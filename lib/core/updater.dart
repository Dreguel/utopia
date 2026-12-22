import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'errors.dart';
import 'theme.dart';

/// Numéro de build injecté par GitHub Actions (--dart-define=BUILD_NUMBER=...).
const int kBuild = int.fromEnvironment('BUILD_NUMBER', defaultValue: 0);
const String kVersionUrl = 'https://github.com/Dreguel/utopia/releases/latest/download/version.json';

class UpdateInfo {
  final int build;
  final String apkUrl;
  final String notes;
  UpdateInfo(this.build, this.apkUrl, this.notes);
}

class Updater {
  static const _ch = MethodChannel('onde/update');
  static bool _checkedThisLaunch = false;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static void _log(String msg) => ErrorLog.add('ℹ︎ Mise à jour : $msg', null, where: 'maj');

  /// Renvoie la mise à jour disponible, ou null si on est à jour.
  static Future<UpdateInfo?> check() async {
    if (!supported) return null;
    try {
      final url = '$kVersionUrl?t=${DateTime.now().millisecondsSinceEpoch}';
      final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final build = (j['build'] as num?)?.toInt() ?? 0;
      final apk = (j['apk'] as String?) ?? '';
      // Jamais d'installation depuis une autre adresse que celle du projet
      if (build > kBuild && apk.startsWith('https://github.com/Dreguel/utopia/releases/')) {
        return UpdateInfo(build, apk, (j['notes'] as String?) ?? '');
      }
    } catch (e) {
      debugPrint('[UTOPIA] vérification de mise à jour impossible : $e');
    }
    return null;
  }

  /// Vérifie une fois par lancement et propose la mise à jour.
  static Future<void> checkOnLaunch(BuildContext context) async {
    if (_checkedThisLaunch || !supported) return;
    _checkedThisLaunch = true;
    final info = await check();
    if (info == null) return clean();
    if (context.mounted) await offer(context, info);
  }

  /// Efface les APK déjà téléchargés (70 à 100 Mo chacun).
  static Future<void> clean() async {
    try {
      for (final f in Directory(await cacheDir()).listSync()) {
        if (f is File && f.path.contains('/utopia-')) await f.delete();
      }
    } catch (_) {}
  }

  static Future<bool> canInstall() async {
    try {
      return (await _ch.invokeMethod<bool>('canInstall')) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> offer(BuildContext context, UpdateInfo info) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvelle version disponible'),
        content: SingleChildScrollView(
          child: Text(
            'Version 1.0.${info.build} (tu as la 1.0.$kBuild).'
            '${info.notes.isNotEmpty ? '\n\n${info.notes}' : ''}',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Plus tard')),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mettre à jour'),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return;

    // 1) L'autorisation d'abord. Android redémarre l'appli quand on l'active :
    //    on ne télécharge donc rien avant, et on reprendra au prochain lancement.
    if (!await canInstall()) {
      _log('autorisation « sources inconnues » manquante');
      if (!context.mounted) return;
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Une autorisation est nécessaire'),
          content: const SingleChildScrollView(
            child: Text(
              'Pour installer la mise à jour, Android doit autoriser UTOPIA à installer des applis.\n\n'
              '1. Appuie sur « Ouvrir les réglages » et active l\'option pour UTOPIA.\n'
              '2. Reviens dans UTOPIA (elle peut redémarrer, c\'est normal) : la mise à jour sera reproposée.\n\n'
              'Fire TV : Paramètres › Ma Fire TV › Options pour les développeurs › Installer des applis inconnues › UTOPIA.',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            FilledButton(
              autofocus: true,
              onPressed: () async {
                Navigator.pop(ctx);
                bool ok = false;
                try {
                  ok = (await _ch.invokeMethod<bool>('openInstallSettings')) ?? false;
                } catch (_) {}
                if (!ok) _log("écran d'autorisation introuvable sur cet appareil");
              },
              child: const Text('Ouvrir les réglages'),
            ),
          ],
        ),
      );
      return;
    }
    if (!context.mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DownloadDialog(info: info),
    );
  }

  static Future<String> cacheDir() async => (await _ch.invokeMethod<String>('cacheDir')) ?? '';

  /// Lance l'installation : écran d'installation Android classique, sinon PackageInstaller.
  static Future<void> install(String path) async {
    try {
      await _ch.invokeMethod('installIntent', {'path': path});
      _log("écran d'installation ouvert");
    } catch (e) {
      _log('installation classique impossible ($e), essai avec PackageInstaller');
      await _ch.invokeMethod('install', {'path': path});
    }
  }
}

class _DownloadDialog extends StatefulWidget {
  final UpdateInfo info;
  const _DownloadDialog({required this.info});

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  double? progress;
  String status = 'Téléchargement…';
  String? error;
  http.Client? _client;
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _cancelled = true;
    _client?.close();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      error = null;
      progress = null;
      status = 'Téléchargement…';
    });
    try {
      final dir = await Updater.cacheDir();
      // Un fichier par version : s'il est déjà complet (ex. après un redémarrage), on ne retélécharge pas
      final file = File('$dir/utopia-${widget.info.build}.apk');
      final done = File('$dir/utopia-${widget.info.build}.ok');
      final ready = await done.exists() && await file.exists() && await file.length() > 1000000;
      if (!ready) {
        // Nettoie les anciens téléchargements
        await Updater.clean();
        _client = http.Client();
        final res = await _client!.send(http.Request('GET', Uri.parse(widget.info.apkUrl)));
        if (res.statusCode != 200) throw 'le serveur a répondu ${res.statusCode}';
        final total = res.contentLength ?? 0;
        var received = 0;
        final sink = file.openWrite();
        await for (final chunk in res.stream) {
          if (_cancelled) break;
          sink.add(chunk);
          received += chunk.length;
          if (total > 0 && mounted) setState(() => progress = received / total);
        }
        await sink.close();
        if (_cancelled) return;
        if (total > 0 && received < total) throw 'téléchargement incomplet ($received / $total octets)';
        await done.writeAsString('ok');
        Updater._log('téléchargé ($received octets)');
      } else {
        Updater._log('fichier déjà téléchargé, réutilisé');
      }
      if (!mounted) return;
      setState(() {
        progress = 1;
        status = "Installation… Confirme sur l'écran d'Android.";
      });
      await Updater.install(file.path);
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'maj');
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Mise à jour'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (error == null) ...[
            Text(status),
            const SizedBox(height: 14),
            LinearProgressIndicator(value: progress, color: C.accent),
            if (progress != null && progress! < 1)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('${(progress! * 100).round()} %', style: TextStyle(color: C.muted)),
              ),
          ] else
            Text('Échec : $error', style: TextStyle(color: C.danger)),
        ],
      ),
      actions: [
        if (error != null) TextButton(onPressed: _run, child: const Text('Réessayer')),
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(progress == 1 || error != null ? 'Fermer' : 'Annuler'),
        ),
      ],
    );
  }
}
