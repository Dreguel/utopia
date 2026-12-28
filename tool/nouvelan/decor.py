#!/usr/bin/env python3
"""Décor de l'intro du Nouvel An : la ville, les chiffres et le logo, en fichiers bruts lus par feu.c.
    python3 decor.py large|debout dossier"""
import math, sys
import cairocffi as cairo
import numpy as np

fmt, out = sys.argv[1], sys.argv[2]
W, H, U = (1920, 1080, 1080) if fmt == 'large' else (900, 1950, 860)
AN = (2026, 2027)
r = np.random.default_rng(31)


def canvas(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    return s, cairo.Context(s)


def arr(s):
    a = np.ndarray((s.get_height(), s.get_stride() // 4, 4), np.uint8, bytes(s.get_data()) if False else s.get_data())
    return a[:, :s.get_width(), ::-1].astype(np.float32) / 255  # A R G B


# ---- La ville : trois rangées d'immeubles. Couche « matière » (éclairée par le feu) et couche « lumières »
CW, CH = int(2.9 * U), int(0.42 * U)
mat, m = canvas(CW, CH)
lum, l = canvas(CW, CH)
l.set_operator(cairo.OPERATOR_OVER)
WARM = [(1, .72, .38), (1, .80, .52), (1, .88, .68), (.80, .90, 1), (1, .64, .30)]
for rang, (haut, pas, gris, eclat) in enumerate([(0.24, 0.045, .16, .40), (0.19, 0.055, .28, .70), (0.12, 0.070, .42, 1.0)]):
    x = -20.0
    while x < CW:
        w = U * pas * r.uniform(.55, 1.5)
        cx = (x + w / 2 - CW / 2) / U
        centre = math.exp(-((abs(cx) - .55) / .42) ** 2) if rang < 2 else .6  # deux quartiers de tours, le milieu dégagé
        h = U * haut * (0.30 + .70 * centre) * r.uniform(.45, 1.0) + U * .012
        if rang == 0 and r.random() < .10: h *= 1.25
        y = CH - h
        # les lumières des rangées de derrière sont cachées par cet immeuble
        l.set_operator(cairo.OPERATOR_SOURCE); l.set_source_rgba(0, 0, 0, 1); l.rectangle(x, y, w, h); l.fill(); l.set_operator(cairo.OPERATOR_OVER)
        g = gris * r.uniform(.75, 1.2)
        p = cairo.LinearGradient(x, 0, x + w, 0); p.add_color_stop_rgba(0, g * 1.25, g * 1.25, g * 1.3, 1); p.add_color_stop_rgba(1, g * .6, g * .6, g * .68, 1)
        m.set_source(p); m.rectangle(x, y, w, h); m.fill()
        toit = r.random()
        if toit < .30:  # étage en retrait
            m.rectangle(x + w * .2, y - U * .012, w * .6, U * .013); m.fill()
            y0 = y - U * .012
        elif toit < .42 and rang < 2:  # flèche
            m.move_to(x + w * .38, y); m.line_to(x + w / 2, y - U * .055); m.line_to(x + w * .62, y); m.fill(); y0 = y - U * .055
            l.set_source_rgba(1, .12, .08, 1); l.arc(x + w / 2, y0, U * .0013, 0, 7); l.fill()
        elif toit < .5:
            m.set_line_width(U * .0012); m.move_to(x + w * .7, y); m.line_to(x + w * .7, y - U * .025); m.stroke()
        # fenêtres
        sx, sy = U * (.0062 + .0014 * rang), U * (.0074 + .0016 * rang)
        style, taux, teinte = r.integers(0, 3), r.uniform(.18, .55), WARM[r.integers(0, len(WARM))]
        fy = y + sy
        while fy < CH - U * .006:
            etage = r.random()
            fx = x + sx * .8
            while fx < x + w - sx:
                if r.random() < (taux if style else (.95 if etage < .22 else .12)):
                    c = teinte if r.random() < .75 else WARM[r.integers(0, len(WARM))]
                    b = eclat * r.uniform(.25, 1.0)
                    l.set_source_rgba(c[0] * b, c[1] * b, c[2] * b, 1); l.rectangle(fx, fy, sx * (.52 if style else .8), sy * .5); l.fill()
                fx += sx
            fy += sy
        x += w * r.uniform(.8, 1.12) + (U * .01 if r.random() < .15 else 0)
# le quai et ses lampadaires
m.set_source_rgba(.10, .10, .12, 1); m.rectangle(0, CH - U * .007, CW, U * .007); m.fill()
l.set_source_rgba(0, 0, 0, 1); l.rectangle(0, CH - U * .007, CW, U * .007); l.fill()
x = 0
while x < CW:
    l.set_source_rgba(1, .80, .50, 1); l.arc(x, CH - U * .010, U * .0017, 0, 7); l.fill()
    x += U * .021
a, b = arr(mat), arr(lum)
np.concatenate([a[..., 1:], a[..., :1], b[..., 1:]], -1).astype(np.float32).tofile(f'{out}/ville.bin')  # RGB matière, A, RGB lumières


# ---- Textes : masque lissé + points tirés régulièrement dedans
def police(c, taille):
    c.select_font_face('Inter', cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD); c.set_font_size(taille)


def chiffres(texte):
    s, c = canvas(W, H); police(c, 100)
    larg = [c.text_extents(k)[4] for k in '2026']
    taille = (0.56 * W if fmt == 'large' else 0.86 * W) / sum(larg) * 100
    c.set_font_size(taille); larg = [v * taille / 100 for v in larg]
    x, y = W / 2 - sum(larg) / 2, H / 2 + taille * .727 / 2
    c.set_source_rgba(1, 1, 1, 1)
    res = []
    for i, k in enumerate(texte):
        s1, c1 = canvas(W, H); police(c1, taille); c1.set_source_rgba(1, 1, 1, 1)
        dx = (larg[i] - c1.text_extents(k)[4]) / 2
        c1.move_to(x + dx, y); c1.show_text(k); res.append(arr(s1)[..., 0]); x += larg[i]
    return res


def logo():
    s, c = canvas(W, H); c.set_source_rgba(1, 1, 1, 1)
    large = .50 * W if fmt == 'large' else .80 * W
    bf = 100.0
    f = .642 * bf / .73; police(c, f)
    esp = f * .05
    adv = [c.text_extents(k)[4] + esp for k in 'TOPIA']
    wU, gap = .537 * bf, f * .07
    k = large / (wU + gap + sum(adv)); bf *= k; f *= k; wU *= k; gap *= k; adv = [v * k for v in adv]
    x0, cy = W / 2 - large / 2, H / 2
    b = bf; ox, oy = x0 - .2315 * b, cy - b / 2
    c.set_line_width(.117 * b); c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.move_to(ox + .29 * b, oy + .245 * b); c.line_to(ox + .29 * b, oy + .56 * b)
    c.arc_negative(ox + .5 * b, oy + .56 * b, .21 * b, math.pi, 0); c.line_to(ox + .71 * b, oy + .245 * b); c.stroke()
    c.arc(ox + .5 * b, oy + .32 * b, .06 * b, 0, 7); c.fill()
    c.save(); c.translate(ox + .5 * b, oy + .32 * b); c.scale(.115 * b, .03 * b); c.arc(0, 0, 1, 0, 7); c.restore(); c.set_line_width(.012 * b); c.stroke()
    police(c, f); x = x0 + wU + gap
    y = cy + bf * .075 + f * .727 / 2 - f * 0.0
    y = oy + .245 * b - .0585 * b + (.56 + .21 + .117 - .245) * b  # même pied que le U
    for ch, d in zip('TOPIA', adv):
        c.move_to(x, y); c.show_text(ch); x += d
    return arr(s)[..., 0]


def points(mask, pas):
    p = []
    for y in np.arange(0, H, pas):
        for x in np.arange(0, W, pas):
            jx, jy = x + r.uniform(-.42, .42) * pas, y + r.uniform(-.42, .42) * pas
            if 0 <= jx < W and 0 <= jy < H and mask[int(jy), int(jx)] > .5: p.append((jx, jy))
    return np.array(p, np.float32)


def voeux():
    s, c = canvas(W, H); c.set_source_rgba(1, 1, 1, 1); c.select_font_face('Inter Medium', cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
    t = U * (.034 if fmt == 'large' else .040); c.set_font_size(t); txt = 'BONNE ANNÉE'; esp = t * .42
    larg = [c.text_extents(k)[4] + esp for k in txt]; x = W / 2 - (sum(larg) - esp) / 2
    for k, d in zip(txt, larg):
        c.move_to(x, H / 2 + U * (.150 if fmt == 'large' else .165)); c.show_text(k); x += d
    return arr(s)[..., 0]


avant, apres = chiffres(str(AN[0])), chiffres(str(AN[1]))
L = logo()
np.stack([np.max(avant, 0), np.max(apres, 0), np.max(avant[:3], 0), L, voeux()]).astype(np.float32).tofile(f'{out}/masques.bin')
pas = 4.6 if fmt == 'large' else 3.6
fixe, six, sept = points(np.max(avant[:3], 0), pas), points(avant[3], pas), points(apres[3], pas)
n6 = max(len(six), len(sept))
six = six[r.permutation(n6) % len(six)]; sept = sept[r.permutation(n6) % len(sept)]
A = np.concatenate([fixe, six]); B = np.concatenate([fixe, sept]); n = len(A)
lp = points(L, 3.4 if fmt == 'large' else 2.6)
lp = lp[r.permutation(max(n, len(lp)))[:n] % len(lp)]
# de gauche à droite dans l'année = de gauche à droite dans le logo, avec un peu de désordre
o, q = np.argsort(B[:, 0] + r.normal(0, W * .05, n)), np.argsort(lp[:, 0] + r.normal(0, W * .02, n))
C = np.empty_like(A); C[o] = lp[q]
bouge = np.r_[np.zeros(len(fixe)), np.ones(n6)]
np.c_[A, B, C, bouge].astype(np.float32).tofile(f'{out}/points.bin')
print(fmt, W, H, U, 'ville', CW, CH, 'points', n)
