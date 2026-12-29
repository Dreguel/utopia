#!/usr/bin/env python3
"""Faux serveur IPTV (Xtream Codes) pour essayer UTOPIA sans abonnement.

    python3 outils/serveur.py [--port 8099] [--films 6000] [--series 1200] [--chaines 2500]

Compte : essai / essai. Titres inventés, affiches dessinées, vidéos fabriquées avec ffmpeg (un compteur
est incrusté dans l'image : on voit à quel moment du film on est).

Pannes, à changer en cours de route : /essai?mode=...
    normal   tout va bien
    panne    le serveur coupe toutes les connexions
    lent     600 Ko/s et 1,5 s d'attente par demande
    une      une seule connexion vidéo à la fois (les autres sont refusées)
    refus    compte refusé (403)
    expire   abonnement expiré
    vide     listes vides
Suivi : /journal (demandes reçues), /etat (ce que l'appli affiche, envoyé par outils/essai.dart).
"""
import argparse, base64, io, json, os, random, re, subprocess, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, unquote, urlparse

A = argparse.ArgumentParser()
A.add_argument('--port', type=int, default=8099)
A.add_argument('--films', type=int, default=6000)
A.add_argument('--series', type=int, default=1200)
A.add_argument('--chaines', type=int, default=2500)
A.add_argument('--dossier', default='/tmp/faux_iptv')
A.add_argument('--rapide', action='store_true', help='vidéos courtes seulement')
O = A.parse_args()
os.makedirs(O.dossier, exist_ok=True)
ETAT = {'mode': 'normal', 'app': {}, 'app_le': 0, 'ordres': []}
JOURNAL, VERROU, OUVERTES = [], threading.Lock(), [0]
rnd = random.Random(7)

# ---------- vidéos : identifiant -> (extension, durée, options ffmpeg, description)
COMPTEUR = "drawtext=text='%{pts\\:hms}':fontsize=h/7:fontcolor=white:box=1:boxcolor=black:x=(w-tw)/2:y=h*0.42"
def mire(t, taille='1280x720', ips=25): return ['-f', 'lavfi', '-i', f'testsrc2=s={taille}:r={ips}', '-f', 'lavfi', '-i', 'sine=440:r=48000', '-t', str(t), '-vf', COMPTEUR]
X264 = ['-c:v', 'libx264', '-preset', 'ultrafast', '-bf', '3', '-b:v', '900k', '-g', '250', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-ac', '2']
L = 120 if O.rapide else 1500
VIDEOS = {
    'film': ('mp4', L, mire(L) + X264 + ['-movflags', '+faststart'], 'Film normal (H.264, stéréo)'),
    'episode': ('mp4', 240, mire(240, '640x360') + X264 + ['-movflags', '+faststart'], 'Épisode très court (4 minutes)'),
    'langues': ('mkv', 600, None, 'Français, québécois, anglais + sous-titres français et forcés'),
    'sansimage': ('mkv', 60, ['-f', 'lavfi', '-i', 'sine=440:r=48000', '-t', '60', '-c:a', 'aac'], 'Fichier sans vidéo'),
    'abime': ('mkv', 60, None, 'Image indéchiffrable, son correct'),
    'chaine': ('ts', 30, mire(30, '640x360') + X264, 'Chaîne en direct (en boucle)'),
    'hevc4k': ('mkv', 300, mire(30, '3840x2160', 24) + ['-c:v', 'libx265', '-preset', 'ultrafast', '-x265-params', 'log-level=error', '-pix_fmt', 'yuv420p10le', '-c:a', 'aac'], '4K HEVC 10 bits'),
}
def ff(args, sortie):
    p = sortie + '.part' + os.path.splitext(sortie)[1]
    subprocess.run(['ffmpeg', '-v', 'error', '-y', *args, p], check=True)
    os.replace(p, sortie)
def chemin(k): return f'{O.dossier}/{k}_{VIDEOS[k][1]}.{VIDEOS[k][0]}'
def fabrique():
    for k, (ext, t, args, _) in VIDEOS.items():
        f = chemin(k)
        if os.path.exists(f): continue
        try:
            if k == 'langues':
                srt = f'{O.dossier}/fr.srt'
                with open(srt, 'w') as h:
                    for i in range(0, t, 3): h.write(f'{i // 3 + 1}\n00:{i // 60:02d}:{i % 60:02d},000 --> 00:{(i + 2) // 60:02d}:{(i + 2) % 60:02d},500\nSous-titre à {i} s\n\n')
                a = ['-f', 'lavfi', '-i', f'testsrc2=s=1280x720:r=25']
                for hz in (440, 330, 550): a += ['-f', 'lavfi', '-i', f'sine={hz}:r=48000']
                a += ['-i', srt, '-i', srt, '-map', '0', '-map', '1', '-map', '2', '-map', '3', '-map', '4', '-map', '5', '-t', str(t), '-vf', COMPTEUR, *X264, '-c:s', 'srt']
                for i, (l, n) in enumerate((('fre', 'VFQ'), ('fre', 'VFF'), ('eng', 'English'))): a += [f'-metadata:s:a:{i}', f'language={l}', f'-metadata:s:a:{i}', f'title={n}']
                for i, n in enumerate(('Français', 'Français forcés')): a += [f'-metadata:s:s:{i}', 'language=fre', f'-metadata:s:s:{i}', f'title={n}']
                ff(a, f)
            elif k == 'abime':
                src = f'{O.dossier}/abime_src.mkv'
                ff(mire(t, '640x360') + X264, src)
                ff(['-i', src, '-c', 'copy', '-bsf:v', 'noise=amount=1'], f)
            elif k == 'hevc4k':
                src = f'{O.dossier}/hevc4k_src.mkv'
                ff(args, src); ff(['-stream_loop', '9', '-i', src, '-c', 'copy'], f)
            else: ff(args, f)
            print('vidéo prête :', k, flush=True)
        except Exception as e: print('vidéo impossible :', k, e, flush=True)
    ETAT['pret'] = True

# ---------- catalogue inventé
M1 = 'Ombre Lumière Rivage Silence Orage Miroir Horizon Secret Tempête Jardin Voyage Mémoire Frontière Royaume Écho Minuit Cascade Labyrinthe Serment Comète'.split()
M2 = 'perdu,de verre,du nord,interdit,des anges,sans fin,écarlate,oublié,du désert,éternel,de papier,des géants,invisible,de cendre'.split(',')
GENRES = 'Action,Comédie,Drame,Science-fiction,Animation,Thriller,Documentaire,Famille,Horreur,Aventure'.split(',')
# Affiches et paysages dessinés pour les essais (aucune vraie affiche)
AFFICHES = "Les sables,Au large,Sous-bois,Totalité,Le dernier étage,La maison vide,Plein sud,Nébula,Seuls là-haut,Blanc,Témoin,Vertiges,La marche,Le gardien du phare,Racines,Les cimes,Elle et lui,Minuit rose,Aurore,Métal froid,Le signal,Orage,La rivière rouge,Chlorophylle,Soleil noir,Duel au crépuscule,Iris,Parallèles,L'hiver dernier,Ascension,La fugue,Orbite 9,Nocturne,Kilomètre zéro,Ambre,Le cercle,Tour de nuit,Étoile filante,Brume,Utopia".split(',')
FONDS = ['desert', 'mer', 'foret', 'cimes', 'espace']
DE = [0, 1, 2, 4, 0, 3, 0, 4, 4, 3, 4, 3, 0, 1, 0, 3, 3, 4, 0, 4, 4, 1, 1, 2, 4, 0, 4, 3, 3, 3, 3, 4, 2, 1, 0, 2, 0, 4, 2, 0]
def nom_beau(i): return AFFICHES[i % 40] + (f' {i // 40 + 1}' if i >= 40 else '')
CHAINES = [(n, c) for n, c in [('TF1 FHD', 1), ('TF1 HD', 1), ('TF1 SD', 1), ('FRANCE 2 FHD', 1), ('FRANCE 2 HD', 1), ('FRANCE 3 HD', 1), ('M6 FHD', 1), ('M6 HD', 1), ('ARTE HD', 1), ('CANAL+ FHD', 1), ('FRANCE 5 HD', 1), ('W9 HD', 1), ('TMC HD', 1), ('CINE+ FRISSON HD', 3), ('GULLI HD', 6), ('LCI HD', 1), ('RTP 1 HD', 4), ('RTP 2 HD', 4), ('SIC HD', 4), ('BBC ONE HD', 5)]]
def titre(): return f'{rnd.choice(M1)} {rnd.choice(M2)}'
MAINT = int(time.time())
CAT_V = [{'category_id': str(i + 1), 'category_name': f'FR | {g}'} for i, g in enumerate(GENRES)] + [{'category_id': '90', 'category_name': 'ESSAIS'}]
CAT_S = [{'category_id': str(i + 1), 'category_name': f'FR | SERIES {g}'} for i, g in enumerate(GENRES)]
CAT_L = [{'category_id': str(i + 1), 'category_name': c} for i, c in enumerate(('FR | GENERALISTES', 'FR | SPORTS', 'FR | CINEMA', 'PT | GERAL', 'UK | GENERAL', 'FR | ENFANTS'))]
SPECIAUX = {1: 'film', 2: 'langues', 3: 'hevc4k', 4: 'sansimage', 5: 'abime'}
NOMS = {1: 'Essai film normal', 2: 'Essai langues et sous-titres', 3: 'Essai 4K HEVC', 4: 'Essai sans image', 5: 'Essai image abimee'}
def films(b): return [{'num': i, 'name': NOMS.get(i) or f'FR - {nom_beau(i - 6)} (MULTI) ({rnd.randint(1980, 2026)}) FHD', 'stream_type': 'movie', 'stream_id': i, 'stream_icon': f'{b}/affiche/{(i - 6) % 40}.jpg', 'rating': str(round(rnd.uniform(3, 9.5), 1)), 'added': str(MAINT - (i + 5000 * (i in NOMS)) * 3600), 'category_id': '90' if i in NOMS else str(rnd.randint(1, 10)), 'container_extension': VIDEOS[SPECIAUX.get(i, 'film')][0]} for i in range(1, O.films + 1)]
def series(b): return [{'num': i, 'name': {1: 'Essai épisodes courts', 2: "Je s'appelle Groot"}.get(i) or nom_beau(i * 7 + 1), 'series_id': i, 'cover': f'{b}/affiche/{(i * 7 + 1) % 40}.jpg', 'plot': 'Une histoire inventée pour les essais.', 'genre': rnd.choice(GENRES), 'releaseDate': f'{rnd.randint(1990, 2026)}-01-01', 'last_modified': str(MAINT - i * 5000), 'rating': str(round(rnd.uniform(4, 9.5), 1)), 'backdrop_path': [f'{b}/fond/{DE[(i * 7 + 1) % 40]}.jpg'], 'category_id': str(rnd.randint(1, 10))} for i in range(1, O.series + 1)]
def chaines(b): return [{'num': i, 'name': {1: 'FR: beIN SPORTS 1 FHD', 7: 'FR: beIN SPORTS 2 HD', 13: 'FR: CANAL+ SPORT', 2: 'FR: Télé Une FHD', 8: 'FR: Télé Une HD', **{20 + k: f"{('FR', 'FR', 'FR', 'FR', 'PT', 'UK', 'FR')[c]}| {n}" for k, (n, c) in enumerate(CHAINES)}}.get(i) or f'FR: Chaîne {i}' + (' FHD' if i % 3 else ' HD'), 'stream_type': 'live', 'stream_id': 100000 + i, 'stream_icon': f'{b}/logo/{i}.png', 'epg_channel_id': f'c{i}', 'added': str(MAINT), 'category_id': str(CHAINES[i - 20][1] if 20 <= i < 20 + len(CHAINES) else i % 6 + 1), 'tv_archive': int(i % 5 == 0 or 20 <= i < 33), 'tv_archive_duration': 3 if i % 5 == 0 or 20 <= i < 33 else 0} for i in range(1, O.chaines + 1)]
def infos_serie(b, sid):
    eps = {str(s): [{'id': str(sid * 1000 + s * 100 + n), 'episode_num': n, 'title': f'Essai - S{s:02d}E{n:02d} - Partie {n}', 'container_extension': 'mp4', 'season': s, 'info': {'plot': 'Résumé inventé.', 'duration_secs': 240, 'movie_image': f'{b}/fond/{n}.jpg'}} for n in range(1, 6)] for s in (1, 2)}
    return {'info': {'name': 'Essai', 'plot': 'Une histoire inventée pour les essais.', 'genre': 'Drame', 'backdrop_path': [f'{b}/fond/{sid % 20}.jpg']}, 'episodes': eps, 'seasons': []}
EQUIPES = ['Paris SG', 'Marseille', 'Lyon', 'Bordeaux', 'Porto', 'Benfica', 'Sporting', 'Lille', 'Nantes', 'Rennes']
PROGS = ['Le grand journal', 'Série : Les cimes', 'Enquête à la une', 'Au large', 'La cuisine de Zoé', 'Sous-bois', 'Météo', 'Nébula', 'Questions pour tous', 'Les sables', 'Série : Les disparus du lac', 'La rivière rouge']
def guide(sid, passe=False, n=6):
    out, t = [], MAINT - MAINT % 1800 - (6 * 3600 if passe else 1800); sport = (sid - 100000) % 6 == 1
    for i in range(20 if passe else n):
        f = lambda x: time.strftime('%Y-%m-%d %H:%M:%S', time.gmtime(x))
        d = 1800 if passe else 6300 if sport and i % 2 == 0 else [1800, 600, 3600, 5400, 2700][(sid + i) % 5]
        h = (t // 3600 + (sid // 12)) % 10
        titre_e = f'Football : Ligue 1. {EQUIPES[h]} - {EQUIPES[(h + 3) % 10]}' if sport and i % 2 == 0 else PROGS[(sid * 3 + i) % len(PROGS)]
        out.append({'title': base64.b64encode(titre_e.encode()).decode(), 'description': base64.b64encode('Programme inventé, avec un résumé un peu long pour voir.'.encode()).decode(), 'start': f(t), 'end': f(t + d), 'start_timestamp': str(t), 'stop_timestamp': str(t + d), 'has_archive': int(t < MAINT)}); t += d
    return {'epg_listings': out}
CACHE = {}
def image(genre, n):
    k = (genre, n)
    if k in CACHE: return CACHE[k]
    from PIL import Image, ImageDraw
    if genre in ('affiche', 'fond'):
        d = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'decors'); b = io.BytesIO()
        if genre == 'fond': CACHE[k] = open(f'{d}/{FONDS[n % 5]}.jpg', 'rb').read(); return CACHE[k]
        Image.open(f'{d}/planche.jpg').convert('RGB').crop((n % 8 * 240, n % 40 // 8 * 360, n % 8 * 240 + 240, n % 40 // 8 * 360 + 360)).save(b, 'JPEG', quality=92); CACHE[k] = b.getvalue(); return CACHE[k]
    if 20 <= n < 20 + len(CHAINES):
        from PIL import ImageFont
        t = re.sub(r' (FHD|HD|SD)$', '', CHAINES[n - 20][0]); im = Image.new('RGBA', (360, 200)); ImageDraw.Draw(im).text((180, 100), t, anchor='mm', fill='white', font=ImageFont.load_default(300 / max(4, len(t)) * 1.5)); b = io.BytesIO(); im.save(b, 'PNG'); CACHE[k] = b.getvalue(); return CACHE[k]
    w, h = {'affiche': (300, 450), 'fond': (1280, 720), 'logo': (200, 120)}[genre]
    r = random.Random(f'{genre}{n}'); c1, c2 = [tuple(r.randint(10, 190) for _ in 'rgb') for _ in 'ab']
    im = Image.new('RGB', (1, h)); im.putdata([tuple(int(a + (b - a) * y / h) for a, b in zip(c1, c2)) for y in range(h)]); im = im.resize((w, h)); d = ImageDraw.Draw(im)
    for _ in range(5): x, y, q = r.randint(0, w), r.randint(0, h), r.randint(h // 12, h // 4); d.ellipse((x - q, y - q, x + q, y + q), fill=tuple(r.randint(30, 230) for _ in 'rgb'))
    b = io.BytesIO(); im.save(b, 'PNG' if genre == 'logo' else 'JPEG'); CACHE[k] = b.getvalue(); return CACHE[k]

class S(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass
    def rep(self, data, type_='application/json', code=200, extra=()):
        b = data if isinstance(data, bytes) else json.dumps(data, ensure_ascii=False).encode()
        self.send_response(code); self.send_header('Content-Type', type_); self.send_header('Content-Length', str(len(b)))
        for k, v in extra: self.send_header(k, v)
        self.end_headers()
        if self.command != 'HEAD': self.wfile.write(b)
    def couper(self): self.close_connection = True; self.connection.close()
    def do_HEAD(self): self.do_GET()
    def do_POST(self):
        b = self.rfile.read(int(self.headers.get('Content-Length', 0)))
        if self.path.startswith('/etat'):
            ETAT['app'] = json.loads(b); ETAT['app_le'] = time.time(); o, ETAT['ordres'] = ETAT['ordres'], []
            return self.rep(o)
        self.rep({})
    def do_GET(self):
        u = urlparse(self.path); q = {k: v[0] for k, v in parse_qs(u.query).items()}; p = unquote(u.path); base = f"http://{self.headers.get('Host')}"
        # commandes du robot, jamais touchées par les pannes
        if p == '/essai':
            if 'mode' in q: ETAT['mode'] = q['mode']
            if 'ordre' in q: ETAT['ordres'].append(q['ordre'])
            if 'vider' in q: JOURNAL.clear()
            return self.rep({'mode': ETAT['mode'], 'pret': ETAT.get('pret', False), 'connexions': OUVERTES[0]})
        if p == '/etat': return self.rep({**ETAT['app'], 'age': round(time.time() - ETAT['app_le'], 1)})
        if p == '/journal': return self.rep(JOURNAL[-400:])
        mode = ETAT['mode']
        with VERROU: JOURNAL.append({'t': round(time.time(), 2), 'chemin': p, **({'action': q['action']} if 'action' in q else {}), **({'range': self.headers['Range']} if self.headers.get('Range') else {}), 'mode': mode})
        if mode == 'panne': return self.couper()
        if mode == 'lent': time.sleep(1.5)
        if p.startswith(('/affiche/', '/fond/', '/logo/')):
            _, g, n = p.split('/'); return self.rep(image(g, int(re.sub(r'\D', '', n) or 0)), 'image/png' if g == 'logo' else 'image/jpeg', extra=[('Cache-Control', 'max-age=3600')])
        if mode == 'refus': return self.rep({}, code=403)
        if p == '/player_api.php': return self.api(q, base, mode)
        m = re.match(r'^/(movie|series|live|timeshift)/[^/]+/[^/]+/(?:.*/)?(\d+)\.?(\w*)$', p)
        if m and mode == 'reel':
            # comme un vrai panneau : une adresse à usage court, puis un autre chemin, le tout loin d'ici
            time.sleep(.35)
            if m[1] != 'live': return self.rep(b'', code=302, extra=[('Location', f'{base}/jeton/{time.time():.3f}{p}')])
        j = re.match(r'^/jeton/[\d.]+/(movie|series)/[^/]+/[^/]+/(\d+)\.?(\w*)$', p)
        if j: time.sleep(.35); return self.video(j[1], int(j[2]), j[3], base)
        if m: return self.video(m[1], int(m[2]), m[3], base)
        self.rep({'erreur': 'inconnu'}, code=404)
    def api(self, q, base, mode):
        bon = q.get('username') == 'essai' and str(q.get('password', '')).startswith('e'); a = q.get('action')
        if not a or not bon:
            return self.rep({'user_info': {'auth': int(bon), 'username': q.get('username'), 'status': 'Expired' if mode == 'expire' else 'Active', 'exp_date': str(MAINT + (-86400 if mode == 'expire' else 90 * 86400)), 'active_cons': str(OUVERTES[0]), 'max_connections': '1' if mode == 'une' else '3'}, 'server_info': {'url': 'essai', 'timestamp_now': int(time.time()), 'timezone': 'UTC'}})
        listes = {'get_vod_categories': lambda: CAT_V, 'get_series_categories': lambda: CAT_S, 'get_live_categories': lambda: CAT_L, 'get_vod_streams': lambda: films(base), 'get_series': lambda: series(base), 'get_live_streams': lambda: chaines(base)}
        if a in listes:
            if mode == 'vide': return self.rep([])
            if a not in CACHE: CACHE[a] = json.dumps(listes[a](), ensure_ascii=False).encode()
            return self.rep(CACHE[a])
        if a == 'get_vod_info': i = int(q.get('vod_id', 0)); return self.rep({'info': {'plot': f"Film inventé. {VIDEOS[SPECIAUX.get(i, 'film')][3]}.", 'genre': 'Essai', 'cast': 'Personne', 'duration': '00:25:00', 'releasedate': '2026-01-01', 'rating': '7.5', 'backdrop_path': [f'{base}/fond/{i % 20}.jpg']}, 'movie_data': {'stream_id': i}})
        if a == 'get_series_info': return self.rep(infos_serie(base, int(q.get('series_id', 0))))
        if a in ('get_short_epg', 'get_simple_data_table'): return self.rep(guide(int(q.get('stream_id', 0)), a != 'get_short_epg', int(q.get('limit', 6))))
        self.rep([])
    def video(self, genre, i, ext, base):
        k = {'movie': SPECIAUX.get(i, 'film'), 'series': 'episode'}.get(genre, 'chaine'); f = chemin(k)
        if ETAT['mode'] == 'morte' and i == 100002: return self.rep({}, code=404)
        if ext == 'm3u8': return self.rep(('#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:30\n#EXT-X-MEDIA-SEQUENCE:0\n' + f'#EXTINF:30,\n{base}/live/essai/essai/{i}.ts\n' * 3).encode(), 'application/vnd.apple.mpegurl')
        if not os.path.exists(f): return self.rep({}, code=404)
        with VERROU:
            if ETAT['mode'] == 'une' and OUVERTES[0] > 0: refuse = True
            else: refuse = False; OUVERTES[0] += 1
        if refuse: JOURNAL.append({'t': round(time.time(), 2), 'refuse': k}); return self.rep({}, code=403)
        try:
            taille = os.path.getsize(f); direct = k == 'chaine'; d, e = 0, taille - 1
            m = re.match(r'bytes=(\d+)-(\d*)', self.headers.get('Range') or '')
            if m and not direct:
                d = int(m[1]); e = min(int(m[2] or e), e)
                if d >= taille: return self.rep({}, code=416, extra=[('Content-Range', f'bytes */{taille}')])
                self.send_response(206); self.send_header('Content-Range', f'bytes {d}-{e}/{taille}')
            else: self.send_response(200)
            self.send_header('Content-Type', 'video/mp2t' if direct else 'video/mp4')
            if direct: self.send_header('Connection', 'close'); self.close_connection = True
            else: self.send_header('Accept-Ranges', 'bytes'); self.send_header('Content-Length', str(e - d + 1))
            self.end_headers()
            if self.command == 'HEAD': return
            with open(f, 'rb') as h:
                h.seek(d); reste = e - d + 1; t0 = time.time(); env = 0; debit = taille / 30
                while True:
                    if ETAT['mode'] == 'panne': return self.couper()
                    b = h.read(min(64 << 10, reste) if not direct else 32 << 10)
                    if not b:
                        if direct: h.seek(0); continue
                        return
                    self.wfile.write(b); reste -= len(b); env += len(b)
                    if direct and env > debit * (time.time() - t0 + 6): time.sleep(.1)
                    if ETAT['mode'] == 'reel': time.sleep(len(b) / 4e6)
                    if ETAT['mode'] == 'lent': time.sleep(len(b) / 600e3)
        except (BrokenPipeError, ConnectionResetError, OSError): self.close_connection = True
        finally:
            with VERROU: OUVERTES[0] -= 1

if __name__ == '__main__':
    threading.Thread(target=fabrique, daemon=True).start()
    print(f'Faux serveur IPTV : http://127.0.0.1:{O.port}  (essai / essai)', flush=True)
    ThreadingHTTPServer(('0.0.0.0', O.port), S).serve_forever()
