// Catalogue volontairement malmené : ce que des serveurs IPTV renvoient vraiment dans leurs mauvais jours.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:typed_data';

import 'package:onde/core/app_state.dart';
import 'package:onde/core/models.dart';
import 'package:onde/core/xtream_api.dart';

import 'fake_data.dart';

/// Valeurs qui remplacent n'importe quel champ.
const List<Object?> bizarres = [
  null, '', ' ', 'null', 0, -1, 3.7, true, 'NaN', 'Infinity', '-', '99999999999999999999999', <Object>[], <String, Object>{},
  '👩‍👩‍👧‍👦🇵🇹', '🎬🎬 📺📺', 'Emoji coupé \ud83d', '\udcfa au début', '<b>gras</b>&amp;', 'ligne\nligne\ttab', '\u202Eretourné', 'http://[mauvaise url', r'${x} %s \u0000',
  'MotSansAucunEspaceVraimentTresTresLongPourVoirSiCaDebordeQuelquePartDansLInterfaceDeLAppli', 'مرحبا بالعالم', '1,5', '2026-13-45', //
];

String _json(List<Map<String, Object?>> Function(Object? Function(Object? normal) t) f, int graine) {
  var n = graine;
  return jsonEncode(f((v) => (n = (n * 1103515245 + 12345) & 0x7fffffff) % 4 == 0 ? bizarres[(n >> 8) % bizarres.length] : v));
}

String vodCats() => _json((t) => [for (var i = 1; i <= 14; i++) {'category_id': t('$i'), 'category_name': t('FR | Films $i')}], 1);
String seriesCats() => _json((t) => [for (var i = 1; i <= 8; i++) {'category_id': t(i), 'category_name': t('Séries $i')}], 2);
String liveCats() => _json((t) => [for (var i = 1; i <= 8; i++) {'category_id': t('$i'), 'category_name': t('FR | Chaînes $i')}], 3);
String films() => _json((t) => [
      for (var i = 1; i <= 150; i++)
        {'stream_id': i % 9 == 0 ? t(i) : i, 'name': t('Film $i'), 'stream_icon': t('test://poster/${i % 8}'), 'category_id': t('${i % 14 + 1}'), 'rating': t('${i % 10}.5'), 'container_extension': t('mp4'), 'added': t('${1700000000 + i}')}
    ], 4);
String series() => _json((t) => [
      for (var i = 1; i <= 60; i++)
        {'series_id': i, 'name': t('Série $i'), 'cover': t('test://poster/${i % 8}'), 'category_id': t('${i % 8 + 1}'), 'rating': t('7'), 'plot': t('Résumé'), 'genre': t('Drame'), 'releaseDate': t('2020-01-01'), 'backdrop_path': t(['test://backdrop/1']), 'last_modified': t('170000000$i'), 'tmdb': t(i)}
    ], 5);
String chaines() => _json((t) => [
      for (var i = 1; i <= 90; i++)
        {'stream_id': 1000 + i, 'num': t(i), 'name': t('FR | Chaîne $i'), 'stream_icon': t('test://logo/${i % 8}'), 'category_id': t('${i % 8 + 1}'), 'epg_channel_id': t('c$i'), 'tv_archive': t(i % 2), 'tv_archive_duration': t('3')}
    ], 6);
Object? infosFilm(int id) => jsonDecode(_json((t) => [
      {'info': t({'plot': t('Résumé'), 'genre': t('Drame'), 'cast': t('Quelqu’un'), 'director': t('Une'), 'releasedate': t('2020-02-02'), 'duration': t('01:40:00'), 'rating': t('8.1'), 'backdrop_path': t(['test://backdrop/2']), 'youtube_trailer': t('')})}
    ], id * 7 + 1))[0];
Object? infosSerie(int id) => id % 11 == 0
    ? bizarres[id % bizarres.length]
    : jsonDecode(_json((t) => [
          {
            'info': t({'plot': t('Résumé'), 'genre': t('Drame'), 'cast': t('X'), 'backdrop_path': t([])}),
            'episodes': id % 5 == 0
                ? [for (var s = 1; s <= 2; s++) [for (var e = 1; e <= 4; e++) {'id': t('$id$s$e'), 'episode_num': t(e), 'title': t('É$e'), 'season': t(s), 'info': t([])}]]
                : {
                    for (var s = 0; s <= id % 4; s++)
                      '$s': t([for (var e = 1; e <= 5; e++) {'id': t('$id$s$e'), 'episode_num': t('$e'), 'title': t('Épisode $e'), 'container_extension': t('mkv'), 'season': t(s), 'info': t({'plot': t('Résumé'), 'duration_secs': t(1500), 'movie_image': t('')})}])
                  }
          }
        ], id * 13 + 5))[0];

class ApiTordue extends FakeApi {
  ApiTordue(super.a);
  @override
  Future<MovieInfo> movieInfo(int id) async => MovieInfo.fromJson(infosFilm(id));
  @override
  Future<SeriesInfo> seriesInfo(int id) async => id % 13 == 0 ? throw XtreamException('Erreur serveur 500') : SeriesInfo.fromJson(infosSerie(id));
  @override
  Future<List<EpgEntry>> archiveEpg(int streamId) => streamId.isEven ? Future.value([]) : super.archiveEpg(streamId);
  @override
  Future<List<EpgEntry>> shortEpg(int streamId, {int limit = 4}) => streamId % 3 == 0 ? Future.value([]) : super.shortEpg(streamId);
}

Catalog lireTordu() {
  Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));
  return readCatalog((
    null,
    {'live_cats': b(liveCats()), 'vod_cats': b(vodCats()), 'series_cats': b(seriesCats()), 'live': b(chaines()), 'vod': b(films()), 'series': b(series())},
    <String>{},
  ));
}

void catalogueTordu() {
  setupCatalog(); // profils, tendances…
  final c = lireTordu(), a = Account(name: '', server: 'http://127.0.0.1:9', username: 'u&=?/é', password: 'p @:/#');
  AppState.I.debugSetup(
    account: a,
    fakeApi: ApiTordue(a),
    liveCats: c.liveCats ?? [],
    live: c.live ?? [],
    vodCats: c.vodCats ?? [],
    movies: c.movies ?? [],
    seriesCats: c.seriesCats ?? [],
    series: c.series ?? [],
  );
  AppState.I.progress.addAll({
    'movie:3': {'type': 'movie', 'id': 3, 'pos': 50, 'dur': 0, 'done': false, 'at': 9},
    'movie:404404': {'type': 'movie', 'id': 404404, 'title': null, 'pos': 'abc', 'dur': '100', 'at': null},
    'ep:404': {'type': 'episode', 'seriesId': 99999, 'epId': '404', 'pos': 30, 'dur': 90, 'done': false, 'at': 8},
    'x': <String, dynamic>{'pos': 5},
  });
  AppState.I.favorites.addAll({'movie:404404', 'series:99999', 'live:-1', 'n’importe quoi', ''});
}
