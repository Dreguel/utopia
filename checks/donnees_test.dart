// Lecture de réponses abîmées : aucune ne doit faire perdre tout un catalogue ni planter.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/look.dart';
import 'package:onde/core/models.dart';
import 'package:onde/core/secrets.dart';
import 'package:onde/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'donnees_tordues.dart';
import 'fake_data.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    NetImage.offline = true;
    await AppState.I.init();
  });
  test('année d’une date écrite n’importe comment', () {
    expect(yearOf('2020-02-01'), '2020');
    expect(yearOf('12/03/1999'), '1999');
    expect(yearOf('👩‍👩‍👧‍👦🇵🇹'), '');
  });
  test('Noël se met tout seul les 24 et 25, puis l’apparence habituelle revient', () async {
    final s = AppState.I;
    addTearDown(() => AppState.clock = null);
    setupCatalog();
    AppState.clock = () => DateTime(2026, 12, 23, 23, 59);
    await s.applyLook(const Look(uiSize: 2, cardRadius: 20).withColor('primary', const Color(0xFF3B82F6)));
    final mien = s.look.encode();
    expect(s.introStyle, 'eclipse');
    await s.setOpt('introStyle', '3d');
    expect(s.introStyle, '3d');
    AppState.clock = () => DateTime(2026, 12, 24, 0, 1);
    s.checkSeason();
    expect(s.look.snow, isTrue);
    expect(s.lookName, 'UTOPIA NOËL');
    expect(s.introStyle, 'noel');
    expect((s.look.uiSize, s.look.cardRadius), (2, 20), reason: 'ses autres réglages restent');
    await s.applyLook(s.look.copyWith(cardGap: 25)); // une retouche pendant Noël…
    AppState.clock = () => DateTime(2026, 12, 25, 23, 59);
    s.checkSeason();
    expect(s.look.cardGap, 25);
    AppState.clock = () => DateTime(2026, 12, 26, 0, 1);
    s.checkSeason();
    expect(s.look.encode(), mien, reason: '…ne change rien à l’apparence habituelle');
    expect(s.introStyle, '3d', reason: 'son choix d’intro revient aussi');
    await s.setOpt('introStyle', 'auto');
    expect(s.introStyle, 'eclipse');
    await s.applyLook(const Look());
  });
  test('l’intro du Nouvel An passe toute seule le 31 et le 1er, et seulement ces jours-là', () async {
    final s = AppState.I;
    addTearDown(() => AppState.clock = null);
    setupCatalog();
    void le(int a, int m, int j, [int h = 12, int min = 0]) {
      AppState.clock = () => DateTime(a, m, j, h, min);
      s.checkSeason();
    }

    le(2026, 12, 30, 23, 59);
    await s.setOpt('introStyle', '3d');
    expect(s.introStyle, '3d');
    le(2026, 12, 31, 0, 0);
    expect(s.introStyle, 'nouvelan', reason: 'même si une autre intro est choisie');
    le(2027, 1, 1, 23, 59);
    expect(s.introStyle, 'nouvelan');
    await s.setOpt(s.introKey, 'eclipse'); // on peut quand même en changer ce jour-là
    expect(s.introStyle, 'eclipse');
    le(2027, 1, 2, 0, 0);
    expect(s.introStyle, '3d', reason: 'son choix habituel revient');
    await s.setOpt('introStyle', 'auto');
    expect(s.introStyle, 'eclipse');
    le(2027, 12, 31);
    expect(s.introStyle, 'eclipse', reason: 'le film montre 2027 : pas pour une autre année');
  });
  test('emoji coupés en deux par le serveur', () {
    expect(asStr('Film \ud83d'), 'Film ');
    expect(asStr('\udcfa Télé'), ' Télé');
    expect(asStr('🎬 Film 🇵🇹'), '🎬 Film 🇵🇹');
  });
  testWidgets('initiales d’un nom qui commence par un emoji', (t) async {
    await t.pumpWidget(const MaterialApp(home: SizedBox(width: 200, height: 200, child: NetImage('', label: '🎬🍿 📺📺 Canal'))));
    expect(t.takeException(), isNull);
    expect(find.textContaining('🎬'), findsOneWidget);
  });
  test('un champ bizarre ne fait pas perdre tout le catalogue', () {
    final c = lireTordu();
    expect(c.errors, isEmpty);
    expect(c.movies!.length, greaterThan(100));
    expect(c.series!.length, 60);
    expect(c.live!.length, 90);
  });
  test('nombres impossibles', () {
    for (final v in bizarres) {
      expect(() => asInt(v), returnsNormally, reason: '$v');
      expect(asDouble(v).isFinite, isTrue, reason: '$v');
      expect(() => imageFrom(v), returnsNormally, reason: '$v');
    }
  });
  test('fiches de 300 films et séries bizarres', () {
    for (var i = 0; i < 300; i++) {
      expect(() => MovieInfo.fromJson(infosFilm(i)), returnsNormally, reason: 'film $i');
      expect(() => SeriesInfo.fromJson(infosSerie(i)), returnsNormally, reason: 'série $i ${jsonEncode(infosSerie(i))}');
    }
  });
  test('réponses coupées en plein milieu ou qui ne sont pas du JSON', () {
    final bon = films();
    for (final t in ['', ' ', '[]', '{}', '[', '[null]', '[1,2]', '["a"]', '{"a":1}', '<html>502</html>', bon.substring(0, bon.length ~/ 2), '[{"stream_id":1}]']) {
      for (final s in ['live_cats', 'vod_cats', 'series_cats', 'live', 'vod', 'series']) {
        expect(() => readCatalog((null, {s: Uint8List.fromList(utf8.encode(t))}, <String>{})), returnsNormally, reason: '$s : $t');
      }
    }
  });
  test('adresses de serveur tapées n’importe comment', () {
    for (final v in [...bizarres.map((x) => '$x'), 'exemple.com:abc', 'http://', '://', 'http://a:b@c:80/x?y=1', 'HTTP://EXEMPLE.com:8080/get.php?username=a&password=b', 'http://[::1]:80']) {
      expect(() => Account.normalizeServer(v), returnsNormally, reason: v);
    }
  });
  test('identifiants jamais visibles dans les messages', () {
    for (final t in [
      "ClientException with SocketException: Failed host lookup, uri=http://serveur.tv:8080/player_api.php?username=Dupont&password=Secret9&action=get_series",
      'Failed to open http://serveur.tv:8080/movie/Dupont/Secret9/1234.mkv.',
      'Failed to open http://serveur.tv/Dupont/Secret9/1234',
      'http://serveur.tv/live/Dupont/Secret9/77.ts puis http://serveur.tv/timeshift/Dupont/Secret9/60/2026-12-22:20-30/8.ts',
      'https://serveur.tv/streaming/timeshift.php?username=Dupont&password=Secret9&stream=3',
      'http://Dupont:Secret9@serveur.tv/x',
    ]) {
      final r = sansSecrets(t);
      expect(r, isNot(contains('Dupont')), reason: r);
      expect(r, isNot(contains('Secret9')), reason: r);
      expect(r, contains('serveur.tv'));
    }
    expect(sansSecrets('Lecture « Film 12 » : reconnexion n°2'), 'Lecture « Film 12 » : reconnexion n°2');
    expect(sansSecrets('https://image.tmdb.org/t/p/w500/abc.jpg'), contains('tmdb'));
  });
}
