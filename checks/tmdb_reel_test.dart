// Avec la vraie clé (GitHub seulement) : TMDB répond-il bien ce que l'appli attend ?
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/shelf.dart';
import 'package:onde/core/tmdb.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Vrai extends HttpOverrides {}

void main() {
  const cle = String.fromEnvironment('CLE_TMDB'); // un autre nom : les autres tests restent sans internet
  TestWidgetsFlutterBinding.ensureInitialized();
  test('acteurs, sagas, saisons et filtres', () async {
    SharedPreferences.setMockInitialValues({});
    HttpOverrides.global = _Vrai();
    Tmdb.debugKey = cle;
    final cast = await Tmdb.cast('movie', 603); // Matrix
    expect(cast.first.name, 'Keanu Reeves');
    expect(cast.first.photo, startsWith('https://'));
    final p = (await Tmdb.person(cast.first.id))!;
    expect(p.born, '1964-09-02');
    expect(p.movies.any((m) => m.title.contains('John Wick')), isTrue);
    expect((await Tmdb.cast('tv', 1396)).first.name, 'Bryan Cranston');
    final id = await Tmdb.collectionOf(603);
    final s = (await Tmdb.collection(id))!;
    print('SAGA ${s.name} : ${s.parts.map((e) => '${e.title} ${e.year}').join(', ')}');
    expect(s.parts.length, greaterThanOrEqualTo(4));
    expect(s.parts.first.year, '1999');
    for (final n in ['Harry Potter', 'Le Seigneur des anneaux', 'Retour vers le futur', 'Moi, moche et méchant', 'L’Âge de glace', 'James Bond', 'Taxi', 'Alien', 'Ocean', 'Cars', 'Dragons', 'Sonic', 'Thor']) {
      final c = await Tmdb.findCollection(n);
      final g = c == null ? null : await Tmdb.collection(c);
      print('SAGA $n → ${g?.name} (${g?.parts.length})');
      expect(g?.parts.length ?? 0, greaterThanOrEqualTo(2), reason: n);
    }
    final e = (await Tmdb.season(1396, 1))!;
    print('SAISON ${e.$1.length} caractères, ${e.$2.length} épisodes, « ${e.$2[1]} »');
    expect(e.$2[1]!.$2, isNotEmpty);
    final celebres = await Tmdb.famous('movie', 1);
    print('QUIZ ${celebres.take(8).map((e) => '${e.title} ${e.year}').join(', ')}');
    expect(celebres.where((e) => e.image.isNotEmpty && e.plot.isNotEmpty).length, greaterThan(15));
    print('SORTIE ${await Tmdb.nextEpisode(1396)} ${await Tmdb.nextEpisode(456)}'); // Breaking Bad : fini ; Les Simpson : toujours
    expect(await Tmdb.nextEpisode(1396), isNull);
    final court = await Tmdb.discover('movie', const Sift(genre: 'Comédie', decade: 1990, length: 1, note: 7).tmdb(movie: true));
    print('FILTRE ${court.take(6).map((e) => '${e.title} ${e.year}').join(', ')}');
    expect(court.every((m) => m.year.startsWith('199')), isTrue);
    expect(await Tmdb.discover('tv', const Sift(genre: 'Policier', decade: 2010).tmdb(movie: false)), isNotEmpty);
  }, skip: cle.isEmpty ? 'pas de clé' : false, timeout: const Timeout(Duration(minutes: 2)));
}
