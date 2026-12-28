// Calcule les images de l'intro (1920×1080, 60 images/s) pour les vidéos des TV.
// Lancé par le workflow « Vidéos d'intro » : flutter test tool/intro_frames_test.dart --update-goldens --dart-define=SON=eclipse
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/widgets/intro.dart';
import 'package:onde/widgets/snow.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../checks/fake_data.dart';

void main() {
  const son = String.fromEnvironment('SON', defaultValue: 'eclipse');
  testWidgets('images', timeout: const Timeout(Duration(minutes: 25)), (t) async {
    SharedPreferences.setMockInitialValues({'opt.introSound': const {'eclipse', 'impact', 'titan', 'pulsar'}.contains(son) ? son : 'eclipse', if (!const {'eclipse', 'impact', 'titan', 'pulsar'}.contains(son)) 'opt.introStyle': son});
    await t.runAsync(() async {
      await loadFonts();
      await AppState.I.init();
      for (final f in const ['coeurs', 'fleurs', 'ete', 'halloween']) {
        await Snow.I.loadSeason(f);
      }
    });
    t.view.physicalSize = const Size(1920, 1080);
    t.view.devicePixelRatio = 2;
    UtopiaIntro.force = true;
    await t.pumpWidget(const MaterialApp(debugShowCheckedModeBanner: false, home: UtopiaIntro(child: ColoredBox(color: Color(0xFF08080E)))));
    await t.pump(const Duration(milliseconds: 180));
    await t.pump();
    for (var i = 0; i <= (son == 'noel' ? 336 : 210); i++) {
      await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('images/${'$i'.padLeft(3, '0')}.png'));
      await t.pump(const Duration(microseconds: 16667));
    }
    await t.pump(const Duration(seconds: 4));
  });
}
