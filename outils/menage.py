#!/usr/bin/env python3
"""Ménage : cherche ce qui ne sert plus à rien dans UTOPIA.    python3 outils/menage.py [--strict]

 - fonctions, classes, champs et constantes jamais utilisés (ou seulement par les tests)
 - fichiers Dart jamais importés, images et sons jamais chargés, dépendances jamais importées
 - réglages lus mais jamais modifiables, ou écrits mais jamais lus
 - fonctions natives (Kotlin / Swift) jamais appelées, et l'inverse
 - blocs de code en double
Lecture du texte seulement : un nom trouvé ici est une piste à vérifier, pas une preuve.
--strict : code d'erreur si une piste sûre reste."""
import collections, glob, os, re, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
lire = lambda p: open(p, encoding='utf-8', errors='ignore').read()
def nu(s):
    """Code sans commentaires ; dans les textes, on ne garde que ${...} et $nom."""
    out, i, n = [], 0, len(s)
    def texte(i):
        brut = i > 0 and s[i - 1] == 'r'; q = s[i:i + 3] if s[i:i + 3] in ("'''", '"""') else s[i]; i += len(q); out.append('""')
        while i < n and not s.startswith(q, i):
            if s[i] == '\\' and not brut: i += 2; continue
            if s[i] == '$' and not brut:
                if s[i + 1:i + 2] == '{':
                    p, i = 1, i + 2; out.append(' ')
                    while i < n and p:
                        c = s[i]
                        if c in '\'"': i = texte(i); continue
                        p += (c == '{') - (c == '}'); out.append(c if p else ' '); i += 1
                    continue
                m = re.match(r'\$(\w+)', s[i:])
                if m: out.append(f' {m[1]} '); i += len(m[0]); continue
            if s[i] == '\n': out.append('\n')
            i += 1
        return i + len(q)
    while i < n:
        if s.startswith('//', i):
            while i < n and s[i] != '\n': i += 1
        elif s.startswith('/*', i): j = s.index('*/', i) + 2; out.append('\n' * s.count('\n', i, j)); i = j
        elif s[i] in '\'"': i = texte(i)
        else: out.append(s[i]); i += 1
    return ''.join(out)
lib = {p: lire(p) for p in sorted(glob.glob('lib/**/*.dart', recursive=True))}; code = {p: nu(t) for p, t in lib.items()}
autres = {p: nu(lire(p)) for d in ('checks', 'shots', 'outils', 'tool') for p in glob.glob(f'{d}/**/*.dart', recursive=True)}
mots = lambda t: collections.Counter(re.findall(r'[A-Za-z_]\w*', t))
C = {p: mots(t) for p, t in code.items()}; total = sum(C.values(), collections.Counter()); hors = sum((mots(t) for t in autres.values()), collections.Counter())
sures = 0
def titre(t, l, sur=True):
    global sures
    if l: print(f'\n{t} ({len(l)})'); [print('  ', x) for x in l]; sures += len(l) * sur

# 1. déclarations
CLES = set('if for while switch catch return assert await build main get set new const final var late static void dynamic required this super else in is as do try throw yield async sync show hide on with case default when factory operator external covariant'.split())
IMPOSE = set('toString hashCode initState dispose didUpdateWidget didChangeDependencies createState noSuchMethod updateShouldNotify paint shouldRepaint shouldRebuild performLayout createRenderObject updateRenderObject invoke addToScene didChangeAppLifecycleState compareTo toJson fromJson debugFillProperties reassemble deactivate activate onPopPage buildTransitions transitionDuration duration curve createSimulation applyPhysicsToUserOffset getAlignment load loadImage obtainKey isRepeated resolve didPush didPop buildPage canTransitionTo delegatedTransition textColor inDirection findFirstFocusInDirection sortDescendants handlePopRoute lerp copyWith'.split())
decl = re.compile(r'''^[ \t]*(?:@\w+(?:\([^)]*\))?\s*)*(?:static |final |const |late |abstract |sealed |external |factory )*(?:
    (?P<cl>class|enum|mixin|extension|typedef)\s+(?P<n1>\w+)
  | (?:[A-Za-z_][\w<>,\s?.()\[\]{}]*?\s)?(?:get\s+)(?P<n2>\w+)
  | (?:[A-Za-z_][\w<>,?. ()]*?[\w>?)]\s+)(?P<n3>\w+)\s*(?=\(|=[^=]|;|=>|,)
)''', re.X | re.M)
jamais, tests = [], []
for p, t in code.items():
    vu = set()
    for m in decl.finditer(t):
        n = m['n1'] or m['n2'] or m['n3']
        if not n or n in CLES or n[0].isupper() and not m['n1'] or n in IMPOSE or n in vu or len(n) < 2: continue
        d = m[0].strip()
        if re.match(r'(return|throw|await|else|case|yield|import|export|part|in|if|new)\b', d): continue
        vu.add(n)
        if total[n] == 1:
            l = t.count('\n', 0, m.end()) + 1
            if '@override' in lib[p].split('\n')[max(0, l - 2)]: continue
            (tests if hors[n] else jamais).append(f'{p}:{l}  {n}')
titre('Jamais utilisés', jamais); titre("Utilisés seulement par les tests et outils", tests, False)
opts = []
for p, t in code.items():
    for m in re.finditer(r'(?<!required )this\.(\w+)(?=\s*(?:=[^,}]*)?[,}])', t):
        n = m[1]
        if not re.search(rf'\b{n}\s*:', '\n'.join(code.values())) and '{' in t[t.rfind('(', 0, m.start()):m.start()]: opts.append(f"{p}:{t.count(chr(10), 0, m.start()) + 1}  {n}")
titre('Options de composants que personne ne remplit', opts)
# 2. fichiers
imp = {os.path.normpath(os.path.join(os.path.dirname(p), x)) for p, t in {**lib}.items() for x in re.findall(r"""(?:import|export|part)\s+'(?!package:|dart:)([^']+)'""", t)} | {'lib/' + x for t in list(lib.values()) + [lire(p) for p in autres] for x in re.findall(r"package:onde/([^']+)", t)}
titre('Fichiers jamais importés', [p for p in lib if p not in imp and p != 'lib/main.dart'])
tout = '\n'.join(list(lib.values()) + [lire(p) for p in glob.glob('tool/*') + glob.glob('packages/**/*.swift', recursive=True) if os.path.isfile(p)] + [lire('pubspec.yaml')])
def cherche(f):
    b = os.path.basename(f); return b in tout.replace(lire('pubspec.yaml'), '') or 'fonts/' in f or b.startswith('neige_') or re.sub(r'_(\w+)\.(m4a|mp4)$', '_', b) in tout and re.search(r'intro_(3d|3d_debout|pelli|pelli_debout|nouvelan|nouvelan_debout|biblio|biblio_debout|eclipse|impact|titan|pulsar|noel|cinema)', b)
titre('Images et sons jamais chargés', [f'{f}  {os.path.getsize(f) // 1024} Ko' for f in sorted(glob.glob('assets/**/*', recursive=True)) if os.path.isfile(f) and not cherche(f) and not f.endswith('.txt')])
y = lire('pubspec.yaml'); deps = re.findall(r'^  ([a-z_0-9]+):', y[y.index('\ndependencies:'):y.index('\ndev_dependencies:')], re.M)
titre('Dépendances jamais importées', [d for d in deps if d not in ('flutter', 'sdk') and f'package:{d}/' not in tout and not re.search(r'libs|_ios|_android|onde_native', d)])
polices = re.findall(r'weight: (\d+)', y); graisses = {'w' + x for x in polices}
# 3. réglages
brut = '\n'.join(lib.values()); lus = set(re.findall(r"opt(?:Int|Str|List)?\(\s*'([\w.]+)'", brut)); ecrits = set(re.findall(r"setOpt\(\s*'([\w.]+)'", brut))
titre('Réglages lus mais que rien ne change', sorted(lus - ecrits), False); titre('Réglages écrits mais jamais lus', sorted(ecrits - lus), False)
# 4. natif
kt = lire('tool/patch_platforms.py'); sw = '\n'.join(lire(p) for p in glob.glob('packages/**/*.swift', recursive=True))
app = set(re.findall(r"(?:invokeMethod(?:<[^>]*>)?|_seconds)\(\s*'(\w+)'", brut)); nat = set(re.findall(r'^\s+"(\w+)" -> ', kt, re.M)) | set(re.findall(r'case "(\w+)"', sw))
titre('Fonctions natives jamais appelées', sorted(nat - app)); titre('Appels natifs sans fonction en face', sorted(app - nat - {'getAll'}), False)
# 5. doublons
B = 9; vus, dbl = {}, []
for p, t in code.items():
    L = [(i + 1, re.sub(r'\s+', ' ', l).strip()) for i, l in enumerate(t.split('\n'))]; L = [(i, l) for i, l in L if len(l) > 3]
    k = 0
    while k + B <= len(L):
        h = '\n'.join(l for _, l in L[k:k + B])
        if h in vus and len(h) > 240: dbl.append(f'{vus[h]}  =  {p}:{L[k][0]}'); k += B; continue
        vus.setdefault(h, f'{p}:{L[k][0]}'); k += 1
titre(f'Blocs en double ({B} lignes ou plus)', dbl, False)
print(f'\n{sum(t.count(chr(10)) for t in lib.values())} lignes dans lib/ ; {sures} piste(s) sûre(s)')
sys.exit(bool(sures) and '--strict' in sys.argv)
