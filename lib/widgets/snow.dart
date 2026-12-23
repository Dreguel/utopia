import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/theme.dart';

/// Neige du fond de Noël : des flocons tombent derrière la page et s'accumulent en bas tant qu'on
/// se promène dans l'appli. Lancer une lecture fait tout fondre ([melt]).
/// Une seule horloge pour toutes les pages : la neige continue d'un écran à l'autre.
class Snow extends ChangeNotifier {
  Snow._();
  static final I = Snow._();

  double time = 0; // avance seulement quand la neige est visible
  double fallen = 0; // secondes de neige accumulée
  int _layers = 0, _fronts = 0;
  Timer? _timer;
  DateTime _busyUntil = DateTime(0);

  /// Un film se lance : on repart d'un sol nu.
  static void melt() => I.fallen = 0;

  /// Part de la hauteur de l'écran couverte : vite visible, puis de plus en plus lente.
  double get depth => 0.36 * (1 - math.exp(-fallen / 900));

  void _attach() {
    if (_layers++ > 0) return;
    HardwareKeyboard.instance.addHandler(_onKey);
    final step = Duration(milliseconds: AppState.I.lite ? 66 : (AppState.I.fades ? 33 : 50));
    _timer = Timer.periodic(step, (_) => _tick(step.inMilliseconds / 1000));
  }

  void _detach() {
    if (--_layers > 0) return;
    HardwareKeyboard.instance.removeHandler(_onKey);
    _timer?.cancel();
    _timer = null;
  }

  /// Appareil modeste : la neige se fige pendant qu'on navigue, la sélection reste fluide.
  bool _onKey(KeyEvent e) {
    if (!AppState.I.fades) _busyUntil = DateTime.now().add(const Duration(milliseconds: 260));
    return false;
  }

  void _tick(double dt) {
    final st = WidgetsBinding.instance.lifecycleState;
    if (st != null && st != AppLifecycleState.resumed) return;
    fallen += dt;
    if (DateTime.now().isBefore(_busyUntil)) return;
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
      child: RepaintBoundary(child: CustomPaint(painter: _SnowPainter(C.bg, AppState.I.lite, widget.front), size: Size.infinite)),
    );
  }
}

class _SnowPainter extends CustomPainter {
  final Color bg;
  final bool lite, front;
  _SnowPainter(this.bg, this.lite, this.front) : super(repaint: Snow.I);

  /// Flocons : place de départ, vitesse, balancement, phase (toujours les mêmes).
  static final _flakes = () {
    final r = math.Random(24);
    return List.generate(96, (i) => (r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble()));
  }();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || !front && Snow.I._fronts > 0) return;
    final t = Snow.I.time, w = size.width, h = size.height;
    Offset at((double, double, double, double) f, double speed, double sway) {
      final y = (f.$2 + t * speed * (0.75 + 0.5 * f.$3)) % 1.0;
      final x = (f.$1 + sway * math.sin(t * (0.35 + 0.5 * f.$4) + f.$4 * 6.28)) % 1.0;
      return Offset(x * w, y * (h + 24) - 12);
    }

    // Trois profondeurs de points : trois dessins seulement, même sur une TV
    final n = lite ? 14 : 26;
    for (final (k, width, speed, a) in [(0, 2.2, 0.028, 0.34), (1, 3.4, 0.042, 0.5), (2, 5.0, 0.060, 0.62)]) {
      final pts = Float32List(n * 2);
      for (var i = 0; i < n; i++) {
        final p = at(_flakes[k * 26 + i], speed, 0.014 + 0.008 * k);
        pts[i * 2] = p.dx;
        pts[i * 2 + 1] = p.dy;
      }
      canvas.drawRawPoints(
          ui.PointMode.points,
          pts,
          Paint()
            ..color = Colors.white.withValues(alpha: a)
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round);
    }

    // Quelques vrais flocons à six branches, qui tournent doucement
    final m = lite ? 6 : 12;
    final lines = Float32List(m * 6 * 3 * 4);
    var j = 0;
    void line(Offset a, Offset b) {
      lines[j++] = a.dx;
      lines[j++] = a.dy;
      lines[j++] = b.dx;
      lines[j++] = b.dy;
    }

    for (var i = 0; i < m; i++) {
      final f = _flakes[80 + i], c = at(f, 0.034, 0.02), r = 6.0 + 7 * f.$3;
      final spin = t * (f.$4 - 0.5) * 0.7 + f.$1 * 6;
      for (var b = 0; b < 6; b++) {
        final d = spin + b * math.pi / 3, mid = c + Offset.fromDirection(d, r * 0.58);
        line(c, c + Offset.fromDirection(d, r));
        line(mid, mid + Offset.fromDirection(d + 0.85, r * 0.36));
        line(mid, mid + Offset.fromDirection(d - 0.85, r * 0.36));
      }
    }
    canvas.drawRawPoints(
        ui.PointMode.lines,
        lines,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.55)
          ..strokeWidth = 1.3
          ..strokeCap = StrokeCap.round);

    // Le tapis de neige : deux dunes, teintées par le fond pour que les textes restent lisibles
    final deep = Snow.I.depth * h;
    if (deep < 0.8) return;
    final (back, _) = _dune(size, deep * 1.12, 1.7);
    canvas.drawPath(back, Paint()..color = Color.lerp(bg, Colors.white, 0.20)!);
    final (front, crest) = _dune(size, deep, 0);
    canvas.drawPath(front, Paint()..color = Color.lerp(bg, Colors.white, 0.32)!);
    canvas.drawPath(
        crest,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.min(3.0, 1 + deep * 0.05)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  static (Path, Path) _dune(Size size, double deep, double phase) {
    final crest = Path();
    final bump = math.min(deep * 0.45, 26.0); // le relief se creuse, puis se stabilise
    const n = 32;
    for (var i = 0; i <= n; i++) {
      final x = i / n;
      final wave = 0.5 * math.sin(x * 5.1 + phase * 2) + 0.32 * math.sin(x * 11.7 + 1.3 + phase) + 0.18 * math.sin(x * 23 + phase * 3);
      final y = size.height - deep - bump * wave;
      i == 0 ? crest.moveTo(0, y) : crest.lineTo(x * size.width, y);
    }
    return (
      Path.from(crest)
        ..lineTo(size.width, size.height + 2)
        ..lineTo(0, size.height + 2)
        ..close(),
      crest,
    );
  }

  @override
  bool shouldRepaint(_SnowPainter o) => o.bg != bg || o.lite != lite;
}
