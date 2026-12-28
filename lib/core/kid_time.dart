import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'models.dart';
import 'watch_log.dart';

/// Temps d'écran d'un profil enfant : tant de minutes par jour, et plus rien après une certaine heure.
class KidTime {
  static const limits = {0: 'Sans limite', 30: '30 minutes', 45: '45 minutes', 60: '1 heure', 90: '1 h 30', 120: '2 heures', 180: '3 heures'};
  static const nights = {0: 'Pas d’heure limite', 1110: '18:30', 1140: '19:00', 1170: '19:30', 1200: '20:00', 1230: '20:30', 1260: '21:00', 1290: '21:30', 1320: '22:00'};
  static const morning = 6 * 60;

  static int limit(String pid) => AppState.I.optInt('kidLimit#$pid', 0);
  static int night(String pid) => AppState.I.optInt('kidNight#$pid', 0);
  static bool get on => AppState.I.profile.kids && (limit(AppState.I.profile.id) > 0 || night(AppState.I.profile.id) > 0);

  static String _day(DateTime d) => '${d.year}-${d.month}-${d.day}';

  /// Rallonge donnée par un adulte, pour aujourd'hui.
  static Future<void> extend(int minutes, {DateTime? now}) async {
    final d = now ?? DateTime.now(), pid = AppState.I.profile.id, p = await SharedPreferences.getInstance();
    await p.setString('kidBonus#$pid', '${_day(d)}|${_bonus(p, pid, d) + minutes}|${d.add(Duration(minutes: minutes)).millisecondsSinceEpoch}');
  }

  static int _bonus(SharedPreferences p, String pid, DateTime d) {
    final b = (p.getString('kidBonus#$pid') ?? '').split('|');
    return b.length > 1 && b[0] == _day(d) ? int.tryParse(b[1]) ?? 0 : 0;
  }

  /// Ce qu'il reste ; rien si aucune limite. [extra] : secondes en cours, pas encore comptées.
  static Future<Duration?> left({DateTime? now, int extra = 0}) async {
    if (!on) return null;
    final d = now ?? DateTime.now(), pid = AppState.I.profile.id, p = await SharedPreferences.getInstance();
    int? best;
    final l = limit(pid);
    if (l > 0) best = (l + _bonus(p, pid, d)) * 60 - await WatchLog.I.today(d) - extra;
    final n = night(pid);
    if (n > 0) {
      final at = d.hour * 60 + d.minute;
      final free = at < morning ? 0 : (n - at) * 60 - d.second;
      // Une rallonge vaut aussi après l'heure du coucher
      final b = (p.getString('kidBonus#$pid') ?? '').split('|');
      final until = b.length > 2 && b[0] == _day(d) ? (asInt(b[2]) - d.millisecondsSinceEpoch) ~/ 1000 : 0;
      final s = free > until ? free : until;
      if (best == null || s < best) best = s;
    }
    return best == null ? null : Duration(seconds: best < 0 ? 0 : best);
  }
}
