// Captures du thème de Noël et des nouvelles intros. → shots/out/
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/look.dart';
import 'package:onde/core/native.dart';
import 'package:onde/main.dart';
import 'package:onde/widgets/common.dart';
import 'package:onde/widgets/intro.dart';
import 'package:onde/widgets/intro_biblio.dart';
import 'package:onde/widgets/intro_films.dart';
import 'package:onde/widgets/snow.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../checks/fake_data.dart';

final _img = <String, ui.Image>{};

class _Mem extends ImageProvider<_Mem> {
  final String path;
  const _Mem(this.path);
  @override
  Future<_Mem> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(_Mem key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: _img[path]!.clone())));
  @override
  bool operator ==(Object other) => other is _Mem && other.path == path;
  @override
  int get hashCode => path.hashCode;
}

void main() {
  late ui.Image sheet, plate, posters;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'opt.introStyle': 'noel'});
    for (final p in [for (var i = 0; i < 8; i++) 'poster_$i.jpg', for (var i = 0; i < 6; i++) 'backdrop_$i.jpg', for (var i = 0; i < 8; i++) 'logo_$i.png']) {
      _img[p] = (await (await ui.instantiateImageCodec(File('shots/img/$p').readAsBytesSync())).getNextFrame()).image;
    }
    sheet = await FilmWall.compose([for (var i = 0; i < 8; i++) _img['poster_$i.jpg']!]);
    Future<ui.Image> read(String p, int? w, int? h) async =>
        (await (await ui.instantiateImageCodec(File(p).readAsBytesSync(), targetWidth: w, targetHeight: h)).getNextFrame()).image;
    plate = await read('assets/intro_biblio_mur.jpg', null, null);
    posters = await read('tool/biblio/planche.jpg', FilmWall.cols * FilmWall.w, FilmWall.rows * FilmWall.h);
    NetImage.resolver = (u) {
      final x = Uri.parse(u), n = x.pathSegments.isEmpty ? '0' : x.pathSegments.first;
      return _Mem('${x.host}_$n.${x.host == 'logo' ? 'png' : 'jpg'}');
    };
    await loadFonts();
    await AppState.I.init();
  });
  setUp(setupCatalog);

  const phone = Device('phone', 393, 852, 2), tv = Device('tv', 960, 540, 2);
  void size(WidgetTester t, Device d) {
    t.view.physicalSize = Size(d.w * d.dpr, d.h * d.dpr);
    t.view.devicePixelRatio = d.dpr;
    addTearDown(t.view.reset);
  }

  for (final d in [phone, tv]) {
    for (final min in [0, 12]) {
      testWidgets('neige ${d.name} $min min', (t) async {
        Native.isTv = d == tv;
        addTearDown(() => Native.isTv = false);
        size(t, d);
        await AppState.I.applyLook(builtInThemes.firstWhere((x) => x.id == 'noel').look);
        await t.runAsync(Snow.I.load);
        Snow.I.fallen = min * 60;
        Snow.I.time = 40;
        await t.pumpWidget(const UtopiaApp());
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(milliseconds: 300));
        }
        expect(Snow.I.fallen, greaterThan(min * 60 + 1), reason: 'la neige doit tomber');
        await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('out/${d.name}_noel_$min.png'));
        await t.pumpWidget(const SizedBox());
        AppState.I.flushArt();
        await t.pump(const Duration(seconds: 1));
        final apres = Snow.I.fallen;
        await t.pump(const Duration(seconds: 2));
        expect(Snow.I.fallen, apres, reason: 'plus de neige à l’écran : l’horloge doit être arrêtée');
      });
    }
    for (final ms in [700, 1150, 1700, 2450, 3500, 4900]) {
      testWidgets('intro noël ${d.name} $ms', (t) async {
        size(t, d);
        UtopiaIntro.force = true;
        addTearDown(() => UtopiaIntro.force = false);
        await t.pumpWidget(const MaterialApp(debugShowCheckedModeBanner: false, home: UtopiaIntro(child: ColoredBox(color: Color(0xFF4A0911)))));
        for (var i = 0; i < ms + 180; i += 20) {
          await t.pump(const Duration(milliseconds: 20));
        }
        await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('out/${d.name}_intro_noel_$ms.png'));
        await t.pump(const Duration(seconds: 4));
      });
    }
    for (final ms in [300, 1400, 2500, 3500]) {
      testWidgets('intro biblio ${d.name} $ms', (t) async {
        size(t, d);
        final clock = AnimationController(vsync: t, upperBound: 40, value: BiblioShot.from + ms / 1000);
        addTearDown(clock.dispose);
        await t.pumpWidget(MaterialApp(
            debugShowCheckedModeBanner: false,
            home: CustomPaint(size: Size.infinite, painter: BiblioShotPainter(clock, BiblioShot(plate, FilmWall(posters))))));
        await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('out/${d.name}_intro_biblio_$ms.png'));
      });
    }
    for (final ms in [400, 1500, 1950, 2380, 3100, 3950]) {
      testWidgets('intro films ${d.name} $ms', (t) async {
        size(t, d);
        await t.pumpWidget(MaterialApp(
            debugShowCheckedModeBanner: false,
            home: CustomPaint(size: Size.infinite, painter: FilmWallPainter(AlwaysStoppedAnimation(ms / 1000 / FilmWall.length), FilmWall(sheet)))));
        await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('out/${d.name}_intro_films_$ms.png'));
      });
    }
  }
}
