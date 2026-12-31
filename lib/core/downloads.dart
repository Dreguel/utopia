import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'app_state.dart';
import 'errors.dart';
import 'models.dart';
import 'native.dart';
import 'secrets.dart';

enum DlState { wait, run, pause, done, error }

/// Un film ou un épisode gardé sur le téléphone.
class DlItem {
  final String key, account, profile, title, sub, image, ext, file;
  final Map<String, dynamic> meta;
  final int addedAt;
  int got, total;
  DlState state;
  String error;
  double speed = 0; // octets par seconde

  DlItem({
    required this.key,
    required this.account,
    required this.profile,
    required this.title,
    required this.sub,
    required this.image,
    required this.ext,
    required this.file,
    required this.meta,
    required this.addedAt,
    this.got = 0,
    this.total = 0,
    this.state = DlState.wait,
    this.error = '',
  });

  bool get isEpisode => meta['type'] == 'episode';
  bool get done => state == DlState.done;
  double get progress => done ? 1 : total > 0 ? (got / total).clamp(0.0, 1.0) : 0;
  int get season => asInt(meta['season']);
  int get number => asInt(meta['ep']);

  /// Temps restant, une fois la vitesse connue.
  Duration? get left => speed < 1000 || total <= got ? null : Duration(seconds: (total - got) ~/ speed);

  // (jamais l'adresse de la vidéo : elle contient le mot de passe du compte)
  Map<String, dynamic> toJson() => {
        'key': key, 'account': account, 'profile': profile, 'title': title, 'sub': sub, 'image': image, 'ext': ext, 'file': file, //
        'meta': meta, 'addedAt': addedAt, 'got': got, 'total': total, 'state': state.name, 'error': error,
      };

  static DlItem? fromJson(Map j) {
    final file = asStr(j['file']);
    if (file.isEmpty || file.contains('/') || asStr(j['key']).isEmpty) return null;
    final st = DlState.values.where((e) => e.name == j['state']).firstOrNull ?? DlState.wait;
    return DlItem(
      key: asStr(j['key']),
      account: asStr(j['account']),
      profile: asStr(j['profile']),
      title: asStr(j['title']),
      sub: asStr(j['sub']),
      image: asStr(j['image']),
      ext: asStr(j['ext']),
      file: file,
      meta: j['meta'] is Map ? Map<String, dynamic>.from(j['meta'] as Map) : {},
      addedAt: asInt(j['addedAt']),
      got: asInt(j['got']),
      total: asInt(j['total']),
      state: st == DlState.run ? DlState.wait : st,
      error: asStr(j['error']),
    );
  }
}

/// Téléchargements hors connexion (téléphones et tablettes).
///
/// Un seul à la fois, et en pause dès qu'on regarde quelque chose en ligne : beaucoup d'abonnements
/// n'acceptent qu'une connexion. Chaque fichier reprend là où il s'était arrêté.
class Downloads extends ChangeNotifier {
  Downloads._();
  static final I = Downloads._();

  /// Remplacé dans les essais.
  @visibleForTesting
  static bool? debugOn;
  @visibleForTesting
  static Directory? debugDir;
  @visibleForTesting
  static List<String> Function(DlItem)? debugUrls;
  @visibleForTesting
  static Duration retryBase = const Duration(seconds: 3);

  static bool get supported => debugOn ?? (!kIsWeb && !Native.isTv && (Platform.isAndroid || Platform.isIOS));

  /// Le transfert est fait par le téléphone (service Android, session iOS) : il continue appli fermée.
  /// Le moteur en Dart plus bas prend le relais sur iPhone si la session d'iOS n'arrive pas à joindre le serveur.
  static bool get _system => debugOn == null && !_own;
  static bool _own = false;
  bool _ownSure = false; // le nôtre y arrive là où iOS échoue : gardé pour la suite
  DateTime? _stuck, _seen;

  /// La session d'iOS n'y arrive pas : on continue avec notre moteur, là où le fichier en est.
  Future<void> _takeOver(String why) async {
    if (_own) return;
    ErrorLog.add('téléchargement iOS : $why', StackTrace.empty, where: 'téléchargements');
    _poll?.cancel();
    _poll = null;
    try {
      await Native.dlQueue(const [], ua: AppState.I.userAgent, wifi: _wifiOnly, pause: true);
    } catch (_) {}
    _own = true;
    _stuck = null;
    for (final x in _all) {
      if (x.done) continue;
      final f = File(path(x)), r = File('${path(x)}.reprise');
      x.got = await f.exists() ? await f.length() : 0;
      if (await r.exists()) await r.delete();
      if (x.state == DlState.run) x.state = DlState.wait;
    }
    _changed();
    unawaited(_pump());
  }

  Directory? _dir;
  final List<DlItem> _all = [];
  bool _ready = false, _wifiOnly = true, _noWifi = false;
  Timer? _tick;

  bool get wifiOnly => _wifiOnly;

  /// En attente du Wi-Fi.
  bool get waitingWifi => _noWifi;

  /// En pause parce qu'une vidéo est lue en ligne.
  bool get held => _holds > 0;

  /// Ceux du compte ouvert. Un profil enfant ne voit que les siens.
  List<DlItem> get items {
    final s = AppState.I, id = s.current?.id ?? '';
    return [for (final x in _all) if (x.account == id && (!s.profile.kids || x.profile == s.profile.id)) x];
  }

  List<DlItem> get ready => [for (final x in items) if (x.done) x];
  bool get busy => _all.any((x) => x.state == DlState.run || x.state == DlState.wait);
  int get used => items.fold(0, (n, x) => n + x.got);

  DlItem? of(String key) {
    final id = AppState.I.current?.id;
    return _all.where((x) => x.key == key && x.account == id).firstOrNull;
  }

  String path(DlItem x) => '${_dir!.path}/${x.file}';

  /// Le film sur le téléphone, prêt à lire (adresse file://), sinon rien.
  String? local(String key) {
    if (!_ready) return null;
    final x = of(key);
    if (x == null || !x.done) return null;
    final f = File(path(x));
    return f.existsSync() ? f.uri.toString() : null;
  }

  Future<void> init() async {
    if (!supported || _ready) return;
    try {
      _dir = debugDir ?? await _folder();
      await _dir!.create(recursive: true);
      final f = File('${_dir!.path}/liste.json');
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        _wifiOnly = j['wifi'] != false;
        _own = _ownSure = debugOn == null && Platform.isIOS && j['moteur'] == 'appli';
        final known = {for (final a in AppState.I.accounts) a.id};
        for (final e in j['items'] as List) {
          final x = e is Map ? DlItem.fromJson(e) : null;
          if (x == null) continue;
          final v = File('${_dir!.path}/${x.file}');
          final size = await v.exists() ? await v.length() : 0;
          if (!known.contains(x.account)) {
            if (size > 0) await v.delete(); // compte retiré de l'appli
            continue;
          }
          x.got = size;
          if (x.done && (size == 0 || x.total > 0 && size < x.total)) x.state = DlState.wait;
          _all.add(x);
        }
      }
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'téléchargements');
    }
    _ready = _dir != null;
    // Ce qui a avancé pendant que l'appli était fermée, avant de redonner la file
    if (_system && _ready) await _read();
    notifyListeners();
    unawaited(_pump());
  }

  /// Hors des sauvegardes d'Android et d'iCloud : des films entiers les bloqueraient.
  static Future<Directory> _folder() async {
    final base = await getApplicationSupportDirectory();
    if (Platform.isAndroid) return Directory('${base.parent.path}/no_backup/telechargements');
    final d = Directory('${base.path}/telechargements');
    await d.create(recursive: true);
    await Native.noBackup(d.path);
    return d;
  }

  Future<void> _saving = Future.value();
  Future<void> _save() => _saving = _saving.then((_) async {
        final d = _dir;
        if (d == null) return;
        try {
          final f = File('${d.path}/liste.tmp');
          await f.writeAsString(jsonEncode({'wifi': _wifiOnly, if (_ownSure) 'moteur': 'appli', 'items': [for (final x in _all) x.toJson()]}), flush: true);
          await f.rename('${d.path}/liste.json');
        } catch (e, st) {
          ErrorLog.add(e, st, where: 'téléchargements');
        }
      });

  void _changed() {
    notifyListeners();
    _save();
  }

  /// Ajoute à la file. Répond combien ont été ajoutés.
  int add(Iterable<(PlayItem, String)> list) {
    final a = AppState.I.current;
    if (a == null || !_ready) return 0;
    var n = 0;
    for (final (p, ext) in list) {
      if (of(p.key) != null) continue;
      final safe = ext.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      final id = p.key.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      _all.add(DlItem(
        key: p.key,
        account: a.id,
        profile: AppState.I.profile.id,
        title: p.title,
        sub: p.subtitle,
        image: p.image,
        ext: ext,
        file: '${id}_${DateTime.now().microsecondsSinceEpoch}$n.${safe.isEmpty ? 'mp4' : safe}',
        meta: p.meta,
        addedAt: DateTime.now().millisecondsSinceEpoch,
      ));
      n++;
    }
    if (n > 0) {
      _changed();
      unawaited(_pump());
    }
    return n;
  }

  void pause(DlItem x) {
    if (x.done) return;
    x.state = DlState.pause;
    if (identical(_now, x)) _cut();
    _changed();
    unawaited(_pump());
  }

  void resume(DlItem x) {
    if (x.done || x.state == DlState.run) return;
    x.state = DlState.wait;
    x.error = '';
    _changed();
    unawaited(_pump());
  }

  Future<void> remove(DlItem x) async {
    _all.remove(x);
    if (_system) await _give();
    if (identical(_now, x)) {
      _cut();
      await _running;
    }
    _changed();
    try {
      final f = File(path(x));
      if (await f.exists()) await f.delete();
      final r = File('${path(x)}.reprise');
      if (await r.exists()) await r.delete();
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'téléchargements');
    }
    unawaited(_pump());
  }

  void setWifiOnly(bool v) {
    _wifiOnly = v;
    _changed();
    unawaited(_system ? _pump() : _check());
  }

  // ---------- Une vidéo en ligne est regardée : on lui laisse la connexion
  int _holds = 0;

  /// Vrai si un téléchargement a dû s'arrêter : le serveur met un instant à libérer la connexion.
  bool hold() {
    _holds++;
    final cut = _system ? _all.any((x) => x.state == DlState.run) : _now != null;
    if (_system) {
      unawaited(_pump());
    } else if (cut) {
      _cut();
    }
    _tell();
    return cut;
  }

  /// (un écran s'ouvre ou se ferme à cet instant : on prévient juste après)
  void _tell() => scheduleMicrotask(() {
        if (_ready) notifyListeners();
      });

  void release() {
    if (_holds > 0) _holds--;
    if (_holds > 0) return;
    _tell();
    Timer(const Duration(milliseconds: 1500), _pump);
  }

  // ---------- File d'attente
  DlItem? _now;
  HttpClient? _client;
  Future<void> _running = Future.value();

  void _cut() {
    _client?.close(force: true);
    _client = null;
  }

  // ---- Transfert par le téléphone
  Timer? _poll;
  int _giving = 0;

  /// Donne au téléphone la file voulue, dans l'ordre.
  Future<void> _give() async {
    final id = AppState.I.current?.id;
    _giving++;
    try {
      await Native.dlQueue([
        for (final x in _all)
          if ((x.state == DlState.wait || x.state == DlState.run) && x.account == id)
            {'cle': x.key, 'fichier': x.file, 'chemin': path(x), 'urls': _urls(x), 'total': x.total, 'titre': x.sub.isEmpty ? x.title : '${x.title} · ${x.sub}'},
      ], ua: AppState.I.userAgent, wifi: _wifiOnly, pause: _holds > 0);
    } catch (e, st) {
      ErrorLog.add(sansSecrets('$e'), st, where: 'téléchargements');
    } finally {
      _giving--;
    }
  }

  /// Relit où il en est.
  Future<void> _read() async {
    try {
      final j = await Native.dlState();
      if (_giving > 0) return; // la file vient de changer : cette réponse est déjà vieille
      _noWifi = j['sansWifi'] == true && _holds == 0;
      var over = false;
      String? broken;
      for (final MapEntry(:key, :value) in ((j['etats'] as Map?) ?? const {}).entries) {
        final x = _all.where((x) => x.key == key && (x.state == DlState.wait || x.state == DlState.run)).firstOrNull;
        if (x == null || value is! Map) continue;
        if (asInt(value['total']) > 0) x.total = asInt(value['total']);
        x.got = asInt(value['recu']);
        x.speed = (value['vitesse'] as num?)?.toDouble() ?? 0;
        switch (value['nom']) {
          case 'done':
            x.state = DlState.done;
            x.total = x.got;
            x.error = '';
          case 'error':
            x.error = asStr(value['pourquoi']);
            if (Platform.isIOS && !x.error.startsWith('Plus assez') && !x.error.startsWith('Cette vidéo')) {
              broken = x.error;
              x.error = '';
              x.state = DlState.wait;
              continue;
            }
            x.state = DlState.error;
          case 'run':
            x.state = DlState.run;
          default:
            x.state = DlState.wait;
        }
        if (x.state == DlState.done || x.state == DlState.error) {
          x.speed = 0;
          over = true;
        }
      }
      if (Platform.isIOS && _ready) {
        // iOS réessaie parfois sans fin et sans rien dire : 25 s appli ouverte sans un octet, on prend le relais
        final now = DateTime.now(), slept = _seen == null || now.difference(_seen!) > const Duration(seconds: 5);
        _seen = now;
        final id = AppState.I.current?.id;
        final waiting = _holds == 0 && !_noWifi && !_all.any((x) => x.state == DlState.run) && _all.any((x) => x.state == DlState.wait && x.account == id);
        if (!waiting || slept) {
          _stuck = waiting ? now : null;
        } else if (now.difference(_stuck ??= now) > const Duration(seconds: 25)) {
          broken ??= 'aucune réponse';
        }
        if (broken != null) return await _takeOver(broken);
      }
      if (over) {
        await _save();
        if (_ready) await _give();
      }
      if (_ready) notifyListeners();
    } catch (e, st) {
      ErrorLog.add(sansSecrets('$e'), st, where: 'téléchargements');
    }
  }

  Future<void> _pumpSystem() async {
    await _give();
    if (!busy) {
      _poll?.cancel();
      _poll = null;
      return;
    }
    var beat = 0, reading = false;
    _poll ??= Timer.periodic(const Duration(milliseconds: 800), (_) async {
      if (reading) return;
      reading = true;
      await _read();
      reading = false;
      if (++beat % 15 == 0) unawaited(_save());
      if (!busy) {
        _poll?.cancel();
        _poll = null;
      }
    });
  }

  Future<void> _pump() async {
    if (_ready && _system) return _pumpSystem();
    if (!_ready || _now != null) return;
    final wait = _all.any((x) => x.state == DlState.wait);
    if (!wait || _tick == null) {
      _tick?.cancel();
      _tick = wait ? Timer.periodic(const Duration(seconds: 15), (_) => _check()) : null;
    }
    if (!wait || _holds > 0) {
      _noWifi = false;
      unawaited(Native.downloading(null));
      return;
    }
    final no = _wifiOnly && !await Native.onWifi();
    if (no != _noWifi) {
      _noWifi = no;
      notifyListeners();
    }
    if (no) {
      unawaited(Native.downloading(null));
      return;
    }
    // (la réponse a pu mettre un moment à venir)
    if (_now != null || _holds > 0) return;
    final x = _all.where((x) => x.state == DlState.wait && x.account == AppState.I.current?.id).firstOrNull;
    if (x == null) {
      unawaited(Native.downloading(null));
      return;
    }
    _now = x;
    x.state = DlState.run;
    notifyListeners();
    final done = Completer<void>();
    _running = done.future;
    try {
      await _run(x);
    } catch (e, st) {
      ErrorLog.add(sansSecrets('$e'), st, where: 'téléchargements');
      _fail(x, 'Une erreur est survenue');
    }
    _cut();
    _now = null;
    x.speed = 0;
    if (x.state == DlState.run) x.state = DlState.wait; // coupé par une vidéo ou par le Wi-Fi perdu
    done.complete();
    _changed();
    unawaited(_pump());
  }

  /// De temps en temps : le Wi-Fi est revenu, ou il vient de partir.
  Future<void> _check() async {
    if (_now == null) return _pump();
    if (_wifiOnly && !await Native.onWifi()) _cut();
  }

  void _fail(DlItem x, String why) {
    if (x.state != DlState.run) return;
    x.state = DlState.error;
    x.error = why;
  }

  bool _alive(DlItem x) => x.state == DlState.run && _holds == 0 && _all.contains(x);

  List<String> _urls(DlItem x) {
    if (debugUrls != null) return debugUrls!(x);
    final api = AppState.I.api;
    if (api == null) return const [];
    return x.isEpisode ? api.episodeUrls(asStr(x.meta['epId']), x.ext) : api.movieUrls(asInt(x.meta['id']), x.ext);
  }

  static const _reserve = 300 * 1024 * 1024; // le téléphone garde toujours un peu de place

  Future<void> _run(DlItem x) async {
    final urls = _urls(x), file = File(path(x));
    if (urls.isEmpty) return _fail(x, 'Pas de compte ouvert');
    var fails = 0, turn = 0;
    var last = '';
    while (_alive(x)) {
      if (fails > 0) {
        if (fails > 7) return _fail(x, last);
        // Le serveur libère l'ancienne connexion avec un peu de retard, ou le réseau est coupé : on patiente
        final until = DateTime.now().add(retryBase * (fails > 4 ? 4 : fails));
        while (_alive(x) && DateTime.now().isBefore(until)) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        if (!_alive(x)) return;
        if (_wifiOnly && !await Native.onWifi()) return;
      }
      final before = x.got;
      final (ok, why) = await _pull(x, urls[turn % urls.length], file);
      if (ok) return;
      if (!_alive(x)) return;
      if (why == 'place') return _fail(x, 'Plus assez de place sur le téléphone');
      last = why;
      if (x.got > before + 256 * 1024) {
        fails = 1; // ça avance quand même
      } else {
        fails++;
        turn++;
      }
    }
  }

  /// Une connexion : vrai si le fichier est complet, sinon pourquoi ça s'est arrêté.
  Future<(bool, String)> _pull(DlItem x, String url, File file) async {
    final client = _client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = AppState.I.userAgent;
    RandomAccessFile? out;
    try {
      x.got = await file.exists() ? await file.length() : 0;
      final req = await client.getUrl(Uri.parse(url));
      if (x.got > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=${x.got}-');
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final res = await req.close().timeout(const Duration(seconds: 30));
      if (res.statusCode == HttpStatus.requestedRangeNotSatisfiable && x.total > 0 && x.got == x.total) {
        await _finish(x);
        return (true, '');
      }
      if (res.statusCode != HttpStatus.ok && res.statusCode != HttpStatus.partialContent) {
        return (false, res.statusCode == HttpStatus.notFound ? 'Cette vidéo n’est plus disponible' : 'Le serveur a refusé (${res.statusCode})');
      }
      final type = '${res.headers.contentType?.mimeType}';
      if (type.startsWith('text/') || type.contains('json') || type.contains('mpegurl')) return (false, 'Le serveur n’a pas envoyé la vidéo');
      // Le serveur ne sait pas reprendre : on recommence le fichier
      final part = res.statusCode == HttpStatus.partialContent;
      if (!part) x.got = 0;
      final range = RegExp(r'/(\d+)$').firstMatch(res.headers.value(HttpHeaders.contentRangeHeader) ?? '');
      final total = part && range != null ? int.parse(range.group(1)!) : (res.contentLength > 0 ? res.contentLength + x.got : 0);
      if (total > 0) x.total = total;
      final free = await Native.freeSpace();
      if (free != null && free < (x.total > 0 ? x.total - x.got : 0) + _reserve) return (false, 'place');

      out = await file.open(mode: part ? FileMode.writeOnlyAppend : FileMode.writeOnly);
      final clock = Stopwatch()..start();
      var mark = x.got, saved = 0, shown = 0;
      await for (final b in res.timeout(const Duration(seconds: 30))) {
        await out.writeFrom(b);
        x.got += b.length;
        final ms = clock.elapsedMilliseconds;
        if (ms - shown >= 700) {
          final now = (x.got - mark) * 1000 / (ms - shown);
          x.speed = x.speed == 0 ? now : x.speed * .7 + now * .3;
          mark = x.got;
          shown = ms;
          notifyListeners();
          unawaited(Native.downloading(x.sub.isEmpty ? x.title : '${x.title} · ${x.sub}', percent: x.total > 0 ? (x.progress * 100).floor() : -1));
          if (_own) _ownSure = true;
          if (ms - saved > 10000) {
            saved = ms;
            unawaited(_save());
          }
        }
        if (!_alive(x)) return (false, '');
      }
      await out.flush();
      if (x.total > 0 && x.got < x.total) return (false, 'La connexion s’est coupée');
      if (x.got < 64 * 1024) return (false, 'Le serveur n’a pas envoyé la vidéo');
      await _finish(x);
      return (true, '');
    } on FileSystemException catch (e) {
      return (false, e.osError?.errorCode == 28 ? 'place' : 'Impossible d’écrire sur le téléphone');
    } on TimeoutException {
      return (false, 'Le serveur ne répond plus');
    } on IOException {
      return (false, 'Pas de connexion au serveur');
    } finally {
      try {
        await out?.close();
      } catch (_) {}
      client.close(force: true);
      if (identical(_client, client)) _client = null;
    }
  }

  Future<void> _finish(DlItem x) async {
    x.state = DlState.done;
    x.total = x.got;
    x.error = '';
  }

  /// Repart de zéro (essais).
  @visibleForTesting
  Future<void> debugReset() async {
    _cut();
    for (final x in _all) {
      if (x.state != DlState.done) x.state = DlState.pause;
    }
    await _running;
    await _saving;
    _tick?.cancel();
    _tick = null;
    _all.clear();
    _holds = 0;
    _ready = _noWifi = false;
    _wifiOnly = true;
  }
}

/// « 1,4 Go », « 320 Mo ».
String fmtSize(int b) {
  if (b >= 1 << 30) return '${(b / (1 << 30)).toStringAsFixed(1).replaceAll('.', ',')} Go';
  return '${(b / (1 << 20)).round()} Mo';
}
