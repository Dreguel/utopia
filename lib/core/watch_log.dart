import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'errors.dart';
import 'genre_tags.dart';
import 'models.dart';
import 'tmdb.dart' show showTitle;

/// Ce qui est vraiment regardé, seconde par seconde, pour « Ton année UTOPIA ». Reste sur l'appareil.
/// Une année = un petit résumé : secondes par jour, par heure et par titre, titres finis.
class WatchLog {
  WatchLog._();
  static final WatchLog I = WatchLog._();

  static const maxTitles = 600;

  String? _key;
  Map<String, dynamic> _data = {};
  DateTime _savedAt = DateTime.now();

  static String keyOf(int year) => 'watch.$year|${AppState.I.scope}';

  Future<Map<String, dynamic>> _open(int year) async {
    final k = keyOf(year);
    if (_key == k) return _data;
    await flush();
    final prefs = await SharedPreferences.getInstance();
    final data = _decode(prefs.getString(k));
    // Deux ouvertures en même temps : la première arrivée compte
    if (_key == k) return _data;
    _key = k;
    return _data = data;
  }

  static Map<String, dynamic> _decode(String? raw) {
    Map<String, dynamic> j = {};
    try {
      if (raw != null) j = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (e) {
      ErrorLog.add(e, null, where: 'année');
    }
    Map<String, dynamic> map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : {};
    return {
      'from': asInt(j['from']) == 0 ? DateTime.now().millisecondsSinceEpoch : asInt(j['from']),
      'd': map(j['d']),
      'h': map(j['h']),
      't': map(j['t']),
      'f': map(j['f']),
    };
  }

  /// Un épisode compte pour sa série.
  static String groupOf(String key, Map<String, dynamic> meta) =>
      meta['type'] == 'episode' ? 'series:${asInt(meta['seriesId'])}' : key;

  static String _day(DateTime d) => '${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  /// [seconds] de plus passées devant ce titre.
  Future<void> watched(String key, String title, String image, Map<String, dynamic> meta, int seconds, {DateTime? now}) async {
    if (seconds <= 0 || AppState.I.current == null) return;
    final at = now ?? DateTime.now();
    final d = await _open(at.year);
    void add(Map m, String k, int v) => m[k] = asInt(m[k]) + v;
    add(d['d'] as Map, _day(at), seconds);
    add(d['h'] as Map, '${at.weekday}-${at.hour}', seconds);
    final titles = d['t'] as Map, g = groupOf(key, meta);
    final t = Map<String, dynamic>.from(titles[g] as Map? ?? {});
    titles[g] = {
      'n': title,
      'i': asStr(meta['poster']).isNotEmpty ? asStr(meta['poster']) : image,
      's': asInt(t['s']) + seconds,
    };
    if (titles.length > maxTitles) {
      final least = titles.keys.reduce((a, b) => asInt(titles[a]['s']) <= asInt(titles[b]['s']) ? a : b);
      titles.remove(least);
    }
    if (DateTime.now().difference(_savedAt).inSeconds >= 45) await flush();
  }

  /// Film ou épisode regardé jusqu'au bout (compté une fois par jour au plus).
  Future<void> finished(String key, Map<String, dynamic> meta, {DateTime? now}) async {
    if (AppState.I.current == null) return;
    final at = now ?? DateTime.now();
    final d = await _open(at.year);
    (d['f'] as Map)[key] = [_day(at), groupOf(key, meta)];
    await flush();
  }

  Future<void> flush() async {
    _savedAt = DateTime.now();
    final k = _key;
    if (k == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(k, jsonEncode(_data));
  }

  /// Relu depuis l'appareil (profil supprimé, sauvegarde restaurée, synchronisation).
  void forget() {
    _key = null;
    _data = {};
  }

  /// Secondes regardées aujourd'hui par ce profil, autres appareils reliés compris.
  Future<int> today([DateTime? now]) async {
    final at = now ?? DateTime.now(), prefs = await SharedPreferences.getInstance();
    final d = await _open(at.year);
    var n = asInt((d['d'] as Map)[_day(at)]);
    try {
      for (final dev in (jsonDecode(prefs.getString('watchx|${AppState.I.scope}') ?? '{}') as Map).values) {
        n += asInt((((dev as Map)['${at.year}'] as Map?)?['d'] as Map?)?[_day(at)]);
      }
    } catch (_) {}
    return n;
  }

  /// Ce que cet appareil a compté, par année (pour la synchro : chacun n'envoie que le sien).
  Future<Map<String, dynamic>> raw() async {
    await flush();
    final prefs = await SharedPreferences.getInstance(), now = DateTime.now().year, out = <String, dynamic>{};
    for (final y in [now - 1, now]) {
      final t = prefs.getString(keyOf(y));
      if (t != null) out['$y'] = jsonDecode(t);
    }
    return out;
  }

  /// Ajoute ce qui a été regardé sur les autres appareils reliés.
  static void _addOthers(Map<String, dynamic> d, String? others, int year) {
    if (others == null) return;
    try {
      for (final dev in (jsonDecode(others) as Map).values) {
        final y = (dev as Map)['$year'];
        if (y is! Map) continue;
        final o = _decode(jsonEncode(y));
        if (asInt(o['from']) < asInt(d['from'])) d['from'] = o['from'];
        for (final part in const ['d', 'h']) {
          (o[part] as Map).forEach((k, v) => (d[part] as Map)[k] = asInt((d[part] as Map)[k]) + asInt(v));
        }
        (o['t'] as Map).forEach((k, v) {
          final mine = (d['t'] as Map)[k];
          (d['t'] as Map)[k] = {...(v as Map), 's': asInt(v['s']) + (mine is Map ? asInt(mine['s']) : 0)};
        });
        (o['f'] as Map).forEach((k, v) => (d['f'] as Map).putIfAbsent(k, () => v));
      }
    } catch (e) {
      ErrorLog.add(e, null, where: 'année, autres appareils');
    }
  }

  Future<YearStats> year(int year) async {
    await flush();
    final prefs = await SharedPreferences.getInstance();
    final d = _decode(prefs.getString(keyOf(year)));
    if (prefs.getString(keyOf(year)) == null) d['from'] = 1 << 52; // jamais suivi : tout vient de l'historique
    _addOthers(d, prefs.getString('watchx|${AppState.I.scope}'), year);
    return YearStats.build(year, d, AppState.I.progress);
  }
}

class YearTitle {
  final String key, title, image;
  final int seconds;
  const YearTitle(this.key, this.title, this.image, this.seconds);
}

class YearStats {
  final int year, seconds, days;
  final List<YearTitle> movies, series, channels;
  final int moviesDone, episodesDone;
  final List<(String, int)> genres; // genre, secondes
  final (DateTime, int)? bestDay; // le jour le plus long, en secondes
  final (DateTime, String, int)? marathon; // le plus d'épisodes d'une même série en un jour
  final int? hour, weekday; // moment préféré

  const YearStats({
    required this.year,
    required this.seconds,
    required this.days,
    required this.movies,
    required this.series,
    required this.channels,
    required this.moviesDone,
    required this.episodesDone,
    required this.genres,
    this.bestDay,
    this.marathon,
    this.hour,
    this.weekday,
  });

  /// Assez regardé pour en faire un résumé.
  bool get enough => seconds >= 3600 && (movies.isNotEmpty || series.isNotEmpty);

  /// Réunit le suivi exact et, pour ce qui date d'avant, l'historique de lecture.
  static YearStats build(int year, Map<String, dynamic> log, Map<String, Map<String, dynamic>> progress) {
    final from = asInt(log['from']);
    final perDay = <String, int>{}, slots = <String, int>{}, secs = <String, int>{};
    final names = <String, (String, String)>{};
    final done = <String, (String, String)>{}; // clé -> jour, groupe
    (log['d'] as Map).forEach((k, v) => perDay['$k'] = asInt(v));
    (log['h'] as Map).forEach((k, v) => slots['$k'] = asInt(v));
    (log['t'] as Map).forEach((k, v) {
      secs['$k'] = asInt(v['s']);
      names['$k'] = (asStr(v['n']), asStr(v['i']));
    });
    (log['f'] as Map).forEach((k, v) {
      if (v is List && v.length > 1) done['$k'] = ('${v[0]}', '${v[1]}');
    });
    for (final e in progress.entries) {
      final p = e.value, at = DateTime.fromMillisecondsSinceEpoch(asInt(p['at']));
      final type = p['type'];
      if (type != 'movie' && type != 'episode' && type != 'drive') continue;
      if (at.year != year || at.millisecondsSinceEpoch >= from || done.containsKey(e.key)) continue;
      final fini = p['done'] == true;
      final s = fini ? asInt(p['dur']) : asInt(p['pos']);
      if (s < 60 || s > 6 * 3600) continue; // « marqué vu » à la main : pas de durée connue
      final g = WatchLog.groupOf(e.key, p), day = WatchLog._day(at);
      perDay[day] = (perDay[day] ?? 0) + s;
      slots['${at.weekday}-${at.hour}'] = (slots['${at.weekday}-${at.hour}'] ?? 0) + s;
      secs[g] = (secs[g] ?? 0) + s;
      names.putIfAbsent(g, () => (asStr(p['title']), asStr(p['poster']).isNotEmpty ? asStr(p['poster']) : asStr(p['image'])));
      if (fini) done[e.key] = (day, g);
    }
    List<YearTitle> top(bool Function(String) want) => topBy(
        [
          for (final e in secs.entries)
            if (want(e.key)) YearTitle(e.key, showTitle(names[e.key]?.$1 ?? ''), names[e.key]?.$2 ?? '', e.value)
        ],
        10,
        (t) => t.seconds);
    DateTime date(String d) => DateTime(year, int.parse(d.substring(0, 2)), int.parse(d.substring(2, 4)));
    final genres = <String, int>{};
    secs.forEach((k, v) {
      for (final g in GenreTags.ofKey(k).take(2)) {
        genres[g] = (genres[g] ?? 0) + v;
      }
    });
    final binge = <(String, String), int>{};
    for (final v in done.values) {
      if (v.$2.startsWith('series:')) binge[v] = (binge[v] ?? 0) + 1;
    }
    final m = binge.entries.isEmpty ? null : binge.entries.reduce((a, b) => b.value > a.value ? b : a);
    final best = perDay.entries.isEmpty ? null : perDay.entries.reduce((a, b) => b.value > a.value ? b : a);
    int? most(int part) {
      final sum = <int, int>{};
      slots.forEach((k, v) {
        final i = int.tryParse(k.split('-')[part]) ?? 0;
        sum[i] = (sum[i] ?? 0) + v;
      });
      return sum.isEmpty ? null : sum.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    }

    return YearStats(
      year: year,
      seconds: perDay.values.fold(0, (a, b) => a + b),
      days: perDay.values.where((v) => v >= 300).length,
      movies: top((k) => k.startsWith('movie:') || k.startsWith('drive:')),
      series: top((k) => k.startsWith('series:')),
      channels: top((k) => k.startsWith('live:')),
      moviesDone: done.keys.where((k) => k.startsWith('movie:') || k.startsWith('drive:')).length,
      episodesDone: done.keys.where((k) => k.startsWith('ep:')).length,
      genres: topBy([for (final e in genres.entries) (e.key, e.value)], 5, (e) => e.$2),
      bestDay: best == null || best.value < 1800 ? null : (date(best.key), math.min(best.value, 86400)),
      marathon: m == null || m.value < 3 ? null : (date(m.key.$1), showTitle(names[m.key.$2]?.$1 ?? ''), m.value),
      weekday: most(0),
      hour: most(1),
    );
  }
}
