#!/usr/bin/env python3
"""Rassemble les constats de plusieurs passages de l'explorateur : python3 outils/constats.py journal.txt"""
import re, sys
t = open(sys.argv[1], errors='replace').read(); c = {}; e = {}
for m in re.finditer(r'CONSTAT x(\d+) (.*)\n   où : (.*)\n   chemin : (.*)(?:\n   détail : (.*))?', t):
    k = m[2]; n, o = c.get(k, (0, None)); c[k] = (n + int(m[1]), o or m.groups()[2:])
for m in re.finditer(r'ÉCRAN (\S+) : (\d+) éléments(?:\n   jamais atteints à la télécommande : (.*))?', t):
    x = e.setdefault(m[1], [0, None]); x[0] = max(x[0], int(m[2])); s = set((m[3] or '').split(' | ')) - {''}; x[1] = s if x[1] is None else x[1] & s
for k, (n, (ou, ch, d)) in sorted(c.items(), key=lambda x: -x[1][0]): print(f'x{n} {k}\n     {ou}\n     {ch}' + (f'\n     {d}' if d else ''))
print('\nÉcrans visités :', ', '.join(f'{k} ({v[0]})' for k, v in sorted(e.items())))
for k, v in e.items():
    if v[1]: print(f'jamais atteints à la télécommande sur {k} :', ' | '.join(sorted(v[1]))[:400])
for l in sorted(set(re.findall(r'(?m)^(?:\s*(?:error|warning) •.*|.*\[E\].*|.*(?:All tests passed|Some tests failed).*|\S+\.dart:\d+:\d+: Error.*)$', t)))[:20]:
    if 'pw.loop' not in l: print(l[:300])
print(len(c), 'constats')
