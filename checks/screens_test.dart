// Tests automatiques : chaque écran est affiché à plusieurs tailles d'appareil
// (petit iPhone, grand téléphone, paysage, tablette, Fire TV, TV 4K).
// Un texte qui déborde, une erreur d'affichage ou un plantage = test en échec.
//
// Lancer : flutter test checks/
// ignore_for_file: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member

import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/models.dart';
import 'package:onde/core/native.dart';
import 'package:onde/core/look.dart';
import 'package:onde/core/sports.dart';
import 'package:onde/core/theme.dart';
import 'package:onde/core/tmdb.dart' show Tmdb, normTitle, showTitle;
import 'package:onde/player/tracks.dart';
import 'package:onde/core/my_videos.dart';
import 'package:media_kit/media_kit.dart' show AudioTrack;
import 'package:onde/main.dart';
import 'package:onde/core/sagas.dart';
import 'package:onde/screens/catalog_screen.dart';
import 'package:onde/core/reminders.dart';
import 'package:onde/screens/discover_screens.dart';
import 'package:onde/screens/guide_screen.dart';
import 'package:onde/core/teams.dart';
import 'package:onde/screens/matches_screen.dart';
import 'package:onde/screens/teams_screen.dart';
import 'package:onde/core/downloads.dart';
import 'package:onde/core/event_show.dart';
import 'package:onde/screens/event_screen.dart';
import 'package:onde/screens/details_screens.dart';
import 'package:onde/screens/downloads_screen.dart';
import 'package:onde/screens/home_screen.dart';
import 'package:onde/screens/live_screen.dart';
import 'package:onde/screens/login_screen.dart';
import 'package:onde/screens/profiles_screen.dart';
import 'package:onde/screens/search_screen.dart';
import 'package:onde/screens/settings_screen.dart';
import 'package:onde/screens/shell.dart';
import 'package:onde/widgets/chips.dart';
import 'package:onde/widgets/common.dart';
import 'package:onde/core/room.dart';
import 'package:onde/core/tv_link.dart';
import 'package:onde/screens/match_screen.dart';
import 'package:onde/screens/quiz_screen.dart';
import 'package:onde/screens/remote_screen.dart';
import 'package:onde/widgets/screensaver.dart';
import 'package:onde/screens/speed_screen.dart';
import 'package:onde/screens/surprise_screen.dart';
import 'package:onde/screens/sync_screen.dart';
import 'package:onde/screens/year_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_data.dart';
import 'fake_tmdb.dart';

Future<void> setDevice(WidgetTester tester, Device d) async {
  tester.view.physicalSize = Size(d.w * d.dpr, d.h * d.dpr);
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
}

Future<void> settle(WidgetTester tester, [int steps = 6]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
  addTearDown(AppState.I.flushArt);
  await tester.pumpWidget(MaterialApp(
    key: UniqueKey(), // un second écran dans le même test remplace vraiment le premier
    theme: buildTheme(),
    shortcuts: tvShortcuts,
    home: Scaffold(body: screen),
  ));
  await settle(tester);
}

/// Bouton rond qui se déploie (son nom n'est écrit que quand il est choisi).
Finder rond(String nom) => find.byWidgetPredicate((w) => w is FoldButton && w.label.startsWith(nom));

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    NetImage.offline = true;
    await loadFonts();
    await AppState.I.init();
  });

  // Chaque test repart du même catalogue (les tests peuvent modifier favoris / progression)
  setUp(setupCatalog);

  test('catégorie Sport : un paquet par bouquet (FR → PT → UK → ES → autres), Canal+ incluse', () {
    var id = 0;
    LiveChannel ch(String name, String cat) =>
        LiveChannel(id: ++id, name: name, logo: '', categoryId: cat, epgId: '', num: id, hasArchive: false, archiveDays: 0);
    final cats = {
      'g': 'FRANCE | Généralistes',
      'sp': 'SPORTS',
      'pt': 'PORTUGAL | Desporto',
      'uk': 'UK | Sports',
      'es': 'ES | Deportes',
      'ar': 'AR | beIN Sports',
      'pl': 'POLSKA | Premium',
    };
    final list = [
      ch('DE: Sky Sport Bundesliga 1', 'sp'),
      ch('Sky Sports Main Event', 'uk'),
      ch('SPORT TV 1 HD', 'pt'),
      ch('Movistar LaLiga', 'es'),
      ch('TF1 HD', 'g'),
      ch('FR | CANAL+ FHD', 'g'),
      ch('Canal+ Cinéma', 'g'),
      ch('beIN Sports 1 HD', 'ar'),
      ch('RMC Sport 1', 'sp'),
      ch('Canal+ Sport 360', 'sp'),
      ch('Canal+ Premium', 'pl'),
      ch('Benfica TV', 'sp'),
      ch('TNT Sports 1', 'sp'),
      ch("La Chaîne L'Équipe", 'g'),
      ch('beIN Sports 1', 'sp'),
      ch('##### FR SPORTS #####', 'sp'),
      ch('FR | Chasse et Pêche', 'sp'),
      ch('Golden Retriever TV', 'sp'),
    ];
    final packs = sportPacks(list, cats);
    final got = [for (final p in packs) '${p.title} : ${p.channels.map((c) => c.name).join(', ')}'];
    expect(got, [
      'Canal+ : FR | CANAL+ FHD, Canal+ Sport 360',
      'beIN Sports : beIN Sports 1, beIN Sports 1 HD',
      'RMC Sport : RMC Sport 1',
      "L'Équipe : La Chaîne L'Équipe",
      'Sport TV : SPORT TV 1 HD',
      'Chaînes des clubs : Benfica TV',
      'Sky Sports : Sky Sports Main Event',
      'TNT Sports : TNT Sports 1',
      'Movistar Plus+ : Movistar LaLiga',
      'Sky Sport : DE: Sky Sport Bundesliga 1',
    ]);
    expect(packs[1].countries, ['France', 'Autres pays']);
    expect(isCanalPlus('|FR| Canal Plus ᴴᴰ'), isTrue);
    expect(isCanalPlus('CANAL+ SÉRIES'), isFalse);
  });

  test('apparence : UTOPIA ORIGINAL = valeurs d\'origine, enregistrement aller-retour', () {
    const o = Look();
    C.apply(o);
    expect(C.bg, const Color(0xFF08080E));
    expect(C.accent, const Color(0xFF8B5CF6));
    expect(C.muted, const Color(0xFF9A9AA8));
    expect(C.panel, const Color(0xFF101016));
    expect(C.progress, C.accent); // « Auto » suit la couleur principale
    expect(C.gradient, isNull);
    final t = builtInThemes.firstWhere((t) => t.id == 'neon').look.copyWith(navStyle: 3, cardRadius: 4);
    expect(Look.decode(t.encode()).sameAs(t), isTrue);
    expect(Look.decode('n\'importe quoi').sameAs(const Look()), isTrue);
    // Valeurs absurdes : ramenées dans les limites
    expect(Look.fromJson({'radius': 99, 'navStyle': -4}).radius, 2);
    expect(builtInThemes.first.name, 'UTOPIA ORIGINAL');
    expect(builtInThemes.first.look.sameAs(const Look()), isTrue);
  });

  testWidgets('apparence propre à chaque profil', (tester) async {
    final s = AppState.I;
    final p0 = s.profile;
    final crimson = builtInThemes.firstWhere((t) => t.id == 'crimson').look;
    await s.applyLook(crimson, 'UTOPIA CRIMSON');
    expect(C.accent, const Color(0xFFE11D48));
    final p2 = await s.addProfile('Test look', 0, false);
    await s.selectProfile(p2);
    expect(C.accent, const Color(0xFF8B5CF6)); // nouveau profil : UTOPIA ORIGINAL
    await s.selectProfile(p0);
    expect(C.accent, const Color(0xFFE11D48));
    await s.applyLook(const Look(), 'UTOPIA ORIGINAL');
    await s.deleteProfile(p2);
    expect(C.accent, const Color(0xFF8B5CF6));
  });

  test('Mes vidéos : lien de dossier Drive reconnu', () {
    expect(MyVideos.parseFolder('https://drive.google.com/drive/folders/1AbCdEfGhIjKlMnOpQrStUvWxYz012345?usp=sharing'),
        '1AbCdEfGhIjKlMnOpQrStUvWxYz012345');
    expect(MyVideos.parseFolder('https://drive.google.com/open?id=1AbCdEfGhIjKlMnOp'), '1AbCdEfGhIjKlMnOp');
    expect(MyVideos.parseFolder('  1AbCdEfGhIjKlMnOp '), '1AbCdEfGhIjKlMnOp');
    expect(MyVideos.parseFolder('bonjour'), '');
    final v = MyVideo('x', 'Le.Film.2019.1080p.MULTI.mkv');
    expect(v.urls.first, contains('id=x'));
    expect(v.key, 'drive:x');
  });

  test('audio : version québécoise / France reconnue', () {
    expect(frenchVariant('fre', 'VFQ'), 'qc');
    expect(frenchVariant('fra', 'Français (Québec)'), 'qc');
    expect(frenchVariant('fr-CA', ''), 'qc');
    expect(frenchVariant('fre', 'VFF'), 'fr');
    expect(frenchVariant('fre', 'TrueFrench'), 'fr');
    expect(frenchVariant('fre', ''), null);
    expect(frenchVariant('eng', 'English'), null);
    final pair = [AudioTrack('1', 'VFQ', 'fre'), AudioTrack('2', '', 'fre'), AudioTrack('3', '', 'eng')];
    final v = frenchVariants(pair);
    expect(v, ['qc', 'fr', null]);
    expect(audioLabel(pair[0], 0, variant: v[0]), 'Français (Québec)');
    expect(audioLabel(pair[1], 1, variant: v[1]), 'Français (France)');
    expect(audioLabel(AudioTrack('4', 'VFQ AC3 5.1', 'fre'), 3), 'Français (Québec) · VFQ AC3 5.1');
  });

  test('comparaison des titres et « les plus récents »', () {
    expect(fold('L’Été à Œdipe'), "l'ete a oedipe");
    expect(normTitle('FR - Amélie (2001) 4K'), 'amelie');
    const affiches = {
      "L'Odyssée (4K) HDR 2026": "L'Odyssée",
      '|IMAX UHD| Aquaman (2018)': 'Aquaman',
      'Harry Potter (MULTI) FHD': 'Harry Potter',
      'Bleach (FR) FHD': 'Bleach',
      'Blade Runner 2049 (MULTI) FHD': 'Blade Runner 2049',
      '1917': '1917',
      'Star Wars: The Rise of Skywalker (3D) MULTI 2019': 'Star Wars: The Rise of Skywalker',
      'Avatar : De feu et de cendres (Version longue)': 'Avatar : De feu et de cendres (Version longue)',
      "Je s'appelle Groot (MULTI) FHD": "Je s'appelle Groot",
      '4K': '4K',
      'Double Vision (FR) HD': 'Double Vision',
      'Dune DOLBY VISION': 'Dune',
    };
    affiches.forEach((brut, beau) => expect(showTitle(brut), beau, reason: brut));
    final r = [for (var i = 0; i < 500; i++) (i * 7919) % 503];
    expect(topBy(r, 20, (x) => x), ([...r]..sort((a, b) => b - a)).take(20));
    expect(topBy([(1, 'a'), (2, 'b'), (2, 'c')], 2, (e) => e.$1), [(2, 'b'), (2, 'c')]); // à égalité : l'ordre du serveur
  });

  test('le filtre adulte masque la catégorie XXX', () {
    expect(AppState.I.liveCats.any((c) => c.name.contains('XXX')), isFalse);
    expect(AppState.I.channels.any((c) => c.categoryId == '3'), isFalse);
  });

  for (final d in devices) {
    group(d.name, () {
      testWidgets('connexion', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const LoginScreen());
        // Aucun compte enregistré => formulaire de connexion
        expect(find.text('Se connecter'), findsOneWidget);
        expect(find.byType(TextField), findsNWidgets(4));
      });

      testWidgets('accueil', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const HomeScreen());
        expect(find.text('Continuer à regarder'), findsOneWidget);
      });

      testWidgets('accueil fin décembre : carte « Ton année »', (tester) async {
        addTearDown(() => AppState.clock = null);
        AppState.clock = () => DateTime(2026, 12, 28, 20);
        for (var i = 1001; i < 1006; i++) {
          AppState.I.progress['movie:$i'] = {'type': 'movie', 'id': i, 'title': 'Film $i', 'image': '', 'pos': 0, 'dur': 7200, 'done': true, 'at': DateTime(2026, 3, i - 1000).millisecondsSinceEpoch};
        }
        await setDevice(tester, d);
        await pumpScreen(tester, const HomeScreen());
        await tester.scrollUntilVisible(find.byType(YearCard, skipOffstage: false), 150, scrollable: find.byType(Scrollable).first);
        expect(find.byType(YearCard, skipOffstage: false), findsOneWidget);
      });

      testWidgets('direct', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const LiveScreen());
        expect(find.textContaining('Chaîne'), findsWidgets);
      });

      if (d.tv) {
        testWidgets('direct : Sport → paquet beIN → retour aux paquets', (tester) async {
          await setDevice(tester, d);
          await pumpScreen(tester, const LiveScreen());
          // Écran large : par le volet ; téléphone : par les pastilles
          void choisir(String id) => Shell.volet!()!.onPick(id);
          if (d.tv) {
            choisir('t:sport');
            await settle(tester);
            final v = Shell.volet!()!;
            expect(v.items.map((e) => e.label), containsAll(['Canal+', 'beIN Sports', 'Sport TV']));
            choisir('p:beIN Sports');
          } else {
            await tester.tap(find.text('Sport'));
            await settle(tester);
            expect(find.text('Canal+'), findsWidgets);
            expect(find.text('Sport TV'), findsOneWidget);
            await tester.tap(find.text('beIN Sports'));
          }
          await settle(tester);
          expect(find.text('beIN SPORTS 1'), findsWidgets);
          expect(find.text('beIN SPORTS 2'), findsWidgets);
          expect(find.text('RMC SPORT 1'), findsNothing);
          expect(Shell.backHandler!(), isTrue);
          await settle(tester);
          expect(find.text('RMC SPORT 1'), findsWidgets);
          expect(Shell.backHandler!(), isFalse);
        });
      }

      testWidgets('films + choix de catégorie', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const CatalogScreen(kind: CatalogKind.movies));
        expect(find.text('Nouveautés'), findsWidgets);
        if (!d.tv) {
        await tester.scrollUntilVisible(find.text('Tous les rayons'), 200, scrollable: find.descendant(of: find.byType(ChipRow), matching: find.byType(Scrollable)).first);
        await tester.ensureVisible(find.text('Tous les rayons'));
        await settle(tester, 2);
        await tester.tap(find.text('Tous les rayons'));
        await settle(tester);
          // Le filtre de la liste des rayons
          await tester.enterText(find.byType(TextField).last, 'gorie 5');
          await settle(tester, 2);
          await tester.tap(find.text('Catégorie 5').last);
          await settle(tester);
          expect(find.text('Catégorie 5'), findsWidgets);
          expect(Shell.backHandler!(), isTrue);
          await settle(tester);
          expect(find.text('Nouveautés'), findsWidgets);
          expect(Shell.backHandler!(), isFalse);
        }
      });

      testWidgets('séries', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const CatalogScreen(kind: CatalogKind.series));
      });

      testWidgets('recherche', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const SearchScreen());
        await tester.enterText(find.byType(TextField), 'film');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await settle(tester);
        expect(find.textContaining('Films ('), findsOneWidget);
      });

      testWidgets('fiche film : saga et acteurs', (tester) async {
        addTearDown(() => Tmdb.debugGet = null);
        await setDevice(tester, d);
        fauxTmdb();
        await pumpScreen(tester, MovieDetailScreen(movie: AppState.I.movieById[1001]!));
        await settle(tester, 6);
        final list = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(find.textContaining('Saga Les Aventuriers', skipOffstage: false), 200, scrollable: list);
        await tester.scrollUntilVisible(find.text('Acteurs', skipOffstage: false), 200, scrollable: list);
        await tester.ensureVisible(find.text('Acteur Numéro 1').first);
        await settle(tester, 2);
        await tester.tap(find.byType(ClipOval).last, warnIfMissed: false);
        await settle(tester);
      });

      testWidgets('acteur, saga, sagas et « où j’en étais »', (tester) async {
        addTearDown(() => Tmdb.debugGet = null);
        await setDevice(tester, d);
        fauxTmdb();
        final s = AppState.I;
        await pumpScreen(tester, const PersonScreen(id: 4, name: 'Actrice Numéro 4'));
        await settle(tester);
        expect(find.textContaining('dans ton abonnement'), findsOneWidget);
        expect(find.textContaining('ans)'), findsOneWidget);
        await pumpScreen(tester, SagaScreen(saga: Saga(1, longTitle, '', 9, [for (var i = 1; i < 8; i++) (i, s.movieById[1000 + i]!)])));
        expect(find.text('Continuer : film 1'), findsOneWidget);
        final info = await s.api!.seriesInfo(5001);
        s.progress['ep:${info.seasons[2]![1].id}'] = {'type': 'episode', 'seriesId': 5001, 'pos': 0, 'dur': 2700, 'done': true, 'at': 5};
        await pumpScreen(tester, RecapScreen(series: s.seriesById[5001]!, info: info));
        await settle(tester);
        expect(find.textContaining('saison 2, épisode 2'), findsOneWidget);
        expect(find.textContaining('S2 · É3', skipOffstage: false), findsNothing);
        await pumpScreen(tester, const CatalogScreen(kind: CatalogKind.movies));
        if (d.tv) {
          await tester.tap(find.text('Sagas'));
          await settle(tester, 10);
          expect(find.text('Les Aventuriers du vendredi'), findsWidgets);
        }
      });

      testWidgets('guide TV et matchs du jour', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const GuideScreen());
        await settle(tester, 6);
        expect(find.textContaining('Journal de 20 heures'), findsWidgets);
        for (final k in [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowLeft]) {
          await tester.sendKeyEvent(k);
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(find.textContaining('Film du soir'), findsWidgets);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await settle(tester);
        expect(find.text('Me le rappeler'), findsOneWidget);
        await tester.tap(find.text('Me le rappeler'));
        await settle(tester);
        expect(Reminders.I.list, isNotEmpty);
        await Reminders.I.remove(Reminders.I.list.first);
        await tester.drag(find.byType(ListView).last, const Offset(-300, 0));
        await settle(tester);
        await pumpScreen(tester, const MatchesScreen());
        await settle(tester, 8);
        await tester.pumpWidget(const SizedBox());
        await settle(tester, 12); // le petit message s'efface
      });

      testWidgets('mes équipes : sport, club, sélection, puis les suivre', (tester) async {
        await setDevice(tester, d);
        final s = AppState.I, avant = {...s.favorites};
        addTearDown(() => s.favorites = avant);
        await pumpScreen(tester, const TeamsScreen());
        expect(find.text('Clubs'), findsOneWidget);
        await tester.ensureVisible(find.text('Benfica').first);
        await settle(tester, 2);
        await tester.tap(find.text('Benfica').first);
        await settle(tester, 2);
        expect(Teams.followed.map((t) => t.name), ['Benfica']);
        expect(find.text('Tu suis'), findsOneWidget);
        await tester.ensureVisible(find.text('Sélections'));
        await settle(tester, 2);
        await tester.tap(find.text('Sélections'));
        await settle(tester, 2);
        await tester.ensureVisible(find.text('Portugal').first);
        await settle(tester, 2);
        await tester.tap(find.text('Portugal').first);
        await settle(tester, 2);
        expect(Teams.followed.length, 2);
        for (final x in Teams.all) {
          final f = find.byKey(ValueKey('sport ${x.id}'));
          await tester.ensureVisible(f);
          await settle(tester, 1);
          await tester.tap(f);
          await settle(tester, 2);
          expect(find.text(x.kinds.first.groups.first.$2.first.name), findsWidgets, reason: x.name);
        }
        final suivi = find.descendant(of: find.byKey(const ValueKey('suivi team:foot.club.benfica')), matching: find.text('Benfica'));
        await tester.ensureVisible(suivi);
        await settle(tester, 1);
        await tester.tap(suivi);
        await settle(tester, 2);
        expect(Teams.followed.map((t) => t.name), ['Portugal']);
        await tester.pumpWidget(const SizedBox());
        await settle(tester, 12);
      });

      testWidgets('synchro et test de connexion', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const SyncScreen());
        expect(find.text('Créer un code'), findsOneWidget);
        await pumpScreen(tester, const SpeedScreen());
        await settle(tester, 6);
        await tester.pumpWidget(const SizedBox());
        await settle(tester, 40);
      });

      testWidgets('on regarde quoi : une partie à deux, jusqu’au match', (tester) async {
        await setDevice(tester, d);
        String? salle;
        var rev = 0;
        Room.debugCall = (f, a) async {
          if (f == 'utopia_lire') return rev == 0 ? null : {'rev': rev, if (rev > (a['p_rev'] as int)) 'contenu': salle};
          salle = a['p_contenu'] as String;
          return {'ok': true, 'rev': ++rev};
        };
        addTearDown(() => Room.debugCall = null);
        await pumpScreen(tester, const MatchScreen());
        await tester.ensureVisible(find.text('Lancer une partie'));
        await tester.runAsync(() async {
          await tester.tap(find.text('Lancer une partie'));
          for (var i = 0; i < 40 && find.byIcon(Icons.favorite_rounded).evaluate().isEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 150));
            await tester.pump(const Duration(milliseconds: 100));
          }
        });
        expect(find.text('Donne ce code à l’autre :'), findsOneWidget);
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(() async {
            await tester.tap(find.byIcon(i == 1 ? Icons.close_rounded : Icons.favorite_rounded));
            for (var k = 0; k < 6; k++) {
              await tester.pump(const Duration(milliseconds: 100));
              await Future<void>.delayed(const Duration(milliseconds: 60));
            }
          });
        }
        expect(find.textContaining('4 / '), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await settle(tester, 10);
      });

      testWidgets('télécommande du téléphone', (tester) async {
        await setDevice(tester, d);
        final recu = <String>[];
        TvLink.debugTv = (path, body) {
          if (body != null) recu.add('$path ${(body as Map).values.join(',')}');
          return path == '/bonjour' ? {'app': 'utopia', 'name': 'TV du salon'} : {'open': true, 'playing': true, 'pos': 600, 'dur': 5400, 'titre': longTitle, 'champ': true, 'texte': ''};
        };
        addTearDown(() => TvLink.debugTv = null);
        await pumpScreen(tester, const RemoteScreen());
        expect(find.text('TV du salon'), findsOneWidget);
        await tester.ensureVisible(find.text('OK'));
        await tester.tap(find.text('OK'));
        await tester.enterText(find.byType(TextField), 'avatar');
        await settle(tester, 2);
        expect(recu, containsAll(['/touche ok', '/texte avatar,false']));
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('quiz à deux joueurs, puis écran de veille', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const QuizScreen());
        await tester.ensureVisible(find.text('2 joueurs'));
        await tester.tap(find.text('2 joueurs'));
        await settle(tester, 3);
        for (var i = 0; i < 14 && find.text('Rejouer').evaluate().isEmpty; i++) {
          final c = find.byWidgetPredicate((w) => w.key is ValueKey<String> && RegExp(r'^\d+-\d$').hasMatch((w.key as ValueKey<String>).value));
          expect(c, findsNWidgets(4));
          await tester.ensureVisible(c.at(i % 4));
          await tester.tap(c.at(i % 4));
          await settle(tester, 2);
          final next = find.byIcon(Icons.arrow_forward_rounded);
          await tester.ensureVisible(next);
          await tester.tap(next);
          await settle(tester, 2);
        }
        expect(find.text('Rejouer'), findsOneWidget);
        await pumpScreen(tester, Screensaver(pictures: Screensaver.pick()));
        await settle(tester, 60);
        await tester.pumpWidget(const SizedBox());
      });

      if (d.tv) {
        testWidgets('recherche TV : la sélection arrive sur le champ, → va au micro, ← revient, encore ← ouvre le menu', (tester) async {
          await setDevice(tester, d);
          Native.isTv = Native.canListen = true;
          addTearDown(() => Native.isTv = Native.canListen = false);
          await tester.pumpWidget(MaterialApp(key: UniqueKey(), theme: buildTheme(), shortcuts: tvShortcuts, home: const Shell()));
          await settle(tester, 10);
          // À la télécommande : l'onglet Recherche du menu, puis OK
          FocusManager.instance.rootScope.descendants.firstWhere((n) => n.debugLabel == 'menu-5').requestFocus();
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 300));
          FocusManager.instance.rootScope.descendants.firstWhere((n) => n.debugLabel == 'menu-5').requestFocus();
          await tester.pump(const Duration(milliseconds: 100));
          await tester.sendKeyEvent(LogicalKeyboardKey.select);
          await settle(tester, 10);
          FocusNode f() => FocusManager.instance.primaryFocus!;
          bool champ() => f().context!.findAncestorStateOfType<EditableTextState>() != null;
          expect(champ(), isTrue, reason: 'ouverture : ${f()} ${f().context!.widget} ${(f().context as Element).debugGetCreatorChain(14)}');
          Future<void> touche(LogicalKeyboardKey k) async {
            await tester.sendKeyEvent(k);
            await tester.pump(const Duration(milliseconds: 700));
            await tester.pump(const Duration(milliseconds: 100));
          }

          await touche(LogicalKeyboardKey.arrowRight);
          expect(champ(), isFalse, reason: 'le micro');
          await touche(LogicalKeyboardKey.arrowLeft);
          expect(champ(), isTrue, reason: 'retour au champ');
          await touche(LogicalKeyboardKey.arrowLeft);
          expect('${f().debugLabel}', startsWith('menu-'));
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 2));
        });
        testWidgets('accueil : une ligne qui apparaît au-dessus ne chasse pas la sélection', (tester) async {
          await setDevice(tester, d);
          final s = AppState.I;
          s.favorites.clear();
          await pumpScreen(tester, const HomeScreen());
          for (var i = 0; i < 4; i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
            await tester.pump(const Duration(milliseconds: 300));
          }
          final l = await s.addList('Nouvelle');
          for (final m in s.movies.take(8)) {
            await s.toggleInList(l, 'movie:${m.id}');
          }
          s.favorites.addAll({'live:1', 'live:4', 'movie:1001', 'series:5002'});
          await s.setTaste('movie:1002', 1);
          await settle(tester, 10);
          expect(FocusManager.instance.primaryFocus!.rect.overlaps(Offset.zero & Size(d.w, d.h)), isTrue);
        });
      }

      testWidgets('avis et listes', (tester) async {
        await setDevice(tester, d);
        final s = AppState.I;
        await pumpScreen(tester, MovieDetailScreen(movie: s.movieById[1001]!));
        await tester.ensureVisible(find.text('Ton avis'));
        await tester.tap(find.text('Ton avis'));
        await settle(tester);
        await tester.tap(find.text('J’aime'));
        await settle(tester);
        expect(s.taste('movie:1001'), 1);
        await s.addList('Avec maman');
        await settle(tester, 2);
        await tester.tap(find.text('Mes listes'));
        await settle(tester);
        await tester.tap(find.text('Avec maman'));
        await settle(tester);
        expect(find.text('Dans 1 liste'), findsOneWidget);
        await pumpScreen(tester, const HomeScreen());
        await settle(tester, 6);
        await tester.scrollUntilVisible(find.text('Avec maman', skipOffstage: false), 200, scrollable: find.byType(Scrollable).first);
      });

      testWidgets('ton année', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, YearScreen(stats: fakeYear()));
        var pages = 0;
        while (find.text('Revoir').evaluate().isEmpty && pages++ < 12) {
          await tester.tapAt(Offset(d.w * .7, d.h * .6));
          await settle(tester, 8);
        }
        expect(find.text('Ton année 2026'), findsOneWidget);
        await tester.tap(find.text('Revoir'));
        await settle(tester, 2);
        expect(find.text('Revoir'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('surprends-moi', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const SurpriseScreen());
        await settle(tester, 10);
        expect(find.text('Regarder'), findsOneWidget);
        await tester.ensureVisible(find.text('Un autre'));
        await tester.tap(find.text('Un autre'));
        await settle(tester, 10);
        expect(find.text('Regarder'), findsOneWidget);
        await tester.ensureVisible(find.text('Film'));
        await tester.tap(find.text('Film'));
        await settle(tester, 10);
        expect(find.text('Voir la série'), findsOneWidget);
      });

      testWidgets('trier et filtrer', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const CatalogScreen(kind: CatalogKind.movies));
        await tester.tap(rond('Trier'));
        await settle(tester);
        await tester.tap(find.text('De A à Z'));
        await settle(tester);
        expect(find.text('Tous les films'), findsOneWidget);
        await tester.tap(rond('Filtrer'));
        await settle(tester);
        await tester.tap(find.text('Note'));
        await settle(tester);
        await tester.tap(find.text('8 et plus'));
        await settle(tester);
        await tester.tap(find.text('Voir le résultat'));
        await settle(tester);
        expect(find.text('Filtrer (1)'), findsOneWidget);
      });

      testWidgets('réglages', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const SettingsScreen());
        for (final (titre, dedans) in const [('Mon profil', 'Mes équipes'), ('Mes appareils', 'Synchroniser mes appareils'), ('Lecture', null), ('Direct', null), ('Apparence', null), ('Contenu', null), ('Abonnement', 'Recharger maintenant'), ('Aide', 'Test de connexion')]) {
          await tester.ensureVisible(find.text(titre).first);
          await settle(tester, 1);
          await tester.tap(find.text(titre).first);
          await settle(tester);
          if (dedans != null) expect(find.text(dedans, skipOffstage: false), findsOneWidget, reason: titre);
          if (d.tv) {
            // (le contenu s'affiche à droite de la liste)
          } else {
            await tester.binding.handlePopRoute();
          }
          await settle(tester);
        }
      });

      testWidgets('fiche film', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, MovieDetailScreen(movie: AppState.I.movies.firstWhere((m) => m.id == 1007)));
        expect(find.text('Reprendre'), findsOneWidget);
      });

      testWidgets('fiche série + choix de saison', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, SeriesDetailScreen(series: AppState.I.series.firstWhere((x) => x.id == 5001)));
        final s3 = find.text('Saison 3');
        await tester.scrollUntilVisible(s3, 250, scrollable: find.byType(Scrollable).first);
        await settle(tester, 2);
        expect(find.text('Saison 1'), findsWidgets);
        await tester.tap(s3);
        await settle(tester);
        expect(find.text('Saison 3', skipOffstage: false), findsOneWidget);
      });

      testWidgets('série à 20 saisons : bouton + liste', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, SeriesDetailScreen(series: AppState.I.series.firstWhere((x) => x.id == 5003)));
        final btn = find.byIcon(Icons.expand_more_rounded);
        await tester.scrollUntilVisible(btn, 250, scrollable: find.byType(Scrollable).first);
        await settle(tester, 2);
        await tester.tap(btn);
        await settle(tester);
        // La liste est construite au fil du défilement : on descend jusqu'à « Saison 12 »
        final s12 = find.text('Saison 12');
        await tester.scrollUntilVisible(s12, 120, scrollable: find.byType(Scrollable).last);
        await settle(tester, 2);
        await tester.tap(s12.last);
        await settle(tester);
        expect(find.text('Saison 12'), findsOneWidget);
      });

      if (d.tv) {
        testWidgets('télécommande : boutons → saisons → retour', (tester) async {
          await setDevice(tester, d);
          await pumpScreen(tester, SeriesDetailScreen(series: AppState.I.series.firstWhere((x) => x.id == 5001)));
          await settle(tester, 2);
          String? label() => FocusManager.instance.primaryFocus?.debugLabel;
          Future<void> key(LogicalKeyboardKey k) async {
            await tester.sendKeyEvent(k);
            await tester.pump(const Duration(milliseconds: 300));
          }

          expect(label(), 'lecture');
          await key(LogicalKeyboardKey.arrowRight);
          expect(label(), 'ma-liste');
          for (var i = 0; i < 2 && !'${label()}'.startsWith('saison-'); i++) {
            await key(LogicalKeyboardKey.arrowDown); // (deux rangées de boutons si l'écran est étroit)
          }
          expect(label(), startsWith('saison-'));
          final before = label();
          await key(LogicalKeyboardKey.arrowRight);
          expect(label(), startsWith('saison-'));
          expect(label(), isNot(before));
          await key(LogicalKeyboardKey.arrowUp);
          expect(label(), 'lecture');
        });
      }

      testWidgets('profils : création + « Qui regarde ? »', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const ProfilesScreen());
        expect(find.text('Qui regarde ?'), findsOneWidget);
        await tester.tap(find.text('Ajouter'));
        await settle(tester);
        await tester.enterText(find.byType(TextField), 'Léa');
        await tester.tap(find.text('Profil enfant'));
        await settle(tester, 2);
        await tester.tap(find.text('Enregistrer'));
        await settle(tester);
        expect(find.text('Léa'), findsOneWidget);
        expect(AppState.I.profiles.length, 2);
        await tester.tap(find.text('Léa'));
        await settle(tester);
        expect(AppState.I.profile.name, 'Léa');
        expect(AppState.I.continueWatching, isEmpty); // nouveau profil = historique vide
      });

      testWidgets('« Gérer » Continuer à regarder', (tester) async {
        await setDevice(tester, d);
        await pumpScreen(tester, const HomeScreen());
        final manage = find.text('Gérer');
        await tester.ensureVisible(manage);
        await settle(tester, 2);
        await tester.tap(manage);
        await settle(tester);
        await tester.tap(find.text(showTitle(longTitle)).last);
        await settle(tester);
        final remove = find.textContaining('Retirer de « Continuer', skipOffstage: false);
        await tester.ensureVisible(remove);
        await settle(tester, 2);
        await tester.tap(remove);
        await settle(tester);
        expect(AppState.I.progressFor('movie:1007'), isNull);
      });

      if (d.tv) {
        testWidgets('ouverture : jamais sur « Gérer », toujours sur la première vignette', (tester) async {
          await setDevice(tester, d);
          await pumpScreen(tester, const HomeScreen());
          Focus.of(tester.element(find.text('Gérer').first)).requestFocus();
          await settle(tester, 6);
          final pf = FocusManager.instance.primaryFocus!;
          expect(find.descendant(of: find.byElementPredicate((e) => e == pf.context), matching: find.text('Gérer')), findsNothing);
          expect(pf.ancestors.any((n) => (n.debugLabel ?? '').startsWith('ligne-Continuer')), isTrue);
        });

        testWidgets('ouverture : sélection sur le Top 10, films du Drive absents des récents', (tester) async {
          await setDevice(tester, d);
          final s = AppState.I, progress = s.progress;
          s.progress = {};
          MyVideos.I.list = [MyVideo('abc', 'Mon film perso.mkv')];
          addTearDown(() {
            s.progress = progress;
            MyVideos.I.list = [];
          });
          await pumpScreen(tester, const HomeScreen());
          await settle(tester, 4);
          final line = FocusManager.instance.primaryFocus!.ancestors.map((n) => n.debugLabel ?? '').where((l) => l.startsWith('ligne-'));
          expect(line.single, startsWith('ligne-Top 10 des films'));
          expect(find.text('Mon film perso', skipOffstage: false), findsNothing);
        });

        testWidgets('télécommande : lignes de l\'accueil', (tester) async {
          await setDevice(tester, d);
          await pumpScreen(tester, const HomeScreen());
          await settle(tester, 2);
          FocusNode? pf() => FocusManager.instance.primaryFocus;
          Future<void> key(LogicalKeyboardKey k) async {
            await tester.sendKeyEvent(k);
            await tester.pump(const Duration(milliseconds: 300));
          }

          final first = pf();
          expect(first, isNotNull);
          await key(LogicalKeyboardKey.arrowRight);
          final second = pf();
          await key(LogicalKeyboardKey.arrowDown);
          expect(pf(), isNot(second));
          await key(LogicalKeyboardKey.arrowUp);
          expect(pf(), same(second)); // revient sur la dernière vignette de « Continuer à regarder »
          await key(LogicalKeyboardKey.arrowUp);
          expect(pf()?.debugLabel, 'action-continue');
          await key(LogicalKeyboardKey.arrowUp);
          expect(pf()?.debugLabel, 'action-lire'); // les boutons de la grande image
          await key(LogicalKeyboardKey.arrowRight);
          expect(pf()?.debugLabel, 'action-infos');
          await key(LogicalKeyboardKey.arrowDown);
          expect(pf(), same(second));
          await settle(tester, 4);
        });

        testWidgets('télécommande : OK maintenu = menu', (tester) async {
          await setDevice(tester, d);
          await pumpScreen(tester, const CatalogScreen(kind: CatalogKind.movies));
          // Va sur la grille et maintient OK sur une affiche
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
          await tester.pump(const Duration(milliseconds: 800));
          await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
          await settle(tester);
          expect(find.text('Infos', skipOffstage: false), findsOneWidget);
        });

        testWidgets('télécommande : bulles → affiches → boutons du titre → autre rayon → Retour', (tester) async {
          await setDevice(tester, d);
          await pumpScreen(tester, const CatalogScreen(kind: CatalogKind.movies));
          Future<void> key(LogicalKeyboardKey k) async {
            await tester.sendKeyEvent(k);
            await tester.pump(const Duration(milliseconds: 300));
          }

          Rect at() => FocusManager.instance.primaryFocus!.rect;
          expect(at().height, greaterThan(100), reason: 'une affiche au départ');
          await key(LogicalKeyboardKey.arrowUp);
          expect(at().height, lessThan(70), reason: 'les pastilles');
          await key(LogicalKeyboardKey.arrowDown);
          expect(at().height, greaterThan(100), reason: 'retour aux affiches');
          await key(LogicalKeyboardKey.arrowRight);
          await key(LogicalKeyboardKey.arrowDown);
          expect(at().height, greaterThan(100), reason: 'ligne suivante');
          final v = Shell.volet!()!;
          v.onPick(v.items.lastWhere((e) => e.id != null).id!);
          await settle(tester);
          expect(at().height, greaterThan(100), reason: 'dans la grille');
          await key(LogicalKeyboardKey.arrowUp);
          await key(LogicalKeyboardKey.arrowUp);
          expect(find.text('Tous les rayons'), findsOneWidget, reason: 'le bouton se déploie');
          await key(LogicalKeyboardKey.arrowRight);
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text('Trier'), findsOneWidget, reason: '→ : le bouton voisin');
          expect(find.text('Tous les rayons'), findsNothing, reason: 'l’autre se replie');
          await key(LogicalKeyboardKey.arrowDown);
          await key(LogicalKeyboardKey.arrowDown);
          expect(at().height, greaterThan(100));
          expect(Shell.backHandler!(), isTrue);
          await settle(tester);
          expect(find.text('Nouveautés'), findsWidgets);
          expect(at().height, greaterThan(100), reason: 'Retour : les nouveautés');
          expect(Shell.backHandler!(), isFalse);
        });
      }

      if (d.tv) {
        testWidgets('menu de gauche : ← l’ouvre partout, → revient, la liste complète dessous', (tester) async {
          await setDevice(tester, d);
          await tester.pumpWidget(const UtopiaApp());
          await settle(tester);
          String label() => '${FocusManager.instance.primaryFocus?.debugLabel}';
          Future<void> key(LogicalKeyboardKey k) async {
            await tester.sendKeyEvent(k);
            await tester.pump(const Duration(milliseconds: 100));
            await tester.pump(const Duration(milliseconds: 300));
          }

          await key(LogicalKeyboardKey.arrowDown);
          await key(LogicalKeyboardKey.arrowDown);
          final here = FocusManager.instance.primaryFocus;
          await key(LogicalKeyboardKey.arrowUp);
          await key(LogicalKeyboardKey.arrowUp);
          await key(LogicalKeyboardKey.arrowUp);
          await key(LogicalKeyboardKey.arrowUp);
          expect(label(), isNot(startsWith('menu')), reason: '↑ ne mène plus au menu');
          await key(LogicalKeyboardKey.arrowDown);
          await key(LogicalKeyboardKey.arrowDown);
          expect(here, isNotNull);
          await key(LogicalKeyboardKey.arrowLeft);
          expect(label(), 'menu-0');
          expect(find.text('Films'), findsWidgets, reason: 'les noms s’affichent');
          await key(LogicalKeyboardKey.arrowRight); // → referme, on retrouve sa place
          expect(label(), isNot(startsWith('menu')));
          await key(LogicalKeyboardKey.arrowLeft);
          await key(LogicalKeyboardKey.arrowDown);
          expect(label(), 'menu-3');
          await key(LogicalKeyboardKey.select);
          await settle(tester);
          expect(rond('Surprends-moi'), findsOneWidget); // Films
          expect(label(), isNot(startsWith('menu')));
          await key(LogicalKeyboardKey.arrowLeft);
          expect(label(), 'menu-3');
          await key(LogicalKeyboardKey.arrowRight);
          Shell.openVolet(); // la bulle « Tous les rayons »
          await settle(tester, 4);
          expect(label(), 'volet-0');
          await key(LogicalKeyboardKey.arrowDown);
          await key(LogicalKeyboardKey.select);
          await settle(tester);
          expect(label(), isNot(startsWith('volet')));
          Shell.openVolet();
          await settle(tester, 4);
          expect(label(), 'volet-1', reason: 'le rayon ouvert');
          await key(LogicalKeyboardKey.arrowLeft);
          expect(label(), isNot(startsWith('volet')), reason: '← referme');
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 2));
        });
      }

      testWidgets('série maison : en avant partout, puis rangée une fois la date passée', (tester) async {
        await setDevice(tester, d);
        SharedPreferences.setMockInitialValues({});
        final end = DateTime(2027, 1, 3, 23);
        var now = DateTime(2026, 12, 31, 13, 59);
        Map eps(String id) => {
              'slug': 't', 'titre': longTitle, 'resume': longTitle, 'fin': end.millisecondsSinceEpoch, 'affiche': 'test://poster/1', 'fond': 'test://poster/2', //
              'episodes': [for (var i = 1; i < 3; i++) {'n': i, 'titre': 'Épisode $i', 'resume': longTitle, 'image': 'test://poster/3', 'id': '$id$i'}],
            };
        var answer = <dynamic, dynamic>{'debut': DateTime(2026, 12, 31, 14).millisecondsSinceEpoch};
        EventShow.debugNow = () => now;
        EventShow.debugFetch = () async => answer;
        addTearDown(() async {
          answer = {};
          await EventShow.I.load();
          EventShow.debugFetch = null;
          EventShow.debugNow = null;
        });
        await EventShow.I.start();
        expect(EventShow.I.out, isFalse);
        await pumpScreen(tester, const HomeScreen());
        expect(find.text('Épisode 1'), findsNothing);
        // 14 h : elle arrive, appli ouverte
        now = DateTime(2026, 12, 31, 14, 0, 1);
        answer = eps('a');
        await EventShow.I.load();
        await settle(tester);
        expect(EventShow.I.featured, isTrue);
        expect(find.text(longTitle), findsWidgets);
        // Vidéo remplacée : la nouvelle, sans perdre l'endroit où on en était
        final k = EventShow.I.playlist.first.key;
        answer = eps('b');
        await EventShow.I.load();
        expect(EventShow.I.playlist.first.urls.first, contains('id=b1'));
        expect(EventShow.I.playlist.first.key, k);
        await pumpScreen(tester, const CatalogScreen(kind: CatalogKind.series));
        expect(find.text('À LA UNE'), findsOneWidget);
        await pumpScreen(tester, const EventScreen());
        expect(find.text('Série UTOPIA · 2 épisodes'), findsOneWidget);
        // L'annonce : une seule fois
        await pumpScreen(tester, Builder(builder: (c) => TextButton(onPressed: () => announceEvent(c), child: const Text('annonce'))));
        await tester.tap(find.text('annonce'));
        await settle(tester);
        expect(find.text('Plus tard'), findsOneWidget);
        await tester.ensureVisible(find.text('Plus tard'));
        await tester.tap(find.text('Plus tard'));
        await settle(tester);
        await tester.tap(find.text('annonce'));
        await settle(tester);
        expect(find.text('Plus tard'), findsNothing);
        // Après le 3 janvier à 23 h : toujours là, mais plus mise en avant
        now = end.add(const Duration(seconds: 1));
        expect(EventShow.I.out, isTrue);
        expect(EventShow.I.featured, isFalse);
        await pumpScreen(tester, const CatalogScreen(kind: CatalogKind.series));
        expect(find.text('À LA UNE'), findsNothing);
      });

      if (!d.tv) {
        testWidgets('téléchargements : la page, la fiche, l’icône et le mode sans internet', (tester) async {
          await setDevice(tester, d);
          final s = AppState.I, a = s.current!.id;
          late Directory dir;
          s.accounts = [s.current!];
          await tester.runAsync(() async {
            dir = await Directory.systemTemp.createTemp('utopia_dl');
            await File('${dir.path}/ok.mkv').writeAsBytes(List.filled(4096, 7));
            await File('${dir.path}/ep.mkv').writeAsBytes(List.filled(4096, 7));
            Map<String, Object> x(String key, String etat, Map<String, Object> meta, {String f = 'rien.mkv', int total = 0, String err = '', String titre = 'Film', String sub = ''}) =>
                {'key': key, 'account': a, 'title': titre, 'sub': sub, 'image': 'test://poster/1', 'ext': 'mkv', 'file': f, 'meta': meta, 'state': etat, 'total': total, 'error': err};
            await File('${dir.path}/liste.json').writeAsString(jsonEncode({
              'items': [
                x('movie:1001', 'done', {'type': 'movie', 'id': 1001}, f: 'ok.mkv', total: 4096, titre: longTitle),
                x('movie:1002', 'pause', {'type': 'movie', 'id': 1002}, total: 5 << 30),
                x('movie:1003', 'error', {'type': 'movie', 'id': 1003}, err: 'Plus assez de place sur le téléphone'),
                x('ep:e2', 'done', {'type': 'episode', 'seriesId': 5001, 'epId': 'e2', 'season': 1, 'ep': 2}, f: 'ep.mkv', total: 4096, titre: 'Série', sub: longTitle),
                x('ep:e1', 'pause', {'type': 'episode', 'seriesId': 5001, 'epId': 'e1', 'season': 1, 'ep': 1}, titre: 'Série', sub: 'S1 · É1  Pilote'),
              ]
            }));
            Downloads.debugOn = true;
            Downloads.debugDir = dir;
            await Downloads.I.init();
          });
          addTearDown(() async {
            s.offline = false;
            s.accounts = [];
            await Downloads.I.debugReset();
            Downloads.debugOn = Downloads.debugDir = null;
          });
          await pumpScreen(tester, const DownloadsScreen());
          expect(find.text('Seulement en Wi-Fi'), findsOneWidget);
          expect(find.text('Plus assez de place sur le téléphone'), findsOneWidget);
          await tester.scrollUntilVisible(find.text('2 épisodes'), 200, scrollable: find.byType(Scrollable).first);
          await tester.scrollUntilVisible(find.text('S1 · É1  Pilote'), 200, scrollable: find.byType(Scrollable).first);
          await tester.ensureVisible(find.text('S1 · É1  Pilote'));
          await settle(tester, 2);
          await tester.longPress(find.text('S1 · É1  Pilote'));
          await settle(tester);
          expect(find.text('Reprendre'), findsWidgets);
          expect(find.text('Annuler'), findsOneWidget);
          for (final (id, etat) in [(1001, 'Téléchargé'), (1002, 'En pause'), (1003, 'Échec'), (1004, 'Télécharger')]) {
            await pumpScreen(tester, MovieDetailScreen(movie: s.movieById[id]!));
            expect(find.text(etat), findsOneWidget, reason: '$id');
          }
          await pumpScreen(tester, SeriesDetailScreen(series: s.series.firstWhere((x) => x.id == 5001)));
          expect(find.text('Télécharger la saison'), findsOneWidget);
          s.offline = true;
          await tester.pumpWidget(MaterialApp(key: UniqueKey(), theme: buildTheme(), home: const Shell()));
          await settle(tester);
          if (!isWide(tester.element(find.byType(Shell)))) {
            await tester.tap(find.text('Pas de connexion. Regarde tes téléchargements.'));
          } else {
            await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('nav-7'))));
          }
          await settle(tester);
          expect(find.byType(DownloadsScreen), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 2));
        });
      }

      testWidgets('appli complète + navigation', (tester) async {
        await setDevice(tester, d);
        await tester.pumpWidget(const UtopiaApp());
        await settle(tester);
        if (d.tv) {
          // Navigation à la télécommande : flèches + OK + retour
          for (final k in [
            LogicalKeyboardKey.arrowDown,
            LogicalKeyboardKey.arrowDown,
            LogicalKeyboardKey.arrowRight,
            LogicalKeyboardKey.arrowRight,
            LogicalKeyboardKey.arrowDown,
            LogicalKeyboardKey.arrowRight,
          ]) {
            await tester.sendKeyEvent(k);
            await tester.pump(const Duration(milliseconds: 250));
          }
          // Menu : on touche chaque entrée
          for (final i in [1, 2, 3, 4, 5, 6, 0]) {
            final item = find.byKey(ValueKey('nav-$i'));
            await tester.tapAt(tester.getCenter(item));
            await settle(tester, 4);
          }
          // Retour = menu, puis haut/bas dans le menu sans « sauter » dans le contenu
          String? label() => FocusManager.instance.primaryFocus?.debugLabel;
          Future<void> key(LogicalKeyboardKey k) async {
            await tester.sendKeyEvent(k);
            await tester.pump(const Duration(milliseconds: 300));
          }

          await tester.binding.handlePopRoute();
          await settle(tester, 2);
          expect(label(), 'menu-0');
          await key(LogicalKeyboardKey.arrowDown);
          expect(label(), 'menu-3');
          await key(LogicalKeyboardKey.select);
          await settle(tester, 4);
          expect(label(), isNot(startsWith('menu')));
          await tester.binding.handlePopRoute();
          await settle(tester, 2);
          expect(label(), 'menu-3');
          for (final want in ['menu-4', 'menu-1', 'menu-2', 'menu-6', 'menu-6']) {
            await key(LogicalKeyboardKey.arrowDown);
            expect(label(), want);
          }
          for (final want in ['menu-2', 'menu-1', 'menu-4', 'menu-3', 'menu-0', 'menu-5', 'menu-profil', 'menu-profil']) {
            await key(LogicalKeyboardKey.arrowUp);
            expect(label(), want);
          }
          await key(LogicalKeyboardKey.arrowRight);
          expect(label(), isNot(startsWith('menu')));
          await settle(tester, 10);
        } else {
          for (final label in ['Direct', 'Films', 'Séries', 'Recherche', 'Accueil']) {
            await tester.tap(find.text(label).last);
            await settle(tester, 4);
          }
          // Menu d'options par appui long sur une vignette « Continuer à regarder »
          final card = find.text('S1 · É2  $longTitle');
          await tester.scrollUntilVisible(card, 200, scrollable: find.byType(Scrollable).first);
          await tester.ensureVisible(card);
          // La barre du haut est transparente sur l'accueil : on redescend un peu
          await tester.drag(find.byType(Scrollable).first, const Offset(0, 220));
          await settle(tester, 2);
          await tester.longPress(card);
          await settle(tester);
          expect(find.textContaining('Retirer de « Continuer', skipOffstage: false), findsOneWidget);
          final seen = find.text('Marquer comme vu', skipOffstage: false);
          await tester.ensureVisible(seen);
          await settle(tester, 2);
          await tester.tap(seen);
          await settle(tester);
          // Réglages depuis la barre du haut
          await tester.tap(find.byTooltip('Réglages'));
          await settle(tester);
          await tester.binding.handlePopRoute();
          await settle(tester);
        }
      });
    });
  }
}
