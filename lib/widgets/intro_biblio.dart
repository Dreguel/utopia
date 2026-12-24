import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/native.dart';
import 'intro_biblio_plan.dart';
import 'intro_films.dart';

/// Intro « Bibliothèque » : une vidéo 3D (tool/biblio) dont un plan est dessiné ici, en direct, avec
/// les affiches du catalogue. De [from] à [to], la vidéo s'efface et laisse voir ce plan ; le son continue.
class BiblioShot {
  final ui.Image plate; // le décor sans les films
  final FilmWall wall; // les affiches
  BiblioShot(this.plate, this.wall);

  static const from = 13.0, to = 16.6, end = 26.8;

  void dispose() {
    plate.dispose();
    wall.dispose();
  }

  static Future<BiblioShot?> load() async {
    final wall = await FilmWall.load();
    if (wall == null) return null;
    try {
      final b = await rootBundle.load('assets/intro_biblio_mur.jpg');
      final codec = await ui.instantiateImageCodec(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
      final img = (await codec.getNextFrame()).image;
      codec.dispose();
      return BiblioShot(img, wall);
    } catch (_) {
      wall.dispose();
      return null; // la vidéo a sa propre version de ce plan
    }
  }
}

/// Horloge qui suit la vidéo sans jamais sauter ni reculer. La position donnée par l'appareil est
/// irrégulière : on avance d'un pas égal, un peu plus vite ou un peu moins vite pour la rejoindre.
class VideoClock extends ValueNotifier<double> {
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _late = 0; // retard restant à rattraper, en secondes
  bool _started = false;
  VideoClock(TickerProvider vsync) : super(0) {
    _ticker = vsync.createTicker(tick);
  }

  bool get started => _started;

  @visibleForTesting
  void tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (dt <= 0) return;
    final fix = (_late * 1.6).clamp(-0.18, 0.18) * dt; // 18 % au plus : invisible à l'œil
    _late -= fix;
    value += dt + fix;
  }

  /// Position mesurée de la vidéo.
  void follow(double now) {
    final gap = now - value;
    if (!_started) {
      _started = true;
      value = now;
      _last = Duration.zero;
      _ticker.start();
    } else if (gap.abs() > 0.8) {
      value = now;
      _late = 0;
    } else {
      _late += (gap - _late) * 0.35; // une mesure isolée compte peu
    }
  }

  void stop() => _ticker.stop();

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

class BiblioShotPainter extends CustomPainter {
  /// Position dans la vidéo, en secondes.
  final ValueListenable<double> clock;
  final BiblioShot shot;
  BiblioShotPainter(this.clock, this.shot) : super(repaint: clock);

  static const _flight = 0.55;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF050302));
    var t = clock.value - BiblioShot.from;
    // Répétition derrière la vidéo, sans être vu : la puce graphique charge les images maintenant,
    // pas au moment où le plan apparaît
    if (clock.value > 1.2 && clock.value < 1.9) t = (clock.value - 1.2) * 5;
    if (t < -0.4 || t > BiblioShot.to - BiblioShot.from + 0.4) return;
    final k = t.clamp(0.0, 3.6);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.transform(_view(k, size));
    canvas.drawImageRect(shot.plate, Offset.zero & Size(shot.plate.width.toDouble(), shot.plate.height.toDouble()),
        const Rect.fromLTWH(0, 0, planW, planH), Paint()..filterQuality = FilterQuality.medium);

    // Rangées d'abord, puis celles qui arrivent par-dessus. L'ombre de toutes, puis les images.
    final n = planCases.length;
    final order = [
      for (final c in planCases)
        if (c[2] <= k) c,
      for (final c in planCases)
        if (c[2] > k && c[2] - k < _flight) c,
    ];
    final xf = Float32List(n * 4), sh = Float32List(n * 4), src = Float32List(n * 4), col = Int32List(n), dark = Int32List(n);
    const s0 = planCw / FilmWall.w;
    var j = 0;
    for (final c in order) {
      final left = c[2] - k; // secondes avant de se poser
      final u = left <= 0 ? 0.0 : left / _flight, e = math.pow(u, 1.7).toDouble();
      final flash = c[2] > 0 && left <= 0 ? math.exp(left / 0.10) : 0.0;
      final x = c[0] + math.cos(c[3]) * 520 * e, y = c[1] - (60 + 300 * math.sin(c[3])) * e;
      final a = c[4] * 1.5 * e, s = s0 * (1 + 1.7 * e + 0.05 * flash);
      _put(xf, j, x, y, a, s);
      final d = 3.0 + 46 * e;
      _put(sh, j, x + d * 0.6, y + d, a, s * (1.03 + 0.10 * e));
      final i = ((c[0] / planCw).round() * 7 + (c[1] / planCh).round() * 11) % FilmWall.count;
      final sx = (i % FilmWall.cols) * FilmWall.w.toDouble(), sy = (i ~/ FilmWall.cols) * FilmWall.h.toDouble();
      src[j * 4] = sx + 1;
      src[j * 4 + 1] = sy + 1;
      src[j * 4 + 2] = sx + FilmWall.w - 1;
      src[j * 4 + 3] = sy + FilmWall.h - 1;
      // Lumière chaude qui tombe d'en haut, éclat quand l'affiche se pose
      final l = (1.0 - 0.20 * (c[1] / planH) + 0.20 * flash).clamp(0.0, 1.0);
      final show = ((_flight - math.max(0, left)) / 0.05).clamp(0.0, 1.0);
      col[j] = Color.fromRGBO((255 * l).round(), (246 * l).round(), (232 * l).round(), show).toARGB32();
      dark[j] = Color.fromRGBO(0, 0, 0, (0.55 - 0.30 * e) * show).toARGB32();
      j++;
    }
    if (j > 0) {
      final rects = Float32List.sublistView(src, 0, j * 4);
      final p = Paint()..filterQuality = FilterQuality.medium;
      canvas.drawRawAtlas(shot.wall.sheet, Float32List.sublistView(sh, 0, j * 4), rects, Int32List.sublistView(dark, 0, j), BlendMode.modulate, null, p);
      canvas.drawRawAtlas(shot.wall.sheet, Float32List.sublistView(xf, 0, j * 4), rects, Int32List.sublistView(col, 0, j), BlendMode.modulate, null, p);
    }
    canvas.restore();
    if (Native.isTv) return; // les deux voiles plein écran coûtent trop cher sur une TV
    // Un reflet qui glisse sur les affiches, et les bords plus sombres comme dans la vidéo
    final r = Offset.zero & size, g = -0.3 + 1.6 * k / 3.6;
    canvas.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(begin: const Alignment(-1, -0.6), end: const Alignment(1, 0.6), colors: const [
            Color(0x00FFE2B8),
            Color(0x24FFE2B8),
            Color(0x00FFE2B8),
          ], stops: [
            (g - 0.22).clamp(0.0, 1.0),
            g.clamp(0.0, 1.0),
            (g + 0.22).clamp(0.0, 1.0),
          ]).createShader(r));
    canvas.drawRect(
        r,
        Paint()
          ..shader = const RadialGradient(radius: 0.95, colors: [Color(0x00000000), Color(0x00000000), Color(0x78000000)], stops: [0, 0.5, 1])
              .createShader(r));
  }

  static void _put(Float32List o, int j, double x, double y, double angle, double scale) {
    final c = math.cos(angle) * scale, s = math.sin(angle) * scale;
    const ax = FilmWall.w / 2, ay = FilmWall.h / 2;
    o[j * 4] = c;
    o[j * 4 + 1] = s;
    o[j * 4 + 2] = x - c * ax + s * ay;
    o[j * 4 + 3] = y - s * ax - c * ay;
  }

  /// Passage de la planche (à plat sur le mur) à l'écran, par la caméra de la vidéo.
  static Float64List _view(double k, Size size) {
    final f = (k * 10).clamp(0.0, planCamera.length - 1.001), i = f.floor(), q = f - i;
    final a = planCamera[i], b = planCamera[i + 1];
    double v(int n) => a[n] + (b[n] - a[n]) * q;
    // Écran large : même cadrage que la vidéo. Écran haut : même hauteur, les côtés sont coupés.
    final focal = math.max(size.width, size.height * 16 / 9) * 27 / 36;
    // Point du mur pour la case (x, y) : (planX0 + x/px, planY, planZ1 - y/px), vu depuis la caméra
    List<double> axis(int n) {
      final ex = v(n), ey = v(n + 1), ez = v(n + 2);
      return [ex / planPx, -ez / planPx, (planX0 - v(1)) * ex + (planY - v(2)) * ey + (planZ1 - v(3)) * ez];
    }

    final right = axis(4), up = axis(7), fwd = axis(10);
    final m = Float64List(16)..[10] = 1;
    for (final (c, n) in [(0, 0), (4, 1), (12, 2)]) {
      m[c] = size.width / 2 * fwd[n] + focal * right[n];
      m[c + 1] = size.height / 2 * fwd[n] - focal * up[n];
      m[c + 3] = fwd[n];
    }
    return m;
  }

  @override
  bool shouldRepaint(BiblioShotPainter o) => o.shot != shot;
}
