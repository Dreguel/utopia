import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'errors.dart';
import 'genre_tags.dart';
import 'models.dart';
import 'segments.dart';
import 'tmdb.dart';

/// « Recommandé pour toi » : d'après ce que ce profil a aimé, fini ou mis dans sa liste.
class Reco {
  final List<Object> titles; // Movie et Series mélangés
  final String because; // titre à l'origine de la deuxième ligne
  final List<Object> becauseOf;
  const Reco(this.titles, [this.because = '', this.becauseOf = const []]);

  static const _day = 24 * 3600 * 1000;

  /// Jamais proposé : déjà vu, commencé, dans une liste, ou « pas pour moi ».
  static bool skip(String key) {
    final s = AppState.I;
    if (s.taste(key) != 0 || s.isFav(key) || s.isWatched(key)) return true;
    if (key.startsWith('movie:')) return s.progressFor(key) != null;
    final id = int.tryParse(key.substring(7));
    return s.progress.values.any((p) => p['type'] == 'episode' && asInt(p['seriesId']) == id);
  }

  static String keyOf(Object o) => o is Movie ? 'movie:${o.id}' : 'series:${(o as Series).id}';

  static Object? _find(String key) {
    final id = int.tryParse(key.substring(key.indexOf(':') + 1)) ?? 0;
    return key.startsWith('movie:') ? AppState.I.movieById[id] : AppState.I.seriesById[id];
  }

  /// Titres de départ et leur poids : un « J'aime » compte plus qu'un film simplement fini.
  static Map<String, double> seeds({DateTime? now}) {
    final s = AppState.I, t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final out = <String, double>{};
    void add(String k, double w) => out[k] = (out[k] ?? 0) + w;
    s.tastes.forEach((k, v) => v > 0 ? add(k, 4) : null);
    for (final f in s.favorites) {
      if (!f.startsWith('live:')) add(f, 1);
    }
    for (final e in s.progress.entries) {
      final p = e.value, type = p['type'];
      if (type != 'movie' && type != 'episode') continue;
      final days = (t - asInt(p['at'])) / _day;
      final w = days < 14 ? 2.0 : days < 60 ? 1.0 : .4;
      if (type == 'movie') {
        add('movie:${asInt(p['id'])}', p['done'] == true ? w : w * .5);
      } else {
        // Une série suivie depuis 40 épisodes ne doit pas tout écraser
        final k = 'series:${asInt(p['seriesId'])}';
        if ((out[k] ?? 0) < 5) add(k, w * .5);
      }
    }
    out.removeWhere((k, _) => s.taste(k) < 0 || _find(k) == null);
    return out;
  }

  static Future<int> _tmdb(Object o) async {
    if (o is Series) return await Segments.tmdbFor(o) ?? 0;
    final m = o as Movie, known = AppState.I.cachedMovieInfo(m.id)?.tmdb ?? 0;
    if (known > 0) return known;
    return await Tmdb.findMovie(m.name, yearOf(m.name)) ?? 0;
  }

  static Future<Reco> load() async {
    final s = AppState.I, scope = s.scope, version = s.catalogVersion;
    final from = seeds();
    if (from.isEmpty) return const Reco([]);
    final best = topBy(from.entries, 12, (e) => e.value);
    final sig = '${best.map((e) => e.key).join(',')}|${Tmdb.available}|${s.profile.kids}';
    final prefs = await SharedPreferences.getInstance(), k = 'reco|$scope';
    List<Object> back(dynamic l) => [for (final e in l as List) if (!skip('$e')) _find('$e')].whereType<Object>().toList();
    // Déjà calculé aujourd'hui avec les mêmes goûts : tout de suite, sans internet
    try {
      final j = jsonDecode(prefs.getString(k) ?? '{}') as Map;
      if (j['sig'] == sig && DateTime.now().millisecondsSinceEpoch - asInt(j['at']) < _day) {
        return Reco(back(j['l']), asStr(j['b']), back(j['bl']));
      }
    } catch (_) {}

    final score = <String, double>{}, near = <String, List<String>>{};
    if (Tmdb.available) {
      await TitleIndex.ensure();
      for (final e in best) {
        final o = _find(e.key);
        if (o == null) continue;
        final id = await _tmdb(o);
        if (id <= 0) continue;
        final movie = o is Movie, found = <String>[];
        for (final (i, it) in (await Tmdb.related(movie ? 'movie' : 'tv', id)).indexed) {
          await TitleIndex.breathe(i);
          final Object? t = movie ? TitleIndex.movie(it, strict: true) : TitleIndex.series(it, strict: true);
          if (t == null) continue;
          final tk = keyOf(t);
          if (skip(tk) || found.contains(tk)) continue;
          found.add(tk);
          score[tk] = (score[tk] ?? 0) + e.value / (i + 6);
        }
        near[e.key] = found;
        if (scope != s.scope || version != s.catalogVersion) return const Reco([]);
      }
    }
    if (score.length < 8) {
      // Sans TMDB : les mieux notés des genres qu'il regarde le plus
      final g = <String, double>{};
      for (final e in from.entries) {
        for (final n in GenreTags.ofKey(e.key).take(2)) {
          g[n] = (g[n] ?? 0) + e.value;
        }
      }
      double fit(List<String> l) => l.fold(0.0, (a, n) => a + (g[n] ?? 0));
      final pool = <Object>[
        ...topBy<Movie>(s.movies.where((m) => m.rating >= 6), 400, (m) => m.rating),
        ...topBy<Series>(s.series.where((x) => x.rating >= 6), 200, (x) => x.rating),
      ];
      for (final o in topBy(pool.where((o) => !skip(keyOf(o))), 24, (o) => fit(o is Movie ? GenreTags.ofMovie(o) : GenreTags.ofSeries(o as Series)))) {
        if (fit(o is Movie ? GenreTags.ofMovie(o) : GenreTags.ofSeries(o as Series)) > 0) score.putIfAbsent(keyOf(o), () => .001);
      }
    }
    final list = topBy(score.entries, 30, (e) => e.value).map((e) => e.key).toList();
    // « Parce que tu as aimé… » : le meilleur départ qui donne une vraie ligne
    final why = best.where((e) => (near[e.key]?.length ?? 0) >= 6).firstOrNull;
    final o = why == null ? null : _find(why.key);
    final name = o == null ? '' : showTitle(o is Movie ? o.name : (o as Series).name);
    final because = why == null ? '' : s.taste(why.key) > 0 ? 'Parce que tu as aimé $name' : 'Parce que tu regardes $name';
    final nearBy = why == null ? const <String>[] : near[why.key]!.take(20).toList();
    if (scope == s.scope && list.isNotEmpty) {
      await prefs.setString(k, jsonEncode({'sig': sig, 'at': DateTime.now().millisecondsSinceEpoch, 'l': list, 'b': because, 'bl': nearBy}));
    }
    return Reco(back(list), because, back(nearBy));
  }

  static Future<Reco> safe() async {
    try {
      return await load();
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'recommandations');
      return const Reco([]);
    }
  }
}
