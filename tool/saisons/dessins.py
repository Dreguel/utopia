# Huit dessins par saison (4 x 2 cases de 96 px), des plus nets aux plus flous, comme les flocons de Noël.
#   python3 tool/saisons/dessins.py assets
import math, sys
import cairocffi as cairo, cv2, numpy as np
N, S = 96, 4  # dessinés 4 fois plus grands, puis réduits
def case(dessin):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, N * S, N * S); c = cairo.Context(s); c.translate(N * S / 2, N * S / 2); c.scale(N * S / 2 * .72, N * S / 2 * .72); dessin(c)
    return np.frombuffer(bytes(s.get_data()), np.uint8).reshape(N * S, N * S, 4).copy()  # BGRA, alpha déjà multiplié
def rgb(h): return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
def fond(c, a, b, r=1.1, x=-.3, y=-.45):
    g = cairo.RadialGradient(x, y, .05, x, y, r * 1.5); g.add_color_stop_rgb(0, *rgb(a)); g.add_color_stop_rgb(1, *rgb(b)); c.set_source(g)
def coeur(a, b):
    def d(c):
        c.move_to(0, .85); c.curve_to(-.25, .55, -.95, .2, -.95, -.32); c.curve_to(-.95, -.78, -.32, -.92, 0, -.42); c.curve_to(.32, -.92, .95, -.78, .95, -.32); c.curve_to(.95, .2, .25, .55, 0, .85); c.close_path()
        fond(c, a, b); c.fill(); c.save(); c.translate(-.5, -.42); c.rotate(-.6); c.scale(.24, .12); c.arc(0, 0, 1, 0, 7); c.set_source_rgba(1, 1, 1, .45); c.fill(); c.restore()
    return d
def petale(a, b, plie=.35):
    def d(c):
        c.move_to(0, .9); c.curve_to(-.75, .45, -.7, -.6, -.12, -.88); c.line_to(0, -.68); c.line_to(.14, -.88); c.curve_to(.78 - plie, -.5, .72 - plie, .5, 0, .9); c.close_path(); fond(c, a, b, 1.2, 0, -.6); c.fill()
        c.move_to(0, .75); c.curve_to(-.05, .3, .04, -.2, 0, -.5); c.set_line_width(.035); c.set_source_rgba(1, 1, 1, .35); c.stroke()
    return d
def fleur(a, b, coeur_):
    def d(c):
        for i in range(5):
            c.save(); c.rotate(i * math.tau / 5); c.translate(0, -.52); c.scale(.34, .46); c.arc(0, 0, 1, 0, 7); c.restore(); fond(c, a, b, .9, 0, 0); c.fill()
        c.arc(0, 0, .2, 0, 7); c.set_source_rgb(*rgb(coeur_)); c.fill()
    return d
def oeuf(a, b, bande):
    def d(c):
        def forme(): c.new_path(); c.move_to(0, -.92); c.curve_to(.48, -.92, .7, -.1, .7, .24); c.curve_to(.7, .7, .36, .92, 0, .92); c.curve_to(-.36, .92, -.7, .7, -.7, .24); c.curve_to(-.7, -.1, -.48, -.92, 0, -.92); c.close_path()
        forme(); fond(c, a, b); c.fill(); c.save(); forme(); c.clip(); c.set_source_rgb(*rgb(bande)); c.set_line_width(.13)
        for y in (-.22, .38):
            c.move_to(-.9, y)
            for i in range(1, 10): c.line_to(-.9 + i * .2, y + (.14 if i % 2 else -.02))
            c.stroke()
        c.restore()
    return d
def lueur(h, dur=.12):
    def d(c):
        g = cairo.RadialGradient(0, 0, 0, 0, 0, 1.25); r = rgb(h)
        for p, a in ((0, 1), (dur, .95), (dur + .1, .42), (.55, .14), (1, 0)): g.add_color_stop_rgba(p, *[v + (1 - v) * max(0, .8 - p * 5) for v in r], a)
        c.set_source(g); c.arc(0, 0, 1.25, 0, 7); c.fill()
    return d
def bulle(h):
    def d(c):
        g = cairo.RadialGradient(0, 0, .5, 0, 0, .92)
        for p, a in ((0, .03), (.75, .12), (.96, .55), (1, 0)): g.add_color_stop_rgba(p, *rgb(h), a)
        c.set_source(g); c.arc(0, 0, .92, 0, 7); c.fill(); c.save(); c.translate(-.4, -.45); c.rotate(-.7); c.scale(.24, .1); c.arc(0, 0, 1, 0, 7); c.set_source_rgba(1, 1, 1, .8); c.fill(); c.restore()
    return d
def souris(ouvre, h='160C22', bord='8E5BD6'):
    def d(c):
        for sx in (-1, 1):
            c.save(); c.scale(sx, 1); y = -.42 * ouvre
            c.move_to(.1, -.05); c.curve_to(.3, -.2, .42, y - .2, .62, y - .18); c.curve_to(.86, y - .1, 1.12, y + .2, 1.18, y + .62); c.curve_to(1.02, y + .42, .9, y + .42, .82, y + .6); c.curve_to(.72, y + .4, .58, y + .42, .5, .32); c.curve_to(.4, .16, .24, .18, .1, .3); c.close_path()
            c.set_source_rgb(*rgb(h)); c.fill_preserve(); c.set_line_width(.045); c.set_source_rgba(*rgb(bord), .85); c.stroke(); c.restore()
        c.save(); c.scale(.17, .32); c.arc(0, .1, 1, 0, 7); c.restore(); c.move_to(-.14, -.2); c.line_to(-.13, -.46); c.line_to(0, -.28); c.line_to(.13, -.46); c.line_to(.14, -.2); c.set_source_rgb(*rgb(h)); c.fill()
        for x in (-.06, .06): c.arc(x, -.16, .028, 0, 7); c.set_source_rgb(1, .72, .2); c.fill()
    return d
def citrouille(c):
    for x, w in ((-.48, .42), (.48, .42), (-.24, .44), (.24, .44), (0, .4)): c.save(); c.translate(x, .12); c.scale(w, .62); c.arc(0, 0, 1, 0, 7); c.restore(); fond(c, 'FFB04A', 'D4570B', 1, 0, -.3); c.fill()
    c.move_to(-.08, -.45); c.line_to(-.04, -.82); c.line_to(.14, -.78); c.line_to(.1, -.45); c.close_path(); c.set_source_rgb(*rgb('4C7A2B')); c.fill(); c.set_source_rgb(*rgb('FFF0A0'))
    for sx in (-1, 1): c.move_to(sx * .14, .02); c.line_to(sx * .46, .02); c.line_to(sx * .3, -.26); c.close_path(); c.fill()
    c.move_to(-.5, .26); c.line_to(-.3, .36); c.line_to(-.18, .27); c.line_to(0, .4); c.line_to(.18, .27); c.line_to(.3, .36); c.line_to(.5, .26); c.curve_to(.34, .66, -.34, .66, -.5, .26); c.close_path(); c.fill()
SAISONS = {
    'coeurs': [coeur('FF9DBB', 'E3174F'), coeur('FFC2D3', 'F0507F'), petale('FFB9CC', 'E2305F'), coeur('FF7C9E', 'B40F3E'), coeur('FFD5E0', 'F2799B'), petale('FF9AB4', 'C21A4A', .1), coeur('FF8DAE', 'E0205A'), coeur('FFC7D7', 'E85C88')],
    'fleurs': [petale('FFE3EE', 'F5A3C4'), fleur('FFFFFF', 'F3D9F2', 'FFCF4A'), petale('FFF3C9', 'F3C95E'), oeuf('CDEBFF', '7CBDF0', 'FFFFFF'), petale('E9FFE0', '9AD88B', .1), oeuf('FFE1EC', 'F29ABB', 'FFF6C8'), petale('FFE3EE', 'F5A3C4', .1), fleur('FFF6D6', 'FFD873', 'F08A3C')],
    'ete': [lueur('FFD36B'), bulle('BFEAFF'), lueur('FFB24A', .08), lueur('FFF0B0', .05), bulle('FFFFFF'), lueur('FF9A5A'), lueur('FFD98A', .2), bulle('D8F4FF')],
    'halloween': [souris(1), souris(.1), citrouille, souris(.6), souris(1), lueur('FF8A1E', .06), souris(.4), lueur('A66BFF', .1)],
}
FLOU = [0, 0, 0, 0, .8, 1.2, 3.2, 4.6]
for nom, dessins in SAISONS.items():
    feuille = np.zeros((N * 2, N * 4, 4), np.uint8)
    for k, d in enumerate(dessins):
        a = cv2.resize(case(d), (N, N), interpolation=cv2.INTER_AREA)
        if FLOU[k]: a = cv2.GaussianBlur(a, (0, 0), FLOU[k])
        al = a[..., 3:].astype(np.float32); a[..., :3] = np.where(al > 0, np.clip(a[..., :3] * 255. / np.maximum(al, 1), 0, 255), a[..., :3]).astype(np.uint8)
        feuille[k // 4 * N:(k // 4 + 1) * N, k % 4 * N:(k % 4 + 1) * N] = a
    cv2.imwrite(f'{sys.argv[1]}/saison_{nom}.png', feuille)
