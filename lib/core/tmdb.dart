import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'errors.dart';
import 'models.dart';

/// Un titre renvoyé par TMDB.
class TmdbItem {
  final int id;
  final String title;
  final String original;
  final String year;
  const TmdbItem(this.id, this.title, this.original, this.year);

  Map<String, dynamic> toJson() => {'id': id, 't': title, 'o': original, 'y': year};
  factory TmdbItem.fromJson(Map<String, dynamic> j) => TmdbItem(asInt(j['id']), asStr(j['t']), asStr(j['o']), asStr(j['y']));
}

class TmdbMovie {
  final String title, year, poster, backdrop, plot;
  const TmdbMovie(this.title, this.year, this.poster, this.backdrop, this.plot);
}

/// The Movie Database : tendances (Top 10) et bandes-annonces.
/// La clé vient du secret GitHub TMDB_KEY (compilation) ou des réglages.
class Tmdb {
  static const _builtIn = String.fromEnvironment('TMDB_KEY');
  static bool get builtIn => _builtIn.isNotEmpty;
  static String get key => AppState.I.tmdbKeyCustom.isNotEmpty ? AppState.I.tmdbKeyCustom : _builtIn;
  static bool get available => key.isNotEmpty || debugTrending != null;

  /// Tests / captures : tendances fournies sans réseau.
  static Map<String, List<TmdbItem>>? debugTrending;

  static final Map<String, List<TmdbItem>> _mem = {};
  static void reset() => _mem.clear();

  static Future<Map<String, dynamic>?> _get(String path, [Map<String, String> q = const {}]) async {
    final k = key.trim();
    if (k.isEmpty) return null;
    // Accepte la « clé d'API » (v3) comme le « jeton d'accès en lecture » (long, commence par eyJ)
    final bearer = k.startsWith('eyJ') || k.length > 60;
    final uri = Uri.https('api.themoviedb.org', '/3$path', {if (!bearer) 'api_key': k, ...q});
    try {
      final r = await http.get(uri, headers: {
        if (bearer) 'Authorization': 'Bearer $k',
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) {
        ErrorLog.add('TMDB : erreur ${r.statusCode}${r.statusCode == 401 ? ' (clé refusée)' : ''}', null, where: 'tmdb');
        return null;
      }
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      return j is Map<String, dynamic> ? j : null;
    } catch (_) {
      return null;
    }
  }

  static String _yearOf(dynamic d) {
    final s = asStr(d);
    return s.length >= 4 ? s.substring(0, 4) : '';
  }

  static final Map<String, List<TmdbItem>> _rel = {};

  /// Titres proches (recommandations TMDB) d'un film ou d'une série.
  static Future<List<TmdbItem>> related(String type, int id) async {
    if (id <= 0) return const [];
    final ck = '$type.$id';
    if (_rel[ck] != null) return _rel[ck]!;
    final items = <TmdbItem>[];
    for (final path in ['/$type/$id/recommendations', '/$type/$id/similar']) {
      final j = await _get(path, {'language': 'fr-FR', 'page': '1'});
      for (final r in (j?['results'] as List?) ?? const []) {
        if (r is! Map) continue;
        items.add(TmdbItem(asInt(r['id']), asStr(r['title'] ?? r['name']), asStr(r['original_title'] ?? r['original_name']),
            _yearOf(r['release_date'] ?? r['first_air_date'])));
      }
      if (items.length >= 12) break;
    }
    return _rel[ck] = items;
  }

  static Map<int, String>? _logos;

  /// Logos officiels des plateformes (fournis par TMDB), par identifiant de plateforme.
  static Future<Map<int, String>> providerLogos() async {
    if (_logos != null) return _logos!;
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString('tmdb.logos');
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        if (DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(asInt(j['at']))) < const Duration(days: 7)) {
          return _logos = {for (final e in (j['m'] as Map).entries) int.parse('${e.key}'): '${e.value}'};
        }
      }
    } catch (_) {}
    final out = <int, String>{};
    for (final type in ['movie', 'tv']) {
      final j = await _get('/watch/providers/$type', {'language': 'fr-FR', 'watch_region': 'FR'});
      for (final r in (j?['results'] as List?) ?? const []) {
        if (r is! Map) continue;
        final path = asStr(r['logo_path']);
        if (path.isNotEmpty) out[asInt(r['provider_id'])] = 'https://image.tmdb.org/t/p/w300$path';
      }
    }
    if (out.isNotEmpty) {
      await prefs.setString('tmdb.logos', jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'm': out.map((k, v) => MapEntry('$k', v))}));
    }
    return _logos = out;
  }

  /// Logo officiel d'un studio (ex. Marvel Studios = 420), fourni par TMDB.
  static Future<String?> companyLogo(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final k = 'tmdb.company.$id';
    final cached = prefs.getString(k);
    if (cached != null) return cached.isEmpty ? null : cached;
    final j = await _get('/company/$id', const {});
    final path = asStr(j?['logo_path']);
    if (j == null) return null;
    final url = path.isEmpty ? '' : 'https://image.tmdb.org/t/p/w500$path';
    await prefs.setString(k, url);
    return url.isEmpty ? null : url;
  }

  static final Map<String, List<TmdbItem>> _disc = {};

  /// Découverte TMDB libre (ex. animés : genre 16 + langue japonaise), 24 h en cache.
  static Future<List<TmdbItem>> discover(String type, Map<String, String> params, {int pages = 3}) async {
    final ck = '$type.${params.entries.map((e) => '${e.key}=${e.value}').join('&')}';
    if (_disc[ck] != null) return _disc[ck]!;
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = 'tmdb.disc.$ck';
    try {
      final raw = prefs.getString(cacheKey);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        if (DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(asInt(j['at']))) < const Duration(hours: 24)) {
          return _disc[ck] = [for (final e in j['items'] as List) TmdbItem.fromJson(Map<String, dynamic>.from(e))];
        }
      }
    } catch (_) {}
    final items = <TmdbItem>[];
    for (var page = 1; page <= pages; page++) {
      final j = await _get('/discover/$type', {'language': 'fr-FR', 'page': '$page', 'sort_by': 'popularity.desc', ...params});
      final res = (j?['results'] as List?) ?? const [];
      for (final r in res) {
        if (r is! Map) continue;
        items.add(TmdbItem(asInt(r['id']), asStr(r['title'] ?? r['name']), asStr(r['original_title'] ?? r['original_name']),
            _yearOf(r['release_date'] ?? r['first_air_date'])));
      }
      if (res.length < 20) break;
    }
    if (items.isNotEmpty) {
      await prefs.setString(cacheKey, jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'items': [for (final i in items) i.toJson()]}));
    }
    return _disc[ck] = items;
  }

  static final Map<String, List<TmdbItem>> _prov = {};

  /// Titres populaires d'une plateforme en France (Netflix, Disney+…), gardés 24 h en cache.
  static Future<List<TmdbItem>> provider(String type, int providerId) async {
    final ck = '$type.$providerId';
    if (_prov[ck] != null) return _prov[ck]!;
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = 'tmdb.prov.$ck';
    try {
      final raw = prefs.getString(cacheKey);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        final at = DateTime.fromMillisecondsSinceEpoch(asInt(j['at']));
        if (DateTime.now().difference(at) < const Duration(hours: 24)) {
          return _prov[ck] = [for (final e in j['items'] as List) TmdbItem.fromJson(Map<String, dynamic>.from(e))];
        }
      }
    } catch (_) {}
    final items = <TmdbItem>[];
    for (final page in ['1', '2', '3', '4', '5']) {
      final j = await _get('/discover/$type', {
        'language': 'fr-FR',
        'page': page,
        'watch_region': 'FR',
        'with_watch_providers': '$providerId',
        'sort_by': 'popularity.desc',
      });
      final res = (j?['results'] as List?) ?? const [];
      for (final r in res) {
        if (r is! Map) continue;
        items.add(TmdbItem(asInt(r['id']), asStr(r['title'] ?? r['name']), asStr(r['original_title'] ?? r['original_name']),
            _yearOf(r['release_date'] ?? r['first_air_date'])));
      }
      if (res.length < 20) break;
    }
    if (items.isNotEmpty) {
      await prefs.setString(cacheKey, jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'items': [for (final i in items) i.toJson()]}));
    }
    return _prov[ck] = items;
  }

  /// Titres les plus regardés de la semaine (« movie » ou « tv »), gardés 6 h en cache.
  static Future<List<TmdbItem>> trending(String type) async {
    final dbg = debugTrending?[type];
    if (dbg != null) return dbg;
    if (_mem[type] != null) return _mem[type]!;
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = 'tmdb.trend.$type';
    try {
      final raw = prefs.getString(cacheKey);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        final at = DateTime.fromMillisecondsSinceEpoch(asInt(j['at']));
        if (DateTime.now().difference(at) < const Duration(hours: 6)) {
          return _mem[type] = [for (final e in j['items'] as List) TmdbItem.fromJson(Map<String, dynamic>.from(e))];
        }
      }
    } catch (_) {}
    final items = <TmdbItem>[];
    // Deux pages : plus de chances de trouver 10 titres disponibles sur ton serveur
    for (final page in ['1', '2', '3']) {
      final j = await _get('/trending/$type/week', {'language': 'fr-FR', 'page': page});
      for (final r in (j?['results'] as List?) ?? const []) {
        if (r is! Map) continue;
        items.add(TmdbItem(
          asInt(r['id']),
          asStr(r['title'] ?? r['name']),
          asStr(r['original_title'] ?? r['original_name']),
          _yearOf(r['release_date'] ?? r['first_air_date']),
        ));
      }
    }
    if (items.isNotEmpty) {
      _mem[type] = items;
      prefs.setString(cacheKey, jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'items': items}));
    }
    return items;
  }

  /// Identifiant TMDB d'une série d'après son nom (quand le serveur ne le donne pas).
  static Future<int?> findTv(String name, String year) async {
    final q = cleanTitle(name);
    if (q.isEmpty) return null;
    final j = await _get('/search/tv', {'query': q, 'language': 'fr-FR', if (year.length == 4) 'first_air_date_year': year});
    final res = (j?['results'] as List?) ?? const [];
    return res.isEmpty ? null : asInt((res.first as Map)['id']);
  }

  /// Fiche d'un film d'après un nom de fichier (pour « Mes vidéos »).
  static Future<TmdbMovie?> searchMovie(String name, String year) async {
    final q = cleanTitle(name.replaceAll(RegExp(r'[._]+'), ' '));
    if (q.isEmpty) return null;
    var j = await _get('/search/movie', {'query': q, 'language': 'fr-FR', if (year.length == 4) 'year': year});
    var res = (j?['results'] as List?) ?? const [];
    if (res.isEmpty && year.isNotEmpty) {
      j = await _get('/search/movie', {'query': q, 'language': 'fr-FR'});
      res = (j?['results'] as List?) ?? const [];
    }
    if (res.isEmpty) return null;
    final m = Map<String, dynamic>.from(res.first as Map);
    String img(dynamic p, int w) => asStr(p).isEmpty ? '' : 'https://image.tmdb.org/t/p/w$w${asStr(p)}';
    return TmdbMovie(asStr(m['title']), _yearOf(m['release_date']), img(m['poster_path'], 500), img(m['backdrop_path'], 1280),
        asStr(m['overview']));
  }

  static Future<int?> findMovie(String name, String year) async {
    final q = cleanTitle(name);
    if (q.isEmpty) return null;
    final j = await _get('/search/movie', {'query': q, 'language': 'fr-FR', if (year.length == 4) 'year': year});
    final res = (j?['results'] as List?) ?? const [];
    return res.isEmpty ? null : asInt((res.first as Map)['id']);
  }

  /// Bande-annonce YouTube (français d'abord, sinon anglais).
  /// Meilleure bande-annonce YouTube : officielle, vraie « Trailer » (pas un teaser, un extrait
  /// ou un making-of), en français si elle existe, sinon en anglais, en HD. Une seule requête.
  static Future<String?> trailer(String type, int id) async {
    final j = await _get('/$type/$id/videos', {'language': 'fr-FR', 'include_video_language': 'fr,en,null'});
    final res = ((j?['results'] as List?) ?? const []).whereType<Map>().where((v) => v['site'] == 'YouTube').toList();
    if (res.isEmpty) return null;
    final bad = RegExp(r'teaser|clip|extrait|featurette|making|behind|spot|recap|review|interview|scene|scène|bonus|promo',
        caseSensitive: false);
    int score(Map v) {
      final t = asStr(v['type']);
      final name = asStr(v['name']);
      var sc = t == 'Trailer' ? 0 : (t == 'Teaser' ? 300 : 600);
      if (bad.hasMatch(name)) sc += 150;
      if (v['official'] != true) sc += 100;
      final lang = asStr(v['iso_639_1']);
      sc += lang == 'fr' ? 0 : (lang == 'en' ? 20 : 40);
      if (asInt(v['size']) < 1080) sc += 10;
      return sc;
    }

    res.sort((a, b) => score(a).compareTo(score(b)));
    return asStr(res.first['key']);
  }
}

// ---------------- Correspondance avec le catalogue du serveur ----------------

const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'å': 'a',
  'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'î': 'i', 'ï': 'i', 'í': 'i', 'ì': 'i',
  'ô': 'o', 'ö': 'o', 'ó': 'o', 'ò': 'o', 'õ': 'o', 'ø': 'o',
  'û': 'u', 'ü': 'u', 'ú': 'u', 'ù': 'u', 'ÿ': 'y', 'ñ': 'n', 'œ': 'oe', 'æ': 'ae',
};

// Préfixes de serveurs IPTV : « |FR| », « [VF] », « FR - », « 4K: », « NF - »…
final _prefix = RegExp(
    r'^\s*(\|[^|]{1,8}\|\s*|\[[^\]]{1,10}\]\s*|(fr|en|es|de|it|pt|ar|tr|nl|pl|ru|uk|us|be|ca|ch|vf|vo|vff|vfq|vost|vostfr|multi|4k|hd|fhd|uhd|sd|nf|amz|dnp|nflx|top)\s*[-:|»]\s*)+',
    caseSensitive: false);
final _brackets = RegExp(r'[\(\[\{][^\)\]\}]*[\)\]\}]');
final _year = RegExp(r'\b(19|20)\d{2}\b');
final _junk = RegExp(
    r'\b(4k|uhd|fhd|hd|sd|hdr|hdr10|dv|dolby|vision|multi|multisub|vf|vff|vfq|vfi|vost|vostfr|vo|truefrench|french|subfrench|1080p|720p|2160p|x264|x265|hevc|h264|web|webrip|bluray|remux|imax)\b');
final _nonAlnum = RegExp(r'[^a-z0-9]+');

/// Titre « nettoyé » pour comparer : « FR - Inception (2010) 4K » → « inception ».
String normTitle(String raw) {
  var s = raw.toLowerCase();
  final b = StringBuffer();
  for (final ch in s.split('')) {
    b.write(_accents[ch] ?? ch);
  }
  s = b.toString();
  s = s.replaceFirst(_prefix, ' ');
  s = s.replaceAll(_brackets, ' ').replaceAll(_year, ' ').replaceAll(_junk, ' ');
  s = s.replaceAll('&', ' and ').replaceAll(_nonAlnum, ' ').trim();
  return s.replaceAll(RegExp(r'\s+'), ' ');
}

/// Titre lisible pour une recherche (sans préfixe de langue, qualité, année).
String cleanTitle(String raw) {
  var s = raw.replaceFirst(_prefix, ' ');
  s = s.replaceAll(_brackets, ' ').replaceAll(_year, ' ');
  s = s.replaceAll(RegExp(_junk.pattern, caseSensitive: false), ' ');
  return s.replaceAll(RegExp(r'[|_]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

Map<String, List<int>> _buildIndex(List<String> names) {
  final m = <String, List<int>>{};
  for (var i = 0; i < names.length; i++) {
    final k = normTitle(names[i]);
    if (k.isEmpty) continue;
    (m[k] ??= []).add(i);
  }
  return m;
}

/// Index « titre nettoyé → films / séries du serveur », recalculé quand le catalogue change.
class TitleIndex {
  static int _version = -1;
  static Map<String, List<int>> _movies = {}, _series = {};
  static Future<void>? _building;

  static Future<void> ensure() {
    final s = AppState.I;
    if (_version == s.catalogVersion) return Future.value();
    final pending = _building;
    if (pending != null) return pending;
    final f = () async {
      final v = s.catalogVersion;
      final mNames = [for (final m in s.movies) m.name];
      final sNames = [for (final x in s.series) x.name];
      // Petits catalogues : tout de suite ; gros catalogues : en arrière-plan (pas de saccade)
      final small = mNames.length + sNames.length < 4000;
      _movies = small ? _buildIndex(mNames) : await compute(_buildIndex, mNames);
      _series = small ? _buildIndex(sNames) : await compute(_buildIndex, sNames);
      _version = v;
    }();
    _building = f;
    f.whenComplete(() {
      if (identical(_building, f)) _building = null;
    });
    return f;
  }

  static final _article = RegExp(r'^(the|le|la|les|l|un|une) ');

  static final _anyYear = RegExp(r'\b(19|20)\d{2}\b');

  static final _hiRes = RegExp(r'(\b|_)(4k|uhd|2160p?|3d|sbs|hdr\d*|dolby\s*vision|dv|remux)(\b|_)', caseSensitive: false);
  static final _fhd = RegExp(r'(\b|_)(fhd|1080p?|full\s*hd)(\b|_)', caseSensitive: false);

  /// Note de « qualité standard » : la version FHD d'abord, la 4K / 3D en dernier
  /// (plus légère, se lance partout, sans lunettes ni écran 4K).
  static int _qualityRank(String text) => _hiRes.hasMatch(text) ? 2 : (_fhd.hasMatch(text) ? 0 : 1);

  static T? _match<T>(TmdbItem it, Map<String, List<int>> idx, List<T> list, String Function(T) name,
      {bool strict = false, String Function(T)? category}) {
    final exact = <String>{};
    for (final t in [it.title, it.original]) {
      final k = normTitle(t);
      if (k.isEmpty) continue;
      exact.add(k);
      exact.add(k.replaceFirst(_article, ''));
    }
    for (final key in exact) {
      var hits = idx[key];
      if (hits == null || hits.isEmpty) continue;
      if (strict && hits.length > 1) {
        // Plusieurs versions du même film : FHD d'abord, 4K / 3D en dernier
        int rank(int h) => h < list.length ? _qualityRank('${name(list[h])} ${category?.call(list[h]) ?? ''}') : 9;
        hits = [...hits]..sort((a, b) => rank(a).compareTo(rank(b)));
      }
      // Plusieurs versions : on préfère celle avec la bonne année
      if (it.year.isNotEmpty) {
        for (final h in hits) {
          if (h < list.length && name(list[h]).contains(it.year)) return list[h];
        }
      }
      if (strict && it.year.isNotEmpty) {
        // Mode strict : jamais un titre d'une autre année (Les 4 Fantastiques 2005 ≠ 2015)
        for (final h in hits) {
          if (h < list.length && !_anyYear.hasMatch(name(list[h]))) return list[h];
        }
        continue;
      }
      if (hits.first < list.length) return list[hits.first];
    }
    // Titre sans sous-titre (« Dune : Deuxième partie » → « dune ») : seulement si l'année colle
    if (it.year.isNotEmpty) {
      for (final t in [it.title, it.original]) {
        final i = t.indexOf(':');
        if (i <= 0) continue;
        final hits = idx[normTitle(t.substring(0, i))];
        for (final h in hits ?? const <int>[]) {
          if (h < list.length && name(list[h]).contains(it.year)) return list[h];
        }
      }
    }
    return null;
  }

  static Map<String, String> _catNames = {};
  static int _catVersion = -1;
  static String _cat(String id) {
    final s = AppState.I;
    if (_catVersion != s.catalogVersion) {
      _catNames = {for (final c in s.vodCats) 'm${c.id}': c.name, for (final c in s.seriesCats) 's${c.id}': c.name};
      _catVersion = s.catalogVersion;
    }
    return _catNames[id] ?? '';
  }

  static Movie? movie(TmdbItem it, {bool strict = false}) =>
      _match(it, _movies, AppState.I.movies, (Movie m) => m.name, strict: strict, category: (Movie m) => _cat('m${m.categoryId}'));
  static Series? series(TmdbItem it, {bool strict = false}) => _match(it, _series, AppState.I.series, (Series x) => x.name,
      strict: strict, category: (Series x) => _cat('s${x.categoryId}'));
}
