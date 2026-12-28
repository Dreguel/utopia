// Fluidité : temps de calcul par appui de télécommande, et nombre de calques transparents
// (ce qui coûte le plus cher au processeur graphique d'une TV).
// ignore_for_file: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/widgets/snow.dart';
import 'package:onde/core/fluidity.dart';
import 'package:onde/core/native.dart';
import 'package:onde/core/theme.dart';
import 'package:onde/screens/details_screens.dart';
import 'package:onde/screens/home_screen.dart';
import 'package:onde/screens/shell.dart';
import 'package:onde/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_data.dart';

/// Calques transparents ou masqués actuellement à l'écran.
int blendLayers() {
  var n = 0;
  void visit(Layer? l) {
    for (; l != null; l = l.nextSibling) {
      if (l is OpacityLayer && (l.alpha ?? 255) > 0 && (l.alpha ?? 255) < 255 || l is ShaderMaskLayer || l is BackdropFilterLayer) n++;
      if (l is ContainerLayer) visit(l.firstChild);
    }
  }

  for (final v in RendererBinding.instance.renderViews) {
    visit(v.debugLayer);
  }
  return n;
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    NetImage.offline = true;
    await loadFonts();
    await AppState.I.init();
  });
  setUp(setupCatalog);

  Future<void> tv(WidgetTester tester) async {
    Native.isTv = true;
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(() {
      Native.isTv = false;
      tester.view.reset();
      AppState.I.flushArt();
    });
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), shortcuts: tvShortcuts, home: const Scaffold(body: HomeScreen())));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('temps par appui', (tester) async {
    await tv(tester);
    Future<double> cost(LogicalKeyboardKey k, int n) async {
      var frames = 0;
      final all = <int>[];
      for (var i = 0; i < n; i++) {
        await tester.sendKeyEvent(k);
        for (var f = 0; f < 16; f++) {
          final w = Stopwatch()..start();
          await tester.pump(const Duration(milliseconds: 16));
          all.add(w.elapsedMicroseconds);
          frames++;
        }
        await tester.pump(const Duration(milliseconds: 300));
      }
      all.sort();
      debugPrint('PERF ${k.keyLabel} : ${(all.reduce((a, b) => a + b) / frames / 1000).toStringAsFixed(2)} ms/image, pire ${(all.last / 1000).toStringAsFixed(1)} ms, '
          '95 % ${(all[(all.length * .95).floor()] / 1000).toStringAsFixed(1)} ms');
      return 0;
    }

    await cost(LogicalKeyboardKey.arrowRight, 12);
    await cost(LogicalKeyboardKey.arrowDown, 8);
    await cost(LogicalKeyboardKey.arrowUp, 8);
    final w = Stopwatch()..start();
    for (var i = 0; i < 20; i++) {
      AppState.I.touch();
      await tester.pump(const Duration(milliseconds: 16));
    }
    debugPrint('PERF mise à jour : ${(w.elapsedMicroseconds / 20000).toStringAsFixed(2)} ms');
  });

  // Un vrai abonnement : 60 000 films, 15 000 séries, 12 000 chaînes. On ouvre chaque onglet, on change de
  // catégorie et on tape une recherche, en notant l'image la plus lente (le fil d'affichage bloqué = saccade).
  for (final televiseur in [true, false]) {
    testWidgets('gros catalogue · ${televiseur ? 'TV' : 'téléphone'}', (tester) async {
      grosCatalogue();
      Native.isTv = televiseur;
      tester.view.physicalSize = televiseur ? const Size(1920, 1080) : const Size(1179, 2556);
      tester.view.devicePixelRatio = televiseur ? 2 : 3;
      addTearDown(() {
        Native.isTv = false;
        tester.view.reset();
        AppState.I.flushArt();
      });
      FocusManager.instance.highlightStrategy = televiseur ? FocusHighlightStrategy.alwaysTraditional : FocusHighlightStrategy.automatic;
      final lentes = <String>[];
      Future<void> mesure(String quoi, Future<void> Function() f, {int images = 40}) async {
        var pire = 0;
        final w = Stopwatch()..start();
        await f();
        pire = w.elapsedMilliseconds;
        for (var i = 0; i < images; i++) {
          w.reset();
          await tester.pump(const Duration(milliseconds: 16));
          if (w.elapsedMilliseconds > pire) pire = w.elapsedMilliseconds;
        }
        debugPrint('GROS ${televiseur ? 'tv ' : 'tel'} ${quoi.padRight(34)} pire image $pire ms');
        if (pire > 400) lentes.add('$quoi : $pire ms');
        await tester.pump(const Duration(milliseconds: 700));
      }

      await mesure('ouverture', () => tester.pumpWidget(MaterialApp(theme: buildTheme(), shortcuts: tvShortcuts, home: const Shell())), images: 150);
      Future<void> onglet(String nom) => mesure('onglet $nom', () async {
            final i = const {'Accueil': [Icons.home_outlined, Icons.home_rounded], 'Direct': [Icons.live_tv_outlined, Icons.live_tv_rounded], 'Films': [Icons.movie_outlined, Icons.movie_rounded],
              'Séries': [Icons.video_library_outlined, Icons.video_library_rounded], 'Replay': [Icons.history_rounded], 'Recherche': [Icons.search_rounded]}[nom]!;
            final t = find.byWidgetPredicate((w) => w is Icon && i.contains(w.icon)).hitTestable();
            expect(t, findsWidgets, reason: nom);
            // Le menu : à gauche sur TV, en bas ou en haut sur téléphone
            final l = t.evaluate().toList();
            Offset ou(Element e) => tester.getCenter(find.byElementPredicate((x) => x == e));
            l.sort((a, b) => televiseur ? ou(a).dx.compareTo(ou(b).dx) : (ou(b).dy - 400).abs().compareTo((ou(a).dy - 400).abs()));
            await tester.tapAt(ou(l.first));
          });
      for (final n in ['Direct', 'Films', 'Séries', if (televiseur) 'Replay', 'Recherche']) {
        await onglet(n);
      }
      if (find.byType(EditableText).evaluate().isNotEmpty) {
        for (final q in ['film', 'film 59', 'aventure']) {
          await mesure('recherche « $q »', () => tester.enterText(find.byType(EditableText).first, q), images: 60);
        }
      }
      if (!televiseur) {
        tester.state<NavigatorState>(find.byType(Navigator)).popUntil((r) => r.isFirst);
        await tester.pump(const Duration(seconds: 1));
      }
      await onglet('Accueil');
      await mesure('masquer une catégorie', () => AppState.I.setCatHidden('vod:v3', true), images: 60);
      await mesure('film ajouté à ma liste', () => AppState.I.toggleFav('movie:1009'));
      await mesure('film marqué vu', () => AppState.I.markWatched('movie:1009', const {}, true));
      for (var i = 0; i < 10; i++) {
        await mesure('${televiseur ? '↓' : 'défile'} accueil $i', () async {
          if (televiseur) {
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          } else {
            await tester.drag(find.byType(Scrollable).first, const Offset(0, -600), warnIfMissed: false);
          }
        }, images: 20);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 70));
      setupCatalog();
      expect(lentes, isEmpty, reason: 'images trop lentes avec un vrai catalogue');
    });
  }

  testWidgets('calques transparents pendant une ouverture de page', (tester) async {
    await tv(tester);
    var worst = 0, sum = 0;
    Future<void> watch() async {
      for (var f = 0; f < 24; f++) {
        await tester.pump(const Duration(milliseconds: 16));
        final n = blendLayers();
        sum += n;
        if (n > worst) worst = n;
      }
    }

    tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => MovieDetailScreen(movie: AppState.I.movies.first)));
    await watch();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await watch();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await watch();
    debugPrint('PERF calques : pire $worst, total $sum');
    expect(worst, 0, reason: 'un calque transparent sur TV = saccade');
    await tester.pump(const Duration(seconds: 1));
  });

  test('trop d\'images en retard : animations légères, mémorisées ; appareil rapide : rien ne change', () async {
    final s = AppState.I;
    addTearDown(() async {
      await s.setOpt('perfSlow', false);
      Fluidity.reset(all: true);
    });
    Fluidity.reset(all: true);
    void frames(int n, int raster) {
      for (var i = 0; i < n; i++) {
        Fluidity.add(3000, raster);
      }
    }

    frames(Fluidity.warmup, 90000); // démarrage : ignoré
    frames(Fluidity.window, 8000);
    expect(s.lite, isFalse);
    Fluidity.busy++;
    frames(Fluidity.window, 90000); // vidéo en cours : ignoré
    Fluidity.busy--;
    expect(s.lite, isFalse);
    frames(Fluidity.window, 28000);
    expect(s.lite, isTrue);
    await s.setOpt('perf', 2); // « Qualité maximale » choisie : on respecte
    expect(s.lite, isFalse);
    await s.setOpt('perf', 0);
  });

  test('neige : jamais plus du tiers du temps de l\'appareil, et jamais arrêtée', () {
    addTearDown(() {
      Fluidity.reset(all: true);
      Fluidity.cost = 8000;
    });
    for (final (raster, ms) in [(5000, 33), (20000, 60), (90000, 160)]) {
      Fluidity.reset(all: true);
      for (var i = 0; i < Fluidity.warmup + 200; i++) {
        Fluidity.busy = 0;
        Fluidity.add(0, raster);
      }
      expect(Snow.step(Fluidity.cost).inMilliseconds, closeTo(ms, 2));
    }
    AppState.I.setOpt('perfSlow', false);
  });

  test('son de l\'intro : chaque choix a son fichier, déclaré dans l\'appli', () {
    final spec = File('pubspec.yaml').readAsStringSync();
    for (final o in AppState.introSounds.where((o) => o.key.isNotEmpty)) {
      final path = 'assets/intro_${o.key}.m4a';
      expect(File(path).lengthSync(), inInclusiveRange(20000, 200000));
      expect(spec, contains(path));
    }
  });

  test('catalogue : écrit une fois, rien à refaire si le serveur renvoie pareil, cache gardé en cas d\'erreur', () {
    final dir = Directory.systemTemp.createTempSync('catalogue');
    addTearDown(() => dir.deleteSync(recursive: true));
    Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));
    const vod = '[{"stream_id": 1, "name": "Amélie", "category_id": "4"}]';
    final first = readCatalog((dir.path, {'vod': b(vod)}, {}));
    expect(first.movies!.single.name, 'Amélie');
    expect(File('${dir.path}/vod.json').readAsStringSync(), vod);
    // Au lancement suivant : lu depuis l'appareil
    expect(readCatalog((dir.path, {}, {})).movies!.single.id, 1);
    // Même réponse, déjà en mémoire : rien. Pas en mémoire : lue.
    expect(readCatalog((dir.path, {'vod': b(vod)}, {'vod'})).read, isEmpty);
    expect(readCatalog((dir.path, {'vod': b(vod)}, {})).read, ['vod']);
    // Réponse vide ou page d'erreur : le cache reste
    for (final bad in ['', '  ', '<html>erreur</html>']) {
      expect(readCatalog((dir.path, {'vod': b(bad)}, {'vod'})).read, isEmpty);
    }
    expect(File('${dir.path}/vod.json').readAsStringSync(), vod);
    // Nouveau film : relu et enregistré
    final more = vod.replaceFirst('Amélie', 'Le Prénom');
    expect(readCatalog((dir.path, {'vod': b(more)}, {'vod'})).movies!.single.name, 'Le Prénom');
    expect(File('${dir.path}/vod.json').readAsStringSync(), more);
  });
}
