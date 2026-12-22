#!/usr/bin/env python3
"""Fabrique l'extrait du banc de son : silence, voix faible (-33 dB), explosion (-9 dB), voix normale (-24 dB).
Demande espeak-ng, ffmpeg et numpy.   python3 outils/extrait_son.py sortie.wav"""
import subprocess, sys, tempfile, wave
import numpy as np
SR = 48000; d = tempfile.mkdtemp()
subprocess.run(['espeak-ng', '-v', 'fr', '-s', '150', '-w', f'{d}/a.wav', "Je ne sais pas si on doit y aller maintenant. Écoute, il faut que tu me fasses confiance, d'accord ? On n'a plus beaucoup de temps devant nous."], check=True)
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', f'{d}/a.wav', '-ar', str(SR), '-ac', '1', f'{d}/v.wav'], check=True)
w = wave.open(f'{d}/v.wav'); v = np.frombuffer(w.readframes(w.getnframes()), np.int16) / 32768.
e = (v[:len(v) // 960 * 960].reshape(-1, 960) ** 2).mean(1); v = v / np.sqrt(e[e > e.max() * 1e-3].mean())
g = np.random.default_rng(1); n = int(2.5 * SR); t = np.arange(n) / SR
b = np.cumsum(g.standard_normal(n)); b -= np.convolve(b, np.ones(2400) / 2400, 'same'); b /= b.std()
boum = b * np.exp(-t * 1.1) + g.standard_normal(n) * .35 * np.exp(-t * 3); boum /= np.sqrt((boum[:SR] ** 2).mean())
x = g.standard_normal(22 * SR) * 10 ** (-68 / 20)
def pose(s, a, db): i = int(a * SR); s = s[:len(x) - i]; x[i:i + len(s)] += s * 10 ** (db / 20)
pose(v[:int(4.5 * SR)], 3, -33); pose(boum, 8, -9); pose(v[:4 * SR], 9.2, -33); pose(v[:6 * SR], 14.5, -24); pose(boum * .8, 17.5, -12)
o = wave.open(sys.argv[1], 'wb'); o.setnchannels(1); o.setsampwidth(2); o.setframerate(SR); o.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
