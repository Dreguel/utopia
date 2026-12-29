// UTOPIA sur iPhone (version web) : va chercher le catalogue chez le fournisseur de la personne.
// Rien n'est gardé ni noté ; les vidéos ne passent jamais par ici. Limité à player_api.php et au site d'UTOPIA.
const CLE = 'sb_publishable_ODm0Tvz3G0rITXZHL7RI5w_g93rjwt7';
const SITES = ['https://dreguel.github.io'];
const ACTIONS = ['', 'get_live_categories', 'get_vod_categories', 'get_series_categories', 'get_live_streams', 'get_vod_streams', 'get_series', 'get_vod_info', 'get_series_info', 'get_short_epg'];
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
