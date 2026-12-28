import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'errors.dart';
import 'models.dart';
import 'quiz.dart' show QuizTitle;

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

class TmdbPerson {
  final int id;
  final String name, role, photo;
  const TmdbPerson(this.id, this.name, this.role, this.photo);
}

class TmdbActor {
  final String name, bio, born, died, place, photo;
  final List<TmdbItem> movies, series;
  const TmdbActor(this.name, this.bio, this.born, this.died, this.place, this.photo, this.movies, this.series);
}

class TmdbSaga {
  final String name, poster;
  final List<TmdbItem> parts;
  const TmdbSaga(this.name, this.poster, this.parts);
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
  static String debugKey = '';
  static String get key => debugKey.isNotEmpty ? debugKey : AppState.I.tmdbKeyCustom.isNotEmpty ? AppState.I.tmdbKeyCustom : _builtIn;
  static bool get available => key.isNotEmpty || debugTrending != null || debugGet != null;

  /// Tests : réponses inventées, par adresse.
  static Map<String, dynamic>? Function(String path, Map<String, String> q)? debugGet;

  /// Tests / captures : tendances fournies sans réseau.
  static Map<String, List<TmdbItem>>? debugTrending;

  static final Map<String, List<TmdbItem>> _mem = {};
  static void reset() {
    _mem.clear();
    _any.clear();
  }

  static List<TmdbItem> _items(Map<String, dynamic>? j) => [
        for (final r in ((j?['results'] as List?) ?? const []).whereType<Map>())
          TmdbItem(asInt(r['id']), asStr(r['title'] ?? r['name']), asStr(r['original_title'] ?? r['original_name']),
              yearOf(asStr(r['release_date'] ?? r['first_air_date']))),
      ];

  /// Plusieurs pages de titres, gardées en mémoire et sur l'appareil pendant [ttl].
  static Future<List<TmdbItem>> _list(String key, Duration ttl, String path, Map<String, String> params, int pages) async {
    if (_mem[key] != null) return _mem[key]!;
    final prefs = await SharedPreferences.getInstance();
    try {
      final j = jsonDecode(prefs.getString(key) ?? '{}') as Map<String, dynamic>;
      if (DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(asInt(j['at']))) < ttl) {
        return _mem[key] = [for (final e in j['items'] as List) TmdbItem.fromJson(Map<String, dynamic>.from(e))];
      }
    } catch (_) {}
    final items = <TmdbItem>[];
    var whole = true;
    for (var page = 1; page <= pages; page++) {
      final j = await _get(path, {'language': 'fr-FR', 'page': '$page', ...params});
      if (j == null) {
        whole = false;
        break;
      }
      final got = _items(j);
      items.addAll(got);
      if (got.length < 20) break;
    }
    // Rien reçu (pas de réseau) : on ne retient rien, on redemandera
    if (items.isEmpty) return items;
    // Réseau coupé en route : on montre ce qu'on a, sans le garder toute la journée
    if (!whole) return items;
    await prefs.setString(key, jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'items': items}));
    return _mem[key] = items;
  }

  static Future<Map<String, dynamic>?> _get(String path, [Map<String, String> q = const {}]) async {
    if (debugGet != null) return debugGet!(path, q);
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

  /// Titres proches (recommandations TMDB) d'un film ou d'une série.
  static Future<List<TmdbItem>> related(String type, int id) async {
    if (id <= 0) return const [];
    final key = 'rel.$type.$id';
    if (_mem[key] != null) return _mem[key]!;
    final items = _items(await _get('/$type/$id/recommendations', {'language': 'fr-FR'}));
    if (items.length < 12) items.addAll(_items(await _get('/$type/$id/similar', {'language': 'fr-FR'})));
    if (items.isNotEmpty) _mem[key] = items;
    return items;
  }

  static String img(dynamic p, int w) => asStr(p).isEmpty ? '' : 'https://image.tmdb.org/t/p/w$w${asStr(p)}';
  static final _any = <String, Object>{};

  /// Une réponse gardée en mémoire (les échecs seront redemandés).
  static Future<T?> _once<T extends Object>(String key, Future<T?> Function() get) async {
    final hit = _any[key];
    if (hit != null) return hit as T;
    final v = await get();
    if (v != null) {
      _any[key] = v;
      if (_any.length > 400) _any.remove(_any.keys.first);
    }
    return v;
  }

  /// Acteurs principaux, dans l'ordre du générique.
  static Future<List<TmdbPerson>> cast(String type, int id) async =>
      await _once('cast.$type.$id', () async {
        final j = await _get('/$type/$id/${type == 'tv' ? 'aggregate_credits' : 'credits'}', {'language': 'fr-FR'});
        if (j == null) return null;
        return [
          for (final p in ((j['cast'] as List?) ?? const []).whereType<Map>().take(20))
            TmdbPerson(asInt(p['id']), asStr(p['name']), asStr(p['character']).isNotEmpty ? asStr(p['character']) : _role(p['roles']), img(p['profile_path'], 185))
        ];
      }) ??
      const [];

  static String _role(dynamic roles) => roles is List && roles.isNotEmpty && roles.first is Map ? asStr((roles.first as Map)['character']) : '';

  /// Un acteur : sa vie en quelques lignes et tout ce qu'il a tourné, le plus connu d'abord.
  static Future<TmdbActor?> person(int id) => _once('person.$id', () async {
        final j = await _get('/person/$id', {'language': 'fr-FR', 'append_to_response': 'combined_credits'});
        if (j == null) return null;
        final credits = j['combined_credits'] is Map ? ((j['combined_credits'] as Map)['cast'] as List?) ?? const [] : const [];
        final seen = <String>{};
        final all = credits.whereType<Map>().where((c) => seen.add('${c['media_type']}${c['id']}')).toList()
          ..sort((a, b) => ((b['vote_count'] as num?) ?? 0).compareTo((a['vote_count'] as num?) ?? 0));
        // Émissions où il est seulement invité : jamais dans sa filmographie
        final self = RegExp(r'self|lui-m[eê]me|elle-m[eê]me', caseSensitive: false);
        List<TmdbItem> of(String t) => _items({
              'results': [for (final c in all) if (c['media_type'] == t && !self.hasMatch(asStr(c['character']))) c]
            });
        return TmdbActor(asStr(j['name']), asStr(j['biography']), asStr(j['birthday']), asStr(j['deathday']), asStr(j['place_of_birth']), img(j['profile_path'], 500), of('movie'), of('tv'));
      });

  /// Saga d'un film (0 : aucune).
  static Future<int> collectionOf(int movie) async {
    if (movie <= 0) return 0;
    return await _once('coll.$movie', () async {
          final j = await _get('/movie/$movie', {'language': 'fr-FR'});
          if (j == null) return null;
          return j['belongs_to_collection'] is Map ? asInt((j['belongs_to_collection'] as Map)['id']) : 0;
        }) ??
        0;
  }

  static String _sagaName(String s) => s.replaceAll(RegExp(r'\s*[-–:(]?\s*(saga|collection)\s*\)?$', caseSensitive: false), '').trim();

  static Future<int?> findCollection(String name) async {
    final j = await _get('/search/collection', {'query': name.replaceAll('’', "'"), 'language': 'fr-FR'});
    final r = ((j?['results'] as List?) ?? const []).whereType<Map>().toList();
    if (r.isEmpty) return null;
    // Le nom qui commence vraiment par celui demandé, sinon le premier trouvé
    final n = fold(name.replaceAll('’', "'")).toLowerCase();
    final starts = r.where((c) => fold(asStr(c['name'])).startsWith(n));
    final m = starts.where((c) => fold(_sagaName(asStr(c['name']))) == n).firstOrNull ?? starts.firstOrNull ?? r.first;
    return asInt(m['id']);
  }

  /// Films déjà sortis d'une saga, dans l'ordre.
  static Future<TmdbSaga?> collection(int id) => _once('saga.$id', () async {
        final j = await _get('/collection/$id', {'language': 'fr-FR'});
        if (j == null) return null;
        final today = DateTime.now().toIso8601String().substring(0, 10);
        final parts = ((j['parts'] as List?) ?? const []).whereType<Map>().where((p) => asStr(p['release_date']).isNotEmpty && asStr(p['release_date']).compareTo(today) <= 0).toList()
          ..sort((a, b) => asStr(a['release_date']).compareTo(asStr(b['release_date'])));
        return TmdbSaga(_sagaName(asStr(j['name'])), img(j['poster_path'], 342), _items({'results': parts}));
      });

  /// Résumés en français des épisodes d'une saison : (résumé de la saison, numéro -> (titre, résumé)).
  static Future<(String, Map<int, (String, String)>)?> season(int tv, int n) => _once('season.$tv.$n', () async {
        final j = await _get('/tv/$tv/season/$n', {'language': 'fr-FR'});
        if (j == null) return null;
        return (
          asStr(j['overview']),
          {
            for (final e in ((j['episodes'] as List?) ?? const []).whereType<Map>()) asInt(e['episode_number']): (asStr(e['name']), asStr(e['overview'])),
          }
        );
      });

  /// Prochain épisode annoncé d'une série : (saison, numéro, date de diffusion).
  static Future<(int, int, String)?> nextEpisode(int tv) async {
    final j = await _get('/tv/$tv', {'language': 'fr-FR'}), n = j?['next_episode_to_air'];
    return n is Map && asStr(n['air_date']).isNotEmpty ? (asInt(n['season_number']), asInt(n['episode_number']), asStr(n['air_date'])) : null;
  }

  /// Titres très connus, avec image et résumé (pour le quiz).
  static Future<List<QuizTitle>> famous(String type, int page, {bool kids = false}) async =>
      await _once('famous.$type.$page.$kids', () async {
        final j = await _get('/discover/$type', {'language': 'fr-FR', 'sort_by': 'vote_count.desc', 'page': '$page', 'include_adult': 'false', if (kids) 'with_genres': type == 'movie' ? '16|10751' : '16|10762'});
        if (j == null) return null;
        return [
          for (final r in ((j['results'] as List?) ?? const []).whereType<Map>())
            QuizTitle(asInt(r['id']), asStr(r['title'] ?? r['name']), yearOf(asStr(r['release_date'] ?? r['first_air_date'])), asStr(r['overview']), img(r['backdrop_path'], 1280), movie: type == 'movie')
        ];
      }) ??
      const [];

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
    if (out.isEmpty) return out; // pas de réseau : on redemandera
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

  static const _day = Duration(hours: 24);

  /// Découverte TMDB libre (ex. animés : genre 16 + langue japonaise).
  static Future<List<TmdbItem>> discover(String type, Map<String, String> params, {int pages = 3}) => _list(
      'tmdb.disc.$type.${params.entries.map((e) => '${e.key}=${e.value}').join('&')}',
      _day, '/discover/$type', {'sort_by': 'popularity.desc', ...params}, pages);

  /// Titres populaires d'une plateforme en France (Netflix, Disney+…).
  static Future<List<TmdbItem>> provider(String type, int providerId) => _list('tmdb.prov.$type.$providerId', _day, '/discover/$type',
      {'sort_by': 'popularity.desc', 'watch_region': 'FR', 'with_watch_providers': '$providerId'}, 5);

  /// Titres les plus regardés de la semaine (« movie » ou « tv »).
  static Future<List<TmdbItem>> trending(String type) async =>
      debugTrending?[type] ?? await _list('tmdb.trend.$type', const Duration(hours: 6), '/trending/$type/week', const {}, 3);

  /// Identifiant TMDB d'après le nom (quand le serveur ne le donne pas).
  static Future<int?> _find(String type, String name, String year, String yearKey) async {
    final q = cleanTitle(name);
    if (q.isEmpty) return null;
    return _items(await _get('/search/$type', {'query': q, 'language': 'fr-FR', if (year.length == 4) yearKey: year})).firstOrNull?.id;
  }

  static Future<int?> findTv(String name, String year) => _find('tv', name, year, 'first_air_date_year');
  static Future<int?> findMovie(String name, String year) => _find('movie', name, year, 'year');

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
    return TmdbMovie(asStr(m['title']), yearOf(asStr(m['release_date'])), img(m['poster_path'], 500), img(m['backdrop_path'], 1280),
        asStr(m['overview']));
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
  var s = fold(raw).replaceFirst(_prefix, ' ');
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

// « vision » et « web » seuls peuvent faire partie d'un vrai titre
final _techEnd = RegExp('(?:${_junk.pattern.replaceFirst('dolby|vision', r'dolby\s+vision').replaceFirst('|web|', '|')}|\\b(?:fr|3d|10bits?|hdr10\\+|atmos)\\b)[+\\s]*\$', caseSensitive: false);
final _techBrackets = RegExp(r'[\(\[\{]([^\)\]\}]*)[\)\]\}]');

/// Titre à afficher en grand : le nom du film sans les étiquettes du serveur.
/// « |IMAX UHD| Aquaman (2018) » → « Aquaman », « Harry Potter (MULTI) FHD » → « Harry Potter ».
/// Une année ou un mot qui fait partie du titre reste (« Blade Runner 2049 », « 1917 »).
String showTitle(String raw) {
  var s = raw.replaceFirst(_prefix, '');
  bool tech(String t) => t.replaceAll(_techEnd, '').replaceAll(_year, '').replaceAll(RegExp(r'[\s/+.,-]|\b(fr|en|pt|es|it|de)\b', caseSensitive: false), '').isEmpty;
  s = s.replaceAllMapped(_techBrackets, (m) {
    var inside = m[1]!;
    for (var i = 0; i < 6; i++) {
      inside = inside.replaceFirst(_techEnd, '').trim();
    }
    return tech(inside) ? ' ' : m[0]!;
  }).trim();
  for (var i = 0; i < 8; i++) {
    final cut = s.replaceFirst(_techEnd, '').trim();
    // « HDR 2026 » : l'année derrière une étiquette part avec elle
    final year = RegExp(r'^(.*\S)\s+(19|20)\d{2}$').firstMatch(cut);
    final next = year != null && _techEnd.hasMatch(year[1]!) ? year[1]! : cut;
    if (next == s || next.isEmpty) break;
    s = next;
  }
  s = s.replaceAll(RegExp(r'\s+'), ' ').replaceFirst(RegExp(r'[\s\-–|:]+$'), '').trim();
  return s.isEmpty ? raw.trim() : s;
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
  static List<Movie> _movieList = const [];
  static List<Series> _seriesList = const [];
  static Future<void>? _building;

  static Future<void> ensure() {
    final s = AppState.I;
    if (_version == s.catalogVersion) return Future.value();
    final pending = _building;
    if (pending != null) return pending;
    final f = () async {
      final v = s.catalogVersion;
      // Mêmes listes pour l'index et la recherche : un catalogue rafraîchi entre-temps donnait
      // brièvement les mauvais titres
      final ml = s.movies, sl = s.series;
      final mNames = [for (final m in ml) m.name];
      final sNames = [for (final x in sl) x.name];
      // Petits catalogues : tout de suite ; gros catalogues : en arrière-plan (pas de saccade)
      final small = mNames.length + sNames.length < 4000;
      final mi = small ? _buildIndex(mNames) : await compute(_buildIndex, mNames);
      final si = small ? _buildIndex(sNames) : await compute(_buildIndex, sNames);
      _movies = mi;
      _series = si;
      _movieList = ml;
      _seriesList = sl;
      _version = v;
    }();
    _building = f;
    f.whenComplete(() {
      if (identical(_building, f)) _building = null;
    });
    return f;
  }

  /// Rend la main à l'affichage toutes les 20 recherches : des centaines d'un bloc figeaient l'accueil au démarrage.
  static Future<void> breathe(int i) async {
    if (i % 20 == 19 && _movieList.length + _seriesList.length > 4000) await Future<void>.delayed(const Duration(milliseconds: 1));
  }

  static final _article = RegExp(r'^(the|le|la|les|l|un|une) ');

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
          if (h < list.length && !_year.hasMatch(name(list[h]))) return list[h];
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
      _match(it, _movies, _movieList, (Movie m) => m.name, strict: strict, category: (Movie m) => _cat('m${m.categoryId}'));
  static Series? series(TmdbItem it, {bool strict = false}) => _match(it, _series, _seriesList, (Series x) => x.name,
      strict: strict, category: (Series x) => _cat('s${x.categoryId}'));
}
