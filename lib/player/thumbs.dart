import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import '../core/app_state.dart';
import '../core/errors.dart';
import 'relay.dart';

/// Une image d'aperçu, telle que mpv la donne (4 octets par point : bleu, vert, rouge, plein).
typedef Shot = ({Duration at, int width, int height, Uint8List pixels});

/// Petites images de l'endroit visé quand on avance ou recule.
///
/// Un second lecteur, sans son ni affichage, saute à l'image clé la plus proche et la rend en petit.
/// Il ne prend jamais une connexion de trop : si l'abonnement n'en a qu'une, le film lui prête la
/// sienne le temps d'une image (voir [Relay]) ; si toutes sont prises ailleurs, pas d'aperçu.
class Thumbs {
  Thumbs(this._url, this._shared);

  final String _url;
  final Relay? _shared; // relais du film quand le serveur n'accepte qu'une connexion

  /// Image à montrer (la dernière prête) ; [ready] dit si c'est bien l'endroit visé.
  final image = ValueNotifier<ui.Image?>(null);
  final ready = ValueNotifier<bool>(false);
  /// Lecteur natif : les points bruts lui sont envoyés. L'appli est alors en pause derrière lui, et
  /// Flutter ne fabrique plus d'images : on garde seulement les points.
  void Function(Shot)? onShot;
  bool _has(int k) => _images.containsKey(k) || _shots.containsKey(k);

  static const width = 320, _slot = 5; // une image gardée par tranche de 5 s
  final _images = <int, ui.Image>{}; // les plus anciennes sont oubliées
  final _shots = <int, Shot>{};
  Relay? _own;
  Player? _p;
  Duration? _target, _aim; // demandé en ce moment ; dernier endroit visé (affiché jusqu'au départ)
  int _dir = 1, _misses = 0;
  bool _busy = false, _dead = false, _disposed = false;

  static bool _told = false;

  @visibleForTesting
  static String skip = 'default';

  bool get solo => _shared != null;
  bool get dead => _dead;
  int _key(Duration d) => d.inSeconds ~/ _slot;

  /// Pas assez de connexions pour le film ET les aperçus : le film passe par le relais dès le départ,
  /// et leur prête la sienne.
  static bool get single {
    final st = AppState.I.status;
    return _full || st != null && st.maxConnections > 0 && st.maxConnections - st.activeConnections < 2;
  }

  static bool _full = false; // vu pendant un film : toutes les connexions étaient prises

  /// Reste-t-il une connexion libre ? (le film compte déjà pour une)
  static Future<bool> _room() async {
    try {
      final st = await AppState.I.api?.authenticate().timeout(const Duration(seconds: 6));
      if (st == null || st.maxConnections <= 0) return true;
      return !(_full = st.activeConnections >= st.maxConnections);
    } catch (_) {
      return true; // pas de réponse : au pire le serveur refusera l'image, jamais le film
    }
  }

  /// Pourquoi il n'y a pas d'image (affiché à la place).
  String why = '';
  DateTime _deadAt = DateTime(2000);

  void _die(String reason) {
    why = reason;
    _dead = true;
    _deadAt = DateTime.now();
    ErrorLog.add('Aperçu : $reason', null, where: 'info');
    if (!_disposed) ready.value = !ready.value; // la barre se redessine
  }

  static const _grid = 30;
  bool _filling = false, _heavy = false;
  int _ticks = 0;

  /// Pendant que le film se lit avec de l'avance : une image toutes les 30 s autour de l'endroit où on
  /// en est, une par une, pour que l'aperçu soit déjà là quand on avance.
  Future<void> fill(Duration at, Duration end) async {
    if (_busy || _disposed || _target != null) return;
    if (_dead) {
      if (DateTime.now().difference(_deadAt) < const Duration(minutes: 1)) return;
      _dead = false;
      _misses = 0;
    }
    // Petite box, 4K, ou connexion prêtée par le film : on espace, pour que ça ne se sente pas
    if (_ticks++ % (solo ? 4 : _heavy || AppState.I.lite ? 3 : 1) != 0) return;
    final here = at.inSeconds ~/ _grid;
    for (final d in const [1, 2, 3, 4, -1, 5, 6, 7, 8, -2, 9, 10, 11, 12, 13, 14, 15, 16, -3, -4]) {
      final t = Duration(seconds: (here + d) * _grid);
      if (t < Duration.zero || end > Duration.zero && t >= end || _has(_key(t))) continue;
      _busy = _filling = true;
      try {
        final shot = await _grab(t);
        if (shot != null) {
          _misses = 0;
          if (!_disposed) await _keep(shot);
        } else if (_target == null && !_dead && !(solo && !_shared!.thumbs) && ++_misses >= 3) {
          _die('pas de réponse du serveur');
        }
      } catch (e) {
        _die('$e');
      }
      _busy = _filling = false;
      _release();
      if (_disposed) return _free();
      if (_target != null) {
        _present();
        unawaited(_run());
      }
      return;
    }
  }

  /// Demande l'image de [at]. Les demandes se remplacent : seule la dernière compte.
  void want(Duration at) {
    if (_disposed) return;
    final old = _target;
    if (old != null && at != old) _dir = at < old ? -1 : 1;
    _target = _aim = at;
    _present();
    if (!_busy && !_dead) _run();
  }

  /// Le film repart : on finit l'image en cours si elle ne lui prend rien, et on s'arrête.
  void done() {
    _target = null;
    if (solo) _release();
  }

  void _present() {
    final t = _aim;
    if (t == null) return;
    // L'image exacte, sinon la plus proche à moins de 20 s : on voit tout de suite quelque chose de juste
    var k = _key(t);
    for (final d in const [0, -1, 1, -2, 2, -3, 3, -4, 4]) {
      if (!_has(k + d)) continue;
      k += d;
      break;
    }
    final hit = _images[k];
    ready.value = _has(k);
    if (hit != null) image.value = hit;
    final s = _shots[k];
    if (s != null) onShot?.call(s);
  }

  Future<void> _run() async {
    _busy = true;
    var cut = 0;
    try {
      while (_target != null && !_dead && !_disposed) {
        // D'abord l'endroit visé, ensuite les deux suivants dans le même sens
        var t = _target!;
        for (var i = 0; i < 3 && _has(_key(t)); i++) {
          t += Duration(seconds: _dir * AppState.I.seekStep.clamp(_slot, 60));
        }
        if (t < Duration.zero || _has(_key(t))) break;
        final shot = await _grab(t);
        if (_disposed) return;
        if (shot == null) {
          if (_target == null) break;
          if (solo && !_shared!.thumbs) {
            // Le film avait besoin de sa connexion : on réessaie un peu après, sans insister
            if (++cut > 3) break;
            await Future<void>.delayed(const Duration(milliseconds: 500));
            continue;
          }
          if (!_dead && ++_misses >= 3) _die('pas de réponse du serveur');
          continue;
        }
        _misses = 0;
        await _keep(shot);
        _present();
      }
    } catch (e) {
      _die('$e');
    } finally {
      _busy = false;
      _release();
      if (_disposed) _free();
    }
  }

  Future<void> _keep(Shot s) async {
    if (onShot != null) {
      _shots[_key(s.at)] = s;
      if (_shots.length > 60) _shots.remove(_shots.keys.first);
      return;
    }
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(s.pixels, s.width, s.height, ui.PixelFormat.bgra8888, c.complete,
        targetWidth: s.width > width ? width : null);
    final img = await c.future;
    if (_disposed) return img.dispose();
    final k = _key(s.at);
    _images.remove(k)?.dispose();
    _images[k] = img;
    while (_images.length > 60) {
      final old = _images.keys.firstWhere((x) => _images[x] != image.value && x != k);
      _images.remove(old)?.dispose();
    }
  }

  void _release() => (_shared ?? _own)?.thumbs = false;

  Future<Shot?> _grab(Duration at) async {
    var p = _p;
    if (p == null) {
      final file = _url.startsWith('file:');
      if (!file && !solo && !await _room()) {
        // Au prochain film, il passera par le relais et prêtera sa connexion
        _die('connexions déjà toutes utilisées');
        return null;
      }
      final relay = file ? null : _shared ?? (_own = await Relay.start(_url, AppState.I.userAgent));
      if (_disposed) return null;
      relay?.thumbs = true;
      p = _p = Player(configuration: const PlayerConfiguration(vo: 'null', bufferSize: 2 * 1024 * 1024));
      // (pas de filtre pour réduire l'image : absent du décodeur Android, la vidéo se fermait aussitôt)
      // Surtout pas « images clés seulement » : le décodeur garde quelques images d'avance avant d'en rendre une,
      // et sur un vrai film il téléchargeait alors 30 à 40 s de vidéo pour chaque aperçu.
      final props = {
        'vid': 'auto', 'aid': 'no', 'sid': 'no', 'ao': 'null', 'hwdec': 'no', 'hr-seek': 'no', //
        'cache': 'no', 'demuxer-readahead-secs': '0', 'network-timeout': '60', 'keep-open': 'yes',
        'stream-lavf-o': 'reconnect=1,reconnect_streamed=1,reconnect_delay_max=4',
        'vd-lavc-threads': '2', 'vd-lavc-fast': 'yes', 'vd-lavc-skiploopfilter': 'all', 'vd-lavc-skipframe': skip,
      };
      for (final e in props.entries) {
        try {
          await (p.platform as dynamic).setProperty(e.key, e.value);
        } catch (_) {}
      }
      if (!_told) p.stream.error.listen((e) => ErrorLog.add('Aperçu : $e', null, where: 'info'));
      await p.open(Media(relay?.thumbUrl ?? _url, start: at), play: false);
    } else {
      (_shared ?? _own)?.thumbs = true;
      await p.seek(at);
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    Future<String> get(String k) async => '${await (p!.platform as dynamic).getProperty(k)}';
    final clock = Stopwatch()..start();
    final first = !_told;
    while (clock.elapsed < const Duration(seconds: 12)) {
      if (_disposed || solo && !_shared!.thumbs) return null; // le film a repris la connexion
      if (_filling && _target != null && _told) return null; // on avance pour de bon : cet endroit-là d'abord
      if (await get('seeking') == 'no' && (int.tryParse(await get('video-out-params/w')) ?? 0) > 0) {
        final w = int.parse(await get('video-out-params/w')), h = int.tryParse(await get('video-out-params/h')) ?? 0;
        final raw = await p.screenshot(format: null);
        if (raw != null && h > 0 && raw.length >= w * h * 4) {
          _told = true;
          _heavy = w > 2000;
          if (first) ErrorLog.add('Aperçu : première image en ${clock.elapsedMilliseconds} ms ($w x $h)', null, where: 'info');
          return _shot(at, raw, w, h);
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    if (first) {
      _told = true;
      ErrorLog.add("Aperçu : rien au bout de 12 s (saut ${await get('seeking')}, vidéo ${await get('video-params/w')} > ${await get('video-out-params/w')}, "
          "piste ${await get('vid')}, décodeur ${await get('video-codec')}, position ${await get('time-pos')})", null, where: 'info');
    }
    return null;
  }

  static Shot _shot(Duration at, Uint8List raw, int w, int h) {
    // mpv peut compléter chaque ligne : on enlève ce remplissage, et on rend l'image opaque
    final stride = raw.length ~/ h;
    final step = w > width * 3 ~/ 2 ? w ~/ width : 1; // on garde un point sur [step]
    final ow = w ~/ step, oh = h ~/ step;
    final px = Uint32List(ow * oh);
    final src = ByteData.sublistView(raw);
    for (var y = 0, i = 0; y < oh; y++) {
      var from = y * step * stride;
      for (var x = 0; x < ow; x++, from += step * 4) {
        px[i++] = src.getUint32(from, Endian.little) | 0xFF000000;
      }
    }
    return (at: at, width: ow, height: oh, pixels: px.buffer.asUint8List());
  }

  void _free() {
    _p?.dispose();
    _p = null;
    _own?.close();
    _own = null;
  }

  void dispose() {
    _disposed = true;
    _target = null;
    onShot = null;
    _release();
    if (!_busy) _free();
    image.value = null;
    for (final i in _images.values) {
      i.dispose();
    }
    _images.clear();
    _shots.clear();
  }
}
