import 'package:flutter/foundation.dart';

import 'app_state.dart';
import 'genre_tags.dart';
import 'models.dart';
import 'tmdb.dart';

/// Trier et filtrer tout le catalogue (jusqu'à 60 000 titres) sans figer l'écran.
class Sift {
  final String sort; // '', 'recent', 'note', 'annee', 'az'
  final String genre;
  final int decade; // 2010 = les années 2010 ; 1 = avant 1980
  final int length; // 1 : moins d'1 h 30, 2 : moins de 2 h, 3 : plus de 2 h
  final double note;
  final bool unseen;
  const Sift({this.sort = '', this.genre = '', this.decade = 0, this.length = 0, this.note = 0, this.unseen = false});

  int get filters => (genre.isEmpty ? 0 : 1) + (decade == 0 ? 0 : 1) + (length == 0 ? 0 : 1) + (note == 0 ? 0 : 1) + (unseen ? 1 : 0);
  bool get active => sort.isNotEmpty || filters > 0;
  String get key => '$sort|$genre|$decade|$length|$note|$unseen';

  Sift copy({String? sort, String? genre, int? decade, int? length, double? note, bool? unseen}) => Sift(
      sort: sort ?? this.sort,
      genre: genre ?? this.genre,
      decade: decade ?? this.decade,
      length: length ?? this.length,
      note: note ?? this.note,
      unseen: unseen ?? this.unseen);

  static const sorts = {'': 'Ordre du serveur', 'recent': 'Ajoutés récemment', 'note': 'Mieux notés', 'annee': 'Plus récents (année)', 'az': 'De A à Z'};
  static const decades = {0: 'Toutes', 2020: 'Années 2020', 2010: 'Années 2010', 2000: 'Années 2000', 1990: 'Années 1990', 1980: 'Années 1980', 1: 'Avant 1980'};
  static const lengths = {0: 'Toutes', 1: 'Moins d’1 h 30', 2: 'Moins de 2 h', 3: 'Plus de 2 h'};
  static const notes = {0.0: 'Toutes', 6.0: '6 et plus', 7.0: '7 et plus', 8.0: '8 et plus'};

  static bool inDecade(String year, int decade) {
    final y = int.tryParse(year) ?? 0;
    if (y == 0) return false;
    return decade == 1 ? y < 1980 : y >= decade && y < decade + 10;
  }

  /// Les mêmes critères, demandés à TMDB : le serveur ne donne ni la durée ni, souvent, le genre ou l'année.
  Map<String, String> tmdb({required bool movie}) {
    final g = genre.isEmpty ? null : GenreTags.all.where((e) => e.$1 == genre).firstOrNull;
    final d = movie ? 'primary_release_date' : 'first_air_date';
    return {
      if (g != null) 'with_genres': movie ? g.$2 : g.$3,
      if (decade > 1) '$d.gte': '$decade-01-01',
      if (decade > 1) '$d.lte': '${decade + 9}-12-31',
      if (decade == 1) '$d.lte': '1979-12-31',
      if (length == 1) 'with_runtime.gte': '40',
      if (length == 1) 'with_runtime.lte': '90',
      if (length == 2) 'with_runtime.gte': '40',
      if (length == 2) 'with_runtime.lte': '120',
      if (length == 3) 'with_runtime.gte': '120',
      if (note > 0) 'vote_average.gte': '$note',
      if (note > 0) 'vote_count.gte': '100',
    };
  }

  static int _yearVersion = -1;
  static Map<int, String> _movieYears = {};

  static Future<Set<int>> _known(Sift f, bool movie) async {
    if (!Tmdb.available || f.genre.isEmpty && f.decade == 0 && f.length == 0) return {};
    await TitleIndex.ensure();
    final out = <int>{};
    final found = await Tmdb.discover(movie ? 'movie' : 'tv', f.tmdb(movie: movie), pages: 12);
    for (final (i, it) in found.indexed) {
      await TitleIndex.breathe(i);
      final id = movie ? TitleIndex.movie(it, strict: true)?.id : TitleIndex.series(it, strict: true)?.id;
      if (id != null) out.add(id);
    }
    return out;
  }

  static Future<void> _breathe(int i) async {
    if (i % 1500 == 1499) await Future<void>.delayed(const Duration(milliseconds: 1));
  }

  Future<List<Movie>> movies(List<Movie> from) async {
    final s = AppState.I, known = await _known(this, true);
    if ((decade != 0 || sort == 'annee') && _yearVersion != s.catalogVersion) {
      final v = s.catalogVersion, years = <int, String>{};
      for (final (i, m) in s.movies.indexed) {
        await _breathe(i);
        final y = yearOf(m.name);
        if (y.isNotEmpty) years[m.id] = y;
      }
      _movieYears = years;
      _yearVersion = v;
    }
    final out = <Movie>[];
    for (final (i, m) in from.indexed) {
      await _breathe(i);
      if (note > 0 && m.rating < note) continue;
      if (unseen && s.isWatched('movie:${m.id}')) continue;
      if (!known.contains(m.id)) {
        if (length != 0) continue;
        if (genre.isNotEmpty && !GenreTags.ofMovie(m).contains(genre)) continue;
        if (decade != 0 && !inDecade(_movieYears[m.id] ?? '', decade)) continue;
      }
      out.add(m);
    }
    return _order(out, (m) => m.name, (m) => m.added, (m) => m.rating, (m) => _movieYears[m.id] ?? '');
  }

  Future<List<Series>> series(List<Series> from) async {
    final s = AppState.I, known = await _known(this, false);
    final seen = {
      for (final p in s.progress.values)
        if (p['type'] == 'episode') asInt(p['seriesId'])
    };
    final out = <Series>[];
    for (final (i, x) in from.indexed) {
      await _breathe(i);
      if (note > 0 && x.rating < note) continue;
      if (unseen && seen.contains(x.id)) continue;
      if (!known.contains(x.id)) {
        if (genre.isNotEmpty && !GenreTags.ofSeries(x).contains(genre)) continue;
        if (decade != 0 && !inDecade(yearOf(x.year).isNotEmpty ? yearOf(x.year) : yearOf(x.name), decade)) continue;
      }
      out.add(x);
    }
    return _order(out, (x) => x.name, (x) => x.lastModified, (x) => x.rating, (x) => yearOf(x.year));
  }

  Future<List<T>> _order<T>(List<T> l, String Function(T) name, num Function(T) added, num Function(T) rating, String Function(T) year) async {
    List<int>? o;
    if (sort == 'az') {
      final names = [for (final x in l) name(x)];
      o = names.length < 1500 ? _byName(names) : await compute(_byName, names);
    } else if (sort.isNotEmpty) {
      final by = switch (sort) { 'note' => rating, 'annee' => (T x) => int.tryParse(year(x)) ?? 0, _ => added };
      final keys = [for (final x in l) by(x).toDouble()];
      o = keys.length < 4000 ? _byNumber(keys) : await compute(_byNumber, keys);
    }
    return o == null ? l : [for (final i in o) l[i]];
  }
}

List<int> _byNumber(List<double> k) => List.generate(k.length, (i) => i)
  ..sort((a, b) {
    final c = k[b].compareTo(k[a]);
    return c != 0 ? c : a.compareTo(b);
  });

/// Sans tenir compte des étiquettes du serveur (« FR| », « 4K ») ni des accents.
List<int> _byName(List<String> names) {
  final k = [for (final n in names) fold(showTitle(n)).toLowerCase().trim()];
  final letter = [for (final s in k) s.isNotEmpty && RegExp(r'^[a-z]').hasMatch(s) ? 0 : 1];
  return List.generate(names.length, (i) => i)
    ..sort((a, b) {
      final c = letter[a].compareTo(letter[b]);
      if (c != 0) return c;
      final d = k[a].compareTo(k[b]);
      return d != 0 ? d : a.compareTo(b);
    });
}
