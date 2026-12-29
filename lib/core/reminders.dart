import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'errors.dart';
import 'models.dart';
import 'shelves.dart';
import 'native.dart';
import 'theme.dart' show fmtHour;

/// Un programme à ne pas rater.
class Reminder {
  final int channel;
  final String channelName, title;
  final DateTime start, end;
  const Reminder(this.channel, this.channelName, this.title, this.start, this.end);

  String get key => '$channel|${start.millisecondsSinceEpoch}';
  Map<String, dynamic> toJson() => {'c': channel, 'n': channelName, 't': title, 's': start.millisecondsSinceEpoch, 'e': end.millisecondsSinceEpoch};
  static Reminder? fromJson(dynamic j) => j is! Map || asInt(j['s']) == 0
      ? null
      : Reminder(asInt(j['c']), asStr(j['n']), asStr(j['t']), DateTime.fromMillisecondsSinceEpoch(asInt(j['s'])), DateTime.fromMillisecondsSinceEpoch(asInt(j['e'])));
}

/// Rappels : un bandeau dans l'appli, et une notification du téléphone si elle est fermée.
class Reminders extends ChangeNotifier {
  Reminders._();
  static final Reminders I = Reminders._();

  static const before = Duration(minutes: 1);

  List<Reminder> list = [];
  String _scope = '';
  final _told = <String>{};
  Timer? _clock;

  /// Appelé quand c'est l'heure (bandeau posé par l'appli).
  void Function(Reminder)? onDue;

  String get _key => 'rappels|${AppState.I.scope}';

  Future<void> load() async {
    if (AppState.I.current == null || _scope == AppState.I.scope) return;
    _scope = AppState.I.scope;
    final p = await SharedPreferences.getInstance();
    try {
      list = [for (final e in jsonDecode(p.getString(_key) ?? '[]') as List) Reminder.fromJson(e)].whereType<Reminder>().toList();
    } catch (e, st) {
      list = [];
      ErrorLog.add(e, st, where: 'rappels');
    }
    _clean(DateTime.now());
    notifyListeners();
  }

  void start() {
    _clock ??= Timer.periodic(const Duration(seconds: 15), (_) => tick());
  }

  @visibleForTesting
  void stop() {
    _clock?.cancel();
    _clock = null;
  }

  void tick([DateTime? at]) {
    final now = at ?? DateTime.now();
    if (AppState.I.current != null && _scope != AppState.I.scope) load();
    for (final r in list.toList()) {
      // Trop tard de plus de 10 minutes (appli fermée à ce moment-là) : on n'en parle plus
      if (now.isBefore(r.start.subtract(before)) || now.isAfter(r.start.add(const Duration(minutes: 10)))) continue;
      if (_told.add(r.key)) onDue?.call(r);
    }
    if (_clean(now)) _save();
  }

  bool _clean(DateTime now) {
    final n = list.length;
    list.removeWhere((r) => now.isAfter(r.start.add(const Duration(minutes: 10))));
    if (list.length == n) return false;
    notifyListeners();
    return true;
  }

  bool has(int channel, DateTime start) => list.any((r) => r.channel == channel && r.start == start);

  /// Pose ou retire. Répond vrai si le rappel est maintenant posé.
  Future<bool> toggle(LiveChannel c, EpgEntry e) async {
    await load();
    final r = Reminder(c.id, LiveShelves.cleanName(c.name), e.title, e.start, e.end);
    final had = list.any((x) => x.key == r.key);
    list.removeWhere((x) => x.key == r.key);
    if (!had) {
      list.add(r);
      list.sort((a, b) => a.start.compareTo(b.start));
      unawaited(Native.notifyAt(_id(r), e.title, 'Maintenant sur ${LiveShelves.cleanName(c.name)}', e.start.subtract(before)));
    } else {
      unawaited(Native.cancelNotify(_id(r)));
    }
    await _save();
    notifyListeners();
    return !had;
  }

  Future<void> remove(Reminder r) async {
    list.removeWhere((x) => x.key == r.key);
    unawaited(Native.cancelNotify(_id(r)));
    await _save();
    notifyListeners();
  }

  static int _id(Reminder r) => (r.channel * 31 + r.start.millisecondsSinceEpoch ~/ 60000) & 0x3fffffff;

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(_key, jsonEncode([for (final r in list) r.toJson()]));

  static String when(DateTime d, [DateTime? now]) {
    final n = now ?? DateTime.now(), days = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inDays;
    const names = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
    return '${days == 0 ? 'aujourd’hui' : days == 1 ? 'demain' : names[d.weekday - 1]} à ${fmtHour(d)}';
  }
}
