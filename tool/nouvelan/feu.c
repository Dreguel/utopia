/* Intro du Nouvel An : simule et dessine le feu d'artifice, la fumée, la ville et son reflet. Lumière en
   virgule flottante (comme un capteur), puis halos et tirage. Sortie : images rgb24 sur la sortie standard.
   gcc -O3 -march=native -ffast-math -fopenmp feu.c -lm -o feu
   ./feu large|debout dossier_decor de a pas > images.rgb   (de, a : numéros d'image à 30 i/s) */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define FPS 30.f
#define MINUIT 3.0f
#define LOGO 7.7f
#define FIN 10.6f
#define PI 3.14159265f
typedef struct { float r, g, b; } C3;
static int W, H, CW, CH, large; static float U;
static float *F, *ville, *masq, *pts; static int NP;
static float yh, zoom; /* horizon à l'écran, grossissement */
static inline float cl(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static inline float seg(float t, float a, float b) { float x = cl((t - a) / (b - a), 0, 1); return x * x * (3 - 2 * x); }
static unsigned h32(unsigned x) { x ^= x >> 16; x *= 0x7feb352dU; x ^= x >> 15; x *= 0x846ca68bU; return x ^ (x >> 16); }
static float rnd(unsigned a, unsigned b) { return (h32(a * 7919u + b * 104729u + 17u) & 0xffffff) / 16777216.f; }
static float vn(float x, float y) { int xi = floorf(x), yi = floorf(y); float fx = x - xi, fy = y - yi; fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy);
#define N(a, b) rnd((a) + 5000, (b) + 9000)
  return (N(xi, yi) * (1 - fx) + N(xi + 1, yi) * fx) * (1 - fy) + (N(xi, yi + 1) * (1 - fx) + N(xi + 1, yi + 1) * fx) * fy; }
static float fbm(float x, float y) { return .5f * vn(x, y) + .25f * vn(x * 2.1f + 9, y * 2.1f) + .125f * vn(x * 4.3f, y * 4.3f + 5) + .07f * vn(x * 8.7f, y * 8.7f); }

/* ---------- Le spectacle ---------- */
enum { PIVOINE, CHRYS, SAULE, PALME, ANNEAU, CREPITE };
typedef struct { float t, x, y, R; int type, n; C3 a, b; float x0, montee, vie, lum; } Obus;
static Obus S[96]; static int NS;
static const C3 OR = {1.f, .56f, .17f}, BLANC = {1.f, .86f, .66f}, VIOLET = {.50f, .20f, 1.f}, BLEU = {.14f, .38f, 1.f}, ROSE = {1.f, .16f, .52f}, ROUGE = {1.f, .10f, .07f}, VERT = {.10f, .95f, .45f}, CYAN = {.12f, .80f, 1.f};
static void obus(float t, float x, float y, float R, int type, C3 a, C3 b, float montee) {
  Obus *o = &S[NS]; if (!large) { x *= .50f; y = .42f + y * 1.50f; R *= .74f; }
  *o = (Obus){t, x, y, R, type, 0, a, b, x * .72f + (rnd(NS, 3) - .5f) * .10f, montee, 0, 1};
  o->n = type == SAULE ? 230 : type == PALME ? 46 : type == ANNEAU ? 110 : type == CHRYS ? 300 : 340;
  o->vie = type == SAULE ? 3.4f : type == PALME ? 2.0f : type == CHRYS ? 1.9f : 1.55f;
  NS++;
}
static void spectacle(void) {
  /* trois fusées, une par seconde ; elles éclatent ensemble à minuit */
  obus(MINUIT, -.52f, .60f, .36f, CHRYS, OR, BLANC, 2.35f);
  obus(MINUIT + .04f, .52f, .60f, .36f, CHRYS, OR, BLANC, 1.45f);
  obus(MINUIT + .08f, 0.f, .70f, .50f, PIVOINE, VIOLET, CYAN, .85f);
  obus(3.55f, -.74f, .42f, .24f, PIVOINE, ROSE, OR, .7f);
  obus(3.72f, .74f, .44f, .25f, PIVOINE, BLEU, BLANC, .7f);
  obus(4.05f, -.30f, .74f, .30f, ANNEAU, CYAN, VIOLET, .8f);
  obus(4.15f, .36f, .72f, .28f, CREPITE, OR, BLANC, .8f);
  obus(4.55f, .66f, .60f, .38f, CHRYS, VIOLET, ROSE, .9f);
  obus(4.75f, -.64f, .62f, .40f, CHRYS, BLEU, CYAN, .9f);
  obus(5.05f, -.80f, .40f, .22f, CREPITE, BLANC, OR, .7f);
  obus(5.20f, .10f, .76f, .36f, PALME, OR, OR, .9f);
  obus(5.45f, .78f, .42f, .24f, PIVOINE, ROUGE, OR, .7f);
  obus(5.75f, -.44f, .68f, .34f, PIVOINE, VERT, BLANC, .8f);
  obus(5.95f, .48f, .70f, .34f, PIVOINE, ROSE, VIOLET, .8f);
  /* bouquet */
  obus(6.35f, -.72f, .56f, .38f, CHRYS, OR, OR, .8f);
  obus(6.45f, .72f, .56f, .38f, CHRYS, OR, OR, .8f);
  obus(6.62f, -.28f, .72f, .34f, PIVOINE, VIOLET, BLANC, .8f);
  obus(6.72f, .28f, .74f, .34f, PIVOINE, CYAN, BLANC, .8f);
  obus(6.92f, -.55f, .70f, .30f, CREPITE, BLANC, OR, .8f);
  obus(7.02f, .55f, .70f, .30f, CREPITE, BLANC, OR, .8f);
  /* le logo s'allume : de grands saules d'or, dans le ciel vers lequel on lève les yeux */
  float h = large ? 1.10f : .92f;
  obus(LOGO, 0.f, h, .74f, SAULE, OR, OR, .9f);
  obus(LOGO + .10f, -.80f, h + .10f, .46f, SAULE, BLANC, OR, .9f);
  obus(LOGO + .16f, .80f, h + .10f, .46f, SAULE, BLANC, OR, .9f);
  obus(LOGO + .85f, -.62f, h + .22f, .24f, PIVOINE, VIOLET, CYAN, .8f);
  obus(LOGO + 1.05f, .64f, h + .20f, .24f, PIVOINE, ROSE, VIOLET, .8f);
  obus(LOGO + 1.45f, -.74f, h - .22f, .20f, CREPITE, OR, BLANC, .8f);
  obus(LOGO + 1.62f, .74f, h - .20f, .20f, CREPITE, OR, BLANC, .8f);
}
static inline void proj(float x, float y, float z, float *sx, float *sy) { float k = U * zoom / (1 + z * .30f); *sx = W * .5f + x * k; *sy = yh - y * k; }
static inline void point(float x, float y, C3 c, float i) { /* goutte de lumière, au quart de pixel près */
  x -= .5f; y -= .5f; int xi = floorf(x), yi = floorf(y); if (xi < 0 || yi < 0 || xi >= W - 1 || yi >= H - 1) return;
  float fx = x - xi, fy = y - yi; for (int k = 0; k < 4; k++) { float w = ((k & 1) ? fx : 1 - fx) * ((k & 2) ? fy : 1 - fy) * i; float *p = F + ((yi + (k >> 1)) * W + xi + (k & 1)) * 3; p[0] += c.r * w; p[1] += c.g * w; p[2] += c.b * w; } }
static void tete(float x, float y, C3 c, float i, float s) { /* étoile : petit disque doux */
  int R = ceilf(s * 2.2f); int xi = floorf(x), yi = floorf(y); float k = 1 / (2 * s * s);
  for (int dy = -R; dy <= R; dy++) for (int dx = -R; dx <= R; dx++) { int X = xi + dx, Y = yi + dy; if (X < 0 || Y < 0 || X >= W || Y >= H) continue;
    float ax = X + .5f - x, ay = Y + .5f - y, w = expf(-(ax * ax + ay * ay) * k) * i; float *p = F + (Y * W + X) * 3; p[0] += c.r * w; p[1] += c.g * w; p[2] += c.b * w; } }
static C3 mel(C3 a, C3 b, float k) { return (C3){a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k}; }
/* Trajectoire d'une étoile : freinée par l'air, puis elle tombe */
static void etoile(const Obus *o, int id, int i, float s, float *x, float *y, float *z) {
  float u = 2 * rnd(id * 1000 + i, 1) - 1, a = 2 * PI * rnd(id * 1000 + i, 2), q = sqrtf(1 - u * u), v = .93f + .10f * rnd(id * 1000 + i, 4);
  float dx = q * cosf(a), dy = u, dz = q * sinf(a);
  if (o->type == ANNEAU) { float b = 2 * PI * (i + .3f * rnd(id * 1000 + i, 1)) / o->n; dx = cosf(b); dy = sinf(b) * .50f; dz = sinf(b) * .86f; v = 1; }
  if (o->type == PALME) { v = .75f + .35f * rnd(id * 1000 + i, 5); if (dy < -.2f) dy *= .4f; }
  if (o->type == CREPITE) v *= powf(rnd(id * 1000 + i, 6), .4f);
  if (o->type == SAULE) v = .55f + .5f * rnd(id * 1000 + i, 6);
  float k = o->type == SAULE ? 1.7f : o->type == PALME ? 1.9f : 3.1f, g = o->type == SAULE ? .16f : o->type == PALME ? .30f : .15f;
  float e = (1 - expf(-k * s)), d = o->R * v * e, f = g * (s / k - e / (k * k)) * 1.6f;
  *x = o->x + dx * d + .012f * s; *y = o->y + dy * d - f; *z = dz * d;
}
static float eclat(const Obus *o, float s) { return s < 0 ? 0 : expf(-s / .10f) * 1.6f + .55f * expf(-s / (o->type == SAULE ? 1.3f : .55f)); }
static void dessineObus(int id, float t) {
  const Obus *o = &S[id]; float s = t - o->t;
  if (s < 0) { /* la fusée monte, avec sa traînée d'étincelles */
    float p = 1 + s / o->montee; if (p < 0) return;
    for (int j = 0; j < 170; j++) { float age = (j + rnd(id * 300 + j, (int)(t * 30))) / 170.f * .62f, q = 1 + (s - age) / o->montee; if (q < 0) break;
      float m = 1 - (1 - q) * (1 - q), x = o->x0 + (o->x - o->x0) * m + (rnd(id * 300 + j, (int)((t - age) * 200) + 1) - .5f) * (.003f + .020f * age), y = o->y * m - .10f * age * age, sx, sy;
      proj(x, y, 0, &sx, &sy); point(sx, sy, mel(BLANC, OR, cl(age * 4, 0, 1)), 2.6f * powf(1 - age / .62f, 2.0f)); }
    float m = 1 - (1 - p) * (1 - p), sx, sy; proj(o->x0 + (o->x - o->x0) * m, o->y * m, 0, &sx, &sy); tete(sx, sy, BLANC, 5, .0013f * U); return; }
  if (s > o->vie * 1.15f) return;
  float queue = o->type == SAULE ? .95f : o->type == PALME ? .60f : o->type == CHRYS ? .36f : o->type == ANNEAU ? .10f : .12f;
  int nq = o->type == SAULE ? 64 : o->type == PALME ? 90 : o->type == CHRYS ? 34 : 10; if (!large) nq = nq * 3 / 4;
  for (int i = 0; i < o->n; i++) {
    float vie = o->vie * (.72f + .40f * rnd(id * 1000 + i, 8)); if (s > vie) continue;
    float r = s / vie, fin = powf(1 - r, .65f) * (1 - seg(r, .80f, 1));
    C3 c = mel(o->a, o->b, seg(r, .35f, .60f)); c = mel((C3){1.6f, 1.35f, 1.1f}, c, cl(s / .22f, 0, 1));
    float sc = 1; if (o->type == CREPITE) { sc = rnd(id * 1000 + i, (int)(t * 24) + 50) > .62f ? 2.8f * seg(s, .25f, .5f) + (s < .35f) : (s < .35f) * .6f; } else if (r > .55f) sc = .55f + .9f * rnd(id * 1000 + i, (int)(t * 20) + 70);
    float x, y, z, sx, sy, px = 0, py = 0;
    for (int j = 0; j < nq; j++) { float age = (j + .5f) / nq * queue; if (age > s) break; etoile(o, id, i, s - age, &x, &y, &z); proj(x, y, z, &sx, &sy);
      float w = powf(1 - age / queue, 1.6f); C3 d = o->type == SAULE || o->type == PALME ? mel(c, (C3){1.f, .40f, .09f}, cl(age / queue * 1.3f, 0, 1)) : c;
      if (o->type == SAULE) { sx += (rnd(i * 64 + j, id) - .5f) * 3.f * age; w *= .4f + 1.2f * rnd(i * 64 + j, (int)(t * 15)); }
      if (j) { float D = hypotf(sx - px, sy - py); int n = cl(ceilf(D / 1.4f), 1, 8); for (int k = 0; k < n; k++) point(px + (sx - px) * k / n, py + (sy - py) * k / n, d, .62f * w * fin * cl(D / n, .15f, 1.4f) * (o->type == SAULE ? 1.1f : 1)); }
      px = sx; py = sy; }
    etoile(o, id, i, s, &x, &y, &z); proj(x, y, z, &sx, &sy);
    float taille = (o->type == SAULE ? .00085f : .00125f) * U / (1 + z * .3f); tete(sx, sy, c, (o->type == SAULE ? 1.5f : 3.0f) * fin * sc, taille < .62f ? .62f : taille); }
}
/* ---------- Étincelles des chiffres et du logo ---------- */
static float centreAn(void) { return large ? .475f : .98f; }
static void etincelles(float t, float beat) {
  float ax, ay; proj(0, centreAn(), 0, &ax, &ay);
  float nait = seg(t, .35f, 1.05f), solide = seg(t, LOGO + .02f, LOGO + .45f); if (t < .3f || solide >= 1) return;
#pragma omp parallel for schedule(static) if (0)
  for (int i = 0; i < NP; i++) { const float *p = pts + i * 7; float a = rnd(i, 1), b = rnd(i, 2), c = rnd(i, 3);
    float ap = seg(t, .35f + .6f * (p[0] / W) * .8f + .15f * a, .62f + .6f * (p[0] / W) * .8f + .2f * a); if (ap <= 0) continue;
    float m = p[6] > 0 ? seg(t, MINUIT + .05f * a, MINUIT + .50f + .28f * a) : 0; /* le 6 éclate, le 7 se pose */
    float x = p[0] + (p[2] - p[0]) * m, y = p[1] + (p[3] - p[1]) * m, vole = m > 0 && m < 1 ? sinf(PI * m) : 0;
    float an = 2 * PI * b, far = (.05f + .16f * c) * U; x += cosf(an) * far * vole; y += sinf(an) * far * vole + .03f * U * vole;
    float X = ax + (x - W * .5f) * zoom, Y = ay + (y - H * .5f) * zoom;
    /* envol vers le logo : une spirale serrée */
    float g = cl((t - (LOGO - .95f + .30f * a)) / .62f, 0, 1); g = g * g * (3 - 2 * g);
    float v2 = sinf(PI * g), lx = p[4], ly = p[5];
    X = X + (lx - X) * g + cosf(an + g * 2.5f) * v2 * (.05f + .13f * c) * U; Y = Y + (ly - Y) * g + sinf(an + g * 2.5f) * v2 * (.05f + .13f * c) * U;
    X += (rnd(i, (int)(t * 30) + 9) - .5f) * .9f; Y += (rnd(i, (int)(t * 30) + 99) - .5f) * .9f;
    float tw = rnd(i, (int)(t * 18 + a * 10) + 20), l = (.13f + 2.1f * powf(tw, 6)) * ap * (1 + 1.7f * beat) * (1 - solide) * (1 + 1.5f * vole + 1.0f * v2);
    C3 col = mel(OR, BLANC, .05f + .85f * tw * tw); if (g < 1 && nait < 1) l *= 1 + 2 * (1 - ap);
    tete(X, Y, col, l, large ? .85f : .78f);
    if (vole > .02f || v2 > .02f) for (int k = 1; k < 5; k++) point(X - cosf(an) * k * 2.2f * (vole + v2), Y - sinf(an) * k * 2.2f * (vole + v2), OR, l * .25f);
  }
}
/* ---------- Images floues à taille réduite ---------- */
static void flou(float *a, int w, int h, float s) { int R = ceilf(s * 2.6f); float *k = malloc((R + 1) * 4), S0 = 0; for (int i = 0; i <= R; i++) { k[i] = expf(-i * i / (2 * s * s)); S0 += i ? 2 * k[i] : k[i]; } for (int i = 0; i <= R; i++) k[i] /= S0;
  float *b = malloc(w * h * 12);
#pragma omp parallel for
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) for (int c = 0; c < 3; c++) { float v = 0; for (int i = -R; i <= R; i++) v += k[abs(i)] * a[(y * w + (int)cl(x + i, 0, w - 1)) * 3 + c]; b[(y * w + x) * 3 + c] = v; }
#pragma omp parallel for
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) for (int c = 0; c < 3; c++) { float v = 0; for (int i = -R; i <= R; i++) v += k[abs(i)] * b[((int)cl(y + i, 0, h - 1) * w + x) * 3 + c]; a[(y * w + x) * 3 + c] = v; }
  free(k); free(b); }
static float *reduit(const float *a, int w, int h, int d, int *ow, int *oh) { int W2 = (w + d - 1) / d, H2 = (h + d - 1) / d; float *o = calloc(W2 * H2 * 3, 4);
#pragma omp parallel for
  for (int y = 0; y < H2; y++) for (int x = 0; x < W2; x++) { float s[3] = {0}; int n = 0; for (int j = 0; j < d && y * d + j < h; j++) for (int i = 0; i < d && x * d + i < w; i++, n++) { const float *p = a + ((y * d + j) * w + x * d + i) * 3; s[0] += p[0]; s[1] += p[1]; s[2] += p[2]; } for (int c = 0; c < 3; c++) o[(y * W2 + x) * 3 + c] = s[c] / n; }
  *ow = W2; *oh = H2; return o; }
static inline void lit(const float *a, int w, int h, float x, float y, float *o) { x = cl(x, 0, w - 1.001f); y = cl(y, 0, h - 1.001f); int xi = x, yi = y; float fx = x - xi, fy = y - yi; const float *p = a + (yi * w + xi) * 3, *q = p + w * 3; for (int c = 0; c < 3; c++) o[c] = (p[c] * (1 - fx) + p[c + 3] * fx) * (1 - fy) + (q[c] * (1 - fx) + q[c + 3] * fx) * fy; }
static float *bruit; /* nuages, calculés une fois */
int main(int n, char **v) {
  large = !strcmp(v[1], "large"); if (large) { W = 1920; H = 1080; U = 1080; } else { W = 900; H = 1950; U = 860; }
  CW = (int)(2.9 * U); CH = (int)(.42 * U); char f[512]; FILE *g;
  ville = malloc(CW * CH * 28L); sprintf(f, "%s/ville.bin", v[2]); g = fopen(f, "rb"); if (fread(ville, 28, CW * CH, g) != (size_t)CW * CH) return 1; fclose(g);
  masq = malloc(W * H * 20L); sprintf(f, "%s/masques.bin", v[2]); g = fopen(f, "rb"); if (fread(masq, 20, W * H, g) != (size_t)W * H) return 1; fclose(g);
  sprintf(f, "%s/points.bin", v[2]); g = fopen(f, "rb"); fseek(g, 0, 2); NP = ftell(g) / 28; rewind(g); pts = malloc(NP * 28); if (!fread(pts, 28, NP, g)) return 1; fclose(g);
  F = malloc(W * H * 12L); float *feu = malloc(W * H * 12L), *G = malloc(W * H * 12L); unsigned char *im = malloc(W * H * 3L); spectacle();
  if (n > 6) { /* liste des tirs, pour le son */ for (int i = 0; i < NS; i++) printf("%f %f %f %d %f\n", S[i].t, S[i].x * (large ? 1 : 2), S[i].R / (large ? 1 : .74f), S[i].type, S[i].montee); return 0; }
  int bw = W / 4 + 2, bh = (H + (int)(1.2f * U)) / 4; bruit = malloc(bw * bh * 4L);
#pragma omp parallel for
  for (int y = 0; y < bh; y++) for (int x = 0; x < bw; x++) bruit[y * bw + x] = fbm(x * 4 / U * 3.2f, y * 4 / U * 6.5f);
  float yh0 = large ? .845f * H : .800f * H, monte = large ? .92f : .72f;
  for (int fr = atoi(v[3]); fr < atoi(v[4]); fr += atoi(v[5])) {
    float t = fr / FPS; zoom = 1 + .045f * seg(t, 0, LOGO) + .010f * t / FIN; float leve = powf(seg(t, 6.55f, 8.35f), 1.1f); yh = yh0 + leve * monte * U + .010f * U * seg(t, 0, 6);
    if (t > MINUIT && t < MINUIT + .5f) { float s = t - MINUIT; yh += .0035f * U * expf(-s / .12f) * sinf(s * 60); }
    if (t > LOGO && t < LOGO + .5f) { float s = t - LOGO; yh += .003f * U * expf(-s / .12f) * sinf(s * 60); }
    memset(F, 0, W * H * 12L); for (int i = 0; i < NS; i++) dessineObus(i, t);
    /* lumière du feu : sur le ciel, la fumée et la ville */
    C3 L = {0, 0, 0}; for (int i = 0; i < NS; i++) { float e = eclat(&S[i], t - S[i].t) * S[i].R * 2.4f; C3 c = mel(S[i].a, BLANC, .25f); L.r += c.r * e; L.g += c.g * e; L.b += c.b * e; }
    { float q = 1 / (1 + .9f * (.3f * L.r + .5f * L.g + .2f * L.b)); L.r *= q; L.g *= q; L.b *= q; }
    float an = seg(t, .35f, 1.2f) * (1 - seg(t, LOGO - .95f, LOGO - .45f)), nuit = seg(t, 0, .7f);
    float beat = 0; for (int k = 0; k < 3; k++) { float s = t - (.0f + .75f + k * .75f); if (s >= 0) beat = fmaxf(beat, expf(-s / .16f)); } if (t >= MINUIT) beat = fmaxf(beat, 1.5f * expf(-(t - MINUIT) / .35f));
    /* fumée, au huitième : bouffées éclairées par les tirs voisins */
    int fw = W / 8, fh = H / 8; float *fu = calloc(fw * fh * 3, 4);
    for (int i = 0; i < NS; i++) { float s = t - S[i].t; if (s < .02f || s > 5) continue;
      C3 l = {.010f, .008f, .012f}; for (int j = 0; j < NS; j++) { float e = eclat(&S[j], t - S[j].t); if (e < .004f) continue; float dx = S[j].x - S[i].x, dy = S[j].y - S[i].y, q = e * .34f / (1 + 14 * (dx * dx + dy * dy)); C3 c = mel(S[j].a, BLANC, .2f); l.r += c.r * q; l.g += c.g * q; l.b += c.b * q; }
      for (int k = 0; k < 9; k++) { float a = 2 * PI * rnd(i * 50 + k, 1), d = S[i].R * .62f * rnd(i * 50 + k, 2) * (1 - expf(-3 * s)), sx, sy; proj(S[i].x + cosf(a) * d + .05f * s, S[i].y + sinf(a) * d * .9f - .012f * s, 0, &sx, &sy);
        float R = S[i].R * U * (.16f + .26f * (1 - expf(-1.6f * s)) + .03f * s) / 8, den = .10f * (1 - expf(-s * 6)) * expf(-s / 2.3f); sx /= 8; sy /= 8;
        for (int y = fmaxf(0, sy - R * 2.4f); y < fminf(fh, sy + R * 2.4f); y++) for (int x = fmaxf(0, sx - R * 2.4f); x < fminf(fw, sx + R * 2.4f); x++) { float q = ((x - sx) * (x - sx) + (y - sy) * (y - sy)) / (R * R), w = den * expf(-q * 1.2f); float *p = fu + (y * fw + x) * 3; p[0] += l.r * w; p[1] += l.g * w; p[2] += l.b * w; } } }
    /* composition au-dessus de l'horizon */
    int am = 0; float ax, ay; proj(0, centreAn(), 0, &ax, &ay); float seven = seg(t, MINUIT + .35f, MINUIT + .8f), sixOut = 1 - seg(t, MINUIT, MINUIT + .18f); (void)am;
    float base = yh, solide = seg(t, LOGO + .02f, LOGO + .45f);
#pragma omp parallel for schedule(dynamic, 8)
    for (int y = 0; y < H; y++) { float Y = (base - y) / (U * zoom); if (y > base + 1) { memset(G + y * W * 3, 0, W * 12L); continue; }
      for (int x = 0; x < W; x++) { float *o = G + (y * W + x) * 3, *p = F + (y * W + x) * 3;
        float hz = expf(-Y * 4.2f), hh = expf(-Y * 1.1f);
        float c[3] = {.0008f + .022f * hz + .0012f * hh, .0012f + .011f * hz + .0018f * hh, .0042f + .013f * hz + .0060f * hh};
        float by = cl((y - base) / 4.f + bh - 4, 0, bh - 1), nz = bruit[(int)by * bw + x / 4]; float ng = cl((nz - .36f) * 2.4f, 0, 1);
        c[0] += L.r * (.0020f + .016f * ng) * (.25f + hh); c[1] += L.g * (.0020f + .016f * ng) * (.25f + hh); c[2] += L.b * (.0020f + .016f * ng) * (.25f + hh);
        float s[3]; lit(fu, fw, fh, x / 8.f - .4f, y / 8.f - .4f, s); float gx = x / (.19f * U) + t * .05f, gy = (y - base) / (.17f * U) + t * .03f, gw = vn(gx * 1.3f + 40, gy * 1.3f) - .5f; float gr = fbm(gx + gw * 1.4f + 60, gy + gw * 1.1f + 60) * 1.9f - .42f; gr = gr < 0 ? 0 : gr * gr * 2.6f; for (int k = 0; k < 3; k++) c[k] += s[k] * gr;
        /* un voile sombre derrière l'année et le logo, pour qu'ils restent lisibles */
        float ombre = 0; { float X = (x - ax) / zoom + W * .5f, Q = (y - ay) / zoom + H * .5f; float hx = cl(1 - fabsf(X - W * .5f) / (W * (large ? .36f : .56f)), 0, 1), hy = cl(1 - fabsf(Q - H * .5f) / (U * (large ? .25f : .22f)), 0, 1); ombre = an * cl(hx * 3, 0, 1) * hy * (2 - hy) * .62f;
          float h2 = cl(1 - fabsf(x - W * .5f) / (W * (large ? .34f : .54f)), 0, 1), h3 = cl(1 - fabsf(y - H * .5f) / (U * .17f), 0, 1); ombre = fmaxf(ombre, seg(t, LOGO - .2f, LOGO + .6f) * cl(h2 * 3, 0, 1) * h3 * (2 - h3) * .80f); }
        for (int k = 0; k < 3; k++) c[k] = (c[k] + p[k]) * (1 - ombre);
        /* étoiles du ciel */
        unsigned hs = h32((unsigned)(x + 7) * 73856093u ^ (unsigned)(int)(y - (int)base + 9000) * 19349663u); if ((hs & 0x3fff) < 5 && Y > .16f) { float b = ((hs >> 15) & 255) / 255.f; b = b * b * .5f * cl((Y - .16f) * 4, 0, 1); c[0] += b; c[1] += b; c[2] += b * 1.1f; }
        /* la ville */
        float vx = (x - W * .5f) / zoom + CW * .5f, vy = CH - (base - y) / zoom; if (vy >= 0 && vy < CH - 1 && vx >= 0 && vx < CW - 1) { int xi = vx, yi = vy; float fx = vx - xi, fy = vy - yi, q[7]; const float *a = ville + (yi * CW + xi) * 7, *b = a + CW * 7; for (int k = 0; k < 7; k++) q[k] = (a[k] * (1 - fx) + a[k + 7] * fx) * (1 - fy) + (b[k] * (1 - fx) + b[k + 7] * fx) * fy;
          float bas = .6f + .4f * (vy / CH), m[3] = {q[0] * (.020f + L.r * .042f) * bas, q[1] * (.020f + L.g * .042f) * bas, q[2] * (.030f + L.b * .042f) * bas};
          float sc = .88f + .24f * rnd(xi / 7 + yi / 9 * 400, (int)(t * 3)); for (int k = 0; k < 3; k++) c[k] = c[k] * (1 - q[3]) + p[k] * q[3] * (1 - ombre) + m[k] + q[4 + k] * q[4 + k] * 1.15f * sc; }
        for (int k = 0; k < 3; k++) o[k] = c[k] * nuit; } }
    /* chiffres : corps doux + étincelles par-dessus */
    float *tmp = F; F = G; etincelles(t, beat);
    F = tmp;
    if (an > 0) {
#pragma omp parallel for
      for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { float X = (x - ax) / zoom + W * .5f, Q = (y - ay) / zoom + H * .5f; if (X < 0 || Q < 0 || X >= W - 1 || Q >= H - 1) continue; int i = (int)Q * W + (int)X, NN = W * H; float com = masq[2 * NN + i], m = com + (masq[i] - com) * sixOut + (masq[NN + i] - com) * seven; if (m < .01f) continue; float ap = seg(t, .5f + .48f * X / W, .95f + .48f * X / W); m *= an * ap * (.20f + .30f * beat); float *o = G + (y * W + x) * 3; o[0] += m * 1.f; o[1] += m * .50f; o[2] += m * .14f; } }
    /* l'eau : le ciel et la ville renversés, brisés par les vaguelettes */
    int y0 = ceilf(base); if (y0 < H)
#pragma omp parallel for schedule(dynamic, 8)
      for (int y = y0 < 0 ? 0 : y0; y < H; y++) { float d = y - base + .5f, prof = d / U; float pers = 1 / (prof + .010f);
        for (int x = 0; x < W; x++) { float wx = (x - W * .5f) / U * pers * .55f, wz = pers * 1.1f; float a1 = vn(wx * 7 + t * .7f, wz * 26 - t * 1.3f) - .5f, a2 = vn(wx * 17 - t * .9f, wz * 60 + t * 1.9f) - .5f; float am2 = (.10f + 1.0f * prof) * U * .060f; float c[3] = {0};
          for (int k = 0; k < 7; k++) { float q = (k - 3) / 3.f, sy = base - d * (1.0f + .22f * q) - (a1 * 1.6f + a2) * am2 * 2.4f - q * .010f * U, sx = x + (a1 + a2 * .8f) * am2 * .55f + q * a2 * 3; float s[3]; if (sy > base - 1) sy = base - 1; lit(G, W, H, sx, sy, s); for (int j = 0; j < 3; j++) c[j] += fminf(s[j], 5) / 7; }
          /* les vagues plus raides renvoient le feu, bien au-dessus de la ville */
          for (int k = 0; k < 5; k++) { float q = vn(wx * 23 + k * 31 + t * 1.1f, wz * 45 + k * 17 - t * 2.1f), h = (.16f + (k + q) * .17f) * U * (large ? 1 : 1.35f), s[3]; if (base - h < 2) continue; lit(G, W, H, x + (a1 + a2) * am2 * 1.2f, base - h, s); float w = .17f * cl(.40f + 1.6f * (a1 + a2) + .5f * q, 0, 1.2f); for (int j = 0; j < 3; j++) c[j] += fminf(s[j], 6) * w; }
          float fr2 = .62f * (1 - .35f * cl(prof * 3, 0, 1)) * (.75f + .9f * cl(a1 + a2 + .25f, 0, 1)); float *o = G + (y * W + x) * 3; o[0] = c[0] * fr2 + .0010f; o[1] = c[1] * fr2 + .0016f; o[2] = c[2] * fr2 * 1.05f + .0035f; } }
    /* le logo, une fois les étincelles rassemblées : or clair, avec un reflet qui passe */
    if (solide > 0) { const float *m = masq + 3L * W * H; float bal = -.2f + 1.5f * cl((t - LOGO - .55f) / 1.1f, 0, 1), feuL = expf(-fmaxf(0, t - LOGO - .02f) / .30f), haut = H * .5f - .075f * U;
#pragma omp parallel for
      for (int i = 0; i < W * H; i++) if (m[i] > .003f) { int x = i % W, y = i / W; float gy = cl((y - haut) / (.15f * U), 0, 1), px = (x - W * .5f) / (W * (large ? .5f : .8f)) + .5f + (y - H * .5f) / U * .35f; float e = expf(-powf((px - bal) / .05f, 2)) * 1.3f + feuL * 1.4f; float bande = .80f + .30f * cosf((gy - .12f) * 7.f) * (1 - .3f * gy); float c[3] = {.74f * bande + e, .46f * bande * (1.25f - .42f * gy) + e * .90f, .155f * bande * (1.9f - 1.3f * gy) + e * .66f}; float a = m[i] * solide; float *o = G + i * 3; for (int k = 0; k < 3; k++) o[k] = o[k] * (1 - a) + c[k] * a; } }
    { const float *m = masq + 4L * W * H; float v = seg(t, LOGO + .75f, LOGO + 1.35f); if (v > 0) for (long i = 0; i < (long)W * H; i++) if (m[i] > .003f) { float a = m[i] * v; float *o = G + i * 3; o[0] = o[0] * (1 - a) + .95f * a; o[1] = o[1] * (1 - a) + .74f * a; o[2] = o[2] * (1 - a) + .50f * a; } }
    /* éclair de minuit et du logo */
    float ec0 = t >= MINUIT ? .13f * expf(-(t - MINUIT) / .09f) : 0; if (t >= LOGO) ec0 = .30f * expf(-(t - LOGO) / .10f); float ecy = t >= LOGO ? H * .5f : ay;
    /* halos de l'objectif */
    int w1, h1, w2, h2, w3, h3; float *b1 = reduit(G, W, H, 2, &w1, &h1);
#pragma omp parallel for
    for (int i = 0; i < w1 * h1 * 3; i++) b1[i] = fminf(b1[i], 14);
    float *b2 = reduit(b1, w1, h1, 4, &w2, &h2), *b3 = reduit(b2, w2, h2, 4, &w3, &h3); float ks = U / 1080; flou(b1, w1, h1, 2.2f * ks); flou(b2, w2, h2, 2.6f * ks); flou(b3, w3, h3, 3.2f * ks);
    float noir = 1 - seg(t, FIN - .45f, FIN - .04f);
#pragma omp parallel for
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { float *o = G + (y * W + x) * 3, a[3], b[3], c[3]; lit(b1, w1, h1, x / 2.f - .25f, y / 2.f - .25f, a); lit(b2, w2, h2, x / 8.f - .44f, y / 8.f - .44f, b); lit(b3, w3, h3, x / 32.f - .48f, y / 32.f - .48f, c);
      float dx = (x - W * .5f) / W, dy = (y - H * .5f) / H, vi = 1 - .55f * (dx * dx + dy * dy); float ha = rnd(x + y * W, fr) + rnd(x + y * W, fr + 7777) - 1; float q[3], ex = (x - W * .5f) / (.55f * U), ey = (y - ecy) / (.42f * U), ec = ec0 * expf(-(ex * ex + ey * ey));
      for (int k = 0; k < 3; k++) { float e = (o[k] * .80f + a[k] * .40f + b[k] * .40f + c[k] * .26f + ec * (k == 2 ? .42f : k ? .72f : 1)) * vi * 1.02f; q[k] = e; }
      float lum = .3f * q[0] + .5f * q[1] + .2f * q[2], over = cl((lum - 2.2f) * .12f, 0, .5f); /* très lumineux : tire vers le blanc, comme une caméra */
      for (int k = 0; k < 3; k++) { float e = q[k] + (lum - q[k]) * over; e = (e * (2.51f * e + .03f)) / (e * (2.43f * e + .59f) + .14f); e = powf(cl(e, 0, 1), 1 / 2.2f); float fond = k == 2 ? 14 / 255.f : 8 / 255.f; e = fond + (e - fond) * noir; if (e < fond && k == 2 && noir < 1) e = fond; im[(y * W + x) * 3 + k] = cl(e * 255 + ha * 1.1f * noir + .5f, 0, 255); } }
    free(b1); free(b2); free(b3); free(fu); fwrite(im, 1, W * H * 3L, stdout); }
  return 0;
}
