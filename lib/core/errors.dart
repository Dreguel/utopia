import 'package:shared_preferences/shared_preferences.dart';

import 'secrets.dart';

/// Journal des erreurs, consultable dans Réglages (pour comprendre les plantages).
class ErrorLog {
  static final List<String> entries = [];
  static SharedPreferences? _prefs;
  static DateTime _last = DateTime(2000);
  static String _lastMsg = '';

  static Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      entries
        ..clear()
        ..addAll((_prefs!.getStringList('errorLog') ?? []).map(sansSecrets));
    } catch (_) {}
  }

  static void add(Object error, StackTrace? stack, {String where = ''}) {
    final msg = sansSecrets(error.toString());
    // Évite de remplir le journal avec la même erreur répétée en boucle
    if (msg == _lastMsg && DateTime.now().difference(_last) < const Duration(seconds: 5)) return;
    _last = DateTime.now();
    _lastMsg = msg;
    final lines = (stack?.toString() ?? '').split('\n').where((l) => l.startsWith('#'));
    final own = lines.where((l) => l.contains('package:onde/'));
    // Aucune ligne de l'appli : on garde le haut de la pile, pour savoir d'où ça vient
    final frames = (own.isEmpty ? lines : own).take(5).join('\n');
    final stamp = DateTime.now().toIso8601String().substring(0, 19).replaceFirst('T', ' ');
    entries.insert(0, '[$stamp]${where.isEmpty ? '' : ' ($where)'} ${msg.length > 600 ? msg.substring(0, 600) : msg}'
        '${frames.isEmpty ? '' : '\n$frames'}');
    while (entries.length > 40) {
      entries.removeLast();
    }
    _prefs?.setStringList('errorLog', entries);
  }

  static Future<void> clear() async {
    entries.clear();
    await _prefs?.remove('errorLog');
  }
}
