// UTOPIA : une série maison (vidéos dans un dossier Google Drive partagé), visible seulement à partir d'une date.
// Avant l'heure, on ne répond que l'heure. Le dossier est relu régulièrement : une vidéo remplacée est prise toute seule.
import postgres from "npm:postgres@3.4.5";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { max: 1, prepare: false, idle_timeout: 20 });
const H = { "access-control-allow-origin": "*", "content-type": "application/json; charset=utf-8", "cache-control": "no-store" };
const json = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: H });

type Fichier = { id: string; nom: string; quand: string };
const VIDEO = /\.(mkv|mp4|m4v|mov|avi|webm|ts|m2ts|wmv|mpe?g)$/i;
const texte = (s: string) => s.replace(/&amp;/g, "&").replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/&lt;/g, "<").replace(/&gt;/g, ">").trim();

const vus = new Map<string, { t: number; l: Fichier[] }>();
async function dossier(id: string): Promise<Fichier[]> {
  const c = vus.get(id);
  if (c && Date.now() - c.t < 60_000) return c.l;
  try {
    const r = await fetch(`https://drive.google.com/embeddedfolderview?id=${id}`, {
      headers: { "user-agent": "Mozilla/5.0", "accept-language": "en-US" }, signal: AbortSignal.timeout(12_000),
    });
    if (!r.ok) throw new Error(`Drive ${r.status}`);
    const h = await r.text(), l: Fichier[] = [];
    for (const bloc of h.split('id="entry-').slice(1)) {
      const i = bloc.match(/^([\w-]+)"/)?.[1], n = bloc.match(/flip-entry-title">([^<]*)</)?.[1];
      if (i && n && VIDEO.test(texte(n))) l.push({ id: i, nom: texte(n), quand: bloc.match(/flip-entry-last-modified"><div>([^<]*)</)?.[1] ?? "" });
    }
    vus.set(id, { t: Date.now(), l });
    return l;
  } catch (e) {
    console.error(String(e));
    if (c) return c.l; // Drive ne répond pas : la dernière liste connue
    throw e;
  }
}

/** Une date plus grande = plus récent (Google écrit l'heure pour aujourd'hui, sinon le jour). */
function age(q: string): number {
  if (/^\d{1,2}:\d{2}/.test(q)) return Date.now() + (Date.parse(`1970-01-01 ${q} UTC`) || 0);
  return Date.parse(/\d{4}|\/\d{2}$/.test(q) ? q : `${q} ${new Date().getUTCFullYear()}`) || 0;
}

/** Numéro d'épisode écrit dans le nom : « Episode 2 », « ép. 2 », « E02 », « partie 2 », « 2.mp4 ». */
function numero(nom: string): number {
  const n = nom.replace(/\.[^.]+$/, "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
  const m = n.match(/(?:episode|epis|ep|part(?:ie)?|e)[\s._-]*0*(\d{1,2})(?!\d)/) ?? n.match(/^0*(\d{1,2})(?!\d)/) ?? n.match(/(?:^|[\s._-])0*(\d{1,2})$/);
  return m ? +m[1] : 0;
}

function range(l: Fichier[], combien: number): (Fichier | undefined)[] {
  const recents = [...l].sort((a, b) => age(b.quand) - age(a.quand)), pris = new Set<string>(), out: (Fichier | undefined)[] = [];
  for (let n = 1; n <= combien; n++) {
    const f = recents.find((x) => numero(x.nom) === n);
    if (f) pris.add(f.id);
    out.push(f);
  }
  // Sans numéro dans le nom : dans l'ordre alphabétique, aux places restantes
  const reste = l.filter((x) => !pris.has(x.id) && numero(x.nom) === 0).sort((a, b) => a.nom.localeCompare(b.nom, "fr", { numeric: true }));
  return out.map((f) => f ?? reste.shift());
}

Deno.serve(async (req) => {
  if (req.method !== "GET") return json({}, 405);
  try {
    const u = new URL(req.url);
    const [e] = await sql`select slug, titre, resume, debut, fin, dossier, episodes, essai, version from utopia.evenements where actif order by debut desc limit 1`;
    if (!e) return json({});
    const essai = u.searchParams.get("essai") === e.essai, debut = +new Date(e.debut), fin = +new Date(e.fin);
    if (Date.now() < debut && !essai) return json({ debut, maintenant: Date.now() });

    const nom = u.searchParams.get("image");
    if (nom) {
      const [i] = await sql`select contenu from utopia.evenement_images where slug = ${e.slug} and nom = ${nom}`;
      if (!i) return json({}, 404);
      return new Response(i.contenu, { headers: { "content-type": "image/jpeg", "cache-control": essai ? "no-store" : "public, max-age=86400", "access-control-allow-origin": "*" } });
    }
    const imgs = new Set((await sql`select nom from utopia.evenement_images where slug = ${e.slug}`).map((x) => x.nom));
    const image = (n: string) => imgs.has(n) ? `${Deno.env.get("SUPABASE_URL")}/functions/v1/utopia-evenement?image=${n}&v=${e.version}${essai ? `&essai=${e.essai}` : ""}` : "";
    const eps = e.episodes as { titre: string; resume?: string }[];
    const fichiers = range(await dossier(e.dossier), eps.length);
    return json({
      slug: e.slug, titre: e.titre, resume: e.resume, debut, fin, maintenant: Date.now(),
      affiche: image("affiche"), fond: image("fond"),
      episodes: eps.map((x, i) => ({ n: i + 1, titre: x.titre, resume: x.resume ?? "", image: image(`ep${i + 1}`), id: fichiers[i]?.id ?? "" })).filter((x) => x.id),
      ...(essai ? { fichiers: await dossier(e.dossier) } : {}),
    });
  } catch (x) {
    console.error(String(x));
    return json({ erreur: true }, 503);
  }
});
