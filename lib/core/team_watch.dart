import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'epg_cache.dart';
import 'fluidity.dart';
import 'matches.dart';
import 'models.dart';
import 'native.dart';
import 'reminders.dart';
import 'sports.dart';
import 'teams.dart';

/// Les matchs du jour de ses équipes : lus en fond dans le guide, pour l'accueil et les rappels.
class TeamWatch extends ChangeNotifier {
  TeamWatch._();
  static final TeamWatch I = TeamWatch._();

  List<Fixture> today = const [];
  Timer? _clock;
  DateTime _read = DateTime(2000);
  String _for = '';
  bool _busy = false;

  static bool get remind => AppState.I.optInt('teamRemind#${AppState.I.profile.id}', 0) == 1;
  static Future<void> setRemind(bool v) => AppState.I.setOpt('teamRemind#${AppState.I.profile.id}', v ? 1 : 0);

  /// Chaînes lues : les paquets de sport, français et portugais d'abord, puis les généralistes.
  static List<LiveChannel> channels(AppState s) {
    final out = <int, LiveChannel>{};
    final general = RegExp(r'\b(tf1|france ?[2345]|m6|w9|tmc|c8|canal ?\+|6ter|rtp ?1|rtp ?2|sic|tvi)\b', caseSensitive: false);
    for (final p in Sports.packs(s)) {
      for (final c in p.channels) {
        out[c.id] = c;
      }
      if (out.length > 110) break;
    }
    for (final c in s.channels.where((c) => general.hasMatch(c.name)).take(30)) {
      out[c.id] = c;
    }
    return out.values.take(140).toList();
  }

  /// La journée va jusqu'à 4 h du matin : les matchs d'Amérique du soir.
  static DateTime endOfDay(DateTime now) => DateTime(now.year, now.month, now.day + (now.hour < 4 ? 0 : 1), 4);

  static List<Fixture> read(List<LiveChannel> from, {DateTime? at}) {
    final now = at ?? DateTime.now();
    return Matches.group([
      for (final c in from)
        for (final e in EpgCache.day.peek(c.id) ?? const <EpgEntry>[]) (c, e)
    ], from: now, to: endOfDay(now), follow: Teams.followed);
  }

  void start() {
    _clock ??= Timer.periodic(const Duration(seconds: 20), (_) => tick());
  }

  @visibleForTesting
  void stop() {
    _clock?.cancel();
    _clock = null;
  }

  String _mine() {
    final s = AppState.I;
    return '${s.scope}|${([for (final f in s.favorites) if (f.startsWith('team:')) f]..sort()).join(',')}';
  }

  /// Toutes les demi-heures, ou dès qu'une équipe change. Jamais pendant un film.
  Future<void> tick() async {
    final s = AppState.I;
    if (_busy || s.current == null || !s.profileChosen || !s.hasCatalog) return;
    final mine = _mine();
    if (!Teams.any) {
      _for = mine;
      return _set(const []);
    }
    final now = DateTime.now();
    if (mine == _for && now.difference(_read) < const Duration(minutes: 30)) {
      return _set([for (final f in today) if (f.end.isAfter(now)) f]);
    }
    if (Fluidity.busy > 0 || Native.playing) return;
    _busy = true;
    try {
      final from = channels(s), sports = Sports.ready;
      if (from.isEmpty) return;
      for (final c in from.reversed) {
        EpgCache.day.listen(c.id);
      }
      for (var i = 0; i < 90 && from.any((c) => EpgCache.day.peek(c.id) == null); i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (_mine() != mine) return;
      }
      if (Sports.ready != sports) return; // les chaînes de sport viennent d'arriver : on relit au prochain tour
      _for = mine;
      _read = DateTime.now();
      final f = Teams.followed;
      _set([for (final x in read(from)) if (Teams.wants(x, f)) x]);
      if (remind) await _remind();
    } finally {
      _busy = false;
    }
  }

  void _set(List<Fixture> l) {
    if (listEquals([for (final f in l) '${f.title}${f.start}${f.on.length}'], [for (final f in today) '${f.title}${f.start}${f.on.length}'])) return;
    today = l;
    notifyListeners();
  }

  /// Un rappel par match, une seule fois : celui qu'on enlève ne revient pas.
  Future<void> _remind() async {
    final p = await SharedPreferences.getInstance(), key = 'teamTold|${AppState.I.scope}', now = DateTime.now();
    final told = {...?p.getStringList(key)};
    var changed = false;
    for (final f in today) {
      final id = '${f.start.year}-${f.start.month}-${f.start.day}|${f.title}';
      if (f.start.difference(now) < const Duration(minutes: 3) || told.contains(id)) continue;
      told.add(id);
      changed = true;
      final (c, e) = f.on.first;
      if (!f.on.any((x) => Reminders.I.has(x.$1.id, x.$2.start))) await Reminders.I.toggle(c, e);
    }
    if (changed) await p.setStringList(key, told.toList().reversed.take(60).toList().reversed.toList());
  }

  /// Rappels tout de suite quand on vient de les demander.
  Future<void> remindNow() async => remind ? _remind() : null;
}
