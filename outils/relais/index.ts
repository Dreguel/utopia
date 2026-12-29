// UTOPIA sur iPhone (version web) : va chercher le catalogue chez le fournisseur de la personne.
// Rien n'est gardé ni noté ; les vidéos ne passent jamais par ici. Limité à player_api.php et au site d'UTOPIA.
const CLE = 'sb_publishable_ODm0Tvz3G0rITXZHL7RI5w_g93rjwt7';
const SITES = ['https://dreguel.github.io'];
const ACTIONS = ['', 'get_live_categories', 'get_vod_categories', 'get_series_categories', 'get_live_streams', 'get_vod_streams', 'get_series', 'get_vod_info', 'get_series_info', 'get_short_epg', 'verifie'];
const EN_PLUS = ['category_id', 'vod_id', 'series_id', 'stream_id', 'limit'];

function prive(h: string): boolean {
  h = h.toLowerCase().replace(/^\[|\]$/g, '');
  if (h.includes(':') || !h.includes('.')) return true; // IPv6 et noms internes : refusés
  if (/(^|\.)(localhost|local|internal|supabase\.co|supabase\.com)$/.test(h)) return true;
  const m = h.match(/^(\d+)\.(\d+)\.(\d+)\.(\d+)$/);
  if (!m) return false;
  const a = +m[1], b = +m[2];
  return a === 0 || a === 10 || a === 127 || a >= 224 || (a === 100 && b >= 64 && b < 128) || (a === 169 && b === 254) || (a === 172 && b >= 16 && b < 32) || (a === 192 && b === 168);
}

// Demande le tout début d'une vidéo et dit seulement si elle répond (jamais l'image, ni l'adresse finale).
async function verifie(origine: string, q: Record<string, unknown>) {
  const genre = String(q.genre), id = String(q.id), ext = String(q.ext), agent = q.agent === 'iphone' ? 'AppleCoreMedia/1.0.0.23A344 (iPhone; U; CPU OS 26_0 like Mac OS X; fr_fr)' : 'VLC/3.0.20 LibVLC/3.0.20';
  if (!['movie', 'live', 'series'].includes(genre) || !/^\d+$/.test(id) || !/^[a-z0-9]{2,4}$/.test(ext)) return { erreur: 'demande' };
  let a = new URL(`/${genre}/${encodeURIComponent(String(q.nom))}/${encodeURIComponent(String(q.passe))}/${id}.${ext}`, origine);
  const suite: string[] = [], debut = Date.now(), arret = new AbortController(), t = setTimeout(() => arret.abort(), 12000);
  try {
    for (let i = 0; i < 6; i++) {
      const r = await fetch(a, { redirect: 'manual', headers: { 'User-Agent': agent, 'Accept': '*/*', ...(genre === 'live' ? {} : { Range: 'bytes=0-65535' }) }, signal: arret.signal });
      suite.push(`${r.status} ${a.protocol.slice(0, -1)}${a.origin === origine ? '' : ' autre serveur'}`);
      const l = r.headers.get('location');
      if (r.status >= 300 && r.status < 400 && l) {
        await r.body?.cancel();
        a = new URL(l, a);
        if (!['http:', 'https:'].includes(a.protocol) || prive(a.hostname)) return { suite, erreur: 'renvoi interne' };
        continue;
      }
      const lu = r.body ? (await r.body.getReader().read()).value : undefined;
      arret.abort();
      const b = lu ?? new Uint8Array(), txt = new TextDecoder().decode(b.slice(0, 16));
      const nature = b[0] === 0x47 ? 'ts' : b[0] === 0x1a && b[1] === 0x45 ? 'mkv' : txt.slice(4, 8) === 'ftyp' ? 'mp4' : txt.startsWith('#EXTM3U') ? 'm3u8' : /^\s*[<{[]/.test(txt) ? 'texte' : b.length ? 'inconnu' : 'vide';
      return { suite, ok: r.ok && b.length > 0 && nature !== 'texte', nature, type: (r.headers.get('content-type') ?? '').slice(0, 40), ms: Date.now() - debut };
    }
    return { suite, erreur: 'trop de renvois' };
  } catch (e) {
    return { suite, erreur: arret.signal.aborted ? 'pas de réponse' : 'coupé', detail: (e as Error).name, ms: Date.now() - debut };
  } finally {
    clearTimeout(t);
  }
}

Deno.serve(async (req: Request) => {
  const origine = req.headers.get('origin') ?? '';
  const h: Record<string, string> = { 'Access-Control-Allow-Origin': SITES.includes(origine) ? origine : SITES[0], 'Access-Control-Allow-Headers': 'content-type, apikey', 'Access-Control-Allow-Methods': 'POST', 'Vary': 'Origin', 'Cache-Control': 'no-store' };
  const non = (code: number, erreur: string, detail = '') => new Response(JSON.stringify({ erreur, detail }), { status: code, headers: { ...h, 'Content-Type': 'application/json' } });
  if (req.method === 'OPTIONS') return new Response(null, { headers: h });
  if (req.method !== 'POST' || !SITES.includes(origine) || req.headers.get('apikey') !== CLE) return non(403, 'refus');
  let q: Record<string, unknown>;
  try { q = await req.json(); } catch { return non(400, 'demande'); }
  let u: URL;
  try { u = new URL(String(q.serveur)); } catch { return non(400, 'adresse'); }
  const action = String(q.action ?? '');
  if (!['http:', 'https:'].includes(u.protocol) || prive(u.hostname) || !ACTIONS.includes(action)) return non(400, 'adresse');
  if (action === 'verifie') return new Response(JSON.stringify(await verifie(u.origin, q)), { headers: { ...h, 'Content-Type': 'application/json' } });
  const vers = new URL('/player_api.php', u.origin);
  vers.searchParams.set('username', String(q.nom ?? ''));
  vers.searchParams.set('password', String(q.passe ?? ''));
  if (action) vers.searchParams.set('action', action);
  for (const k of EN_PLUS) if (q[k] != null) vers.searchParams.set(k, String(q[k]));
  try {
    let r: Response | null = null, a = vers;
    for (let i = 0; i < 4; i++) {
      r = await fetch(a, { redirect: 'manual', headers: { 'User-Agent': 'IPTVSmartersPro', 'Accept': '*/*' }, signal: AbortSignal.timeout(45000) });
      const l = r.headers.get('location');
      if (r.status < 300 || r.status > 399 || !l) break;
      a = new URL(l, a);
      if (!['http:', 'https:'].includes(a.protocol) || prive(a.hostname)) return non(400, 'adresse');
    }
    if (!r!.ok) return non(502, 'fournisseur', String(r!.status));
    return new Response(r!.body, { headers: { ...h, 'Content-Type': 'application/json' } });
  } catch (e) {
    return non(504, 'injoignable', (e as Error).name);
  }
});
