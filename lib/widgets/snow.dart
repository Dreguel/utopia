import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/fluidity.dart';
import '../core/native.dart';

/// Neige du fond de Noël : des flocons tombent derrière la page et s'accumulent en bas tant qu'on
/// se promène dans l'appli. Elle tombe sans jamais s'arrêter. Lancer une lecture fait tout fondre ([melt]).
/// Congères et flocons sont de vraies images (tool/neige) : tout tient en trois dessins par image.
/// Une seule horloge pour toutes les pages : la neige continue d'un écran à l'autre.
class Snow extends ChangeNotifier {
  Snow._();
  static final I = Snow._();

  double time = 0; // avance seulement quand la neige est visible
  double fallen = 0; // secondes de neige accumulée
  int _layers = 0, _fronts = 0;
  Timer? _timer;

  /// Qualité, de 0 (tout) à 4 (le minimum) : baisse toute seule si l'appareil peine. La neige ne s'arrête jamais.
  int level = 0;
  static const _count = [150, 90, 60, 40, 24], _ms = [33, 33, 50, 66, 100];

  /// Mesures du robot : niveau imposé, ou aucune neige (-1).
  void fix(int l) {
    _off = l < 0;
    level = math.max(0, l);
    Fluidity.relief = null;
    _off ? _timer?.cancel() : _start();
    notifyListeners();
  }

  bool _off = false;

  bool _lighten() {
    if (level >= _count.length - 1) return false;
    level++;
    _start();
    return true;
  }

  void _start() {
    _timer?.cancel();
    final step = Duration(milliseconds: _ms[level]);
    _timer = Timer.periodic(step, (_) => _tick(step.inMilliseconds / 1000));
  }

  /// Un film se lance : on repart d'un sol nu.
  static void melt() => I.fallen = 0;

  /// Part de la hauteur de l'écran couverte : vite visible, puis de plus en plus lente.
  double get depth => 0.20 * (1 - math.exp(-fallen / 600));

  List<ui.Image>? _art; // flocons, congère du fond, congère de devant
  bool _loading = false;

  Future<void> load() async {
    if (_art != null || _loading) return;
    _loading = true;
    try {
      _art = [
        for (final n in ['flocons.png', 'sol1.webp', 'sol2.webp'])
          await rootBundle.load('assets/neige_$n').then((b) async {
            final codec = await ui.instantiateImageCodec(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
            final img = (await codec.getNextFrame()).image;
            codec.dispose();
            return img;
          }),
      ];
      notifyListeners();
    } catch (_) {
      _loading = false; // on réessaiera à la page suivante
    }
  }

  void _attach() {
    load();
    if (_layers++ > 0) return;
    level = math.max(level, AppState.I.lite ? 2 : (Native.isTv ? 1 : 0));
    Fluidity.relief = _lighten;
    _start();
  }

  void _detach() {
    if (--_layers > 0) return;
    _timer?.cancel();
    _timer = null;
    Fluidity.relief = null;
  }

  void _tick(double dt) {
    final st = WidgetsBinding.instance.lifecycleState;
    if (st != null && st != AppLifecycleState.resumed) return;
    fallen += dt;
    time += dt;
    notifyListeners();
  }
}

class SnowLayer extends StatefulWidget {
  /// Accueil TV : la grande image et ses dégradés cachent le fond, la neige passe donc juste
  /// au-dessus ; celle de la page se tait pendant ce temps.
  final bool front;
  const SnowLayer({super.key, this.front = false});

  @override
  State<SnowLayer> createState() => _SnowLayerState();
}

class _SnowLayerState extends State<SnowLayer> {
  bool _on = false;

  void _set(bool on) {
    if (on == _on) return;
    _on = on;
    if (widget.front) Snow.I._fronts += on ? 1 : -1;
    on ? Snow.I._attach() : Snow.I._detach();
  }

  @override
  void dispose() {
    _set(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Page cachée derrière une autre (ou derrière le lecteur) : tout s'arrête
    _set(TickerMode.of(context));
    return IgnorePointer(
      child: RepaintBoundary(child: CustomPaint(painter: _SnowPainter(widget.front), size: Size.infinite)),
    );
  }
}

class _SnowPainter extends CustomPainter {
  final bool front;
  _SnowPainter(this.front) : super(repaint: Snow.I);

  static const _cell = 96.0;

  /// Flocons : place, hauteur, distance (0 loin, 1 tout près), hasard. Beaucoup de loin, peu de près.
  static final _flakes = () {
    final r = math.Random(24);
    return List.generate(150, (i) => (r.nextDouble(), r.nextDouble(), math.pow(r.nextDouble(), 3.4).toDouble(), r.nextDouble()));
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final art = Snow.I._art;
    if (art == null || Snow.I._off || size.isEmpty || !front && Snow.I._fronts > 0) return;
    final t = Snow.I.time, w = size.width, h = size.height, deep = Snow.I.depth * h;
    final fine = Snow.I.level == 0 ? FilterQuality.medium : FilterQuality.low;

    // Le tapis : deux vraies congères, celle du fond un peu plus haute et dans l'ombre
    if (deep > 1 && Snow.I.level < 3) _drift(canvas, size, art[2], deep * 1.22, Paint()..filterQuality = fine);

    // Les flocons, en un seul dessin. Le vent souffle par vagues, plus fort sur les flocons proches.
    final n = Snow._count[Snow.I.level], u = size.shortestSide / 540;
    final xf = Float32List(n * 4), src = Float32List(n * 4), col = Int32List(n);
    final wind = 26 * math.sin(t * 0.11) + 11 * math.sin(t * 0.29 + 1.7);
    for (var i = 0; i < n; i++) {
      final (x0, y0, z, r) = _flakes[i];
      final d = (4.5 + 25 * z) * u.clamp(0.85, 1.6); // diamètre
      final fall = (26 + 78 * z) * (0.85 + 0.3 * r); // points par seconde
      final span = h + 60, wide = w + 80;
      final y = (y0 * span + t * fall) % span - 30;
      final x = (x0 * wide + t * 7 * (0.4 + z) + wind * (0.5 + 1.6 * z) + (5 + 9 * z) * math.sin(t * (0.5 + 0.7 * r) + r * 40)) % wide - 40;
      final a = r * 6.28 + t * (r - 0.5) * 0.9, s = d / (_cell * 0.62);
      final c = math.cos(a) * s, q = math.sin(a) * s;
      xf[i * 4] = c;
      xf[i * 4 + 1] = q;
      xf[i * 4 + 2] = x - c * _cell / 2 + q * _cell / 2;
      xf[i * 4 + 3] = y - q * _cell / 2 - c * _cell / 2;
      // Nets au milieu, flous tout près comme dans un objectif
      final k = z > 0.62 ? 6 + i % 2 : (z > 0.34 ? 4 + i % 2 : i % 4);
      src[i * 4] = (k % 4) * _cell;
      src[i * 4 + 1] = (k ~/ 4) * _cell;
      src[i * 4 + 2] = src[i * 4] + _cell;
      src[i * 4 + 3] = src[i * 4 + 1] + _cell;
      final light = z > 0.62 ? 0.30 + 0.25 * r : 0.62 + 0.38 * math.min(1, z * 3.2);
      col[i] = Color.fromRGBO(255, 255, 255, light).toARGB32();
    }
    canvas.drawRawAtlas(art[0], xf, src, col, BlendMode.modulate, null, Paint()..filterQuality = fine);

    if (deep > 1) _drift(canvas, size, art[1], deep, Paint()..filterQuality = fine);
  }

  /// Une congère dont la crête monte à [deep] du bas. L'image garde ses proportions, les côtés sont coupés.
  static void _drift(Canvas canvas, Size size, ui.Image img, double deep, Paint p) {
    const crest = 0.09; // haut de l'image, au-dessus des bosses
    final need = size.height * 0.27; // assez haut pour la couche la plus épaisse
    final scale = math.max(size.width / img.width, need / (img.height * (1 - crest)));
    final iw = img.width * scale, ih = img.height * scale;
    canvas.drawImageRect(img, Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH((size.width - iw) / 2, size.height - deep - ih * crest, iw, ih), p);
  }

  @override
  bool shouldRepaint(_SnowPainter o) => o.front != front;
}
