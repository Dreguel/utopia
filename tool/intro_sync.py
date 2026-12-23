#!/usr/bin/env python3
"""Mesure l'énergie de chaque son d'intro (graves, voix, souffle) toutes les 25 ms, pour que
l'animation bouge exactement avec ce qu'on entend. Écrit lib/widgets/intro_sync.dart.

    python3 tool/intro_sync.py
"""
import subprocess
import string

import numpy as np
from scipy.signal import butter, sosfiltfilt

SR, STEP, COUNT = 48000, 0.025, 160
ABC = string.digits + string.ascii_uppercase + string.ascii_lowercase
BANDS = (("graves", 35, 170), ("voix", 500, 3200), ("souffle", 3500, 11000))

out = ["// Généré par tool/intro_sync.py à partir des sons de assets/ : ne pas modifier à la main.",
       "// Énergie toutes les 25 ms, de 0 (silence) à z (maximum) : graves, voix, souffle.",
       "const introEnergy = <String, List<String>>{"]
for name in ("eclipse", "impact", "titan", "pulsar", "noel"):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"assets/intro_{name}.m4a", "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").astype(float)
    out.append(f"  '{name}': [")
    count = 260 if name == 'noel' else COUNT  # l'intro de Noël est plus longue
    for band, lo, hi in BANDS:
        y = sosfiltfilt(butter(3, [lo, hi], "band", fs=SR, output="sos"), x) ** 2
        w = int(SR * STEP)
        e = np.array([np.sqrt(y[int(i * w):int((i + 1) * w)].mean()) if (i + 1) * w <= len(y) else 0 for i in range(count)])
        e = (e / e.max()) ** 0.7
        out.append("    '" + "".join(ABC[int(round(v * 61))] for v in e) + f"', // {band}")
        print(name, band, " ".join(f"{v:.1f}" for v in e[:130:5]))
    out.append("  ],")
out.append("};\n")
open("lib/widgets/intro_sync.dart", "w").write("\n".join(out))
