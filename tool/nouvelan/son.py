#!/usr/bin/env python3
"""Son de l'intro du Nouvel An, entièrement synthétisé et calé sur les tirs de feu.c.
    ./feu large large 0 0 1 liste > tirs.txt ; python3 son.py tirs.txt son.wav"""
import sys, wave
import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt
SR, DUR, MINUIT, LOGO = 48000, 11.4, 3.0, 7.7
N = int(SR * DUR); t = np.arange(N) / SR; rng = np.random.default_rng(12)
hz = lambda m: 440 * 2 ** ((m - 69) / 12)
def filt(x, lo=None, hi=None, o=2): return sosfilt(butter(o, [lo, hi] if lo and hi else (lo or hi), 'band' if lo and hi else 'high' if lo else 'low', fs=SR, output='sos'), x)
def pan(x, p): a = (np.clip(p, -1, 1) + 1) * np.pi / 4; return np.stack([x * np.cos(a), x * np.sin(a)])
def pose(b, s, at):
    i = int(at * SR); j = max(0, -i); i = max(i, 0); n = min(s.shape[1] - j, N - i)
    if n > 0: b[:, i:i + n] += s[:, j:j + n]
feu, mus = np.zeros((2, N)), np.zeros((2, N))
for i, (at, x, R, typ, montee) in enumerate(np.loadtxt(sys.argv[1])):
    typ = int(typ); at += .035  # le son arrive juste après la lumière
    # la fusée : un souffle qui monte et s'éloigne, parfois un sifflement
    n = int(montee * SR); q = np.arange(n) / n; souffle = filt(rng.normal(0, 1, n), 900, 4200) * np.sin(np.pi * np.minimum(q * 1.05, 1)) ** .7 * (1 - .75 * q)
    s = souffle * .040
    if i % 3 == 0:
        f = 1250 + 1500 * q ** .7 + 25 * np.sin(2 * np.pi * 19 * q * montee); s += np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * q) ** 1.5 * .010
    pose(feu, pan(s, x * .8), at - montee)
    # l'éclatement : claquement, ventre, roulement
    n = int(2.4 * SR); u = np.arange(n) / SR; F = 1.0 + 1.1 * R
    ph = 2 * np.pi * np.cumsum(34 + 62 * np.exp(-u / .045)) / SR
    ventre = np.sin(ph) * np.exp(-u / (.16 + .22 * R)) * (1 - np.exp(-u / .002))
    clac = filt(rng.normal(0, 1, n), 700, 5000) * np.exp(-u / .018)
    roul = filt(rng.normal(0, 1, n), None, 420) * np.exp(-u / (.22 + .5 * R)) * (1 - np.exp(-u / .004))
    amp = (.26 + .55 * R) * (1.25 if at < MINUIT + .2 or at > LOGO and at < LOGO + .1 else .62) * (.6 if at > LOGO + .3 else 1)
    pose(feu, pan((ventre * .85 + clac * .22 + roul * 1.5) * amp * .55, x * .7), at)
    # crépitement
    if typ in (5, 2, 1):
        nb, a0, a1, g = {5: (150, .3, 1.35, .085), 2: (110, .7, 2.6, .024), 1: (40, .8, 1.6, .022)}[typ]
        for _ in range(nb):
            m = int(.012 * SR); c = rng.normal(0, 1, m) * np.exp(-np.arange(m) / SR / rng.uniform(.0010, .0030)); pose(feu, pan(np.diff(c, prepend=0) * g * rng.uniform(.2, 1), x * .7 + rng.uniform(-.35, .35)), at + a0 + (a1 - a0) * rng.beta(1.6, 2.2))
def cloche(at, m, g, dec, p=0):
    u = np.clip(t - at, 0, None); f = hz(m); s = sum(a * np.sin(2 * np.pi * f * k * u + j) * np.exp(-u / (dec * d)) for j, (k, a, d) in enumerate([(.5, .55, 1.3), (1, 1, 1), (1.19, .5, .75), (1.5, .35, .6), (2, .6, .5), (2.51, .25, .35), (3.01, .22, .28), (4.2, .14, .16)]))
    return pan(g * s * (t >= at) * (1 - np.exp(-u / .0025)), p)
def nappe(at, m, g, att, dec, cut):
    u = np.clip(t - at, 0, None); o = np.zeros((2, N))
    for v in range(6):
        ph = 2 * np.pi * hz(m + (v - 2.5) * .055) * t + rng.uniform(0, 6.3) + .004 * hz(m) * np.sin(2 * np.pi * (4.6 + .2 * v) * t) / 5
        o += pan(sum(np.sin(ph * k) / k ** 1.15 for k in range(1, 10)), v / 2.5 - 1)
    e = np.where(t < at, 0, (1 - np.exp(-u / att)) * np.exp(-u / dec)); return g / 6 * np.stack([filt(c, None, cut) for c in o]) * e
def tenue(at, fin, m, g, att, cut):
    o = nappe(at, m, g, att, 60, cut); return o * np.clip((fin - t) / .5, 0, 1)
# les trois secondes : tic grave de l'horloge, tension qui monte
for k in range(3):
    mus += cloche(.75 + k * .75, 86, .040 + .010 * k, .22) + cloche(.75 + k * .75, 50, .10 + .02 * k, .30)
for m in (38, 45, 50, 57): mus += tenue(.15, MINUIT + .1, m, .16, 1.6, 900) * np.clip(t / MINUIT, 0, 1) ** 1.4
mus += pan(filt(rng.normal(0, 1, N), 500, 6000) * np.clip((t - 1.4) / 1.6, 0, 1) ** 3 * (t < MINUIT) * .055, 0)
# minuit : la cloche, l'accord de ré majeur, puis sol et la ; ré à nouveau quand le logo s'allume
mus += cloche(MINUIT, 50, .30, 3.0) + cloche(MINUIT, 62, .13, 1.8, -.2) + cloche(MINUIT + 1.5, 50, .16, 2.4) + cloche(MINUIT + 3.0, 50, .15, 2.4)
for at, fin, notes in [(MINUIT, 4.6, (38, 50, 57, 62, 66, 69, 74)), (4.5, 6.1, (43, 50, 55, 62, 67, 71, 74)), (6.0, 7.75, (45, 52, 57, 61, 69, 73, 76))]:
    for m in notes: mus += tenue(at, fin, m, .20 if m < 60 else .15, .05 if at == MINUIT else .18, 2600)
for k, m in enumerate([74, 78, 81, 86, 79, 83, 86, 91, 76, 81, 85, 88]): mus += cloche(MINUIT + .375 * (k + 1), m, .030, .5, .6 * (-1) ** k)
n0 = np.clip((t - 6.7) / 1.0, 0, 1) ** 3 * (t < LOGO); mus += pan(filt(rng.normal(0, 1, N), 900, 9000) * n0 * .07, 0)
for m in (26, 38, 50, 57, 62, 66, 69, 74, 78, 81): mus += nappe(LOGO, m, .26 if m < 60 else .17, .02, 1.35, 3200)
mus += cloche(LOGO, 62, .16, 2.4) + cloche(LOGO, 50, .16, 2.6) + cloche(LOGO + .55, 86, .045, .9, .3) + cloche(LOGO + .72, 90, .035, .9, -.3) + cloche(LOGO + .9, 93, .03, 1.0)
u = np.clip(t - LOGO, 0, None); mus += pan(np.sin(2 * np.pi * np.cumsum(30 + 55 * np.exp(-u / .06)) / SR) * np.exp(-u / .55) * (t >= LOGO) * .55, 0)
# l'air de la nuit, l'écho sur l'eau et les immeubles
nuit = np.stack([filt(rng.normal(0, 1, N), 80, 700) for _ in range(2)]) * .006 * np.clip(t / .8, 0, 1)
def salle(x, dur, hi, retard):
    n = int(dur * 2.2 * SR); u = np.arange(n) / SR; ir = np.stack([filt(rng.normal(0, 1, n), 120, hi) * np.exp(-u / dur * 2.6) * np.clip((u - retard) / .02, 0, 1) for _ in range(2)]); ir /= np.sqrt((ir ** 2).sum(1, keepdims=True)); return np.stack([fftconvolve(a, b)[:N] for a, b in zip(x, ir)])
feu = np.stack([filt(c, None, 7500) for c in feu])
mix = feu + .60 * salle(feu, 1.9, 2600, .09) + mus * .80 + .35 * salle(mus, 2.2, 5000, .02) + nuit
mix = np.stack([filt(c, 26) for c in mix]); mix /= np.sqrt((mix ** 2).mean()) / .125
mix = np.tanh(mix * 1.05) / 1.05
mix *= np.clip((DUR - t) / 1.0, 0, 1) ** 1.3 * np.clip(t / .03, 0, 1); mix *= .58 / np.abs(mix).max()  # aussi fort que les autres intros
w = wave.open(sys.argv[2], 'wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((mix.T * 32767).astype('<i2').tobytes()); w.close()
for a in range(12): seg_ = mix[:, a * SR:(a + 1) * SR]; print(a, 'rms %.1f dB crête %.2f' % (20 * np.log10(np.sqrt((seg_ ** 2).mean()) + 1e-9), np.abs(seg_).max()))
