// Captures d'écran (téléphone + TV) générées pendant la compilation, pour vérifier le design.
// Lancer : flutter test shots/shots_test.dart --update-goldens  → images dans shots/out/
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/event_show.dart';
import 'package:onde/screens/event_screen.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/native.dart';
import 'package:onde/core/look.dart';
import 'package:onde/core/theme.dart';
import 'package:onde/main.dart';
import 'package:onde/screens/catalog_screen.dart';
import 'package:onde/screens/details_screens.dart';
import 'package:onde/screens/live_screen.dart';
import 'package:onde/screens/profiles_screen.dart';
import 'package:onde/screens/settings_screen.dart';
import 'package:onde/screens/replay_screen.dart';
import 'package:onde/screens/login_screen.dart';
import 'package:onde/screens/home_screen.dart';
import 'package:onde/core/launcher.dart';
import 'package:onde/widgets/panels.dart';
import 'package:onde/widgets/common.dart';
import 'package:onde/widgets/intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../checks/fake_data.dart';

final _images = <String>[
  for (var i = 0; i < 8; i++) 'shots/img/poster_$i.jpg',
  for (var i = 0; i < 6; i++) 'shots/img/backdrop_$i.jpg',
  for (var i = 0; i < 8; i++) 'shots/img/logo_$i.png',
];

/// Images décodées une fois (hors du temps simulé des tests), puis servies instantanément.
final _decoded = <String, ui.Image>{};

class _Preloaded extends ImageProvider<_Preloaded> {
  final String path;
  const _Preloaded(this.path);

  @override
  Future<_Preloaded> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Preloaded key, ImageDecoderCallback decode) {
    final img = _decoded[path];
    if (img == null) throw StateError('image manquante : $path');
    return OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: img.clone())));
  }

  @override
  bool operator ==(Object other) => other is _Preloaded && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

ImageProvider _resolve(String url) {
  final u = Uri.parse(url);
  final kind = u.host; // poster / backdrop / logo
  final n = u.pathSegments.isEmpty ? '0' : u.pathSegments.first;
  final ext = kind == 'logo' ? 'png' : 'jpg';
  return _Preloaded('shots/img/${kind}_$n.$ext');
}

Future<void> _precache(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

const phone = Device('phone', 393, 852, 2);
const tv = Device('tv', 960, 540, 2);
const se = Device('iphoneSE', 320, 568, 2);
const ipad = Device('ipad', 820, 1180, 1.5);
const ipadL = Device('ipadPaysage', 1180, 820, 1.5);
const tv4k = Device('tv4k', 1920, 1080, 1);

/// Écran de démonstration d'un panneau (comme dans le lecteur : audio / sous-titres)
class _PanelDemo extends StatelessWidget {
  final bool tracks;
  const _PanelDemo({this.tracks = true});

  @override
  Widget build(BuildContext context) {
    return Builder(builder: (ctx) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (tracks) {
          showPanel(ctx, title: 'Audio et sous-titres', subtitle: 'Série 2 · S1 · É2', columns: true, sections: [
            PanelSection('Audio', [
              PanelOption(label: 'Français', sublabel: 'Dolby Digital Plus · 5.1', selected: true, onTap: () {}),
              PanelOption(label: 'Français · VFQ', sublabel: 'AAC · Stéréo', onTap: () {}),
              PanelOption(label: 'Anglais', sublabel: 'Dolby Digital · 5.1', onTap: () {}),
            ]),
            PanelSection('Sous-titres', [
              PanelOption(label: 'Désactivés', selected: true, onTap: () {}),
              PanelOption(label: 'Français', onTap: () {}),
              PanelOption(label: 'Français · SDH', onTap: () {}),
              PanelOption(label: 'Anglais', onTap: () {}),
            ]),
          ]);
        } else {
          Menus.movie(ctx, AppState.I.movies.firstWhere((m) => m.id == 1007));
        }
      });
      return Container(color: const Color(0xFF1A2230));
    });
  }
}

Future<void> _shot(WidgetTester tester, Device d, String name, Widget? screen,
    {Future<void> Function()? before}) async {
  Native.isTv = d.name.startsWith('tv');
  addTearDown(() => Native.isTv = false);
  addTearDown(AppState.I.flushArt);
  tester.view.physicalSize = Size(d.w * d.dpr, d.h * d.dpr);
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(screen == null
      ? const UtopiaApp()
      : MaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, shortcuts: tvShortcuts, home: Scaffold(body: screen)));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await _precache(tester);
  if (before != null) await before();
  await _precache(tester);
  await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('out/${d.name}_$name.png'));
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    for (final p in _images) {
      final codec = await ui.instantiateImageCodec(File(p).readAsBytesSync());
      _decoded[p] = (await codec.getNextFrame()).image;
    }
    NetImage.resolver = _resolve;
    await loadFonts();
    await AppState.I.init();
  });
  setUp(setupCatalog);

  Future<void> keys(WidgetTester t, List<LogicalKeyboardKey> ks) async {
    for (final k in ks) {
      await t.sendKeyEvent(k);
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }
  }

  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV accueil', (t) => _shot(t, tv, '1_accueil', null,
      before: () => keys(t, [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowRight])));
  // Appareil modeste : même accueil et même fiche, en animations légères
  for (final film in [false, true]) {
    testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV modeste ${film ? 'film' : 'accueil'}', (t) async {
      AppState.I.lowEndDevice = true;
      addTearDown(() => AppState.I.lowEndDevice = false);
      await _shot(t, tv, film ? '18_modeste_film' : '17_modeste_accueil',
          film ? MovieDetailScreen(movie: AppState.I.movies.firstWhere((m) => m.id == 1007)) : null,
          before: film ? null : () => keys(t, [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowRight]));
    });
  }
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV menu ouvert', (t) => _shot(t, tv, '2_menu', null,
      before: () => keys(t, [LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowLeft])));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV direct', (t) => _shot(t, tv, '3_direct', const LiveScreen()));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV films', (t) => _shot(t, tv, '4_films', const CatalogScreen(kind: CatalogKind.movies)));
  Future<void> serie() async {
    EventShow.debugFetch = () async => {
          'slug': 't', 'titre': 'Titre de la série', 'resume': 'Le résumé de la série, sur une ou deux lignes, pour voir ce que ça donne à l’écran.', 'fin': DateTime(2100).millisecondsSinceEpoch, //
          'titree': true, 'affiche': AppState.I.movies[3].poster, 'fond': AppState.I.series[1].backdrop,
          'episodes': [for (var i = 1; i < 3; i++) {'n': i, 'titre': 'Épisode $i', 'image': AppState.I.series[i].backdrop, 'id': 'x$i'}],
        };
    await EventShow.I.load();
    addTearDown(() async {
      EventShow.debugFetch = () async => {};
      await EventShow.I.load();
      EventShow.debugFetch = null;
    });
  }

  for (final d in [tv, phone]) {
    final q = d.name;
    testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'série maison accueil $q', (t) async {
      await serie();
      await _shot(t, d, '20_serie_accueil', const HomeScreen());
    });
    testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'série maison fiche $q', (t) async {
      await serie();
      await _shot(t, d, '21_serie_fiche', const EventScreen());
    });
    testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'série maison annonce $q', (t) async {
      await serie();
      await _shot(t, d, '22_serie_annonce', Builder(builder: (c) => GestureDetector(onTap: () => announceEvent(c), child: const ColoredBox(color: Color(0xFF101014), child: SizedBox.expand()))),
          before: () async {
        await (await SharedPreferences.getInstance()).remove('eventShow.seen|t');
        await t.tapAt(const Offset(200, 200));
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 300));
        }
      });
    });
  }
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV films, bouton déployé', (t) => _shot(t, tv, '4b_films_bouton', const CatalogScreen(kind: CatalogKind.movies),
      before: () => keys(t, [LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowRight])));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV série', (t) => _shot(t, tv, '5_serie',
      SeriesDetailScreen(series: AppState.I.series.firstWhere((x) => x.id == 5002)),
      before: () => keys(t, [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowRight])));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV série 20 saisons', (t) => _shot(t, tv, '5b_serie_20_saisons',
      SeriesDetailScreen(series: AppState.I.series.firstWhere((x) => x.id == 5003)),
      before: () => keys(t, [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowDown])));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV film', (t) => _shot(t, tv, '6_film',
      MovieDetailScreen(movie: AppState.I.movies.firstWhere((m) => m.id == 1007))));
  for (final (dev, ms) in [(phone, 1150), (phone, 1350), (phone, 2000), (tv, 1150), (tv, 1350), (tv, 2000)]) {
    testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Intro ${dev.name} $ms ms', (t) async {
      t.view.physicalSize = Size(dev.w * dev.dpr, dev.h * dev.dpr);
      t.view.devicePixelRatio = dev.dpr;
      addTearDown(t.view.reset);
      UtopiaIntro.force = true;
      addTearDown(() => UtopiaIntro.force = false);
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, home: UtopiaIntro(child: Container(color: const Color(0xFF1A2230)))));
      for (var i = 0; i < ms; i += 50) {
        await t.pump(const Duration(milliseconds: 50));
      }
      await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('out/${dev.name}_0_intro_$ms.png'));
      await t.pump(const Duration(seconds: 3));
    });
  }
  for (final dev in [phone, ipad]) {
    testWidgets(timeout: const Timeout(Duration(seconds: 90)), '${dev.name} profils', (t) async {
      if (AppState.I.profiles.length < 2) await AppState.I.addProfile('Léa', 1, true);
      await _shot(t, dev, '7_profils', const ProfilesScreen());
    });
  }
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV profils', (t) async {
    await AppState.I.addProfile('Léa', 1, true);
    await AppState.I.addProfile('Papa', 3, false);
    await _shot(t, tv, '7_profils', const ProfilesScreen());
  });

  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV panneau audio', (t) => _shot(t, tv, '8_panneau_audio', const _PanelDemo()));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV menu options', (t) => _shot(t, tv, '9_menu_options', const _PanelDemo(tracks: false)));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV 4K accueil', (t) => _shot(t, tv4k, '1_accueil', null,
      before: () => keys(t, [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowRight])));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'iPad accueil', (t) => _shot(t, ipad, '1_accueil', null));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'iPad série', (t) => _shot(t, ipad, '2_serie',
      SeriesDetailScreen(series: AppState.I.series.firstWhere((x) => x.id == 5002))));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'iPad paysage accueil', (t) => _shot(t, ipadL, '1_accueil', null));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'iPhone SE accueil', (t) => _shot(t, se, '1_accueil', null));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'iPhone SE film', (t) => _shot(t, se, '2_film',
      MovieDetailScreen(movie: AppState.I.movies.firstWhere((m) => m.id == 1007))));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone connexion', (t) => _shot(t, phone, '0_connexion', const LoginScreen()));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone panneau audio', (t) => _shot(t, phone, '8_panneau_audio', const _PanelDemo()));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone menu options', (t) => _shot(t, phone, '9_menu_options', const _PanelDemo(tracks: false)));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone saisons', (t) => _shot(t, phone, '10_saisons',
      SeriesDetailScreen(series: AppState.I.series.firstWhere((x) => x.id == 5002)), before: () async {
        await t.scrollUntilVisible(find.text('Saison 2'), 250, scrollable: find.byType(Scrollable).first);
        await t.ensureVisible(find.text('Épisodes'));
        await t.pump(const Duration(milliseconds: 600));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone accueil', (t) => _shot(t, phone, '1_accueil', null));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone accueil (bas)', (t) => _shot(t, phone, '2_accueil_bas', null, before: () async {
        await t.drag(find.byType(Scrollable).first, const Offset(0, -600));
        await t.pump(const Duration(milliseconds: 500));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone direct', (t) => _shot(t, phone, '3_direct', null, before: () async {
        await t.tap(find.text('Direct').last);
        await t.pump(const Duration(milliseconds: 500));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone films', (t) => _shot(t, phone, '4_films', null, before: () async {
        await t.tap(find.text('Films').last);
        await t.pump(const Duration(milliseconds: 500));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone série', (t) => _shot(t, phone, '5_serie',
      SeriesDetailScreen(series: AppState.I.series.firstWhere((x) => x.id == 5002))));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone film', (t) => _shot(t, phone, '6_film',
      MovieDetailScreen(movie: AppState.I.movies.firstWhere((m) => m.id == 1007))));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone réglages', (t) => _shot(t, phone, '7_reglages', const SettingsScreen()));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone réglages lecture', (t) => _shot(t, phone, '11_reglages_lecture',
      const SettingsScreen(), before: () async {
        await t.tap(find.text('Lecture'));
        await t.pump(const Duration(milliseconds: 600));
        await t.pump(const Duration(milliseconds: 600));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone replay', (t) => _shot(t, phone, '12_replay',
      const ReplayScreen(), before: () async {
        await t.tap(find.text('FR | Chaîne 4 HD'));
        await t.pump(const Duration(milliseconds: 600));
        await t.pump(const Duration(milliseconds: 600));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV réglages', (t) => _shot(t, tv, '10_reglages', const SettingsScreen(),
      before: () => keys(t, [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowRight])));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV réglages apparence', (t) => _shot(t, tv, '11_reglages_apparence',
      const SettingsScreen(),
      before: () => keys(t, [for (var i = 0; i < 5; i++) LogicalKeyboardKey.arrowDown])));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV replay', (t) => _shot(t, tv, '12_replay', const ReplayScreen(),
      before: () => keys(t, [LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowDown])));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV accueil Top 10', (t) => _shot(t, tv, '13_top10', null,
      before: () => keys(t, [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowDown])));

  // ---- Nouveautés : Sport, profils, apparence ----
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV sport paquets', (t) => _shot(t, tv, '14_sport', const LiveScreen(),
      before: () async {
        await t.tap(find.text('Sport'));
        await t.pump(const Duration(milliseconds: 400));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV sport beIN', (t) => _shot(t, tv, '15_sport_bein', const LiveScreen(),
      before: () async {
        await t.tap(find.text('Sport'));
        await t.pump(const Duration(milliseconds: 400));
        await t.tap(find.text('beIN Sports'));
        await t.pump(const Duration(milliseconds: 600));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone sport', (t) => _shot(t, phone, '13_sport', const LiveScreen(),
      before: () async {
        await t.tap(find.text('Sport').last);
        await t.pump(const Duration(milliseconds: 500));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV profil (édition)', (t) => _shot(t, tv, '16_profil_edition', const ProfilesScreen(),
      before: () async {
        await t.tap(find.text('Ajouter'));
        await t.pump(const Duration(milliseconds: 500));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone profil (édition)', (t) => _shot(t, phone, '14_profil_edition', const ProfilesScreen(),
      before: () async {
        await t.tap(find.text('Ajouter'));
        await t.pump(const Duration(milliseconds: 500));
      }));
  // ---- Personnalisation ----
  Future<void> withLook(Look l) async {
    await AppState.I.applyLook(l, 'test');
    addTearDown(() => AppState.I.applyLook(const Look(), 'UTOPIA ORIGINAL'));
  }

  LookTheme theme(String id) => builtInThemes.firstWhere((t) => t.id == id);

  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV accueil ocean + grand', (t) async {
    await withLook(theme('ocean').look.copyWith(uiSize: 2));
    await _shot(t, tv, '18_accueil_ocean_grand', null);
  });
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'Téléphone accueil luxury', (t) async {
    await withLook(theme('luxury').look);
    await _shot(t, phone, '15_accueil_luxury', null);
  });
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV direct neon', (t) async {
    await withLook(theme('neon').look);
    await _shot(t, tv, '19_direct_neon', const LiveScreen());
  });
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV accueil perso', (t) async {
    await withLook(const Look(
      navStyle: 3,
      cardRadius: 0,
      titleCaps: true,
      posterScale: 0.85,
      showBanner: false,
      railOrder: ['newmovies', 'continue', 'top10', 'newepisodes', 'mychannels', 'recents', 'mylist', 'newseries', 'categories'],
    ));
    await _shot(t, tv, '21_accueil_perso', null);
  });
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV apparence rapide', (t) => _shot(t, tv, '20_apparence_rapide', null,
      before: () async {
        await t.tap(find.byIcon(Icons.palette_outlined).first);
        await t.pump(const Duration(milliseconds: 500));
      }));
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV accueil premium', (t) async {
    await withLook(theme('premium').look);
    await _shot(t, tv, '26_accueil_premium', null);
  });
  testWidgets(timeout: const Timeout(Duration(seconds: 90)), 'TV direct premium', (t) async {
    await withLook(theme('premium').look);
    await _shot(t, tv, '27_direct_premium', const LiveScreen());
  });
}
