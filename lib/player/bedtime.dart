import 'package:flutter/foundation.dart';

/// Minuterie d'arrêt. Elle suit la soirée, pas le film : on peut changer de titre sans la perdre.
class Bedtime {
  /// Heure d'arrêt, ou rien.
  static DateTime? at;

  /// Arrêt à la fin du film ou de l'épisode en cours.
  static bool afterThis = false;

  static final changed = ValueNotifier(0);

  static bool get on => at != null || afterThis;

  static void minutes(int n, {DateTime? now}) {
    at = (now ?? DateTime.now()).add(Duration(minutes: n));
    afterThis = false;
    changed.value++;
  }

  static void afterCurrent() {
    at = null;
    afterThis = true;
    changed.value++;
  }

  static void off() {
    at = null;
    afterThis = false;
    changed.value++;
  }

  static Duration? left([DateTime? now]) => at?.difference(now ?? DateTime.now());

  static bool due([DateTime? now]) => at != null && !(now ?? DateTime.now()).isBefore(at!);

  static String get label {
    final l = left();
    if (afterThis) return 'Arrêt à la fin';
    if (l == null) return 'Minuterie';
    final m = (l.inSeconds / 60).ceil();
    return 'Arrêt dans ${m < 1 ? 1 : m} min';
  }
}
