import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'errors.dart';
import 'models.dart';
import 'native.dart';
import 'segments.dart';
import 'tmdb.dart' show Tmdb, showTitle;

/// Prochain épisode des séries suivies : une notification le jour de sa sortie, même appli fermée.
class AirDates {
  static bool _busy = false;

  /// Séries suivies : dans une liste, aimées, ou regardées ces trois derniers mois.
  static List<Series> followed([DateTime? now]) {
    final s = AppState.I, since = (now ?? DateTime.now()).subtract(const Duration(days: 90)).millisecondsSinceEpoch;
    final last = <int, int>{};
    for (final p in s.progress.values) {
      if (p['type'] != 'episode' || asInt(p['at']) < since) continue;
      final id = asInt(p['seriesId']);
      if (asInt(p['at']) > (last[id] ?? 0)) last[id] = asInt(p['at']);
    }
    for (final k in [...s.favorites, for (final t in s.tastes.entries) if (t.value > 0) t.key]) {
      if (k.startsWith('series:')) last.putIfAbsent(int.tryParse(k.substring(7)) ?? 0, () => 1);
    }
    final l = last.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return l.map((e) => s.seriesById[e.key]).whereType<Series>().take(25).toList();
  }

  /// 19 h le jour de sortie ; déjà passé : rien.
  static DateTime? moment(String airDate, [DateTime? now]) {
    final d = DateTime.tryParse(airDate);
    if (d == null) return null;
    final t = DateTime(d.year, d.month, d.day, 19);
    return t.isAfter(now ?? DateTime.now()) ? t : null;
  }

  /// Une fois par jour au plus.
  static Future<void> refresh() async {
    final s = AppState.I;
    if (_busy || !Native.canNotify || !Tmdb.available || !s.episodeAlerts || s.seriesById.isEmpty) return;
    _busy = true;
    try {
      final p = await SharedPreferences.getInstance(), k = 'sorties|${s.scope}', today = DateTime.now().toIso8601String().substring(0, 10);
      Map<String, dynamic> j = {};
      try {
        j = Map<String, dynamic>.from(jsonDecode(p.getString(k) ?? '{}') as Map);
      } catch (_) {}
      if (j['jour'] == today) return;
      final old = {for (final i in j['ids'] is List ? j['ids'] as List : const []) asInt(i)}, now = <int>{};
      for (final x in followed()) {
        final id = await Segments.tmdbFor(x) ?? 0;
        final e = id == 0 ? null : await Tmdb.nextEpisode(id);
        final t = e == null ? null : moment(e.$3);
        if (t == null) continue;
        final n = 0x20000000 | x.id & 0xfffffff;
        if (await Native.notifyAt(n, showTitle(x.name), 'Saison ${e!.$1}, épisode ${e.$2} : il sort aujourd’hui', t)) now.add(n);
      }
      for (final n in old.difference(now)) {
        await Native.cancelNotify(n);
      }
      await p.setString(k, jsonEncode({'jour': today, 'ids': now.toList()}));
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'sorties d’épisodes');
    } finally {
      _busy = false;
    }
  }

  /// Séries suivies qui viennent de recevoir un épisode sur le serveur, chacune annoncée une seule fois.
  static Future<List<Series>> fresh() async {
    final s = AppState.I;
    if (!s.episodeAlerts) return const [];
    final p = await SharedPreferences.getInstance(), k = 'annonces|${s.scope}';
    final told = (p.getStringList(k) ?? []).toSet(), out = <Series>[];
    for (final x in followed()) {
      if (s.hasNewEpisodes(x) && told.add('${x.id}|${x.lastModified}')) out.add(x);
    }
    if (out.isNotEmpty) await p.setStringList(k, told.toList().reversed.take(120).toList());
    return out;
  }
}
