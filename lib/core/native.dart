import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Fonctions natives : icône alternative (Android + iOS) et AirPlay (iOS).
class Native {
  static const _android = MethodChannel('onde/update');
  static const _ios = MethodChannel('onde/native');

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get _isIOS => !kIsWeb && Platform.isIOS;

  static bool get canSwitchIcon => _isAndroid || _isIOS;
  static bool get airPlaySupported => _isIOS;

  static MethodChannel get _ch => _isIOS ? _ios : _android;

  /// Vrai sur Android TV / Google TV / Fire TV (pas de Cast, navigation télécommande).
  static bool isTv = false;

  /// Appareil peu puissant (≤ 1,8 Go de RAM, ex. Fire TV Stick) : mode léger automatique.
  static bool lowEnd = false;

  static Future<void> init() async {
    if (!_isAndroid) return;
    try {
      isTv = (await _android.invokeMethod<bool>('isTv')) ?? false;
      lowEnd = (await _android.invokeMethod<bool>('lowEnd')) ?? false;
      canListen = (await _android.invokeMethod<bool>('peutEcouter')) ?? false;
    } catch (_) {}
  }

  /// Autorise la réception multicast (recherche des TV DLNA sur le Wi-Fi).
  static Future<void> multicast(bool on) async {
    if (!_isAndroid) return;
    try {
      await _android.invokeMethod('multicast', {'on': on});
    } catch (_) {}
  }

  /// Téléphone : notification à une heure précise, même appli fermée. (Les TV n'en affichent pas.)
  static bool get canNotify => (_isAndroid && !isTv) || _isIOS;

  static Future<bool> notifyAt(int id, String title, String body, DateTime at) async {
    if (!canNotify || !at.isAfter(DateTime.now())) return false;
    try {
      return await _ch.invokeMethod<bool>('notifyAt', {'id': id, 'title': title, 'body': body, 'at': at.millisecondsSinceEpoch}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Autorisation d'afficher des notifications (progression d'un téléchargement).
  static Future<void> askNotify() async {
    if (!_isAndroid || isTv) return;
    try {
      await _android.invokeMethod('demandeNotif');
    } catch (_) {}
  }

  /// Un téléchargement tourne : Android laisse l'appli travailler en arrière-plan ([title] null : c'est fini).
  static Future<void> downloading(String? title, {int percent = -1}) async {
    if (isTv || title == null && !_downloading) return;
    final was = _downloading;
    _downloading = title != null;
    if (!_isAndroid) {
      // iPhone : l'appli reste éveillée même écran éteint
      if (was != _downloading) await keepAwake('dl', _downloading);
      return;
    }
    try {
      await _android.invokeMethod('telecharge', {'title': title, 'percent': percent});
    } catch (_) {}
  }

  static bool _downloading = false;

  /// Téléchargements menés par le téléphone lui-même, même appli fermée. Donne la file voulue ;
  /// répond vrai si un transfert a été coupé.
  static Future<bool> dlQueue(List<Map<String, Object>> file, {required String ua, required bool wifi, required bool pause}) async =>
      await _ch.invokeMethod<bool>('dlFile', {'file': file, 'ua': ua, 'wifi': wifi, 'pause': pause}) ?? false;

  static Future<Map> dlState() async => await _ch.invokeMethod<Map>('dlEtat') ?? const {};

  /// Connexion sans compteur (Wi-Fi, câble). Inconnu : on dit oui.
  static Future<bool> onWifi() async {
    try {
      if (!_isAndroid) return (await dlState())['wifi'] != false;
      return await _android.invokeMethod<bool>('wifi') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Fréquences possibles de l'écran (numéro → images par seconde) et celle en cours.
  static Future<(int, Map<int, double>)?> screenModes() async {
    if (!_isAndroid) return null;
    try {
      final m = await _android.invokeMapMethod<String, dynamic>('ecranModes');
      if (m == null) return null;
      return ((m['id'] as num).toInt(), {for (final x in m['modes'] as List) ((x as Map)['id'] as num).toInt(): (x['hz'] as num).toDouble()});
    } catch (_) {
      return null;
    }
  }

  /// Change la fréquence de l'écran ([id] 0 : retour au réglage de la TV).
  static Future<void> screenMode(int id) async {
    if (!_isAndroid) return;
    try {
      await _android.invokeMethod('ecran', {'id': id});
    } catch (_) {}
  }

  /// Place libre en octets, si on peut la connaître.
  static Future<int?> freeSpace() async {
    if (!canSwitchIcon) return null;
    try {
      return (await _ch.invokeMethod<num>('place'))?.toInt();
    } catch (_) {
      return null;
    }
  }

  /// iPhone : ce dossier n'entre pas dans la sauvegarde iCloud.
  static Future<void> noBackup(String path) async {
    if (!_isIOS) return;
    try {
      await _ios.invokeMethod('sansSauvegarde', {'path': path});
    } catch (_) {}
  }

  static Future<void> cancelNotify(int id) async {
    if (!canNotify) return;
    try {
      await _ch.invokeMethod('notifyCancel', {'id': id});
    } catch (_) {}
  }

  /// Ferme complètement l'appli (Android). Sans animation : pas de flash à la fermeture.
  static Future<void> exitApp() async {
    if (_isAndroid) {
      try {
        await _android.invokeMethod('exit');
        return;
      } catch (_) {}
    }
    await SystemNavigator.pop();
  }

  /// Quitter pendant un téléchargement : l'appli passe en arrière-plan au lieu de se fermer.
  static Future<bool> toBack() async {
    if (!_isAndroid || isTv) return false;
    try {
      return await _android.invokeMethod<bool>('arriere') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Lecteur natif d'Android (tool/LecteurActivity.kt). Répond à sa fermeture ; null s'il n'existe pas ici.
  static bool get hasPlayer => _isAndroid;
  /// Le lecteur natif est à l'écran.
  static bool playing = false;

  /// Télécommande depuis le téléphone (toggle, seek, stop, etat). Répond où il en est.
  static Future<Map<String, Object?>?> remote(String what, double v) async {
    try {
      return await _android.invokeMapMethod<String, Object?>('lecteurCommande', {'c': what, 'v': (v * 1000).round()});
    } catch (_) {
      return null;
    }
  }

  static Future<String> deviceName() async {
    try {
      return await _android.invokeMethod<String>('deviceName') ?? 'TV';
    } catch (_) {
      return 'TV';
    }
  }

  static String _short = '';

  /// « Fire TV Salon », « iPhone »… : pour reconnaître ses appareils dans la synchro.
  static Future<String> shortName() async {
    if (_short.isNotEmpty) return _short;
    if (_isAndroid) return _short = await deviceName();
    return _short = _isIOS ? 'iPhone ou iPad' : 'Appareil';
  }

  /// Aperçus demandés par le lecteur natif : position en ms, -1 quand on a fini d'avancer.
  static void Function(int)? _thumb;
  static set onThumb(void Function(int)? f) {
    _thumb = f;
    _listen();
  }

  /// Mini-fenêtre ouverte ou refermée.
  static final pip = ValueNotifier(false);

  static void _listen() {
    if (!_isAndroid) return;
    _android.setMethodCallHandler((c) async {
      if (c.method == 'apercu') _thumb?.call(c.arguments as int);
      if (c.method == 'pip') pip.value = c.arguments == true;
    });
  }

  /// Quitter l'appli pendant un film le garde dans une mini-fenêtre (téléphones Android).
  static bool get canPip => _isAndroid && !isTv;
  static Future<void> pipReady(bool on) async {
    if (!canPip) return;
    _listen();
    try {
      await _android.invokeMethod('pipReady', {'on': on});
    } catch (_) {}
  }

  static Future<bool> pipNow() async {
    if (!canPip) return false;
    try {
      return await _android.invokeMethod<bool>('pipNow') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Touche envoyée par le téléphone, comme si elle venait de la vraie télécommande.
  static Future<void> key(String k) async {
    if (!_isAndroid) return;
    try {
      await _android.invokeMethod('touche', {'k': k});
    } catch (_) {}
  }

  /// Recherche à la voix : ce qui a été dit, ou rien. (Absente des Fire TV.)
  static bool canListen = false;
  static Future<String> listen() async {
    try {
      return await _android.invokeMethod<String>('ecoute') ?? '';
    } catch (_) {
      return '';
    }
  }

  static void sendThumb(int width, int height, Uint8List pixels) =>
      _android.invokeMethod('apercu', {'w': width, 'h': height, 'px': pixels}).catchError((_) => null);

  /// [look] : ce qu'il faut pour l'habiller comme le lecteur UTOPIA (sous-titre, couleurs, pas, icônes).
  static Future<({Duration pos, Duration dur, bool ended, bool seen, bool next, String? error})?> play(String url,
      {required String title, required Duration start, required String userAgent, required Map<String, Object> look}) async {
    if (!_isAndroid) return null;
    playing = true;
    try {
      final r = await _android.invokeMapMethod<String, Object?>(
          'lecteur', {'url': url, 'title': title, 'start': start.inMilliseconds, 'ua': userAgent, 'look': look});
      if (r == null) return null;
      return (
        pos: Duration(milliseconds: r['pos'] as int),
        dur: Duration(milliseconds: r['dur'] as int),
        ended: r['ended'] == true,
        seen: r['seen'] == true,
        next: r['next'] == true,
        error: r['error'] as String?,
      );
    } catch (_) {
      return null;
    } finally {
      playing = false;
    }
  }

  /// Son de l'intro (assets/intro_<nom>.m4a).
  /// Répond quand le son sort vraiment, avec sa position en secondes (null = pas de son).
  static Future<double?> introSound(String name) => _seconds('introSound', {'name': name});

  /// Joue l'intro en vidéo par-dessus l'appli (TV ; partout pour Éclipse 3D). Répond quand l'image est finie ([end], en
  /// secondes) ou passée ; faux si l'appareil n'a pas pu la lire.
  /// Pendant [gap], l'image de la vidéo s'efface (le son continue) et laisse voir l'appli.
  static Future<bool> introVideo(String name, {required bool sound, required double end, (double, double)? gap}) async {
    if (!canSwitchIcon) return false;
    try {
      return await _ch.invokeMethod<bool>('introVideo', {'name': name, 'sound': sound, 'end': (end * 1000).round(), if (gap != null) 'gapFrom': (gap.$1 * 1000).round(), if (gap != null) 'gapTo': (gap.$2 * 1000).round()}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Où en est le son (ou la vidéo) de l'intro.
  static Future<double?> introPosition() => _seconds('introPosition');

  static Future<double?> _seconds(String method, [Map<String, Object>? args]) async {
    if (!canSwitchIcon) return null;
    try {
      final ms = await _ch.invokeMethod<num>(method, args);
      return ms == null || ms < 0 ? null : ms / 1000;
    } catch (_) {
      return null;
    }
  }

  /// Compresseur audio d'Android : 0 = éteint, 1 = voix claires, 2 = nuit, 3 = léger.
  /// Répond la session audio à donner au lecteur (null si l'appareil n'en est pas capable).
  static Future<int?> voice(int mode) async {
    if (!_isAndroid) return null;
    try {
      final id = await _android.invokeMethod<int>('voice', {'mode': mode});
      return id == null || id <= 0 ? null : id;
    } catch (_) {
      return null;
    }
  }

  static Future<void> stopIntro() async {
    if (!canSwitchIcon) return;
    try {
      await _ch.invokeMethod('stopIntro');
    } catch (_) {}
  }

  static Future<bool> isAltIcon() async {
    if (!canSwitchIcon) return false;
    try {
      return (await _ch.invokeMethod<bool>('getIcon')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setAltIcon(bool alt) async {
    if (!canSwitchIcon) return;
    await _ch.invokeMethod('setIcon', {'alt': alt});
  }

  static final _awake = <String>{};

  /// iPhone : l'appli continue de tourner écran éteint (téléchargement, diffusion vers une TV).
  static Future<void> keepAwake(String why, bool on) async {
    if (!_isIOS) return;
    final was = _awake.isNotEmpty;
    on ? _awake.add(why) : _awake.remove(why);
    if (was == _awake.isNotEmpty) return;
    try {
      await _ch.invokeMethod('eveil', {'on': _awake.isNotEmpty});
    } catch (_) {}
  }

  /// La page de l'appli dans les Réglages de l'iPhone.
  static Future<void> openSettings() async {
    try {
      await _ios.invokeMethod('reglages');
    } catch (_) {}
  }

  /// Ouvre le lecteur iOS natif (bouton AirPlay intégré).
  /// Renvoie la position (en secondes) quand on le ferme.
  static Future<double> playNative(String url, {required String userAgent, double start = 0, bool pip = false}) async {
    final r = await _ios.invokeMethod<num>('playNative', {'url': url, 'userAgent': userAgent, 'start': start, 'pip': pip});
    return (r ?? 0).toDouble();
  }
}
