#!/usr/bin/env python3
"""Compose les trois signatures sonores de l'intro (créations originales, tout est synthétisé ici).

Calées sur l'animation (2,6 s) : le U se dessine 0,05→0,88 · la planète apparaît vers 0,85 ·
TOPIA se dévoile à partir de 1,30 · l'éclat traverse le mot 1,77→2,24 · l'écho finit après.

    python3 tool/intro_sound.py dossier_de_sortie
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


def riser(a, b, amp, f0=250, f1=5200):
    """Souffle qui monte pendant que le U se dessine."""
    x = np.clip((t - a) / (b - a), 0, 1)
    out = np.zeros((2, N))
    for k in range(10):
        c = f0 * (f1 / f0) ** (k / 9)
        w = np.exp(-((x * 9 - k) ** 2) / 1.6)
        out += np.stack([filt(rng.standard_normal(N), c * 0.75, c * 1.35) for _ in range(2)]) * w
    shape = np.where((t >= a) & (t < b), x ** 1.7, 0) + np.where(t >= b, np.exp(-(t - b) / 0.05), 0)
    return amp * out * shape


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


def cosmos():
    """Ample et spatial : souffle, note de la planète, grand accord lumineux."""
    x = riser(0.05, HIT, 0.10) + glide(0.05, HIT, 45, 57, 0.10)
    x += bell(PLANET, 81, 0.16, 0.7, 1.4, 0.2)
    x += boom(HIT, 130, 55, 0.42, 0.55)
    for m, a in [(38, .30), (45, .26), (50, .24), (54, .20), (57, .18), (64, .15), (69, .09)]:
        x += pad(HIT, m, a, 0.05, 1.05, 2600)
    for i, m in enumerate([74, 78, 81, 88]):
        x += bell(SHINE + i * 0.105, m, 0.085, 0.8, 1.2, -0.5 + i * 0.33)
    return reverb(x, 2.6, 0.42)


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


def cristal():
    """Doux et net : une note pour le U, puis cinq pour T-O-P-I-A."""
    x = riser(0.05, 0.95, 0.035, 700, 6000) + glide(0.05, 0.9, 52, 64, 0.09)
    x += bell(PLANET, 76, 0.17, 0.6, 1.0, 0.0)
    for i, m in enumerate([64, 68, 71, 75, 80]):
        x += bell(HIT + i * 0.115, m, 0.20 + 0.012 * i, 0.75, 1.1, -0.6 + 0.3 * i)
    for m, a in [(40, .22), (52, .18), (59, .15), (63, .10), (68, .10)]:
        x += pad(HIT + 0.46, m, a, 0.12, 0.95, 2200)
    x += boom(HIT + 0.46, 110, 82, 0.16, 0.4)
    return reverb(x, 2.2, 0.36, 6500)


def master(x):
    x = np.stack([filt(c, lo=35) for c in x])
    x = np.tanh(x / np.abs(x).max() * 1.25)
    x[:, :240] *= np.linspace(0, 1, 240)
    x *= np.clip((DUR - t) / 0.9, 0, 1) ** 1.5
    return x / np.abs(x).max() * 0.80


if __name__ == "__main__":
    out = sys.argv[1]
    for name, make in (("cosmos", cosmos), ("impact", impact), ("cristal", cristal)):
        x = master(make())
        src = ["ffmpeg", "-hide_banner", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-"]
        pcm = lambda g: (x.T * g * 32767).astype("<i2").tobytes()
        # Même volume ressenti pour les trois (-17 LUFS), par simple gain : le contraste est conservé
        log = subprocess.run([*src, "-af", "ebur128", "-f", "null", "-"], input=pcm(1), capture_output=True).stderr.decode()
        loud = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])
        gain = min(10 ** ((-17 - loud) / 20), 0.84 / np.abs(x).max())
        subprocess.run([*src, "-v", "error", "-c:a", "aac", "-b:a", "128k", f"{out}/intro_{name}.m4a"], input=pcm(gain), check=True)
