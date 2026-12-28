import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'errors.dart';

/// Sauvegarde facultative : profils, progression, listes, réglages et comptes dans un fichier
/// qui reste sur l'appareil même si on désinstalle l'appli
/// (Android : dossier Téléchargements/UTOPIA ; iPhone : dossier UTOPIA de l'app Fichiers).
class Backup {
  static const _android = MethodChannel('onde/update');
  static const _ios = MethodChannel('onde/native');
  static MethodChannel get _ch => Platform.isIOS ? _ios : _android;

  static bool get supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static const fileName = 'utopia-sauvegarde.json';

  // Données purement techniques, inutiles dans une sauvegarde
  static bool _keep(String k) => !RegExp(r'^(flutter\.)?(errorLog|sync\.device|tmdb\.|skip\.\d|movieArt|myVideos\.list)').hasMatch(k);

  static String _encode() {
    final prefs = AppState.I.exportPrefs();
    return const JsonEncoder.withIndent(' ').convert({
      'app': 'UTOPIA',
      'version': 1,
      'date': DateTime.now().toIso8601String(),
      'prefs': {
        for (final e in prefs.entries)
          if (_keep(e.key)) e.key: e.value,
      },
    });
  }

  /// Écrit la sauvegarde. Renvoie l'endroit où elle se trouve (texte à afficher).
  static Future<String> save() async {
    final where = await _ch.invokeMethod<String>('backupWrite', {'name': fileName, 'content': _encode()});
    await AppState.I.setOpt('backupLast', DateTime.now().toIso8601String());
    return where ?? 'Téléchargements/UTOPIA';
  }

  /// Sauvegarde automatique (nuit), silencieuse.
  static Future<void> autoSave() async {
    if (!supported || !AppState.I.backupEnabled || !AppState.I.backupAuto) return;
    try {
      await save();
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'sauvegarde auto');
    }
  }

  /// Lit la sauvegarde à l'endroit habituel, sinon propose de choisir le fichier.
  static Future<String?> _read({bool pick = false}) async {
    String? content;
    if (!pick) {
      try {
        content = await _ch.invokeMethod<String>('backupRead', {'name': fileName});
      } catch (_) {}
    }
    if (content == null || content.isEmpty) {
      content = await _ch.invokeMethod<String>('backupPick');
    }
    return content;
  }

  /// Date de la sauvegarde trouvée (pour confirmer avant de restaurer), ou null.
  static Future<(DateTime?, Map<String, dynamic>)?> find({bool pick = false}) async {
    final content = await _read(pick: pick);
    if (content == null || content.isEmpty) return null;
    final j = jsonDecode(content);
    if (j is! Map || j['app'] != 'UTOPIA' || j['prefs'] is! Map) {
      throw const FormatException("Ce fichier n'est pas une sauvegarde UTOPIA");
    }
    return (DateTime.tryParse('${j['date']}'), Map<String, dynamic>.from(j['prefs'] as Map));
  }

  static Future<void> restore(Map<String, dynamic> prefs) => AppState.I.importPrefs(prefs);
}
