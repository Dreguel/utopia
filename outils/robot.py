#!/usr/bin/env python3
"""Robot : utilise la vraie appli sur un Android branché ou simulé (adb) et note tout ce qui cloche.

    python3 outils/robot.py tv|tel [--touches 250] [--graine 1] [--sortie /tmp/essais] [--seul film,direct]

L'APK doit être compilé avec -t outils/essai.dart et outils/serveur.py doit tourner sur la même machine.
Rend un code d'erreur si un essai échoue ; rapport.md et captures dans le dossier de sortie.
"""
import argparse, json, os, random, re, subprocess, sys, time, traceback, urllib.error, urllib.request
A = argparse.ArgumentParser(); A.add_argument('ecran', choices=['tv', 'tel']); A.add_argument('--touches', type=int, default=250); A.add_argument('--graine', type=int, default=1); A.add_argument('--sortie', default='/tmp/essais'); A.add_argument('--seul', default=''); A.add_argument('--part', default='1/1'); A.add_argument('--port', default='8099')
O = A.parse_args(); os.makedirs(O.sortie, exist_ok=True)
P = 'com.dreguel.onde'; TV = O.ecran == 'tv'
K = dict(haut=19, bas=20, gauche=21, droite=22, ok=23, retour=4, accueil=3, pause=85, avance=90, suivant=87, menu=82)

def web(chemin):
    with urllib.request.urlopen(f'http://127.0.0.1:{O.port}{chemin}', timeout=8) as r: return json.load(r)
def adb(*a, brut=False, t=40):
    r = subprocess.run(['adb', *a], capture_output=True, timeout=t); return r.stdout if brut else r.stdout.decode(errors='replace').strip()
def sh(c): return adb('shell', c)
def touche(*n, pause=.35):
    for k in n: sh(f'input keyevent {K[k]}'); time.sleep(pause)
def etat(): return web('/etat')
def mode(m): web(f'/essai?mode={m}')
def ordre(o): web(f'/essai?ordre={o}')
def photo(nom):
    b = adb('exec-out', 'screencap', '-p', brut=True)
    with open(f'{O.sortie}/{nom}.png', 'wb') as f: f.write(b)
def appuie_photo(touche_, n, nom, apres=.8, suite=0):
    """Plusieurs appuis puis des photos dans la même commande : l'aperçu ne reste qu'un instant"""
    noms = [nom] + [f'{nom}_s{i}' for i in range(1, suite + 1)]
    sh(f'input keyevent {K[touche_]}; input keyevent ' + ' '.join([str(K[touche_])] * (n - 1)) + f'; sleep {apres}; ' + '; sleep .4; '.join(f'screencap -p /sdcard/{x}.png' for x in noms))
    for x in noms: adb('pull', f'/sdcard/{x}.png', f'{O.sortie}/{x}.png')
def vivant(): return bool(sh(f'pidof {P}'))
def textes(e=None): return [x['t'] for x in (e or etat()).get('textes', [])]
class Rate(Exception): pass
def attendre(quoi, test, t=30):
    fin = time.time() + t; e = {}; morts = 0
    while time.time() < fin:
        e = etat()
        morts = 0 if vivant() else morts + 1
        if morts > 5: raise Rate(f"l'appli s'est fermée en attendant : {quoi}")
        try: r = test(e)
        except (KeyError, TypeError, IndexError): r = None
        if r: return e
        time.sleep(.7)
    l = e.get('lecteur'); print('      sélection à cet instant :', json.dumps(e.get('focus'), ensure_ascii=False), flush=True); raise Rate(f'jamais arrivé en {t} s : {quoi}' + (f' ; lecteur {json.dumps(l, ensure_ascii=False)[:300]}' if l else f' ; écran {textes(e)[:12]}'))
def verifie(ok, quoi):
    if not ok: raise Rate(quoi)
def lancer(froid=True):
    if froid: sh(f'am force-stop {P}'); time.sleep(1)
    sh(f'am start -n {P}/.MainActivity')
    if froid and TV: time.sleep(3); sh('input keyevent 19') # la toute première flèche ne fait que sortir du mode tactile
def fermer(): ordre('fermer'); attendre('fermeture du lecteur', lambda e: 'lecteur' not in e, 15)
def joue(e, mini=0): l = e['lecteur']; return l['joue'] and not l['charge'] and l['position'] > mini
ERREURS0 = lambda: list(etat().get('erreurs', []))

# ---------- essais
def e_demarrage():
    """L'appli s'ouvre et affiche l'accueil"""
    t0 = time.time(); lancer(); attendre("l'accueil avec le catalogue", lambda e: e['age'] < 4 and e['catalogue']['films'] > 1000 and len(e['textes']) > 8 and 'lecteur' not in e, 120)
    time.sleep(3); photo('accueil'); return f'accueil en {time.time() - t0:.0f} s (simulateur, version de test)'
def e_film():
    """Un film se lance, avance rapide, et reprend au bon endroit"""
    ordre('film:1'); attendre('la lecture', lambda e: joue(e, 3), 45); photo('film')
    ordre('aller:600'); attendre('le saut à 10:00', lambda e: joue(e, 604), 40); time.sleep(12); avant = etat()['lecteur']['position']; fermer(); time.sleep(1)
    ordre('film:1'); e = attendre('la reprise', lambda e: joue(e, 5), 45); apres = e['lecteur']['position']; photo('film_reprise'); fermer()
    verifie(abs(apres - avant) < 20, f'quitté à {avant:.0f} s, repris à {apres:.0f} s'); return f'quitté à {avant:.0f} s, repris à {apres:.0f} s'
def e_telecommande():
    """Lecteur à la télécommande : pause, avance, options, retour"""
    if not TV: return 'sans objet sur téléphone'
    ordre('film:1'); attendre('la lecture', lambda e: joue(e, 3), 45); time.sleep(5)
    p = etat()['lecteur']['position']; touche('avance'); attendre("l'avance rapide", lambda e: e['lecteur']['position'] > p + 22, 9)
    touche('pause'); attendre('la pause', lambda e: not e['lecteur']['joue'], 8); touche('pause'); attendre('la relance', lambda e: e['lecteur']['joue'], 8)
    touche('bas', 'bas', 'bas'); time.sleep(1); f = etat().get('focus') or {}; photo('options')
    for _ in range(4): # un retour de trop quitterait l'appli
        if 'lecteur' in etat(): touche('retour', pause=1.6)
    attendre('la sortie du lecteur', lambda e: 'lecteur' not in e, 10); return f"sélection sur « {' '.join(f.get('textes', []))} »"
def ou(e=None): f = (e or etat()).get('focus') or {}; return f"{f.get('nom', '')}[{' '.join(x for x in f.get('textes', []) if x)[:30]}]"
def aller_sur(*mots):
    """Télécommande : descend jusqu'aux options du lecteur puis va à droite jusqu'au bouton voulu."""
    chemin = []
    for k in ['bas'] * 4 + ['droite'] * 7:
        o = ou(); chemin.append(o)
        if any(m in o for m in mots): return o
        if k == 'bas' and any(m in o for m in ('Audio', 'suivant', 'Vitesse', 'Favori', 'Chaînes')): k = 'droite'
        touche(k, pause=.9)
    raise Rate(f'bouton {mots[0]} introuvable à la télécommande : {" > ".join(chemin)}')
def e_intro():
    """Intro Bibliothèque : la vidéo, le plan dessiné avec les affiches (13 à 16,6 s), puis la vidéo."""
    sh('logcat -c')
    for k, d in enumerate((9, 12, 13, 14, 15, 17, 34)): # le simulateur met plusieurs secondes par photo : une par passage
        avant = int(sh("logcat -d | grep -c 'MediaPlayerNative: info/warning (3, 0)'") or 0); ordre('intro')
        fin = time.time() + 40
        while time.time() < fin and int(sh("logcat -d | grep -c 'MediaPlayerNative: info/warning (3, 0)'") or 0) <= avant: time.sleep(.8)
        t0 = time.time(); time.sleep(d - .5); a = time.time() - t0; photo('intro_tmp'); b = time.time() - t0
        os.rename(f'{O.sortie}/intro_tmp.png', f'{O.sortie}/intro_{k}_{a:04.1f}_a_{b:04.1f}'.replace('.', '-') + '.png'); time.sleep(max(0, 32 - b))
    verifie(vivant(), "l'appli tourne encore après l'intro")
def e_pellicule():
    """Intro Pellicule : la vidéo entière, puis l'appli"""
    ordre('intro:pelli')
    for i, d in enumerate((7, 6, 5, 25)): time.sleep(d); photo(f'pelli_{i}')
    verifie(vivant(), "l'appli tourne encore après l'intro")
def e_nouvelan():
    """Intro du Nouvel An : le film entier, puis l'appli"""
    ordre('intro:nouvelan')
    for i, d in enumerate((4, 3, 3, 20)): time.sleep(d); photo(f'an_{i}')
    verifie(vivant(), "l'appli tourne encore après l'intro")
def e_annee():
    """Ton année UTOPIA : toutes les pages, jusqu'au résumé, puis Fermer"""
    ordre('annee'); attendre('la première page', lambda e: any('ton année' in t for t in textes(e)), 15); time.sleep(2.5); photo('annee_0')
    for i in range(1, 9):
        if any(t == 'Revoir' for t in textes()): break
        touche('droite') if TV else sh('input tap 900 1200'); time.sleep(2.6); photo(f'annee_{i}')
    attendre('le résumé', lambda e: 'Revoir' in textes(e), 12); time.sleep(2); photo('annee_fin')
    if TV: verifie('Fermer' in ou(), f'sélection : {ou()}')
    touche('ok') if TV else touche('retour'); attendre('la fermeture', lambda e: 'Revoir' not in textes(e), 8)
def e_fiche():
    """Fiche d'un film : avis, listes, saga, acteurs, page d'un acteur ; fiche série : « où j'en étais »"""
    ordre('tmdb'); time.sleep(3); ordre('fiche:1'); attendre('la fiche', lambda e: any(t in ('Lecture', 'Regarder', 'Reprendre') for t in textes(e)), 20); time.sleep(3); photo('fiche')
    if TV:
        touche('droite', pause=1); touche('droite', pause=1); verifie('Ton avis' in ou(), f'sélection : {ou()}'); touche('ok', pause=1.5); photo('fiche_avis'); touche('ok', pause=1.5); verifie('J’aime' in ou(), f'après le choix : {ou()}')
        for _ in range(8):
            if any(t.startswith('Acteur Num') for t in etat()['focus'].get('textes', [])) or 'AN' in ou(): break
            touche('bas', pause=1); photo('fiche_saga') if 'fiche_saga' not in vus_photos else None; vus_photos.add('fiche_saga')
        photo('fiche_acteurs'); touche('ok', pause=4); photo('acteur'); attendre('la page acteur', lambda e: any('dans ton abonnement' in t for t in textes(e)), 15); touche('retour', pause=1.5)
    else:
        for i in range(3): sh('input swipe 500 1700 500 700 400'); time.sleep(1.5); photo(f'fiche_bas_{i}')
    ordre('fermer'); time.sleep(1); ordre('serie:3'); attendre('la série', lambda e: any(t.startswith(('Lecture', 'Reprendre')) for t in textes(e)), 20); time.sleep(2); photo('serie')
    t = [x for x in etat()['textes'] if x['t'] == 'Où j’en étais ?']
    if t: sh(f"input tap {t[0]['x']} {t[0]['y']}"); time.sleep(3); photo('recap')
    ordre('fermer'); return 'avec « où j’en étais »' if t else 'série jamais commencée'
vus_photos = set()
def e_surprise():
    """Surprends-moi : un titre sort, un autre au second tirage"""
    ordre('surprise'); attendre('un titre', lambda e: 'Regarder' in textes(e), 40); time.sleep(2); photo('surprise'); a = textes()
    if TV: touche('droite', 'ok'); time.sleep(5); attendre('un autre titre', lambda e: 'Regarder' in textes(e), 25); photo('surprise_2'); verifie(textes() != a, 'toujours le même titre')
    ordre('fermer')
def bulle(nom):
    for _ in range(12):
        if nom in ou(): break
        touche('droite', pause=1.2)
    verifie(nom in ou(), f'bulle « {nom} » introuvable : {ou()}'); touche('ok', pause=2.5)
def e_tri():
    """Films : trier de A à Z et filtrer par note, à la télécommande"""
    ordre('catalogue'); time.sleep(5); photo('tri_0'); verifie('Nouveautés' in textes(), 'lignes absentes')
    if TV:
        touche('haut', 'haut', pause=1.5); bulle('Tous les rayons'); verifie('volet' in ou(), f'volet de gauche : {ou()}'); photo('volet'); touche('ok', pause=3); photo('rayon')
        touche('haut', 'haut', pause=1)
        for _ in range(4):
            if 'Trier' in ou(): break
            touche('droite', pause=1)
        verifie('Trier' in ou(), f'bouton Trier inaccessible : {ou()}'); touche('ok', pause=2); photo('tri_panneau'); touche('bas', 'bas', 'bas', 'bas', pause=.5); touche('ok', pause=5)
        attendre('le titre « Tous les films »', lambda e: 'Tous les films' in textes(e), 15); photo('tri_az')
    ordre('fermer')
def e_minuterie():
    """Minuterie : l'avertissement, on repousse, puis elle coupe vraiment"""
    ordre('film:1'); attendre('la lecture', lambda e: joue(e, 3), 60); ordre('minuterie:25')
    attendre("l'avertissement", lambda e: any('Bonne nuit' in t for t in textes(e)), 20); time.sleep(1); photo('minuterie')
    if TV: verifie('Encore' in ou(), f'sélection : {ou()}'); touche('ok')
    else: ordre('minuterie:1000'); t = [x for x in etat()['textes'] if x['t'].startswith('Encore')][0]; sh(f"input tap {t['x']} {t['y']}")
    attendre('la suite du film', lambda e: joue(e, 5) and not any('Bonne nuit' in t for t in textes(e)), 15); time.sleep(3); ordre('minuterie:7')
    attendre("l'arrêt", lambda e: 'lecteur' not in e, 40)
def e_pause():
    """En pause : résumé, acteurs, heure de fin"""
    ordre('film:1'); attendre('la lecture', lambda e: joue(e, 3), 60); time.sleep(6)
    if TV: touche('pause')
    else:
        ordre('pause'); time.sleep(3)
        if not etat()['lecteur']['commandes']: sh('input tap 1200 850')
    time.sleep(4); photo('pause')
    attendre("l'heure de fin", lambda e: any(t.startswith('Fin à') for t in textes(e)), 8); fermer()
def e_neige():
    """Ce que coûte la neige, à l'accueil puis en naviguant : sans (0), avec (1)"""
    lancer(); time.sleep(20); touche('bas', pause=1); out = []
    for n in (0, 1, 0, 1):
        ordre(f'neige:{n}'); time.sleep(10); ordre(f'mesure:repos{n}'); time.sleep(13)
        ordre(f'mesure:navigue{n}')
        for _ in range(7): touche('droite', 'droite', 'gauche', pause=.3)
        time.sleep(6); photo(f'neige_{n}')
    return ' / '.join(l[7:] for l in sh("logcat -d | grep -o 'MESURE .*'").strip().split('\n')[-8:])
def e_profils():
    """Choix du profil : une grande image derrière, dès le démarrage à froid"""
    ordre('profil:Lea'); time.sleep(8)
    for k in range(2): # la première fois, l'appli retient les images ; ensuite elles sont là tout de suite
        lancer(); time.sleep(6); touche('haut', pause=2.5); photo(f'profils_{k}_debut'); time.sleep(6); photo(f'profils_{k}')
        attendre('« Qui regarde ? »', lambda e: any('Qui regarde' in t['t'] for t in e['textes']), 25)
    touche('ok', pause=3)
def e_format():
    """Changer le format de l'image à la télécommande : la sélection reste, et le film répond encore"""
    if not TV: return 'sans objet sur téléphone'
    ordre('film:1'); attendre('la lecture', lambda e: joue(e, 3), 45); suivi = [ou()]; time.sleep(6); suivi.append(ou())
    touche('haut', pause=.6)
    for tour in range(5):
        touche('bas', pause=.6) # les commandes repartent pour 6 s
        aller_sur('Original', 'Remplir', 'Étirer', 'Forcer'); touche('ok', pause=2); e = attendre('le panneau du format', lambda e: any("Format de l'image" in t for t in textes(e)), 8); photo(f'format_{tour}'); a = ou(e)
        verifie(e['focus'] and not e['focus']['fige'] and e['focus']['textes'], f'rien de sélectionné dans le panneau : {a}')
        touche('bas', pause=.8); b = ou(); verifie(a != b, f'la sélection ne bouge pas dans le panneau : {a}'); touche('ok', pause=[.2, 1.5, 5.5, .2, 1.5][tour]); e = etat(); c = ou(e); photo(f'format_{tour}_apres'); print(f'      tour {tour} : {a} > {b} > choix > {c}', flush=True)
        verifie(e['focus'] and not e['focus']['fige'] and c not in ('[]', ''), f'plus rien de sélectionné après le choix : {c}')
    time.sleep(6); p = etat()['lecteur']['position']; touche('avance'); attendre("que le film réponde encore", lambda e: e['lecteur']['position'] > p + 20, 9); touche('retour', 'retour', pause=1.2); attendre('la sortie du lecteur', lambda e: 'lecteur' not in e, 10)
def e_langues():
    """Version française choisie, sous-titres désactivés"""
    ordre('film:2'); e = attendre('la lecture', lambda e: joue(e, 4), 45); photo('langues'); l = e['lecteur']; fermer(); return f"audio {l['audio']}, sous-titres {l['sous_titres']}"
NATIF = lambda: 'LecteurActivity' in sh("dumpsys activity activities | grep -E 'ResumedActivity'")
def e_groot():
    """Groot : sur TV le lecteur natif habillé UTOPIA (commandes, aperçu, panneaux, 4K), sur téléphone le lecteur UTOPIA"""
    def natif():
        fin = time.time() + 40
        while time.time() < fin and not NATIF(): time.sleep(1)
        verifie(NATIF(), "le lecteur natif ne s'ouvre pas")
    ordre('episode:2:2:1')
    if not TV: attendre('la lecture', lambda e: joue(e, 2), 60); verifie(not NATIF(), 'lecteur natif sur téléphone'); photo('groot'); fermer(); return 'lecteur UTOPIA'
    natif(); time.sleep(6); touche('ok', pause=1); photo('groot_commandes'); touche('ok', pause=1)
    touche('haut', 'bas', 'bas', pause=.6); photo('groot_options'); touche('ok', pause=1.5); photo('groot_pistes'); touche('retour', pause=1); verifie(NATIF(), 'Retour dans un panneau quitte le lecteur')
    touche('droite', 'ok', pause=1.2); photo('groot_image'); touche('retour', pause=1); time.sleep(5)
    appuie_photo('droite', 4, 'groot_apercu'); time.sleep(4); appuie_photo('droite', 5, 'groot_apercu2'); time.sleep(20); photo('groot'); touche('retour', pause=3); time.sleep(2); print('      ', [x for x in etat()['erreurs'] if 'perçu' in x], flush=True)
    verifie(not NATIF(), 'Retour ne quitte pas le lecteur natif'); attendre('la fermeture', lambda e: 'lecteur' not in e, 20); pos = [v.get('pos') for k, v in etat()['progression'].items() if k == 'ep:2201']; verifie(pos and pos[0] > 60, f'position perdue : {pos}')
    ordre('episode:2:2:2'); natif(); time.sleep(6); photo('groot_2'); touche('retour', pause=3); return f'position gardée : {pos[0]} s'
def e_envoi():
    """Film, épisode, Groot et chaîne envoyés par le téléphone : la TV les ouvre au bon endroit et obéit"""
    if not TV: return 'la TV seulement'
    import hashlib
    ordre('fermer'); time.sleep(3); adb('forward', 'tcp:47811', 'tcp:47811')
    cle = hashlib.sha256(('utopia-tv|http://10.0.2.2:8099|essai|' + etat()['passe']).encode()).hexdigest()
    def dit(chemin, corps=None, c=cle):
        q = urllib.request.Request(f'http://127.0.0.1:47811{chemin}', data=json.dumps(corps).encode() if corps is not None else None, headers={'x-utopia': c})
        with urllib.request.urlopen(q, timeout=15) as r: return json.load(r)
    try: dit('/bonjour', c='faux'); raise Rate('un inconnu est accepté')
    except urllib.error.HTTPError as e: verifie(e.code == 403, f'code {e.code}')
    nom = dit('/bonjour')['name']
    def attend(quoi, t, s=60):
        fin = time.time() + s
        while time.time() < fin:
            e = dit('/etat')
            if t(e): return e
            time.sleep(1)
        raise Rate(f'{quoi} : {e}')
    dit('/lire', {'key': 'movie:1', 'meta': {'type': 'movie', 'id': 1, 'ext': 'mp4', 'title': 'Essai film normal'}, 'pos': 300, 'dur': 1500})
    attend('film à 5:00', lambda e: e['playing'] and not e['loading'] and 300 <= e['pos'] < 340); dit('/commande', {'c': 'seek', 'v': 700}); attend('saut', lambda e: 700 <= e['pos'] < 740 and not e['loading'])
    dit('/commande', {'c': 'toggle', 'v': 0}); attend('pause', lambda e: not e['playing'], 10); photo('envoi_film')
    dit('/lire', {'key': 'ep:2201', 'meta': {'type': 'episode', 'seriesId': 2, 'epId': '2201', 'season': 2, 'ep': 1, 'title': 'Groot'}, 'pos': 40, 'dur': 240})
    attend('Groot', lambda e: NATIF() and e['open'] and e['pos'] >= 38); dit('/commande', {'c': 'stop', 'v': 0}); attend('fermeture de Groot', lambda e: not e['open'], 20)
    dit('/lire', {'key': 'live:100001', 'meta': {}, 'channel': 100001, 'pos': 0, 'dur': 0}); attend('la chaîne', lambda e: e['playing'] and not e['loading']); dit('/commande', {'c': 'stop', 'v': 0}); attend('fermeture', lambda e: not e['open'], 20); return f'TV « {nom} »'
def e_telephone():
    """Le téléphone pilote toute l'appli : flèches, OK, clavier, retour, son ; et le lecteur de Groot"""
    if not TV: return 'la TV seulement'
    import hashlib
    ordre('fermer'); time.sleep(2); adb('forward', 'tcp:47811', 'tcp:47811'); cle = hashlib.sha256(('utopia-tv|http://10.0.2.2:8099|essai|' + etat()['passe']).encode()).hexdigest()
    def dit(chemin, corps=None):
        q = urllib.request.Request(f'http://127.0.0.1:47811{chemin}', data=json.dumps(corps).encode() if corps is not None else None, headers={'x-utopia': cle})
        with urllib.request.urlopen(q, timeout=15) as r: return json.load(r)
    def appuie(*n, pause=.7):
        for k in n: dit('/touche', {'k': k}); time.sleep(pause)
    a = [etat()['focus'], textes()]; appuie('bas'); appuie('bas'); b = [etat()['focus'], textes()]; verifie(a != b, f'les flèches ne bougent rien : {a[0]}')
    appuie(*['gauche'] * 6); time.sleep(2); verifie('menu' in ou(), f'menu de gauche : {ou()}')
    for _ in range(9):
        if 'Recherche' in ou() or ou().startswith('menu-5'): break
        appuie('haut', pause=2.2) # l'état affiché arrive avec un peu de retard
    appuie('ok', pause=2.5); photo('telephone_recherche')
    for _ in range(4):
        if dit('/etat').get('champ'): break
        appuie('haut')
    verifie(dit('/etat').get('champ'), f'champ de recherche introuvable : {ou()}')
    dit('/texte', {'t': 'essai'}); attendre('les résultats', lambda e: any('Essai film normal' in t for t in textes(e)), 15); photo('telephone_texte'); dit('/texte', {'t': 'essai', 'fini': True}); time.sleep(1); appuie('accueil', 'son+')
    ordre('film:1'); attendre('la lecture', lambda e: joue(e, 3), 60); e = dit('/etat'); verifie('Essai film normal' in e['titre'], str(e)); appuie('lecture'); attendre('la pause', lambda e: not e['lecteur']['joue'], 8); appuie('retour', 'retour', 'retour', 'retour', 'retour', pause=1.2); attendre('la sortie', lambda e: 'lecteur' not in e, 10)
    ordre('episode:2:2:1'); fin = time.time() + 40
    while time.time() < fin and not NATIF(): time.sleep(1)
    time.sleep(5); appuie('ok', pause=1.2); photo('telephone_groot'); appuie('retour', pause=2); appuie('retour', pause=2) if NATIF() else None; verifie(not NATIF(), 'Retour ne ferme pas Groot'); attendre('la fermeture', lambda e: 'lecteur' not in e, 20)
def e_mini():
    """Mini-fenêtre : on quitte l'appli pendant un film, il continue dans un coin ; retour en plein écran"""
    if TV: return 'téléphone seulement'
    ordre('film:1'); attendre('la lecture', lambda e: joue(e, 3), 60); p = etat()['lecteur']['position']; sh('input keyevent 3'); time.sleep(6); photo('mini'); d = sh('dumpsys activity activities | grep -i -m3 "pinned"'); verifie('pinned' in d.lower(), 'pas de mini-fenêtre')
    attendre('le film qui continue', lambda e: e['lecteur']['position'] > p + 4, 20); sh(f'am start -n {P}/.MainActivity'); time.sleep(4); photo('mini_retour'); verifie(joue(etat()), 'le film ne continue pas'); fermer()
def e_telechargement():
    """Un film téléchargé : continue écran éteint, reprend après une coupure, puis se regarde sans internet"""
    if TV: return 'téléphone seulement'
    def appuie(t):
        x = [x for x in attendre(f'« {t} »', lambda e: any(x['t'] == t for x in e['textes']), 20)['textes'] if x['t'] == t][-1]; sh(f"input tap {x['x']} {x['y']}"); time.sleep(1.5)
    def dl(e=None): return (e or etat())['telecharges'][0]
    sh(f'pm grant {P} android.permission.POST_NOTIFICATIONS'); mode('lent'); ordre('fiche:1'); time.sleep(5); photo('dl_fiche'); appuie('Télécharger')
    attendre('le début du téléchargement', lambda e: dl(e)['etat'] == 'run' and dl(e)['recu'] > 1_000_000, 40); photo('dl_en_cours'); ordre('telechargements'); time.sleep(4); photo('dl_page')
    sh('input keyevent 3'); time.sleep(3); a = dl()['recu']; n = sh(f'dumpsys notification --noredact | grep -A25 "pkg={P}" | grep -m2 -E "android.t(itle|ext)="'); sh('cmd statusbar expand-notifications'); time.sleep(2); photo('dl_notif'); sh('cmd statusbar collapse'); time.sleep(12); b = dl()['recu']
    verifie(b > a + 2_000_000, f"arrêté en arrière-plan : {a} puis {b}"); verifie('Essai film normal' in n, f'pas de notification : {n}')
    # Balayée des applis récentes : l'appli est fermée, le service continue
    dossier = 'no_backup/telechargements'; taille = lambda: max([int(x) for x in sh(f"run-as {P} sh -c 'stat -c %s {dossier}/*.mkv {dossier}/*.mp4 2>/dev/null'").split() if x.isdigit()] or [0])
    t = (re.findall(r'Task\{[^}]*#(\d+)[^}]*' + re.escape(P), sh('dumpsys activity recents')) or re.findall(r'taskId=(\d+)[^\n]*' + re.escape(P), sh('am stack list')) or [''])[0]; sh(f'am stack remove {t}'); time.sleep(4); vit = P in sh('dumpsys activity activities | grep -E "ResumedActivity|Hist "'); a = taille(); time.sleep(8); b = taille()
    verifie(not vit, f'appli pas fermée (tâche {t})'); verifie(a > 0 and b > a + 1_500_000, f'arrêté appli fermée : {a} puis {b}'); lancer(False)
    e = attendre('la reprise de l’appli', lambda e: e['age'] < 4 and dl(e)['etat'] == 'run', 90); verifie(dl(e)['recu'] >= b, f'reparti en arrière : {b} puis {dl(e)}')
    lancer(); e = attendre('la reprise après fermeture forcée', lambda e: e['age'] < 4 and dl(e)['etat'] == 'run', 90); c = dl(e)['recu']; verifie(c > 1_000_000, f'reparti de zéro : {c}')
    attendre("l'accueil", lambda e: len(e['textes']) > 8, 60); time.sleep(6)
    ordre('film:6'); attendre('un autre film en ligne', lambda e: joue(e, 2), 90); time.sleep(3); x = dl(); time.sleep(5); y = dl(); verifie(x['recu'] == y['recu'], f'télécharge pendant un film en ligne : {x} {y}'); fermer(); mode('normal')
    attendre('la fin du téléchargement', lambda e: dl(e)['etat'] == 'done', 200); f = dl(); verifie(f['recu'] == f['total'], str(f))
    mode('panne'); lancer(); attendre('le mode sans internet', lambda e: e['age'] < 4 and e['hors_ligne'], 120); time.sleep(3); photo('dl_sans_internet'); ordre('telechargements'); time.sleep(3); photo('dl_page_fini')
    appuie('Essai film normal'); attendre('le film sans internet', lambda e: joue(e, 3), 40); ordre('aller:1200'); attendre('le saut à 20:00 sans internet', lambda e: joue(e, 1203), 30); photo('dl_lecture'); fermer(); mode('normal'); return f"{f['total'] // 1_000_000} Mo"
def e_decodeurs():
    """Chaque façon de décoder donne une image, en Full HD et en 4K, et l'appli compte les images perdues"""
    vus = []
    for f in (1, 3):
        ordre(f'film:{f}'); attendre('la lecture', lambda e: joue(e, 2), 60)
        for d in (1, 0): ordre(f'decodeur:{d}'); time.sleep(3); p = etat()['lecteur']['position']; attendre(f'le film {f} avec le décodage {d}', lambda e: joue(e, p + 4), 40); photo(f'decodeur_{f}_{d}')
        fermer(); time.sleep(2)
    return ''
def e_serie():
    """La série maison : annoncée, en tête de l'accueil, se lit, et l'épisode 2 suit"""
    ordre('serie'); time.sleep(9); photo('serie_annonce'); verifie(any('Plus tard' in t for t in textes()), f'pas d’annonce : {textes()[:12]}')
    if TV: touche('ok', pause=2)
    else: x = [x for x in etat()['textes'] if x['t'] == 'Regarder'][-1]; sh(f"input tap {x['x']} {x['y']}")
    attendre('l’épisode 1', lambda e: joue(e, 2), 60); photo('serie_lecture'); d = etat()['lecteur']; ordre(f"aller:{int(d.get('duree', 1500)) - 4}"); time.sleep(12); attendre('l’épisode 2', lambda e: joue(e, 2) and e['lecteur']['position'] < 120, 60); fermer(); time.sleep(3); photo('serie_accueil'); verifie('Série d’essai' in textes(), f'pas sur l’accueil : {textes()[:15]}'); return ''
def e_match():
    """On regarde quoi ? : la partie se lance (vrai serveur de synchro)"""
    ordre('match'); time.sleep(4); photo('match_0'); t = [x for x in etat()['textes'] if x['t'] == 'Lancer une partie'][0]
    touche('ok') if TV else sh(f"input tap {t['x']} {t['y']}")
    attendre('les cartes', lambda e: any(t.startswith('Donne ce code') for t in textes(e)), 60); time.sleep(2); photo('match_1')
    if TV: touche('droite', 'gauche', pause=1.2)
    else:
        for _ in range(3): # le simulateur perd parfois un geste
            sh('input swipe 400 1100 1050 1130 350'); time.sleep(5)
            if any(t.startswith('2 / ') for t in textes()): break
        attendre('la deuxième carte', lambda e: any(t.startswith('2 / ') for t in textes(e)), 15); time.sleep(1.5)
        for _ in range(3):
            sh('input swipe 700 1100 60 1150 300'); time.sleep(4)
            if any(t.startswith('3 / ') for t in textes()): break
    attendre('la troisième carte', lambda e: any(t.startswith('3 / ') for t in textes(e)), 15); photo('match_2'); ordre('fermer')
def e_synchro():
    """Synchro : créer un code (vrai serveur), l'écran relié, puis tout effacer"""
    ordre('synchro'); time.sleep(4); photo('synchro_0'); t = [x for x in etat()['textes'] if x['t'] == 'Créer un code'][0]
    touche('ok') if TV else sh(f"input tap {t['x']} {t['y']}")
    attendre('le code', lambda e: any(t.startswith('À jour') for t in textes(e)), 60); time.sleep(1); photo('synchro_1'); ordre('fermer'); time.sleep(6)
    ordre('synchro:neuf'); attendre('la proposition', lambda e: any(t.startswith('Reprendre «') for t in textes(e)), 30); time.sleep(1); photo('synchro_neuf'); t = [x for x in etat()['textes'] if x['t'].startswith('Reprendre «')][0]
    touche('ok') if TV else sh(f"input tap {t['x']} {t['y']}")
    time.sleep(5); photo('synchro_neuf_2'); ordre('synchro'); attendre('relié sans code', lambda e: any(t.startswith('À jour') for t in textes(e)), 30); ordre('synchro:fin'); time.sleep(6); photo('synchro_2'); verifie('Créer un code' in textes(), 'toujours relié'); ordre('fermer')
def e_veille():
    """Écran de veille, réveillé par une touche ; quiz à deux joueurs"""
    ordre('veille'); time.sleep(6); photo('veille_0'); time.sleep(14); photo('veille_1'); touche('ok') if TV else sh('input tap 500 900'); time.sleep(2); photo('veille_fin')
    ordre('quiz'); time.sleep(3); photo('quiz_0'); touche('droite', 'ok', pause=1) if TV else sh('input tap ' + ' '.join(str(v) for v in [(x['x'], x['y']) for x in etat()['textes'] if x['t'] == '2 joueurs'][0]))
    attendre('la première question', lambda e: any(t.startswith('1 / ') for t in textes(e)), 40); time.sleep(7); photo('quiz_1')
    if TV: touche('bas', 'ok', pause=1); time.sleep(1); photo('quiz_2'); verifie('joueur 2' in ou(), f'sélection : {ou()}'); touche('ok'); time.sleep(4); photo('quiz_3')
    ordre('fermer')
def e_enfant():
    """Temps d'écran d'un enfant : au bout d'une minute, le film s'arrête"""
    ordre('enfant:1'); time.sleep(1); ordre('film:1'); attendre('la fin du temps', lambda e: any('fini pour' in t for t in textes(e)), 110); time.sleep(1); photo('enfant'); verifie(not etat()['lecteur']['joue'], 'le film continue')
    if TV: verifie('accord' in ou(), f'sélection : {ou()}'); touche('ok', pause=2); verifie('lecteur' not in etat(), 'toujours dans le lecteur')
    else: ordre('fermer')
    ordre('enfant:0'); time.sleep(1)
def e_themes():
    """Thèmes de fête à l'accueil et leurs intros"""
    if not TV: return 'le simulateur de téléphone ne le supporte pas (vérifié à part sur TV)'
    for t in ('valentin', 'paques', 'ete', 'halloween'): ordre(f'theme:{t}'); time.sleep(9); photo(f'theme_{t}')
    ordre('theme:original'); time.sleep(4)
    for t in ('valentin', 'halloween'): ordre(f'intro:{t}'); time.sleep(3.2); photo(f'fete_{t}'); time.sleep(2.5); photo(f'fete_{t}_1'); time.sleep(2.5); photo(f'fete_{t}_2'); time.sleep(9)
    verifie(vivant(), "l'appli tourne encore")
def e_accueil():
    """Toutes les lignes de l'accueil, dans l'ordre"""
    lancer(); attendre("l'accueil", lambda e: len(e['textes']) > 8 and e['catalogue']['films'] > 1000, 90); time.sleep(12); vues = []
    for i in range(16):
        for t in textes(): (t in ('Animés', 'Par plateforme', 'Ma liste') or t.startswith(('Films ajoutés', 'Séries ', 'Action', 'Coméd', 'Thrill', 'Drame', 'Horreur', 'Science', 'À voir', 'Continuer', 'Chaînes réc', 'Nouveaux'))) and t not in vues and vues.append(t)
        if i in (0, 3, 6, 9): photo(f'accueil_{i:02d}')
        if TV: touche('bas', pause=1.2)
        else: sh('input swipe 500 1600 500 700 400'); time.sleep(1.2)
    return ' > '.join(vues)
def e_apercu():
    """Aperçu en image quand on avance, avec plusieurs connexions puis une seule ; le film repart au bon endroit"""
    if not TV: return 'à la télécommande seulement'
    for m in ('normal', 'une'):
        mode(m)
        if m == 'une': lancer(); attendre('le catalogue', lambda e: e['catalogue']['films'] > 1000, 60); time.sleep(8)
        ordre('film:1'); attendre('la lecture', lambda e: joue(e, 2), 60); time.sleep(28); print('      ', [x for x in etat()['erreurs'] if 'perçu' in x][-3:], flush=True); p = etat()['lecteur']['position']
        appuie_photo('droite', 8, f'apercu_{m}', .15); attendre('le saut', lambda e: joue(e, p + 70), 40); time.sleep(3)
        appuie_photo('gauche', 6, f'apercu_{m}_retour', .1); time.sleep(8); attendre('la suite', lambda e: joue(e, p + 30), 40); fermer(); time.sleep(2)
    mode('normal')
def e_apercu_reel():
    """Aperçu dans les conditions d'un vrai serveur IPTV : redirection, lenteur, débit limité, MKV puis 4K"""
    if not TV: return 'à la télécommande seulement'
    mode('reel'); lancer(); attendre('le catalogue', lambda e: e['catalogue']['films'] > 1000, 90); time.sleep(5); bilan = []
    for f, n in ((2, 'mkv'), (1, 'mp4'), (3, '4k')):
        ordre(f'film:{f}'); attendre('la lecture', lambda e: joue(e, 2), 90); time.sleep(3 if n == 'mkv' else 40)
        appuie_photo('droite', 7, f'reel_{n}', .1, 2); time.sleep(10); appuie_photo('droite', 4, f'reel_{n}_2', .1, 1); time.sleep(8)
        bilan.append(f"{n} {etat()['lecteur']['position']:.0f} s"); fermer(); time.sleep(2)
    mode('normal'); return ', '.join(bilan) + ' ; ' + ' / '.join(x[22:] for x in etat()['erreurs'] if 'perçu' in x)
def e_apparence():
    """Intros dans Apparence"""
    ordre('apparence'); time.sleep(4); photo('apparence'); touche('retour', pause=1)
def e_lecteur_habituel():
    """Films normaux : jamais le lecteur natif, même après une fermeture forcée en pleine lecture"""
    for f in (1, 2):
        ordre(f'film:{f}'); attendre('la lecture', lambda e: joue(e, 2), 45)
        for _ in range(8): time.sleep(5); verifie(not NATIF(), "le lecteur natif s'est ouvert tout seul")
        photo(f'habituel_{f}'); sh(f'am force-stop {P}'); lancer(); time.sleep(8); ordre(f'film:{f}'); attendre('la lecture après fermeture forcée', lambda e: joue(e, 2), 60); verifie(not NATIF(), 'lecteur natif après fermeture forcée'); fermer()
def e_4k():
    """Film 4K HEVC 10 bits"""
    ordre('film:3'); e = attendre("une image 4K", lambda e: (e['lecteur']['largeur'] or 0) > 3000, 60); time.sleep(12); verifie(not NATIF(), 'lecteur natif hors Groot'); photo('4k'); l = e['lecteur']; fermer(); return f"image {l['largeur']} px"
def e_sans_image():
    """Fichier sans vidéo : l'appli le dit"""
    ordre('film:4'); attendre('le message', lambda e: any('ne contient pas de vidéo' in x for x in e['erreurs']), 45); photo('sans_image'); fermer()
def e_abime():
    """Image indéchiffrable : autres décodages essayés, puis message, jamais l'autre lecteur"""
    ordre('film:5'); attendre('le message', lambda e: any('illisible ici' in x for x in e['erreurs']), 90); verifie(not NATIF(), 'lecteur natif hors Groot'); photo('image_abimee'); fermer()
def e_episodes():
    """Fin d'un épisode très court : la saison 2 s'enchaîne"""
    ordre('episode:1:1:5'); attendre('la lecture', lambda e: joue(e, 3), 45); ordre('aller:232'); e = attendre("l'épisode 1 de la saison 2", lambda e: 'S2' in e['lecteur']['sous'] and joue(e, 1), 60); s = e['lecteur']['sous']; time.sleep(3); fermer()
    p = etat()['progression']; verifie(p.get('ep:1105', {}).get('done') is True, "S1 É5 n'est pas marqué vu"); return s
def e_direct():
    """Chaîne en direct, zapping, puis coupure du serveur"""
    ordre('chaine:0'); a = attendre('la chaîne', lambda e: joue(e, 1), 45)['lecteur']['titre']; time.sleep(5)
    if TV: touche('bas'); attendre('le zapping', lambda e: e['lecteur']['titre'] != a and joue(e, .5), 30)
    photo('direct'); mode('panne'); time.sleep(16); photo('direct_coupe'); mode('normal'); attendre('le retour après la coupure', lambda e: joue(e) and not e['lecteur']['reconnexion'] and not e['lecteur']['erreur'], 90); fermer()
def e_guide():
    """Guide TV en grille, matchs du jour, rappel qui s'affiche pendant un film"""
    ordre('guide'); time.sleep(9); photo('guide_0')
    if TV:
        touche('bas', 'bas', 'droite', 'droite', 'bas', pause=1); time.sleep(3); photo('guide_1'); touche('ok', pause=2); photo('guide_panneau'); verifie(any('Me le rappeler' in t for t in textes()), 'panneau du rappel absent'); touche('ok', pause=2); photo('guide_rappel')
    else: sh('input swipe 900 1200 300 1200 300'); time.sleep(2); photo('guide_1')
    ordre('fermer'); time.sleep(1); ordre('matchs'); attendre('des matchs', lambda e: 'Matchs du jour' in textes(e) and any(' – ' in t and 'SG' in t or ' – Porto' in t or 'Benfica' in t for t in textes(e)), 60); time.sleep(4); photo('matchs')
    ordre('fermer'); time.sleep(1); ordre('film:1'); attendre('la lecture', lambda e: joue(e, 3), 60); ordre('rappel')
    attendre('le bandeau', lambda e: 'Le match de ce soir' in textes(e), 45); time.sleep(1); photo('rappel')
    if TV: verifie('Non merci' in ou(), f'sélection : {ou()}'); touche('ok', pause=2); verifie('lecteur' in etat(), 'le film a été coupé')
    fermer()
def e_equipes():
    """Mes équipes : on en choisit, leurs matchs passent en premier, puis sur l'accueil"""
    ordre('equipes'); time.sleep(3); photo('equipes_0')
    if TV: verifie('Football' in ou(), f'sélection : {ou()}'); [touche('bas', pause=1) for _ in range(3) if not ('Clubs' in ou() or 'Sélections' in ou())]; [touche('droite', pause=1) for _ in range(1) if 'Clubs' in ou()]; touche('ok', pause=1); photo('equipes_selections'); verifie('Maroc' in textes() or 'Portugal' in textes(), 'pas les sélections'); touche('bas', 'bas', 'ok', pause=1); photo('equipes_choix'); verifie('Tu suis' in textes(), 'rien de choisi à la télécommande')
    ordre('fermer'); time.sleep(1); [ordre(f'equipes:foot.club.{x}') for x in ('benfica', 'porto', 'paris-saint-germain', 'marseille', 'sporting')]; time.sleep(1); ordre('equipes'); time.sleep(3); photo('equipes_1'); ordre('fermer'); time.sleep(1)
    ordre('matchs'); attendre('mes matchs', lambda e: 'Tes équipes' in textes(e), 60); time.sleep(3); photo('equipes_matchs'); ordre('fermer'); time.sleep(1)
    if TV:
        time.sleep(45); touche('haut', 'haut', 'haut', 'haut', pause=1)
        for _ in range(9):
            if 'Les matchs de tes équipes' in textes(): break
            touche('bas', pause=1.5)
    else:
        for _ in range(30): # la ligne arrive quand les programmes sont lus ; le simulateur perd parfois un geste
            if 'Les matchs de tes équipes' in textes(): break
            sh('input swipe 500 1500 500 1000 400'); time.sleep(3)
            if _ % 8 == 7: [sh('input swipe 500 700 500 1700 300') for _ in range(6)]
    attendre("la ligne de l'accueil", lambda e: 'Les matchs de tes équipes' in textes(e), 90); time.sleep(3); photo('equipes_accueil')
def e_secours():
    """Une chaîne morte : son autre version prend le relais toute seule"""
    mode('morte'); ordre('chaine:1'); attendre('le relais', lambda e: joue(e, 1) and e['lecteur']['cle'] == 'live:100008', 90); photo('secours'); mode('normal'); fermer()
def e_debit():
    """Test de connexion"""
    ordre('debit'); attendre('le verdict', lambda e: 'Recommencer' in textes(e), 90); time.sleep(1); photo('debit'); t = [x for x in textes() if 'Mb/s' in x or 'ms' in x]; ordre('fermer'); return ' · '.join(t)
def e_deux():
    """Deux chaînes côte à côte : les deux images, le son suit la sélection, plein écran"""
    ordre('deux:3:4'); time.sleep(16); photo('deux')
    if TV: touche('droite', pause=2); photo('deux_droite'); touche('bas', pause=8); photo('deux_zap'); touche('ok'); attendre('le plein écran', lambda e: joue(e, 1), 45); touche('retour', 'retour', 'retour', pause=1.5) if 'lecteur' in etat() else None
    ordre('fermer'); time.sleep(2); verifie(vivant(), "l'appli tourne encore")
def e_deux_boucle():
    """Deux chaînes ouvertes puis fermées, encore et encore, puis un film aussitôt : le son ne plante jamais"""
    pid = sh(f'pidof {P}').strip()
    for i in range(14):
        ordre('deux:1:7'); time.sleep(7); ordre('fermer'); time.sleep(.4 if i % 2 else 2)
        if i % 3 == 2: ordre('film:1'); time.sleep(6); ordre('fermer'); time.sleep(.3)
        verifie(sh(f'pidof {P}').strip() == pid, f"l'appli a planté au tour {i + 1}")
    ordre('film:1'); attendre('un film juste après', lambda e: joue(e, 3), 45); fermer(); return '14 tours'
def e_double_ok():
    """Deux OK rapprochés pendant qu'un film s'ouvre : un seul lecteur, et Retour ne plante pas"""
    if not TV: return 'la TV seulement'
    vues = lambda: int(sh("logcat -d | grep -c 'VideoOutputManager.create'") or 0)
    ordre('film:1'); attendre('la lecture', lambda e: joue(e, 3), 45); fermer(); time.sleep(3); pid = sh(f'pidof {P}').strip()
    for tour in range(6): # à froid, l'ouverture prend plus de deux secondes : c'est là que les OK s'empilent
        lancer(); attendre("l'accueil", lambda e: e['age'] < 4 and len(e['textes']) > 8, 120); time.sleep(5); touche('bas', pause=.5); touche('bas', 'haut', pause=.3); n = vues()
        for _ in range(4 if tour % 2 else 3): touche('ok', pause=(.1, .35, .7)[tour % 3])
        time.sleep(8); m = vues(); print(f'      endroit tour {tour} : {m - n} lecteur(s)'); pid = sh(f'pidof {P}').strip()
        for _ in range(5):
            if 'lecteur' in etat(): touche('retour', pause=2)
        verifie(sh(f'pidof {P}').strip() == pid, "l'appli a planté"); verifie(m - n <= 1, f'{m - n} lecteurs ouverts')
    ordre('fermer')
def e_erreur():
    """Serveur en panne au lancement d'un film : le message, « Réessayer » sélectionné, et ça repart avec OK"""
    mode('panne'); ordre('film:2'); attendre('le message', lambda e: e['lecteur']['erreur'], 240); time.sleep(1); photo('erreur'); o = ou()
    if TV: verifie('Réessayer' in o, f'sélection sur {o}'); touche('droite'); r = ou(); verifie('Retour' in r, f'→ mène à {r}'); touche('gauche')
    mode('normal')
    if TV: touche('ok')
    else:
        b = next(t for t in etat()['textes'] if t['t'] == 'Réessayer'); sh(f"input tap {b['x']} {b['y']}")
    attendre('la reprise', lambda e: joue(e, 2), 60); fermer(); return o
def e_chaines():
    """Liste des chaînes ouverte pendant le direct : la chaîne en cours est sélectionnée, on en change"""
    if not TV: return 'à la télécommande seulement'
    ordre('chaine:3'); a = attendre('la chaîne', lambda e: joue(e, 1), 45)['lecteur']['titre']; time.sleep(8); touche('gauche', pause=1.5); o = ou(); photo('chaines'); verifie(a[:12] in o, f'chaîne {a}, sélection sur {o}')
    touche('bas', 'ok', pause=.8); e = attendre('la chaîne suivante', lambda e: e['lecteur']['titre'] != a and joue(e, .5), 30); b = e['lecteur']['titre']; fermer(); return f'{a} > {b}'
def e_une_connexion():
    """Serveur à une seule connexion : la reprise marche"""
    ordre('film:1'); attendre('la lecture', lambda e: joue(e, 2), 45); ordre('aller:900'); attendre('le saut', lambda e: joue(e, 904), 30); time.sleep(4); fermer()
    mode('une'); ordre('film:1'); e = attendre('la reprise', lambda e: joue(e, 895), 60); fermer(); mode('normal'); return f"repris à {e['lecteur']['position']:.0f} s"
def e_quitter():
    """Touche accueil pendant un film, puis retour dans l'appli"""
    ordre('film:1'); attendre('la lecture', lambda e: joue(e, 3), 45); touche('accueil'); time.sleep(5); verifie(vivant(), "fermée en arrière-plan"); lancer(froid=False); attendre("le retour", lambda e: e['age'] < 3, 25); time.sleep(2); photo('retour_appli'); fermer()
def e_panne_demarrage():
    """Ouverture pendant une panne : pas de blocage, puis tout revient"""
    mode('panne'); lancer(); time.sleep(35); verifie(vivant(), 'fermée pendant la panne'); photo('ouverture_en_panne'); e = etat(); vus = textes(e); mode('normal')
    verifie(e['age'] < 5, "l'appli ne répond plus"); verifie(len(vus) > 2, f'écran vide : {vus}'); lancer(); attendre('le retour du catalogue', lambda e: e['age'] < 4 and e['catalogue']['films'] > 1000 and len(e['textes']) > 8, 120); return f'pendant la panne : {vus[:6]}'
def e_rotation():
    """Téléphone tourné dans tous les sens"""
    if TV: return 'sans objet sur TV'
    sh('settings put system accelerometer_rotation 0')
    for r in (1, 0, 3, 0): sh(f'settings put system user_rotation {r}'); time.sleep(2); photo(f'rotation_{r}')
    verifie(vivant(), 'fermée en tournant')
def memoire(): m = sh(f"dumpsys meminfo {P} | grep -m1 'TOTAL'").split(); return int(m[1]) // 1024 if len(m) > 1 and m[1].isdigit() else 0
def e_endurance():
    """Un film malmené longtemps : pauses, sauts, langue, sorties et reprises ; ni plantage, ni mémoire qui gonfle"""
    lancer(); attendre("l'accueil", lambda e: len(e['textes']) > 8 and e['catalogue']['films'] > 1000, 90); time.sleep(5); pid = sh(f'pidof {P}'); m = []
    for tour in range(7):
        ordre(f'film:{2 if tour % 2 else 1}'); attendre('la lecture', lambda e: joue(e, 1), 60); time.sleep(8)
        for but in ((120 + tour * 40, 40, 400) if tour % 2 else (120 + tour * 60, 40, 700 + tour * 20)): ordre(f'aller:{but}'); attendre(f'le saut à {but}', lambda e: joue(e, but + 1) and e['lecteur']['position'] < but + 40, 40)
        if TV:
            touche('pause'); attendre('la pause', lambda e: not e['lecteur']['joue'], 8); time.sleep(3); touche('pause'); attendre('la relance', lambda e: e['lecteur']['joue'], 8)
            p = etat()['lecteur']['position']; touche('avance', 'avance'); attendre("l'avance", lambda e: joue(e, p + 25), 20)
            touche('bas', pause=.5); aller_sur('Audio'); touche('ok', pause=1.2); touche('bas', 'haut', pause=.3); touche('retour', pause=1.2)
        else:
            for _ in range(4): sh(f"input tap {random.randint(200, 900)} {random.randint(500, 1800)}"); time.sleep(.5)
            ordre('pause'); time.sleep(2); ordre('film:1') if 'lecteur' not in etat() else sh('input keyevent 85'); time.sleep(3)
        time.sleep(20); l = etat()['lecteur']; verifie(not l['erreur'], f"erreur au tour {tour + 1} : {l['erreur']}"); fermer(); time.sleep(3); m.append(memoire()); verifie(sh(f'pidof {P}') == pid, f"l'appli a redémarré au tour {tour + 1}")
    print('      mémoire après chaque tour (Mo) :', m, flush=True); verifie(m[-1] < m[1] + 260, f'la mémoire gonfle : {m}'); return f'7 tours, mémoire {m[1]} → {m[-1]} Mo'
def e_v2():
    """Toutes les pages de la V2, vues comme à la télé ou au téléphone"""
    if TV:
        lancer(); attendre("l'accueil", lambda e: len(e['textes']) > 8 and e['catalogue']['films'] > 1000, 90); time.sleep(8); touche('ok', pause=1) if 'Non merci' in ou() else None; photo('v2_accueil')
        def page(n):
            if 'Non merci' in ou(): touche('ok', pause=1.5)
            touche('retour', pause=2.5); verifie('menu-' in ou(), f'Retour ne mène pas au menu : {ou()}')
            for _ in range(11): touche('haut', pause=.15)
            cible = {1: 'menu-3', 2: 'menu-4', 3: 'menu-1', 4: 'menu-2', 5: 'menu-5', 6: 'menu-6'}[n]
            for _ in range(11):
                time.sleep(1.4)
                if ou().startswith(cible): break
                touche('bas', pause=.2)
            touche('ok', pause=1); time.sleep(6); photo(f'v2_page{n}'); e = etat(); o = ou(e); verifie('menu' not in o and e['focus'] and not e['focus']['fige'], f'page {n} : sélection sur {o}'); return o
        l = [page(1)]; touche('bas', pause=1.5); touche('bas', pause=2); touche('ok', pause=1.5) if 'Non merci' in ou() else None; photo('v2_films_bas'); touche('gauche', pause=2); photo('v2_menu'); verifie('menu-3' in ou(), f'← ouvre le menu : {ou()}'); touche('droite', pause=1.5); touche('haut', 'haut', 'haut', 'haut', pause=1.2); photo('v2_bulles'); bulle('Tous les rayons'); photo('v2_volet_films')
        for _ in range(8): touche('bas', pause=.3)
        touche('ok', pause=4); photo('v2_rayon'); touche('retour', pause=2.5); photo('v2_retour')
        l.append(page(2)); l.append(page(3)); photo('v2_direct'); touche('haut', pause=1.2); bulle('ralistes'); time.sleep(1.5); photo('v2_direct_2'); touche('droite', pause=2.2); photo('v2_qualites'); q = ou(); verifie('qualite-' in q, f'boutons de qualité : {q}'); touche('ok', pause=8); photo('v2_qualite_lue'); fermer(); time.sleep(2)
        touche('menu', pause=2); photo('v2_chaine_menu'); touche('retour', pause=1.5)
        l.append(page(4)); l.append(page(5)); l.append(page(6)); touche('droite', 'ok', pause=2); photo('v2_reglage'); touche('retour', pause=1.5); verifie('reglage-' in ou() or 'Mes appareils' in ou(), f'Retour du réglage : {ou()}'); return ' ; '.join(l)
    lancer(); attendre("l'accueil", lambda e: len(e['textes']) > 8, 90); time.sleep(8); photo('v2_tel_accueil')
    for n in ('Films', 'Séries', 'Direct', 'Recherche'):
        t = [x for x in etat()['textes'] if x['t'] == n][-1]; sh(f"input tap {t['x']} {t['y']}"); time.sleep(6); photo(f'v2_tel_{fold(n)}')
        if n == 'Films': b = [x for x in etat()['textes'] if x['t'] == 'Ma liste'][0]; sh(f"input swipe 900 {b['y']} 150 {b['y']} 400"); time.sleep(2); photo('v2_tel_rayon')
def fold(s): return s.lower().replace('é', 'e')
def e_singe():
    """Touches au hasard dans toute l'appli"""
    g = random.Random(O.graine); faites = []; perdu = 0; vus = set(); lancer(); attendre("l'accueil", lambda e: e['age'] < 4 and len(e['textes']) > 8, 120); time.sleep(5)
    for i in range(O.touches):
        e = etat()
        if TV: k = g.choices(['bas', 'haut', 'droite', 'gauche', 'ok', 'retour'], [26, 14, 24, 12, 17, 7])[0]; touche(k, pause=.3)
        else:
            t = e.get('textes') or []; q = g.random()
            interdits = ('déconnecter', 'Changer de compte', 'Supprimer', 'Quitter')
            if q < .55 and t:
                c = g.choice(t); k = f"appui « {c['t'][:24]} »"
                if not any(m in c['t'] for m in interdits): sh(f"input tap {c['x']} {c['y']}")
            elif q < .85: k = 'glisser'; sh('input swipe 500 1500 500 500 250' if g.random() < .7 else 'input swipe 500 600 500 1500 250')
            else: k = 'retour'; touche('retour')
            time.sleep(.5)
        faites.append(k)
        if i % 5 == 4:
            time.sleep(.5)
            if not vivant():
                if 'remove task' in sh(f"logcat -d -t 4000 | grep 'Killing.*{P}' | tail -1"): lancer(); time.sleep(14); continue # deux Retour à l'accueil : l'appli se ferme, c'est voulu
                if sh('dumpsys activity activities | grep -m1 -E "mResumedActivity|topResumedActivity"').find(P) < 0 and 'retour' in faites[-5:]: lancer(); time.sleep(14); continue # sortie normale par Retour
                raise Rate(f'plantage après : {faites[-12:]}')
            e = etat()
            if e['age'] > 12: photo('singe_fige'); raise Rate(f"l'appli ne répond plus après : {faites[-12:]}")
            vus.update(textes(e)[:6])
            if sh('dumpsys activity activities | grep -m1 -E "mResumedActivity|topResumedActivity"').find(P) < 0: lancer(froid=False); time.sleep(2)
            f = e.get('focus')
            if TV and (not f or f.get('fige')) and 'lecteur' not in e:
                perdu += 1
                if perdu >= 3: photo('singe_selection_perdue'); raise Rate(f'plus rien de sélectionné après : {faites[-15:]} ; écran {textes(e)[:8]}')
            else: perdu = 0
            if i % 50 == 49: photo(f'singe_{i + 1}')
    return f'{O.touches} touches, {len(vus)} textes différents vus'

ESSAIS = [(n[2:], f) for n, f in list(globals().items()) if n.startswith('e_') and callable(f)]
ESSAIS.sort(key=lambda e: e[0] in ('profils', 'intro', 'pellicule', 'nouvelan')) # le plus lourd pour le simulateur : en dernier
# Durée habituelle en secondes (les autres : 30), pour partager le travail à égalité entre les simulateurs
LONGS = {'endurance': 490, 'telechargement': 300, 'intro': 270, 'v2': 150, 'double_ok': 190, 'apercu': 145, 'deux_boucle': 145, 'themes': 90, 'groot': 85, 'equipes': 75, 'erreur': 60, 'guide': 60, 'accueil': 50, 'profils': 55, 'telephone': 50, 'deux': 50}
def ma_part(noms):
    k, n = map(int, O.part.split('/')); tas = [[0, i, []] for i in range(1, n + 1)]
    for x in sorted(noms, key=lambda x: -(LONGS.get(x, 30) if x != 'singe' else 1.6 * O.touches)):
        m = min(tas); m[0] += LONGS.get(x, 30) if x != 'singe' else 1.6 * O.touches; m[2].append(x)
    return tas[k - 1][2]
def main():
    details = set(); res = []; choisis = ma_part([n for n, _ in ESSAIS if n != 'demarrage' and n in (O.seul.split(',') if O.seul else dict(ESSAIS))]); journal = subprocess.Popen(f'adb logcat -G 16M; adb logcat -c; exec adb logcat > {O.sortie}/logcat.txt', shell=True); connues = set()
    for nom, f in ESSAIS:
        if nom not in choisis and nom != 'demarrage': continue
        t0 = time.time(); mode('normal')
        try:
            if not vivant() and nom != 'demarrage': lancer(); attendre("l'accueil", lambda e: e['age'] < 4 and len(e['textes']) > 8, 120)
            note = f() or ''; ok = True
        except Exception as x:
            ok = False; note = str(x) if isinstance(x, Rate) else traceback.format_exc()[-400:]
            try: photo(f'ECHEC_{nom}'); mode('normal'); ordre('fermer'); time.sleep(3)
            except Exception: pass
        try: e = etat().get('erreurs', [])
        except Exception: e = []
        neuves = [x[:260] for x in e if x not in connues and 'ℹ︎' not in x and 'reconnexion' not in x and 'Zone mismatch' not in x]; connues.update(e)
        res.append((nom, f.__doc__, ok, note, time.time() - t0, neuves)); print(f"{'OK   ' if ok else 'ECHEC'} {nom:16s} {time.time() - t0:4.0f} s  {note}", flush=True)
        try: d = set(etat().get('details', [])) - details; details |= d
        except Exception: d = set()
        for x in list(d)[:4]: print('      endroit exact :', x[:260], flush=True)
        for x in neuves[:4]: print('      erreur notée par l\'appli :', x.replace('\n', ' | '), flush=True)
    journal.terminate(); log = open(f'{O.sortie}/logcat.txt', errors='replace').read()
    import re # détail des erreurs d'affichage : quel élément, quel fichier
    for b in re.findall(r'overflowed by.*?(?:\n.*?){0,30}', log)[:3]: print('DETAIL', ' '.join(x.split('flutter :')[-1].strip() for x in b.splitlines())[:900])
    fatals = [l for l in log.splitlines() if 'FATAL EXCEPTION' in l or 'Fatal signal' in l or 'ANR in ' + P in l]
    for l in fatals[:5]: print('PLANTAGE', l[:220])
    with open(f'{O.sortie}/rapport.md', 'w') as h:
        h.write(f'# Essais sur {O.ecran}\n\n| Essai | Résultat | Détail |\n|---|---|---|\n' + ''.join(f"| {d} | {'réussi' if ok else '**raté**'} | {str(n).replace('|', '/')[:300]} |\n" for _, d, ok, n, _, _ in res))
        h.write('\n## Erreurs notées par l\'appli\n\n' + ''.join(f'- ({n}) {x}\n' for n, _, _, _, _, l in res for x in l) + ''.join(f'- PLANTAGE {l}\n' for l in fatals))
    rates = sum(not r[2] for r in res); print(f'BILAN {O.ecran} : {len(res) - rates}/{len(res)} réussis, {len(fatals)} plantage(s)'); sys.exit(bool(rates or fatals))
main()
