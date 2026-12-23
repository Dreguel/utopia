import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Silhouette du père Noël, de son traîneau et de ses rennes (dessin original, en tracés).
/// Repère : le traîneau est à l'origine, l'attelage part vers la droite sur environ 480 unités.
class Sleigh {
  static const width = 480.0, middle = 172.0;

  static Path _p(String d) {
    final path = Path();
    for (final m in RegExp(r'([MLCZ])([^MLCZ]*)').allMatches(d)) {
      final v = [for (final x in m[2]!.trim().split(RegExp(r'\s+'))) if (x.isNotEmpty) double.parse(x)];
      switch (m[1]) {
        case 'M':
          path.moveTo(v[0], v[1]);
        case 'L':
          path.lineTo(v[0], v[1]);
        case 'C':
          path.cubicTo(v[0], v[1], v[2], v[3], v[4], v[5]);
        default:
          path.close();
      }
    }
    return path;
  }

  static final _body = [
    _p('M-34 -4 C-37 -17 -21 -20 -8 -17 C6 -14 17 -17 25 -27 C29 -33 31 -40 36 -45 C39 -48 44 -49 48 -46 L60 -38 C62 -36 61 -32 57 -32 L48 -33 C43 -31 42 -24 40 -16 C38 -5 31 2 20 3 C8 6 -6 0 -16 3 C-27 7 -34 4 -34 -4Z'),
    _p('M-32 -12 C-39 -20 -45 -17 -44 -11 L-34 -5Z'),
    _p('M39 -44 L29 -51 L34 -40Z'),
  ];
  static final _front = [
    _p('M16 -8 C28 -6 34 2 44 5 L63 -3 C66 -3 66 0 64 1 L46 12 C36 10 24 8 12 4Z'),
    _p('M12 -6 C24 0 30 10 38 15 L54 13 C57 14 56 17 54 17 L36 22 C26 16 14 10 6 3Z'),
  ];
  static final _back = [
    _p('M-20 -12 C-34 -6 -40 4 -49 9 L-68 9 C-71 10 -70 13 -68 13 L-46 16 C-36 10 -24 8 -12 3Z'),
    _p('M-16 -8 C-28 0 -30 10 -38 17 L-55 25 C-57 27 -55 30 -53 29 L-33 23 C-26 14 -16 10 -8 3Z'),
  ];
  static final _antlers = [
    _p('M42 -47 C38 -58 31 -63 21 -67'),
    _p('M38 -56 L41 -68'),
    _p('M31 -62 L31 -74'),
    _p('M45 -47 C44 -58 49 -64 47 -76'),
    _p('M45.5 -58 L55 -67'),
    _p('M47.5 -66 L41 -74'),
  ];
  static final _sled = [
    _p('M-64 -26 C-54 -26 -50 -14 -44 -8 L12 -8 C24 -8 26 -20 40 -22 C41 -24 45 -22 44 -19 C41 0 30 16 10 18 L-42 18 C-60 14 -66 -8 -70 -18 C-71 -24 -68 -26 -64 -26Z'),
    _p('M-58 -14 C-66 -34 -54 -48 -42 -50 L-46 -58 L-34 -57 L-37 -50 C-24 -46 -18 -30 -22 -8Z'),
    _p('M-26 -6 C-32 -30 -20 -42 -7 -41 C8 -40 13 -22 11 -6Z'),
    _p('M-6 -34 C6 -34 14 -28 24 -27 C28 -27 29 -21 25 -20 C14 -18 2 -20 -8 -22Z'),
    _p('M-13 -48 C-14 -58 -5 -60 0 -58 C5 -56 6 -52 5 -49 C8 -49 8 -46 5 -45 C10 -38 6 -28 -1 -26 C-8 -28 -13 -38 -13 -48Z'),
    _p('M-15 -51 C-16 -62 -24 -67 -33 -64 C-26 -75 -4 -74 6 -53 C2 -56 -8 -56 -15 -51Z'),
  ];
  static final _runners = [
    _p('M-66 30 L34 30 C54 30 60 18 50 11'),
    _p('M-44 18 L-46 30'),
    _p('M-12 18 L-12 30'),
    _p('M18 17 L22 30'),
  ];

  static void _reindeer(Canvas c, double phase, Paint fill, Paint line) {
    final swing = 0.30 * (0.5 + 0.5 * math.sin(phase));
    c.save();
    c.rotate(0.05 * math.cos(phase));
    for (final (legs, x, y, a) in [(_front, 14.0, -2.0, swing), (_back, -14.0, -4.0, -swing)]) {
      c.save();
      c.translate(x, y);
      c.rotate(a);
      c.translate(-x, -y);
      for (final p in legs) {
        c.drawPath(p, fill);
      }
      c.restore();
    }
    for (final p in _body) {
      c.drawPath(p, fill);
    }
    for (final p in _antlers) {
      c.drawPath(p, line..strokeWidth = 2.6);
    }
    c.restore();
  }

  /// [t] en secondes : galop et balancement.
  static void paint(Canvas c, double t, Color color) {
    final fill = Paint()..color = color;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    double bob(int i) => 3 * math.sin(t * 9 - i * 0.9);
    const at = [118.0, 232.0, 346.0];
    final reins = Path()..moveTo(26, -23 + bob(0));
    for (var i = 0; i < 3; i++) {
      final b = bob(i + 1);
      reins.cubicTo(at[i] - 90, -30 + b, at[i] - 40, -26 + b, at[i] + 8, -15 + b - 6 * (i + 1));
    }
    c.drawPath(reins, line..strokeWidth = 1.3);
    for (var i = 0; i < 3; i++) {
      c.save();
      c.translate(at[i], bob(i + 1) - 6 * (i + 1));
      _reindeer(c, t * 13 + i * 1.4, fill, line);
      c.restore();
    }
    c.save();
    c.translate(0, bob(0));
    for (final p in _sled) {
      c.drawPath(p, fill);
    }
    c.drawCircle(const Offset(-34, -62), 4.2, fill); // pompon
    for (final p in _runners) {
      c.drawPath(p, line..strokeWidth = 4);
    }
    c.restore();
  }
}
