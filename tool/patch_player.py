"""Après « flutter pub get » : l'image vidéo n'est jamais dessinée plus grande que l'écran.

Sans ça, un film 4K sur une TV Full HD fait calculer à la puce graphique quatre fois trop de points
à chaque image : elle ne suit pas, et le film saccade.
"""
import json, urllib.parse
c = json.load(open('.dart_tool/package_config.json'))
racine = next(p['rootUri'] for p in c['packages'] if p['name'] == 'media_kit_video')
f = urllib.parse.unquote(racine.removeprefix('file://')).rstrip('/') + '/lib/src/video_controller/android_video_controller/real.dart'
s = open(f, encoding='utf-8').read()
if 'UTOPIA' not in s:
    for a, b in ((r"import 'dart:async';", "import 'dart:async';\nimport 'dart:math' as math;\nimport 'dart:ui' as ui;"),
                 ('        final int width;\n        final int height;\n', '        int width;\n        int height;\n'),
                 ('        final isZero = width == 0 || height == 0;\n', '''        // UTOPIA : pas plus grand que l'écran
        final screens = ui.PlatformDispatcher.instance.displays;
        final most = screens.isEmpty ? 0 : screens.first.size.longestSide.round();
        final longest = math.max(width, height);
        if (most >= 1280 && longest > most) {
          width = (width * most / longest / 2).round() * 2;
          height = (height * most / longest / 2).round() * 2;
        }
        final isZero = width == 0 || height == 0;
''')):
        assert s.count(a) == 1, f'le lecteur a changé, à revoir : {a!r}'
        s = s.replace(a, b)
    open(f, 'w', encoding='utf-8').write(s)
print('lecteur : image limitée à la taille de l\'écran')
