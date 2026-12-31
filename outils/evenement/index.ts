// UTOPIA : une série maison (vidéos dans un dossier Google Drive partagé), visible seulement à partir d'une date.
// Avant l'heure, on ne répond que l'heure. Le dossier est relu régulièrement : une vidéo remplacée est prise toute seule.
import postgres from "npm:postgres@3.4.5";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { max: 1, prepare: false, idle_timeout: 20 });
const H = { "access-control-allow-origin": "*", "content-type": "application/json; charset=utf-8", "cache-control": "no-store" };
const json = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: H });

type Fichier = { id: string; nom: string; quand: string };
const VIDEO = /\.(mkv|mp4|m4v|mov|avi|webm|ts|m2ts|wmv|mpe?g)$/i;
const texte = (s: string) => s.replace(/&amp;/g, "&").replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/&lt;/g, "<").replace(/&gt;/g, ">").trim();

const IMAGE = /\.(jpe?g|png|webp)$/i;
// (une vidéo envoyée depuis un iPhone peut arriver sans extension : « Maman »)
const video = (n: string) => VIDEO.test(n) || !/\.[a-z0-9]{2,5}$/i.test(n);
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
      if (i && n && !/\/folders\//.test(bloc) && (video(texte(n)) || IMAGE.test(texte(n)))) l.push({ id: i, nom: texte(n), quand: bloc.match(/flip-entry-last-modified"><div>([^<]*)</)?.[1] ?? "" });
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

const simple = (s: string) => s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, " ");

/** La vidéo de chaque épisode : d'abord un mot du nom (« mot »), sinon le numéro, sinon l'ordre alphabétique. La plus récente gagne. */
function range(l: Fichier[], eps: { mot?: string }[]): (Fichier | undefined)[] {
  const recents = [...l].sort((a, b) => age(b.quand) - age(a.quand));
  // Deux mots possibles (« mae » et « dessinee ») : le plus long, donc le plus précis
  const duMot = (x: Fichier) => eps.reduce((m, e, i) => e.mot && simple(x.nom).includes(e.mot) && e.mot.length > (eps[m]?.mot?.length ?? 0) ? i : m, -1);
  const out = eps.map((_, i) => recents.find((x) => duMot(x) === i));
  const libres = recents.filter((x) => duMot(x) < 0);
  eps.forEach((_, i) => out[i] ??= libres.find((x) => numero(x.nom) === i + 1));
  const reste = libres.filter((x) => numero(x.nom) === 0).sort((a, b) => a.nom.localeCompare(b.nom, "fr", { numeric: true }));
  return out.map((f) => f ?? reste.shift());
}

Deno.serve(async (req) => {
  if (req.method !== "GET") return json({}, 405);
  try {
    const u = new URL(req.url);
    const [e] = await sql`select slug, titre, resume, debut, fin, dossier, episodes, images, essai, version from utopia.evenements where actif order by debut desc limit 1`;
    if (!e) return json({});
    const essai = u.searchParams.get("essai") === e.essai, debut = +new Date(e.debut), fin = +new Date(e.fin);
    if (Date.now() < debut && !essai) return json({ debut, maintenant: Date.now() });

    const eps = e.episodes as { titre: string; resume?: string; mot?: string; id?: string; sauf?: string }[];
    // « sauf » : un fichier qui se lit mal ; l'épisode attend le prochain qui portera son nom
    const mauvais = new Set(eps.map((x) => x.sauf).filter(Boolean));
    // Dossier illisible : les fichiers connus (« id » de chaque épisode)
    const tout = await dossier(e.dossier).catch(() => [] as Fichier[]), videos = tout.filter((x) => video(x.nom) && !mauvais.has(x.id));
    if (!videos.length) console.error("dossier vide ou illisible");
    const fichiers = videos.length ? range(videos, eps) : eps.map((x) => x.id ? { id: x.id, nom: "", quand: "" } : undefined);
    // Les images sont dans le même dossier : « affiche », « fond », « image 1 », « image 2 ». Le téléphone les a renommées ? `images` donne { "affiche": "id du fichier" }. Sinon, l'aperçu que Drive fait de la vidéo.
    const images = tout.filter((x) => IMAGE.test(x.nom)).sort((a, b) => age(b.quand) - age(a.quand));
    const choisie = (mot: string) => images.find((x) => ` ${simple(x.nom)} `.includes(` ${mot} `)) ?? (e.images?.[mot] && (!tout.length || images.some((x) => x.id === e.images[mot])) ? { id: e.images[mot] as string } : undefined);
    const image = (mot: string, secours = 0) => {
      const id = (choisie(mot) ?? fichiers[secours] ?? fichiers.find((x) => x))?.id;
      return id ? `https://drive.google.com/thumbnail?id=${id}&sz=w${mot === "affiche" ? 1000 : 1600}` : "";
    };
    return json({
      slug: e.slug, titre: e.titre, resume: e.resume, debut, fin, maintenant: Date.now(),
      affiche: image("affiche"), titree: !!choisie("affiche"), fond: image("fond"),
      episodes: eps.map((x, i) => ({ n: i + 1, titre: x.titre, resume: x.resume ?? "", image: image(`image ${i + 1}`, i), id: fichiers[i]?.id ?? "" })).filter((x) => x.id),
      ...(essai ? { fichiers: tout } : {}),
    });
  } catch (x) {
    console.error(String(x));
    return json({ erreur: true }, 503);
  }
});
