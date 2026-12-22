// Lecture de réponses abîmées : aucune ne doit faire perdre tout un catalogue ni planter.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/models.dart';
import 'package:onde/core/secrets.dart';
import 'package:onde/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'donnees_tordues.dart';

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
