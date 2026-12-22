import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'models.dart';
import 'tmdb.dart';

/// Un passage à sauter (intro, récap, générique de fin).
class Segment {
  final String kind; // intro | recap | credits
  final Duration start;
  final Duration? end; // null = jusqu'à la fin
  final bool learned; // appris de l'utilisateur (pas de la base communautaire)
  const Segment(this.kind, this.start, this.end, {this.learned = false});

  bool contains(Duration pos, Duration dur) {
    final e = end ?? dur;
    return pos >= start && pos < e - const Duration(seconds: 2);
  }

  String get label => switch (kind) { 'recap' => 'Passer le récap', 'credits' => 'Générique', _ => "Passer l'intro" };
}

/// Timings des épisodes :
/// 1) base communautaire TheIntroDB (gratuite, par identifiant TMDB + saison + épisode) ;
/// 2) sinon, ce que l'appli a appris quand tu as sauté l'intro toi-même sur un autre épisode.
class Segments {
  static const _api = 'https://api.theintrodb.org/v4/media';

  /// Tests : pas de réseau.
  static bool offline = false;

  static final Map<String, List<Segment>> _mem = {};

  static List<Segment> _parse(Map<String, dynamic> j) {
    final out = <Segment>[];
    for (final kind in ['intro', 'recap', 'credits']) {
      final list = j[kind];
      if (list is! List || list.isEmpty || list.first is! Map) continue;
      final m = list.first as Map;
      final s = asInt(m['start_ms']);
      final e = m['end_ms'] == null ? null : asInt(m['end_ms']);
      if (e != null && e <= s) continue;
      out.add(Segment(kind, Duration(milliseconds: s), e == null ? null : Duration(milliseconds: e)));
    }
    return out;
  }

  /// Identifiant TMDB d'une série : donné par le serveur, sinon cherché par nom (gardé en mémoire).
  static Future<int?> tmdbFor(Series s, {int infoTmdb = 0}) async {
    if (s.tmdb > 0) return s.tmdb;
    if (infoTmdb > 0) return infoTmdb;
    final prefs = await SharedPreferences.getInstance();
    final k = 'tmdb.series.${s.id}';
    final cached = prefs.getInt(k);
    if (cached != null) return cached > 0 ? cached : null;
    if (!Tmdb.available || offline) return null;
    final id = await Tmdb.findTv(s.name, s.year);
    await prefs.setInt(k, id ?? 0);
    return id;
  }

  static Future<List<Segment>> forEpisode({
    required Series series,
    required int season,
    required int episode,
    int infoTmdb = 0,
    Duration? duration,
  }) async {
    final out = <Segment>[];
    final tmdb = offline ? null : await tmdbFor(series, infoTmdb: infoTmdb);
    if (tmdb != null) out.addAll(await _fetch(tmdb, season, episode, duration));
    // Épisode très court : pas d'intro à deviner (elle ferait sauter la moitié de l'épisode)
    final short = duration != null && duration < AppState.shortEpisode;
    if (!short && !out.any((x) => x.kind == 'intro')) {
      final l = await learned(series.id);
      if (l != null) out.add(l);
    }
    return out;
  }

  static Future<List<Segment>> _fetch(int tmdb, int season, int episode, Duration? duration) async {
    final key = '$tmdb.$season.$episode';
    if (_mem[key] != null) return _mem[key]!;
    final prefs = await SharedPreferences.getInstance();
    final ck = 'skip.$key';
    try {
      final raw = prefs.getString(ck);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        final at = DateTime.fromMillisecondsSinceEpoch(asInt(j['at']));
        final found = j['data'] is Map && _parse(Map<String, dynamic>.from(j['data'])).isNotEmpty;
        // Trouvé : gardé 30 jours. Rien trouvé : on redemande après 2 jours (la base grandit)
        if (DateTime.now().difference(at) < Duration(days: found ? 30 : 2)) {
          return _mem[key] = found ? _parse(Map<String, dynamic>.from(j['data'])) : [];
        }
      }
    } catch (_) {}
    var result = <Segment>[];
    Map<String, dynamic>? data;
    try {
      final uri = Uri.parse(_api).replace(queryParameters: {
        'tmdb_id': '$tmdb',
        'season': '$season',
        'episode': '$episode',
        if (duration != null && duration > Duration.zero) 'duration_ms': '${duration.inMilliseconds}',
      });
      final r = await http.get(uri, headers: {'User-Agent': 'UTOPIA/1.0', 'Accept': 'application/json'}).timeout(
          const Duration(seconds: 8));
      if (r.statusCode == 200) {
        final j = jsonDecode(utf8.decode(r.bodyBytes));
        if (j is Map<String, dynamic>) {
          data = j;
          result = _parse(j);
        }
      } else if (r.statusCode != 404) {
        return []; // erreur passagère : on ne garde rien en cache
      }
    } catch (_) {
      return [];
    }
    await prefs.setString(ck, jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'data': data}));
    return _mem[key] = result;
  }

  // ---------- Apprentissage ----------
  static Future<Segment?> learned(int seriesId) async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString('skip.learn.$seriesId');
    if (v == null) return null;
    final p = v.split(',');
    if (p.length != 2) return null;
    final s = int.tryParse(p[0]) ?? 0, e = int.tryParse(p[1]) ?? 0;
    if (e <= s) return null;
    return Segment('intro', Duration(milliseconds: s), Duration(milliseconds: e), learned: true);
  }

  /// L'utilisateur a sauté de [from] à [to] au début d'un épisode : c'est sûrement l'intro.
  static Future<void> learn(int seriesId, Duration from, Duration to) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('skip.learn.$seriesId', '${from.inMilliseconds},${to.inMilliseconds}');
  }
}
