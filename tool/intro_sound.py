#!/usr/bin/env python3
"""Compose les signatures sonores de l'intro (créations originales, tout est synthétisé ici).

Calées sur l'animation (2,6 s) : le U se dessine 0,05→0,88 · la planète apparaît vers 0,85 ·
TOPIA se dévoile à partir de 1,30 · l'éclat traverse le mot 1,77→2,24 · l'écho finit après.

    python3 tool/intro_sound.py dossier_de_sortie

Les fichiers de assets/ font foi (« Éclipse » a été choisie par André) : ne pas les régénérer.
Après tout changement de son : python3 tool/intro_sync.py
"""
import re
import subprocess
import sys

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

SR, DUR = 48000, 4.4
N = int(SR * DUR)
t = np.arange(N) / SR
rng = np.random.default_rng(7)
PLANET, HIT, SHINE = 0.85, 1.30, 1.77
hz = lambda midi: 440 * 2 ** ((midi - 69) / 12)


def filt(x, lo=None, hi=None, order=2):
    if lo and hi:
        return sosfilt(butter(order, [lo, hi], "band", fs=SR, output="sos"), x)
    return sosfilt(butter(order, lo or hi, "high" if lo else "low", fs=SR, output="sos"), x)


def env(at, attack, decay):
    """Montée douce puis extinction naturelle, à partir de [at]."""
    x = np.clip(t - at, 0, None)
    return np.where(t < at, 0, (1 - np.exp(-x / max(attack, 1e-4) * 3)) * np.exp(-x / decay))


def pan(x, p):
    a = (p + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)])


def bell(at, midi, amp, decay=0.9, bright=2.0, p=0.0):
    f, x = hz(midi), np.clip(t - at, 0, None)
    mod = bright * np.exp(-x / (decay * 0.25)) * np.sin(2 * np.pi * f * 2.756 * x)
    s = np.sin(2 * np.pi * f * x + mod) + 0.35 * np.sin(2 * np.pi * f * 2 * x)
    return pan(amp * s * env(at, 0.003, decay), p)


def pad(at, midi, amp, attack, decay, cutoff=1800, voices=5):
    """Nappe chaude : plusieurs voix légèrement désaccordées, larges en stéréo."""
    out = np.zeros((2, N))
    for v in range(voices):
        d = (v - (voices - 1) / 2) * 0.07
        ph = 2 * np.pi * hz(midi + d) * t + rng.uniform(0, 6.28)
        s = sum(np.sin(ph * k) / k ** 1.25 for k in range(1, 9))
        out += pan(s, 0.8 * (v / (voices - 1) * 2 - 1))
    return amp / voices * np.stack([filt(c, hi=cutoff) for c in out]) * env(at, attack, decay)


def boom(at, f0, f1, amp, decay):
    x = np.clip(t - at, 0, None)
    f = f1 + (f0 - f1) * np.exp(-x / 0.06)
    s = np.sin(2 * np.pi * np.cumsum(f) / SR)
    s = np.tanh(1.8 * s)  # harmoniques : audible aussi sur les petites enceintes d'une TV
    return pan(amp * s * env(at, 0.004, decay), 0)


def glide(a, b, m0, m1, amp):
    x = np.clip((t - a) / (b - a), 0, 1)
    f = hz(m0 + (m1 - m0) * x ** 2)
    ph = 2 * np.pi * np.cumsum(f) / SR
    s = np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.15 * np.sin(3 * ph)
    shape = np.where((t >= a) & (t < b), np.sin(np.pi / 2 * x) ** 2, 0) + np.where(t >= b, np.exp(-(t - b) / 0.12), 0)
    return pan(amp * s * shape, 0)


def reverb(x, secs, wet, damp=5200):
    n = int(SR * secs)
    tail = np.exp(-np.arange(n) / SR / (secs / 5))
    out = []
    for c in x:
        ir = filt(rng.standard_normal(n), 180, damp) * tail
        out.append(fftconvolve(c, ir / np.sqrt((ir ** 2).sum()))[:N])
    return x + wet * np.stack(out)


def aspire(at, amp, lo=300, hi=4200, tau=0.28):
    """Aspiration (son « à l'envers ») qui mène au coup."""
    w = np.where(t < at, np.exp((t - at) / tau), np.exp(-np.clip(t - at, 0, None) / 0.02))
    return amp * np.stack([filt(rng.standard_normal(N), lo, hi) for _ in range(2)]) * w


def thump(at, amp, lo=90, hi=1400, decay=0.09):
    return pan(filt(rng.standard_normal(N), lo, hi) * env(at, 0.002, decay) * amp, 0)


def brass(at, midi, amp, decay, voices=7):
    """Cuivre de cinéma : le son s'ouvre d'un coup puis se referme."""
    x = np.clip(t - at, 0, None)
    out = np.zeros((2, N))
    for v in range(voices):
        d = (v - (voices - 1) / 2) * 0.05
        ph = 2 * np.pi * hz(midi + d) * t + rng.uniform(0, 6.28)
        s = np.zeros(N)
        for k in range(1, 15):
            f = hz(midi) * k
            if f > 9000:
                break
            # les aigus arrivent vite et repartent plus tôt que les graves
            s += np.sin(ph * k) / k * np.exp(-x * (k - 1) * 0.42) * (1 - np.exp(-x / (0.006 + 0.004 * k)))
        out += pan(s, 0.7 * (v / (voices - 1) * 2 - 1))
    return amp / voices * out * env(at, 0.008, decay)


def impact():
    """Grave et cinéma : aspiration, puis un seul coup massif."""
    swell = np.where(t < HIT, np.exp((t - HIT) / 0.28), np.exp(-np.clip(t - HIT, 0, None) / 0.02))
    x = np.stack([filt(rng.standard_normal(N), 300, 4200) for _ in range(2)]) * swell * 0.16
    x += pad(0.05, 33, 0.16, 0.9, 3.0, 500) * (t < HIT)
    x += boom(HIT, 170, 41, 0.62, 0.75)
    x += pan(filt(rng.standard_normal(N), 90, 1400) * env(HIT, 0.002, 0.09) * 0.55, 0)
    for m, a in [(29, .34), (36, .34), (41, .26), (48, .22), (55, .15), (60, .10)]:
        x += pad(HIT, m, a, 0.02, 0.95, 1700, 7)
    for m, a in [(72, .06), (79, .045)]:
        x += bell(HIT + 0.01, m, a, 1.3, 3.2)
    x += bell(SHINE + 0.1, 84, 0.045, 1.0, 1.0, 0.4)
    return reverb(x, 3.0, 0.40, 3800)


def titan():
    """Le plus massif : cuivres graves, coup profond, métal qui résonne."""
    x = aspire(HIT, 0.14, 200, 3000, 0.32) + glide(0.05, HIT, 26, 38, 0.16)
    x += boom(HIT, 190, 37, 0.66, 0.85) + thump(HIT, 0.6)
    for m, a in [(26, .42), (33, .30), (38, .30), (45, .20), (50, .12)]:
        x += brass(HIT, m, a, 1.0)
    for k, a in [(1, .05), (2.76, .035), (5.4, .02), (8.93, .012)]:
        x += pan(a * np.sin(2 * np.pi * 220 * k * t) * env(HIT, 0.002, 1.5 / k ** 0.4), 0.3 * (-1) ** int(k))
    return reverb(x, 3.2, 0.42, 3600)


def eclipse():
    """Sombre et mystérieux : le coup, puis un chœur qui s'ouvre avec l'éclat."""
    x = aspire(HIT, 0.13, 500, 6000, 0.22) + pad(0.05, 37, 0.14, 0.9, 3, 450) * (t < HIT)
    x += boom(HIT, 150, 46, 0.58, 0.7) + thump(HIT, 0.42, 70, 900, 0.12)
    for m, a in [(25, .32), (32, .26), (37, .26), (44, .20)]:
        x += pad(HIT, m, a, 0.03, 0.9, 1300, 7)
    # chœur : voyelle « a » (formants) sur un accord qui passe du sombre au clair
    for m, a in [(56, .30), (61, .26), (65, .24), (68, .18), (73, .12)]:
        v = pad(HIT + 0.18, m, a, 0.42, 1.0, 5000, 7)
        x += sum(g * np.stack([filt(c, f * 0.86, f * 1.16) for c in v]) for f, g in [(750, 1.5), (1150, 1.1), (2700, 0.6)])
    x += bell(SHINE + 0.12, 80, 0.04, 1.2, 1.0, -0.3)
    return reverb(x, 3.4, 0.50, 4600)


def pulsar():
    """Moderne et tendu : pulsations qui accélèrent, puis le coup et sa traîne électrique."""
    x = aspire(HIT, 0.12, 400, 5200, 0.25)
    at, step = 0.10, 0.23
    while at < HIT - 0.07:
        g = 0.3 + 0.7 * at / HIT
        x += boom(at, 95, 62, 0.13 * g, 0.07) + bell(at, 57, 0.035 * g, 0.10, 1.6, 0.4 * np.sin(at * 20))
        at += step
        step *= 0.84
    x += boom(HIT, 180, 44, 0.64, 0.65) + thump(HIT, 0.5)
    for m, a in [(28, .36), (35, .28), (40, .28), (47, .20), (52, .15), (59, .10)]:
        x += pad(HIT, m, a, 0.015, 0.85, 2300, 7)
    wob = 0.5 + 0.5 * np.cos(2 * np.pi * np.cumsum(2 + 9 * np.exp(-np.clip(t - HIT, 0, None) / 0.5)) / SR)
    x += pad(HIT, 64, 0.16, 0.02, 0.8, 5200, 7) * wob
    return reverb(x, 2.8, 0.38, 4200)


def grelots(at, amp, n=1, p=0.0):
    """Un coup de grelots de traîneau : une poignée de petites billes de métal, jamais tout à fait ensemble."""
    out = np.zeros((2, N))
    for _ in range(9):
        d = at + abs(rng.normal(0, 0.012))
        f = rng.uniform(3900, 7600)
        x = np.clip(t - d, 0, None)
        s = np.sin(2 * np.pi * f * x) + 0.6 * np.sin(2 * np.pi * f * 1.51 * x)
        out += pan(s * env(d, 0.001, rng.uniform(0.05, 0.13)), np.clip(p + rng.uniform(-0.5, 0.5), -1, 1))
    return amp / 9 * out


def longueur(secs):
    """Change la durée des sons fabriqués ensuite."""
    global DUR, N, t
    DUR, N = secs, int(SR * secs)
    t = np.arange(N) / SR


def cloche(at, midi, amp, decay=1.6, p=0.0):
    """Cloche d'église : partiels inharmoniques, frappe douce, longue traîne."""
    f, out = hz(midi), np.zeros(N)
    for k, a, d in [(0.5, .35, 1.3), (1, 1, 1), (1.19, .55, .8), (1.5, .35, .7), (2, .75, .6), (2.74, .28, .4), (3.76, .18, .28), (5.4, .08, .18)]:
        out += a * np.sin(2 * np.pi * f * k * t) * env(at, 0.002, decay * d)
    return pan(amp * out, p)


def ho(at, secs, midi, amp):
    """« Ho » : souffle du « h », puis une voix grave et ronde (formants du « o »)."""
    x = np.clip(t - at - 0.07, 0, None)
    u = np.clip(x / secs, 0, 1)
    f0 = hz(midi) * (1.10 - 0.24 * u + 0.05 * np.exp(-x / 0.03)) * (1 + 0.012 * np.sin(2 * np.pi * 5.6 * t))
    f0 *= 1 + 0.006 * filt(rng.standard_normal(N), hi=18) * 12
    ph = 2 * np.pi * np.cumsum(f0) / SR
    src = sum(np.sin(ph * k + 0.3 * k) / k ** 1.05 for k in range(1, 34))
    shape = np.where(t < at + 0.07, 0, np.minimum(1, x / 0.045) * np.clip((secs - x) / (secs * 0.55), 0, 1) ** 1.2)
    # le « o » s'arrondit vers « ou » en fin de syllabe
    voix = sum(g * filt(src, f * 0.88, f * 1.13) for f, g in [(420, 1.5), (760, 1.0), (2350, 0.14), (3050, 0.09)]) + 0.35 * filt(src, hi=190)
    souffle = filt(rng.standard_normal(N), 380, 1900) * np.where((t > at - 0.02) & (t < at + 0.13), np.sin(np.pi * np.clip((t - at + 0.02) / 0.15, 0, 1)) ** 2, 0)
    return pan(amp * (voix * shape + 0.55 * souffle), 0)


def noel():
    """Noël : le traîneau passe devant la lune sur l'air de « Jingle Bells » (J. Pierpont, 1857, domaine
    public) aux clochettes ; la dernière note tombe sur le coup, puis les cloches sonnent."""
    longueur(6.6)
    hit, u = 3.40, 3.25 / 12
    x = aspire(hit, 0.09, 700, 7000, 0.22) + pad(0.05, 41, 0.10, 1.2, 4, 600) * (t < hit)
    at = 0.15
    for m, d in [(81, 1), (81, 1), (81, 2), (81, 1), (81, 1), (81, 2), (81, 1), (84, 1), (77, 1.5), (79, .5)]:
        x += bell(at, m, 0.17, 0.55, 0.8, 0.25 * np.sin(m * 3 + at)) + bell(at, m + 12, 0.045, 0.35, 0.5, 0.4)
        x += bell(at, m - 12, 0.055, 0.5, 0.6)
        at += d * u
    for i in range(12):  # grelots des rennes, un temps sur deux plus fort
        x += grelots(0.15 + i * u, (0.20 + 0.012 * i) * (1.0 if i % 2 == 0 else 0.55), p=-0.7 + 0.12 * i)
    for i, m in enumerate((46, 45, 43)):
        x += ho(0.62 + i * 0.47, 0.34 + 0.05 * (i == 2), m, 0.42 - 0.03 * i)
    # le coup : dernière note de l'air, et toutes les cloches
    x += boom(hit, 150, 44, 0.42, 0.6) + thump(hit, 0.25, 70, 900, 0.12) + grelots(hit, 0.9)
    for m, a, p in [(53, .17, 0), (57, .12, -.4), (60, .12, .4), (65, .11, -.2), (69, .10, .2)]:
        x += cloche(hit, m, a, 1.8, p)
    x += bell(hit, 81, 0.16, 1.1, 0.8) + bell(hit, 93, 0.06, 0.8, 0.5)
    for m, a in [(41, .22), (48, .18), (57, .20), (60, .18), (65, .18), (69, .14)]:  # chœur en fa majeur
        v = pad(hit + 0.14, m, a, 0.36, 1.1, 5000, 7)
        x += sum(g * np.stack([filt(c, f * 0.86, f * 1.16) for c in v]) for f, g in [(750, 1.3), (1150, .9), (2700, 0.5)])
    for i, (m, a) in enumerate([(77, .09), (81, .09), (84, .10), (89, .12)]):  # le carillon monte avec les lettres
        x += bell(hit + (i + 2) * u / 1.0 * 0.75, m, a, 0.9, 0.8, 0.5 * (-1) ** i)
    x += cloche(hit + 4 * u, 60, .09, 1.4, .3) + cloche(hit + 6 * u, 65, .08, 1.4, -.3)
    for i in range(1, 7):
        x += grelots(hit + i * u, 0.30 * 0.82 ** i, p=0.5 * (-1) ** i)
    return reverb(x, 3.0, 0.40, 6500)


def cinema():
    """Mes films : pellicule qui accélère, grand recul, puis l'accord quand le mot s'allume (2,35 s)."""
    hit = 2.35
    x = aspire(hit, 0.15, 260, 5200, 0.34) + glide(1.35, hit, 31, 43, 0.12)
    at, step = 0.06, 0.155
    while at < 1.75:  # une affiche qui passe = un déclic
        g = 0.55 + 0.45 * at / 1.75
        x += pan(filt(rng.standard_normal(N), 1200, 6500) * env(at, 0.001, 0.018) * 0.34 * g, 0.6 * np.sin(at * 23))
        x += boom(at, 120, 70, 0.10 * g, 0.05)
        at += step
        step *= 0.93
    x += pad(0.05, 31, 0.16, 0.8, 3.0, 600) * (t < hit)
    x += boom(hit, 175, 41, 0.60, 0.75) + thump(hit, 0.5)
    for m, a in [(31, .34), (38, .26), (43, .26), (50, .20), (55, .14), (59, .10)]:
        x += brass(hit, m, a, 0.85)
    for m, a in [(62, .10), (67, .10), (71, .08)]:
        x += pad(hit, m, a, 0.10, 0.9, 3000, 7)
    x += bell(hit + 0.30, 86, 0.05, 1.0, 1.0, -0.3) + bell(hit + 0.48, 91, 0.04, 1.0, 1.0, 0.3)
    return reverb(x, 2.8, 0.40, 4200)


def master(x):
    x = np.stack([filt(c, lo=35) for c in x])
    x = np.tanh(x / np.abs(x).max() * 1.25)
    x[:, :240] *= np.linspace(0, 1, 240)
    x *= np.clip((DUR - t) / 0.9, 0, 1) ** 1.5
    return x / np.abs(x).max() * 0.80


if __name__ == "__main__":
    out = sys.argv[1]
    for name, make in (("titan", titan), ("eclipse", eclipse), ("pulsar", pulsar), ("noel", noel), ("cinema", cinema)):
        if len(sys.argv) > 2 and name not in sys.argv[2:]:
            continue
        longueur(4.4)
        x = master(make())
        src = ["ffmpeg", "-hide_banner", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-"]
        pcm = lambda g: (x.T * g * 32767).astype("<i2").tobytes()
        # Même volume ressenti pour toutes (-17 LUFS), par simple gain : le contraste est conservé
        log = subprocess.run([*src, "-af", "ebur128", "-f", "null", "-"], input=pcm(1), capture_output=True).stderr.decode()
        loud = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])
        gain = min(10 ** ((-17 - loud) / 20), 0.84 / np.abs(x).max())
        subprocess.run([*src, "-v", "error", "-c:a", "aac", "-b:a", "128k", f"{out}/intro_{name}.m4a"], input=pcm(gain), check=True)
