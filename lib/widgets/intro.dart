import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/look.dart';

/// Ouverture de l'appli :
/// 1. le « U » se dessine comme un ruban de lumière ;
/// 2. la petite planète apparaît, avec son anneau ;
/// 3. le U glisse à gauche et « TOPIA » se dévoile derrière lui, puis un éclat traverse le mot ;
/// 4. zoom à travers le logo et fondu vers l'appli.
/// Dessin vectoriel (net sur tous les écrans), aucune image à charger. Sur un appareil modeste,
/// pas de halo flou : seulement des tracés, déplacements et fondus. Un appui la passe.
class UtopiaIntro extends StatefulWidget {
  final Widget child;
  const UtopiaIntro({super.key, required this.child});

  static bool _played = false;

  /// Captures d'écran automatiques : forcer l'intro malgré l'environnement de test.
  static bool force = false;

  @override
  State<UtopiaIntro> createState() => _UtopiaIntroState();
}

class _UtopiaIntroState extends State<UtopiaIntro> with SingleTickerProviderStateMixin {
  late final bool _show;
  late final bool _lite;
  AnimationController? _c;

  static const bg = Color(0xFF08080E);
  static const brand = [Color(0xFF5BA0E0), Color(0xFF8B5CF6), Color(0xFFC056D0)];

  @override
  void initState() {
    super.initState();
    final testing = Platform.environment.containsKey('FLUTTER_TEST');
    _show = (UtopiaIntro.force || !UtopiaIntro._played && !testing) && Look.cur.animations;
    _lite = AppState.I.lite;
    UtopiaIntro._played = true;
    if (_show) {
      _c = AnimationController(vsync: this, duration: Duration(milliseconds: _lite ? 2000 : 2600))
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed && mounted) setState(() {});
        });
      // On laisse l'appli construire sa première page avant de lancer l'animation :
      // pas de saccade au démarrage
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 180), () {
          if (mounted && _c != null && !_c!.isAnimating && _c!.value == 0) _c!.forward();
        });
      });
      // Les touches de la télécommande passent l'intro, sans toucher au focus de l'accueil
      HardwareKeyboard.instance.addHandler(_onKey);
    }
  }

  bool _onKey(KeyEvent e) {
    final c = _c;
    if (c == null || c.isCompleted) return false;
    if (e is KeyDownEvent) _skip();
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _c?.dispose();
    super.dispose();
  }

  void _skip() {
    final c = _c;
    if (c == null || c.isCompleted) return;
    if (c.value < 0.86) c.value = 0.86; // directement au zoom de sortie
    c.forward();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final running = _show && c != null && !c.isCompleted;
    // Toujours la même structure : à la fin de l'intro, l'appli en dessous n'est PAS reconstruite
    // (sinon les profils disparaissaient puis réapparaissaient)
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        if (running)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _skip,
              child: RepaintBoundary(child: AnimatedBuilder(animation: c, builder: (context, _) => _frame(context, c.value))),
            ),
          ),
      ],
    );
  }

  double _measuredFor = -1;
  Size _wordSize = Size.zero;

  static double _seg(double t, double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  TextStyle _style(double font) => TextStyle(
        fontFamily: 'Inter',
        fontSize: font,
        fontWeight: FontWeight.w900,
        letterSpacing: font * 0.05,
        color: Colors.white,
        height: 1,
        decoration: TextDecoration.none,
      );

  Widget _frame(BuildContext context, double t) {
    final size = MediaQuery.sizeOf(context);
    final short = math.min(size.width, size.height);
    final wideScreen = size.width > size.height;

    // Taille finale du U à côté des lettres (boîte de dessin : le U en occupe ~64 % en hauteur)
    final bf = (wideScreen ? short * 0.22 : short * 0.2).clamp(70.0, 260.0);
    final bi = bf * 1.55; // taille au début, seul au centre
    final font = 0.642 * bf / 0.73;
    const word = 'TOPIA';
    if (_measuredFor != font) {
      final tp = TextPainter(text: TextSpan(text: word, style: _style(font)), textDirection: TextDirection.ltr)..layout();
      _wordSize = Size(tp.width, tp.height);
      _measuredFor = font;
      tp.dispose();
    }
    final wordW = _wordSize.width, wordH = _wordSize.height;
    final wU = 0.537 * bf;
    final gap = font * 0.07;
    final total = wU + gap + wordW;
    final cx = size.width / 2, cy = size.height / 2;
    final x0 = cx - total / 2; // bord gauche du U visible, à la fin

    final draw = _seg(t, 0.02, 0.34, Curves.easeInOutCubic); // le U se dessine
    final planet = _seg(t, 0.28, 0.44, Curves.easeOutBack); // la planète apparaît
    final move = _seg(t, 0.46, 0.66, Curves.easeInOutCubic); // le U glisse
    final reveal = _seg(t, 0.5, 0.74, Curves.easeOutCubic); // les lettres se dévoilent
    final sweep = _seg(t, 0.68, 0.86, Curves.easeInOut); // éclat sur le mot
    final out = _seg(t, 0.86, 1, Curves.easeInCubic); // zoom à travers + fondu

    final b = bi + (bf - bi) * move;
    final uc = Offset.lerp(Offset(cx, cy), Offset(x0 - 0.2315 * bf + bf / 2, cy), move)!;
    final uScale = 1.12 - 0.12 * _seg(t, 0, 0.3);
    final lettersLeft = x0 + wU + gap;

    return Opacity(
      opacity: 1 - out,
      child: ColoredBox(
        color: bg,
        child: Transform.scale(
          scale: 1 + 0.35 * out,
          child: Stack(
            children: [
              // Halo doux derrière le logo (dégradé radial, rien à flouter)
              Positioned.fill(
                child: Opacity(
                  opacity: (0.55 * _seg(t, 0.1, 0.45) * (1 - 0.4 * move)).clamp(0.0, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment((uc.dx / size.width) * 2 - 1, 0),
                        radius: 0.6,
                        colors: [const Color(0xFF8B5CF6).withAlpha(70), bg.withAlpha(0)],
                      ),
                    ),
                  ),
                ),
              ),
              // TOPIA, dévoilé de gauche à droite derrière le U
              Positioned(
                left: lettersLeft,
                top: cy - wordH / 2 + bf * 0.075,
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: reveal,
                    child: Transform.translate(
                      offset: Offset(-wordW * 0.18 * (1 - reveal), 0),
                      child: Opacity(
                        opacity: reveal,
                        child: ShaderMask(
                          blendMode: BlendMode.srcATop,
                          shaderCallback: (r) => _sweepShader(r, sweep),
                          child: ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (r) => const LinearGradient(colors: brand).createShader(r),
                            child: Text(word, style: _style(font)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Le U (dessiné)
              Positioned(
                left: uc.dx - b / 2,
                top: uc.dy - b / 2,
                width: b,
                height: b,
                child: Transform.scale(
                  scale: uScale,
                  child: CustomPaint(painter: _UPainter(draw: draw, planet: planet, glow: !_lite)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Shader _sweepShader(Rect r, double s) {
    if (s <= 0 || s >= 1) {
      return const LinearGradient(colors: [Color(0x00FFFFFF), Color(0x00FFFFFF)]).createShader(r);
    }
    final x = -0.2 + 1.4 * s;
    return LinearGradient(
      colors: const [Color(0x00FFFFFF), Color(0xB0FFFFFF), Color(0x00FFFFFF)],
      stops: [(x - 0.12).clamp(0.0, 1.0), x.clamp(0.0, 1.0), (x + 0.12).clamp(0.0, 1.0)],
    ).createShader(r);
  }
}

/// Le U de l'icône, en vecteur : deux jambages arrondis reliés par un demi-cercle,
/// avec la planète et son anneau entre les deux.
class _UPainter extends CustomPainter {
  final double draw, planet;
  final bool glow;
  _UPainter({required this.draw, required this.planet, required this.glow});

  @override
  void paint(Canvas canvas, Size size) {
    final b = size.width;
    final stroke = 0.117 * b;
    final lx = 0.29 * b, rx = 0.71 * b, top = 0.245 * b, cyArc = 0.56 * b, r = 0.21 * b;
    final path = Path()
      ..moveTo(lx, top)
      ..lineTo(lx, cyArc)
      ..arcToPoint(Offset(rx, cyArc), radius: Radius.circular(r), clockwise: false)
      ..lineTo(rx, top);
    final metric = path.computeMetrics().first;
    final part = metric.extractPath(0, metric.length * draw);
    final shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: _UtopiaIntroState.brand,
    ).createShader(Offset.zero & size);

    if (draw > 0) {
      if (glow) {
        canvas.drawPath(
          part,
          Paint()
            ..shader = shader
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke * 1.5
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
      }
      canvas.drawPath(
        part,
        Paint()
          ..shader = shader
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
    // Tête lumineuse du ruban pendant qu'il se dessine
    if (draw > 0 && draw < 1) {
      final tan = metric.getTangentForOffset(metric.length * draw);
      if (tan != null) {
        canvas.drawCircle(
          tan.position,
          stroke * 0.9,
          Paint()..shader = ui.Gradient.radial(tan.position, stroke * 0.9, [const Color(0xE6FFFFFF), const Color(0x00FFFFFF)]),
        );
      }
    }

    // Planète + anneau
    if (planet > 0) {
      final c = Offset(0.5 * b, 0.32 * b);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(planet.clamp(0.0, 1.3));
      const col = Color(0xFF7E6CF2);
      canvas.drawCircle(Offset.zero, 0.06 * b, Paint()..color = col);
      canvas.rotate(0.25 * (1 - planet.clamp(0.0, 1.0)));
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 0.23 * b, height: 0.06 * b),
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.012 * b,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_UPainter o) => o.draw != draw || o.planet != planet || o.glow != glow;
}
