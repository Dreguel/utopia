import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/fluidity.dart';
import '../core/look.dart';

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

  /// Chaque pas de la neige fait redessiner tout l'écran. Elle ne prend donc jamais plus du tiers du
  /// temps de l'appareil : 30 pas par seconde s'il est rapide, moins s'il peine. Elle ne s'arrête jamais.
  static Duration step(double cost, {bool lite = false}) =>
      Duration(microseconds: (cost * 3).clamp(lite ? 66000.0 : 33000.0, 160000.0).round());

  /// Appareil lent : moins de flocons, dessin plus simple.
  bool get _light => AppState.I.lite || Fluidity.cost > 14000;

  void _next() {
    final d = step(Fluidity.cost, lite: AppState.I.lite);
    _timer = Timer(d, () {
      _tick(d.inMicroseconds / 1e6);
      if (_layers > 0) _next();
    });
  }

  /// Un film se lance : on repart d'un sol nu.
  static void melt() => I.fallen = 0;

  /// Part de la hauteur de l'écran couverte : vite visible, puis de plus en plus lente.
  double get depth => 0.13 * (1 - math.exp(-fallen / 420));

  /// Dessins d'une saison (assets/saison_*.png), chargés quand on en a besoin.
  static final _seasons = <String, ui.Image>{};
  static final _asked = <String>{};
  static ui.Image? season(String name) => _seasons[name];

  Future<void> loadSeason(String name) async {
    if (name.isEmpty || !_asked.add(name)) return;
    try {
      final b = await rootBundle.load('assets/saison_$name.png');
      final codec = await ui.instantiateImageCodec(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
      _seasons[name] = (await codec.getNextFrame()).image;
      codec.dispose();
      notifyListeners();
    } catch (_) {
      _asked.remove(name);
    }
  }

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
    Look.cur.fall.isEmpty ? load() : loadSeason(Look.cur.fall);
    if (_layers++ > 0) return;
    _next();
  }

  void _detach() {
    if (--_layers > 0) return;
    _timer?.cancel();
    _timer = null;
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
    if (Look.cur.fall.isNotEmpty) Snow.I.loadSeason(Look.cur.fall);
    if (Look.cur.snow) Snow.I.load();
    return IgnorePointer(
      child: RepaintBoundary(child: CustomPaint(painter: _SnowPainter(widget.front), size: Size.infinite)),
    );
  }
}

class SeasonSwarm {
  /// Pour l'intro d'une fête.
  static void paint(Canvas canvas, Size size, String kind, double t, double alpha, {double gust = 0}) {
    final img = Snow.season(kind);
    if (img != null && alpha > .01) _SnowPainter.swarm(canvas, size, img, kind, t, 44, alpha, FilterQuality.medium, gust: gust);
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
    if (!Look.cur.snow && Look.cur.fall.isNotEmpty) return _season(canvas, size, Look.cur.fall);
    final art = Snow.I._art;
    if (art == null || size.isEmpty || !front && Snow.I._fronts > 0) return;
    final t = Snow.I.time, w = size.width, h = size.height, deep = Snow.I.depth * h;
    final fine = AppState.I.fades ? FilterQuality.medium : FilterQuality.low;

    // Le tapis : deux vraies congères, celle du fond un peu plus haute et dans l'ombre
    if (deep > 1) _drift(canvas, size, art[2], deep * 1.22, Paint()..filterQuality = fine);

    // Les flocons, en un seul dessin. Le vent souffle par vagues, plus fort sur les flocons proches.
    final light = Snow.I._light, n = light ? 60 : (AppState.I.fades ? 150 : 90), u = size.shortestSide / 540;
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
      final alpha = z > 0.62 ? 0.30 + 0.25 * r : 0.62 + 0.38 * math.min(1, z * 3.2);
      col[i] = Color.fromRGBO(255, 255, 255, alpha).toARGB32();
    }
    canvas.drawRawAtlas(art[0], xf, src, col, BlendMode.modulate, null, Paint()..filterQuality = fine);

    if (deep > 1) _drift(canvas, size, art[1], deep, Paint()..filterQuality = fine);
  }

  void _season(Canvas canvas, Size size, String kind) {
    final img = Snow.season(kind);
    if (img == null || size.isEmpty || !front && Snow.I._fronts > 0) return;
    swarm(canvas, size, img, kind, Snow.I.time, Snow.I._light ? 16 : (AppState.I.fades ? 34 : 24), 1, AppState.I.fades ? FilterQuality.medium : FilterQuality.low);
  }

  /// Cœurs et pétales tombent en se balançant, les lumières d'été montent, les chauves-souris traversent.
  static void swarm(Canvas canvas, Size size, ui.Image img, String kind, double t, int n, double alpha, FilterQuality q, {double gust = 0}) {
    final w = size.width, h = size.height, u = size.shortestSide / 540;
    final xf = Float32List(n * 4), src = Float32List(n * 4), col = Int32List(n);
    for (var i = 0; i < n; i++) {
      final (x0, y0, z, r) = _flakes[i];
      final near = i % 8 > 5; // les deux derniers dessins sont flous : tout près
      var cell = i % 8, d = (near ? 46 + 30 * r : 15 + 24 * math.sqrt(z) + 6 * r) * u.clamp(.85, 1.7);
      final span = h + 140, wide = w + 160, go = .55 + .45 * r + z;
      var y = (y0 * span + t * 24 * go) % span - 70;
      var x = (x0 * wide + 22 * math.sin(t * (.35 + .4 * r) + r * 40)) % wide - 80;
      var a = math.sin(t * (.5 + .5 * r) + r * 30) * .55;
      if (kind == 'ete') {
        y = h - y;
        a = 0;
        d *= 1.25;
      } else if (kind == 'halloween' && (cell == 0 || cell == 1 || cell == 3 || cell == 4 || cell == 6)) {
        final dir = i.isEven ? 1 : -1, run = (x0 * wide + t * (46 + 70 * r)) % wide - 80;
        x = dir > 0 ? run : w - run;
        y = h * (.06 + .8 * y0) + 26 * u * math.sin(t * 1.3 + r * 20);
        a = .22 * math.sin(t * 1.3 + r * 20 + 1.2) * dir;
        // Les ailes battent : ouvertes, à demi, repliées
        if (cell != 6) cell = const [0, 3, 1, 3][((t * (5 + 3 * r) + r * 9) % 4).floor()];
        d *= 1.5;
      }
      x += gust * (x0 - .5) * w;
      y += gust * (y0 - .5) * h * .6;
      final s = d / (_cell * .72), c = math.cos(a) * s, k = math.sin(a) * s;
      xf[i * 4] = c;
      xf[i * 4 + 1] = k;
      xf[i * 4 + 2] = x - c * _cell / 2 + k * _cell / 2;
      xf[i * 4 + 3] = y - k * _cell / 2 - c * _cell / 2;
      src[i * 4] = (cell % 4) * _cell;
      src[i * 4 + 1] = (cell ~/ 4) * _cell;
      src[i * 4 + 2] = src[i * 4] + _cell;
      src[i * 4 + 3] = src[i * 4 + 1] + _cell;
      final twinkle = kind == 'ete' ? .45 + .55 * (.5 + .5 * math.sin(t * (1 + r) + r * 50)) : 1.0;
      col[i] = Color.fromRGBO(255, 255, 255, (near ? .38 : .5 + .35 * r) * twinkle * alpha).toARGB32();
    }
    canvas.drawRawAtlas(img, xf, src, col, BlendMode.modulate, null, Paint()..filterQuality = q);
  }

  /// Une congère dont la crête monte à [deep] du bas. L'image garde ses proportions, les côtés sont coupés.
  static void _drift(Canvas canvas, Size size, ui.Image img, double deep, Paint p) {
    const crest = 0.09; // haut de l'image, au-dessus des bosses
    final need = size.height * 0.18; // assez haut pour la couche la plus épaisse
    final scale = math.max(size.width / img.width, need / (img.height * (1 - crest)));
    final iw = img.width * scale, ih = img.height * scale;
    canvas.drawImageRect(img, Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH((size.width - iw) / 2, size.height - deep - ih * crest, iw, ih), p);
  }

  @override
  bool shouldRepaint(_SnowPainter o) => o.front != front;
}
