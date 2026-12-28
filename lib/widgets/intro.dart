import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/look.dart';
import '../core/native.dart';
import 'common.dart' show VeilIn;
import 'intro_biblio.dart';
import 'intro_films.dart';
import 'intro_sync.dart';
import 'sleigh.dart';
import 'snow.dart';

/// Ouverture de l'appli, menée par le son (secondes) :
/// 0,00 → 1,30  le noir ; la lumière est aspirée vers le centre et trace le « U » ;
/// 1,30         le coup : éclair, onde de choc, l'éclipse s'allume derrière le U ;
/// 1,45 → 2,35  le chœur s'ouvre : le U glisse, T-O-P-I-A apparaît, la couronne respire ;
/// 1,89         la cloche : un éclat traverse le mot ;
/// 3,05 → 3,50  zoom à travers le logo, vers l'appli.
/// L'énergie du son (intro_sync.dart) pilote la lumière image par image. Tout est dessiné sans
/// calque transparent ni flou. Un appui passe l'intro.
/// Sur TV, la puce graphique est trop lente : la même animation est jouée en vidéo
/// (assets/intro_<son>.mp4, fabriquée par .github/workflows/intro.yml).
/// Éclipse 3D : la même histoire filmée en vraie 3D, en vidéo sur tous les appareils.
/// Bibliothèque : film 3D de 27 s, avec un plan dessiné en direct (intro_biblio.dart).
/// Pellicule : film 3D de 20 s, du projecteur aux lettres d'acier.
/// Nouvel An : 2026 devient 2027 sous un feu d'artifice, film de 11 s (tool/nouvelan/).
/// Saint-Valentin, Pâques, été, Halloween : l'éclipse aux couleurs de la fête, avec ses cœurs, ses fleurs…
/// Noël : d'abord la lune et le traîneau du père Noël ([UtopiaIntro.prelude] secondes), puis la même en rouge et or. « Mes films » : voir intro_films.dart.
class UtopiaIntro extends StatefulWidget {
  final Widget child;
  const UtopiaIntro({super.key, required this.child});

  static bool _played = false;

  /// Captures d'écran automatiques : forcer l'intro malgré l'environnement de test.
  static bool force = false;

  static const length = 3.5, exit = 3.05, prelude = 2.10;

  @override
  State<UtopiaIntro> createState() => _UtopiaIntroState();
}

class _UtopiaIntroState extends State<UtopiaIntro> with TickerProviderStateMixin {
  late final bool _show;
  AnimationController? _c;
  Timer? _resync;
  bool _reveal = false; // vidéo finie : l'appli apparaît sous un voile qui se dissipe
  bool _video = false; // TV et Éclipse 3D : l'intro est une vidéo, l'appli se prépare derrière
  late final String _style = AppState.I.introStyle;
  BiblioShot? _shot; // « Bibliothèque » : le plan dessiné avec les vraies affiches
  VideoClock? _live; // suit la vidéo, pour ce plan
  FilmWall? _wall; // « Mes films » : le mur d'affiches préparé d'avance
  late double _length = UtopiaIntro.length + (_style == 'noel' ? UtopiaIntro.prelude : 0);
  late double _exit = _length - UtopiaIntro.length + UtopiaIntro.exit;

  @override
  void initState() {
    super.initState();
    final testing = Platform.environment.containsKey('FLUTTER_TEST');
    _show = (UtopiaIntro.force || !UtopiaIntro._played && !testing) && Look.cur.animations;
    UtopiaIntro._played = true;
    if (!_show) return;
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: (_length * 1000).round()))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) setState(() {});
      });
    // On laisse l'appli construire sa première page avant de lancer l'animation : pas de saccade
    WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(milliseconds: 180), _start));
    // Les touches de la télécommande passent l'intro, sans toucher au focus de l'accueil
    HardwareKeyboard.instance.addHandler(_onKey);
    // Le mur d'affiches se renouvelle tout seul chaque semaine, une fois l'appli tranquille
    if (_style == 'films' || _style == 'biblio') Timer(const Duration(seconds: 45), FilmWall.prepare);
  }

  /// L'image part quand le son sort vraiment (une TV peut mettre un moment à le lancer), puis se
  /// recale une fois dessus pendant le noir du début.
  Future<void> _start() async {
    final c = _c;
    if (!mounted || c == null || c.isAnimating || c.value > 0) return;
    if (_style == 'films') {
      final wall = await FilmWall.load();
      if (!mounted) return wall?.dispose();
      if (c.isAnimating || c.value > 0) return wall?.dispose();
      if (wall != null) {
        setState(() {
          _wall = wall;
          _length = FilmWall.length;
          _exit = FilmWall.exit;
        });
        c.duration = Duration(milliseconds: (_length * 1000).round());
      }
    }
    final party = _Party.of[_style];
    if (party != null) await Snow.I.loadSeason(party.fall);
    if (!mounted) return;
    final chosen = AppState.I.introSound;
    // Noël et « Mes films » ont leur propre son, sauf si l'intro est réglée sans son
    final own = _wall != null ? 'cinema' : (_style == 'noel' ? 'noel' : chosen);
    final sound = chosen.isEmpty ? '' : own;
    if (_style == 'biblio') {
      final shot = await BiblioShot.load();
      if (!mounted) return shot?.dispose();
      if (c.isAnimating || c.value > 0) return shot?.dispose();
      _shot = shot;
      if (shot != null) _followVideo();
    }
    final cinema = const {'3d': 3.88, 'biblio': BiblioShot.end, 'pelli': 19.9, 'nouvelan': 10.6}[_style];
    final film = party != null && Native.isTv ? _style : null; // fêtes : sur TV, le film fait avec cette même animation // fin des films rendus d'avance dans Blender (tool/), en large et en hauteur
    if (cinema != null || Native.isTv && _wall == null) {
      setState(() => _video = true);
      final screen = View.of(context).physicalSize;
      final name = cinema != null ? '$_style${screen.height > screen.width ? '_debout' : ''}' : film ?? (own.isEmpty ? 'eclipse' : own);
      final ok = await Native.introVideo(name, sound: sound.isNotEmpty, end: cinema ?? _length - 0.05,
          gap: _shot == null ? null : (BiblioShot.from, BiblioShot.to));
      _live?.stop();
      if (!mounted) return;
      setState(() => _video = false);
      if (ok) {
        _reveal = true;
        c.value = 1;
        return;
      }
    }
    if (sound.isEmpty) {
      c.forward();
      return;
    }
    final at = await Native.introSound(sound).timeout(const Duration(milliseconds: 900), onTimeout: () => null);
    if (!mounted || c.isAnimating || c.value > 0) return; // passée entre-temps
    c.forward(from: (at ?? 0) / _length);
    if (at == null) return;
    _resync = Timer(const Duration(milliseconds: 450), () async {
      final now = await Native.introPosition();
      if (!mounted || now == null || now <= 0 || now > 1.1) return;
      if ((now - c.value * _length).abs() > 0.04) c.forward(from: now / _length);
    });
  }

  /// Le plan en direct se cale sur la position de la vidéo, vérifiée plusieurs fois par seconde.
  void _followVideo() {
    final live = _live = VideoClock(this);
    _resync = Timer.periodic(const Duration(milliseconds: 250), (timer) async {
      final asked = Stopwatch()..start();
      final now = await Native.introPosition();
      if (!mounted || !_video) return timer.cancel();
      // La moitié de l'aller-retour s'est écoulée depuis la mesure
      if (now != null && now > 0) live.follow(now + asked.elapsedMicroseconds / 2e6);
    });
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
    _resync?.cancel();
    _wall?.dispose();
    _live?.dispose();
    _shot?.dispose();
    _c?.dispose();
    super.dispose();
  }

  void _skip() {
    final c = _c;
    if (c == null || c.isCompleted) return;
    if (_video) {
      Native.stopIntro();
      return;
    }
    final out = _exit / _length;
    if (c.value < out) {
      _resync?.cancel();
      c.value = out; // directement au zoom de sortie
      Native.stopIntro();
    }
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
        if (_reveal) const Positioned.fill(child: IgnorePointer(child: VeilIn(ms: 420))),
        if (running)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _skip,
              child: _video && _shot != null
                  ? RepaintBoundary(child: CustomPaint(painter: BiblioShotPainter(_live!, _shot!), size: Size.infinite))
                  : _video
                  ? ColoredBox(color: _style == 'noel' ? _IntroPainter.redNight : _Party.of[_style]?.bg ?? _IntroPainter.night)
                  : RepaintBoundary(
                child: CustomPaint(
                    painter: _wall != null
                        ? FilmWallPainter(c, _wall!)
                        : _IntroPainter(c, introEnergy[_style == 'noel' ? 'noel' : AppState.I.introSound] ?? introEnergy['eclipse']!, noel: _style == 'noel', party: _Party.of[_style]),
                    size: Size.infinite,
                  ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Couleurs et dessins d'une fête.
class _Party {
  final String fall;
  final Color bg, violet, glow, warm, planet;
  final List<Color> brand;
  const _Party(this.fall, this.bg, this.brand, this.violet, this.glow, this.warm, this.planet);

  static const of = {
    'valentin': _Party('coeurs', Color(0xFF1E0510), [Color(0xFFFFB3C8), Color(0xFFFF4D80), Color(0xFFD81B60)], Color(0xFFE11D62), Color(0xFFFFA9C1), Color(0xFFFFF0F4), Color(0xFFFF5C8A)),
    'paques': _Party('fleurs', Color(0xFF0A1C13), [Color(0xFFFFE58F), Color(0xFF8FE0AC), Color(0xFFF7B2CF)], Color(0xFF3FAE7A), Color(0xFFFFF0B8), Color(0xFFFFFDF0), Color(0xFF7ED6A5)),
    'ete': _Party('ete', Color(0xFF061B2E), [Color(0xFFFFE07A), Color(0xFFFF9A3D), Color(0xFFFF6F61)], Color(0xFFFF7A3D), Color(0xFFFFD58A), Color(0xFFFFF6DC), Color(0xFFFFB24A)),
    'halloween': _Party('halloween', Color(0xFF0A0510), [Color(0xFFFFC46B), Color(0xFFFF7A1A), Color(0xFF9B5CFF)], Color(0xFF7B2FF2), Color(0xFFFF9A3D), Color(0xFFFFEBD0), Color(0xFFFF8A1E)),
  };
}

class _IntroPainter extends CustomPainter {
  final Animation<double> clock;
  final List<String> energy;
  final bool noel;
  final _Party? party;
  _IntroPainter(this.clock, this.energy, {this.noel = false, this.party}) : super(repaint: clock);

  static const night = Color(0xFF08080E), redNight = Color(0xFF2A050B);
  late final bg = party?.bg ?? (noel ? redNight : night);
  late final List<Color> brand = party?.brand ?? (noel
      ? const [Color(0xFFFFE3A0), Color(0xFFFFF8EA), Color(0xFFFFC861)]
      : const [Color(0xFF5BA0E0), Color(0xFF8B5CF6), Color(0xFFC056D0)]);
  late final violet = party?.violet ?? (noel ? const Color(0xFFD4182E) : const Color(0xFF8B5CF6));
  late final glow = party?.glow ?? (noel ? const Color(0xFFFFC27A) : const Color(0xFFB79CFF));
  late final warm = party?.warm ?? (noel ? const Color(0xFFFFF4DC) : const Color(0xFFF3E9FF));
  static const hit = 1.30, bell = 1.89, word = 'TOPIA';

  /// Particules : direction, distance, vitesse, taille (toujours les mêmes).
  static final _dust = () {
    final r = math.Random(11);
    return List.generate(46, (i) => (i / 46 * math.pi * 2 + r.nextDouble() * 0.12, r.nextDouble(), r.nextDouble(), r.nextDouble()));
  }();

  double _band(int b, double t) {
    final s = energy[b], x = (t / 0.025).clamp(0.0, s.length - 1.001);
    double at(int i) {
      final c = s.codeUnitAt(i);
      return (c < 58 ? c - 48 : c < 91 ? c - 55 : c - 61) / 61;
    }

    final i = x.floor();
    return at(i) + (at(i + 1) - at(i)) * (x - i);
  }

  static double _seg(double t, double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    // [now] : temps du son. [t] : temps de l'animation, qui attend la fin du passage du traîneau à Noël
    final pre = noel ? UtopiaIntro.prelude : 0.0;
    final now = clock.value * (UtopiaIntro.length + pre), t = now - pre;
    final x = t - hit; // temps depuis le coup
    final after = x >= 0;
    final low = _band(0, now), voice = _band(1, now), air = _band(2, now) * (noel ? _seg(t, -0.05, 0.35) : 1);
    final out = _seg(t, UtopiaIntro.exit, UtopiaIntro.length, Curves.easeInCubic), k = 1 - out;

    final short = size.shortestSide, wide = size.width > size.height;
    final center = size.center(Offset.zero);
    final u = short / 540; // unité : 1 px sur un écran de 540 de haut

    canvas.drawRect(Offset.zero & size, Paint()..color = bg.withValues(alpha: k));

    // ---- Mise en page du logo (le U dessiné occupe ~64 % de sa boîte)
    final bf = (wide ? short * 0.22 : short * 0.2).clamp(70.0, 260.0);
    final font = 0.642 * bf / 0.73;
    final full = _text(word, font)..layout();
    final wordW = full.width, wordH = full.height;
    final wU = 0.537 * bf, gap = font * 0.07;
    final x0 = center.dx - (wU + gap + wordW) / 2;
    final move = _seg(t, 1.44, 1.84, Curves.easeInOutCubic);

    // Le U : aspiré (il se tasse) avant le coup, projeté au coup, puis il se pose
    final punch = after ? 0.42 * math.exp(-x / 0.13) * math.cos(x * 15) : -0.10 * air;
    final b = (bf * 1.6 + (bf - bf * 1.6) * move) * (1 + punch);
    final uc = Offset.lerp(center, Offset(x0 - 0.2315 * bf + bf / 2, center.dy), move)!;

    canvas.save();
    // Zoom de sortie + secousse du coup
    final zoom = 1 + 0.45 * out;
    canvas.translate(center.dx, center.dy);
    canvas.scale(zoom);
    canvas.translate(-center.dx, -center.dy);
    if (after && x < 0.6) {
      final a = 9 * u * math.exp(-x / 0.10);
      canvas.translate(a * math.sin(x * 71), a * math.cos(x * 58));
    }

    // ---- Ambiance : la salle entière s'éclaire avec les graves et le chœur
    final amb = after ? 0.30 * low + 0.16 * voice : 0.10 * low;
    if (amb > 0.01) {
      final r = size.longestSide * 0.62;
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.radial(center, r, [violet.withValues(alpha: amb * k), violet.withValues(alpha: 0)]),
      );
    }

    if (noel) {
      _moon(canvas, size, now, t);
      _snowfall(canvas, size, now, u, k);
    }

    // Les dessins de la fête : discrets avant le coup, soufflés par lui, puis ils retombent autour du mot
    if (party != null) {
      SeasonSwarm.paint(canvas, size, party!.fall, 6 + now * (after ? 2.2 : 1.2), (after ? 1.0 : .35 * _seg(t, .2, 1.1)) * k, gust: after ? .55 * x * math.exp(-x / .32) : 0);
    }

    // ---- L'éclipse : disque noir, couronne de lumière qui respire avec le chœur
    final eclipse = after ? _seg(t, hit, hit + 0.16) : 0.0;
    if (eclipse > 0) {
      final ec = Offset.lerp(uc, center, 0.55 + 0.45 * move)!;
      final rise = _seg(t, 1.42, 2.05, Curves.easeInOutCubic);
      final target = math.max(1.6 * bf, (wU + gap + wordW) * 0.58); // le mot tient dans le disque
      final r = (bf * 0.98 + (target - bf * 0.98) * rise) * (1 + 0.05 * low) * (0.72 + 0.28 * eclipse);
      final power = (0.42 * low + 0.62 * voice).clamp(0.0, 1.0) * k * eclipse;
      _rays(canvas, ec, r, t, voice, power);
      canvas.drawCircle(ec, r, Paint()..color = bg.withValues(alpha: 0.78 * eclipse * k)); // le disque cache la lumière
      final reach = r * (1.55 + 0.35 * voice);
      canvas.drawCircle(
        ec,
        reach,
        Paint()
          ..shader = ui.Gradient.radial(ec, reach, [
            bg.withValues(alpha: 0),
            bg.withValues(alpha: 0),
            warm.withValues(alpha: 0.85 * power),
            glow.withValues(alpha: 0.42 * power),
            violet.withValues(alpha: 0.12 * power),
            violet.withValues(alpha: 0),
          ], [
            0,
            r / reach - 0.035,
            r / reach,
            r / reach + 0.07,
            r / reach + 0.2,
            1,
          ]),
      );
      // Le point éclatant au bord (« diamant »), qui s'allume à la cloche
      final gem = _seg(t, bell - 0.05, bell + 0.10) * math.exp(-math.max(0.0, t - bell - 0.1) / 0.55) * k;
      if (gem > 0.01) _star(canvas, ec + Offset.fromDirection(-math.pi / 4, r), 64 * u * (0.5 + 0.5 * gem), gem);
    }

    // ---- Poussière de lumière : aspirée avant le coup, soufflée après
    final dot = Paint()..strokeCap = StrokeCap.round;
    for (final (dir, d, v, s) in _dust) {
      double r, tail, alpha;
      if (!after) {
        final tau = 0.22 + 0.34 * v;
        final far = math.exp(x / tau);
        r = short * (0.24 + 0.62 * d) * (1 - far);
        tail = math.min(r, short * 0.62 * far / tau * 0.09);
        alpha = air * (0.35 + 0.65 * s) * (1 - _seg(t, hit - 0.05, hit));
      } else {
        final go = 1 - math.exp(-x / (0.30 + 0.35 * v));
        r = bf * 0.35 + short * (0.30 + 0.85 * d) * go;
        tail = -short * 0.16 * math.exp(-x / 0.14);
        alpha = math.exp(-x / (0.35 + 0.5 * s)) * k;
      }
      if (alpha < 0.02) continue;
      final p = uc + Offset.fromDirection(dir, r), q = uc + Offset.fromDirection(dir, math.max(0.0, r + tail));
      dot
        ..strokeWidth = (1.0 + 1.6 * s) * u
        ..color = Color.lerp(glow, warm, s)!.withValues(alpha: alpha.clamp(0.0, 1.0));
      canvas.drawLine(p, q, dot);
    }

    // ---- Le coup : deux ondes de choc et un éclair
    if (after && x < 1.1) {
      for (final (delay, width, color) in [(0.0, 26.0, warm), (0.10, 12.0, brand[0])]) {
        final p = ((x - delay) / 0.95).clamp(0.0, 1.0);
        if (p <= 0 || p >= 1) continue;
        final r = bf * 0.4 + size.longestSide * 0.68 * Curves.easeOutQuart.transform(p);
        final a = math.pow(1 - p, 2.2) * 0.8;
        for (final (w, f) in [(1.5, 0.07), (1.1, 0.10), (0.75, 0.14), (0.45, 0.2), (0.22, 0.35), (0.09, 1.0)]) {
          canvas.drawCircle(
              uc,
              r,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = width * u * w * (1 + 2.2 * p)
                ..color = color.withValues(alpha: a * f * k));
        }
      }
    }

    // ---- Le U
    final charge = after ? 1.0 : math.pow(_seg(t, 0.05, hit, Curves.linear), 1.35).toDouble();
    final settled = noel ? _seg(t, 1.95, 3.05, Curves.easeOutSine) : 0.0; // la neige se pose sur le mot
    if (settled > 0) {
      _u(canvas, uc - Offset(0, 0.030 * bf * settled), b, draw: 1, thick: 1.04, light: 0, planet: 0, alpha: k, snow: true);
    }
    _u(canvas, uc, b,
        draw: charge,
        thick: after ? 1 : 0.16 + 0.30 * air,
        light: after ? 0.55 * math.exp(-x / 0.5) + 0.45 * voice : air,
        planet: after ? _seg(t, hit, hit + 0.34, Curves.easeOutBack) : 0,
        alpha: (after ? 1.0 : 0.35 + 0.65 * air) * k);

    // ---- TOPIA : une lettre après l'autre, portées par le chœur
    // (le U est passé : elles apparaissent dans son sillage)
    if (t > 1.76) {
      final left = x0 + wU + gap, top = center.dy - wordH / 2 + bf * 0.075;
      final sweep = -0.25 + 1.5 * _seg(t, bell - 0.06, bell + 0.62, Curves.easeInOutSine);
      for (var i = 0; i < word.length; i++) {
        final p = _seg(t, 1.78 + i * 0.07, 2.14 + i * 0.07, Curves.easeOutQuart);
        if (p <= 0) continue;
        final lx = full.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx;
        canvas.save();
        canvas.translate(left + lx - 26 * u * (1 - p), top);
        final area = Rect.fromLTWH(-lx, 0, wordW, wordH);
        final a = p * k;
        // Lumière du chœur : la lettre arrive blanche puis prend sa couleur
        final heat = ((1 - p) * 0.9 + 0.22 * voice).clamp(0.0, 1.0);
        if (settled > 0) {
          canvas.save();
          canvas.translate(0, -0.046 * font * settled);
          _paintText(canvas, word[i], font, LinearGradient(colors: [_snowWhite.withValues(alpha: a), _snowWhite.withValues(alpha: a)]).createShader(area));
          canvas.restore();
        }
        _paintText(canvas, word[i], font,
            LinearGradient(colors: [for (final c in brand) Color.lerp(c, warm, heat)!.withValues(alpha: a)]).createShader(area));
        if (sweep > -0.2 && sweep < 1.2) {
          _paintText(
              canvas,
              word[i],
              font,
              LinearGradient(
                begin: const Alignment(-1, -0.25),
                end: const Alignment(1, 0.25),
                colors: [const Color(0x00FFFFFF), Colors.white.withValues(alpha: 0.95 * a), const Color(0x00FFFFFF)],
                stops: [(sweep - 0.13).clamp(0.0, 1.0), sweep.clamp(0.0, 1.0), (sweep + 0.13).clamp(0.0, 1.0)],
              ).createShader(area));
        }
        canvas.restore();
      }
    }
    full.dispose();
    canvas.restore();

    if (after && x < 0.5) {
      final f = 0.62 * math.exp(-x / 0.075);
      if (f > 0.01) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()
            ..shader = ui.Gradient.radial(uc, size.longestSide * 0.75, [warm.withValues(alpha: f), violet.withValues(alpha: f * 0.35)]),
        );
      }
    }
  }

  static const _snowWhite = Color(0xFFFFFFFF), _shade = Color(0xFF150207);

  /// Ouverture de Noël : le traîneau passe devant la lune, puis la lune se resserre en un point de
  /// lumière qui va tracer le U.
  void _moon(Canvas canvas, Size size, double now, double t) {
    final close = _seg(t, -0.15, 0.50, Curves.easeInCubic);
    if (close >= 1) return;
    final show = _seg(now, 0, 0.45), a = show * (1 - 0.6 * close);
    final c = size.center(Offset.zero), full = size.shortestSide * 0.40, r = full * (1 - close) * (0.94 + 0.06 * show);
    // Halo, disque, quelques mers à peine marquées
    canvas.drawCircle(
        c,
        r * 2.1,
        Paint()
          ..shader = ui.Gradient.radial(c, r * 2.1, [
            const Color(0xFFFFC27A).withValues(alpha: 0.55 * a),
            const Color(0xFFD4182E).withValues(alpha: 0.28 * a),
            const Color(0xFFD4182E).withValues(alpha: 0),
          ], [0.45, 0.62, 1]));
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(c - Offset(r * 0.3, r * 0.35), r * 1.5,
              [const Color(0xFFFFF9E8).withValues(alpha: a), const Color(0xFFFFE3A8).withValues(alpha: a), const Color(0xFFF2B866).withValues(alpha: a)], [0, 0.6, 1]));
    for (final (x, y, s) in [(-0.42, -0.30, 0.22), (0.30, -0.48, 0.13), (0.44, 0.30, 0.20), (-0.15, 0.52, 0.16), (-0.60, 0.22, 0.10)]) {
      canvas.drawCircle(c + Offset(x * r, y * r), s * r, Paint()..color = const Color(0xFFE0A050).withValues(alpha: 0.20 * a));
    }

    // Collines enneigées et sapins, qui s'enfoncent quand la lune se referme
    final w = size.width, h = size.height, down = h * 0.24 * close + h * 0.03 * (1 - show);
    double hill(double x, double p) => h * 0.90 + down + h * 0.035 * math.sin(x / w * 5.2 + p) + h * 0.015 * math.sin(x / w * 13 + p * 2);
    void ground(double p, double dy, Color col) {
      final path = Path()..moveTo(0, h + 2);
      for (var i = 0; i <= 28; i++) {
        path.lineTo(w * i / 28, hill(w * i / 28, p) + dy);
      }
      canvas.drawPath(path..lineTo(w, h + 2)..close(), Paint()..color = col.withValues(alpha: show));
    }

    ground(0.6, -h * 0.02, const Color(0xFF5A1420));
    final firs = Path();
    for (final (x, s) in [(0.05, 1.0), (0.11, 0.7), (0.19, 0.85), (0.80, 0.75), (0.88, 1.05), (0.95, 0.8)]) {
      final fx = x * w, fh = h * 0.13 * s, fy = hill(fx, 0.6) - h * 0.015;
      for (var i = 0; i < 3; i++) {
        final top = fy - fh * (1 - i * 0.24), low = fy - fh * (0.46 - i * 0.23), half = fh * (0.17 + 0.075 * i);
        firs
          ..moveTo(fx, top)
          ..lineTo(fx + half, low)
          ..lineTo(fx - half, low)
          ..close();
      }
    }
    canvas.drawPath(firs, Paint()..color = _shade.withValues(alpha: show));
    ground(2.4, h * 0.035, const Color(0xFF7A2230));

    // Le traîneau, avec sa traînée d'étincelles
    final p = (now - 0.10) / 2.15;
    if (p <= 0 || p >= 1) return;
    final s = 1.9 * full / Sleigh.width, span = w + Sleigh.width * s * 1.15;
    Offset at(double q) => Offset((q - 0.5) * span + w / 2, c.dy + full * (0.30 - 0.62 * (q - 0.5) - 0.9 * (q - 0.5) * (q - 0.5)));
    final here = at(p);
    final spark = Paint();
    for (var i = 1; i <= 26; i++) {
      final q = p - 0.10 - i * 0.012, j = math.sin(i * 12.9) * 0.5 + 0.5;
      final e = at(q) + Offset(0, (22 + 26 * j) * s + i * 0.8 * s);
      spark.color = const Color(0xFFFFE3A0).withValues(alpha: (1 - i / 27) * (0.45 + 0.55 * math.sin(now * 22 + i * 2.1).abs()));
      canvas.drawCircle(e, (1.6 + 2.6 * j) * s * (1 - i / 40), spark);
    }
    canvas.save();
    canvas.translate(here.dx, here.dy);
    canvas.rotate(-0.10 + 0.05 * (p - 0.5));
    canvas.scale(s);
    canvas.translate(-Sleigh.middle, 0);
    Sleigh.paint(canvas, now, _shade);
    canvas.restore();
  }

  /// Flocons de l'intro de Noël : trois profondeurs, soufflés un instant par le coup.
  void _snowfall(Canvas canvas, Size size, double t, double u, double k) {
    final r = math.Random(5);
    final since = t - hit - UtopiaIntro.prelude;
    final gust = since > 0 ? 0.60 * math.exp(-since / 0.5) * since : 0.0;
    final p = Paint();
    for (var i = 0; i < 110; i++) {
      final d = i % 3, x0 = r.nextDouble(), y0 = r.nextDouble(), s = r.nextDouble();
      final y = (y0 + t * (0.07 + 0.06 * d) * (0.8 + 0.4 * s)) % 1.0;
      final x = x0 + 0.012 * math.sin(t * 1.4 + s * 6.28) + gust * (x0 - 0.5);
      p.color = Colors.white.withValues(alpha: (0.22 + 0.2 * d) * k * _seg(t, 0, 0.5));
      canvas.drawCircle(Offset(x * size.width, y * size.height), (1.1 + 1.0 * d + 0.7 * s) * u, p);
    }
  }

  /// Rayons de la couronne : ils s'allongent avec la voix et tournent lentement.
  void _rays(Canvas canvas, Offset c, double r, double t, double voice, double power) {
    if (power < 0.02) return;
    final path = Path();
    const n = 26;
    for (var i = 0; i < n; i++) {
      final s = 0.5 + 0.5 * math.sin(i * 2.4 + t * 1.3) * math.sin(i * 5.1 - t * 0.7);
      final a = i / n * math.pi * 2 + t * 0.10, w = 0.018 + 0.030 * s;
      final len = r * (1.12 + (0.35 + 0.85 * s) * voice);
      path
        ..moveTo(c.dx + math.cos(a - w) * r, c.dy + math.sin(a - w) * r)
        ..lineTo(c.dx + math.cos(a) * len, c.dy + math.sin(a) * len)
        ..lineTo(c.dx + math.cos(a + w) * r, c.dy + math.sin(a + w) * r)
        ..close();
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.radial(c, r * 2.2, [
          glow.withValues(alpha: 0.75 * power),
          glow.withValues(alpha: 0.55 * power),
          violet.withValues(alpha: 0),
        ], [0, 0.46, 0.95]),
    );
  }

  /// Étoile à quatre branches.
  void _star(Canvas canvas, Offset c, double r, double a) {
    canvas.drawCircle(c, r * 0.8,
        Paint()..shader = ui.Gradient.radial(c, r * 0.8, [Colors.white.withValues(alpha: 0.9 * a), glow.withValues(alpha: 0.25 * a), glow.withValues(alpha: 0)], [0, 0.25, 1]));
    final p = Path();
    for (var i = 0; i < 8; i++) {
      final o = c + Offset.fromDirection(i * math.pi / 4, i.isEven ? r * 1.5 : r * 0.07);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(p..close(), Paint()..color = Colors.white.withValues(alpha: 0.9 * a));
  }

  /// Le U de l'icône : deux jambages arrondis reliés par un demi-cercle, la planète et son anneau.
  void _u(Canvas canvas, Offset at, double b,
      {required double draw, required double thick, required double light, required double planet, required double alpha, bool snow = false}) {
    if (draw <= 0 || alpha <= 0) return;
    canvas.save();
    canvas.translate(at.dx - b / 2, at.dy - b / 2);
    final stroke = 0.117 * b;
    final lx = 0.29 * b, rx = 0.71 * b, top = 0.245 * b, cy = 0.56 * b;
    final path = Path()
      ..moveTo(lx, top)
      ..lineTo(lx, cy)
      ..arcToPoint(Offset(rx, cy), radius: Radius.circular(0.21 * b), clockwise: false)
      ..lineTo(rx, top);
    final metric = path.computeMetrics().first;
    final part = draw >= 1 ? path : metric.extractPath(0, metric.length * draw);
    void line(double width, double a, double white) => canvas.drawPath(
        part,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
            for (final c in brand) (snow ? _snowWhite : Color.lerp(c, warm, white)!).withValues(alpha: (a * alpha).clamp(0.0, 1.0)),
          ]).createShader(Rect.fromLTWH(0, 0, b, b))
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round);
    if (snow) {
      line(stroke * thick, 1, 0);
      canvas.restore();
      return;
    }
    // Halo en tracés superposés (pas de flou à calculer)
    for (var i = 8; i >= 1; i--) {
      line(stroke * thick + stroke * i * (0.13 + 0.16 * light), 0.022 + 0.030 * light, 0.3);
    }
    line(stroke * thick, 1, 0.75 * light * (draw < 1 ? 1 : 0.6));
    if (draw < 1) {
      final tan = metric.getTangentForOffset(metric.length * draw);
      if (tan != null) {
        final r = stroke * (0.8 + 1.3 * light);
        canvas.drawCircle(tan.position, r,
            Paint()..shader = ui.Gradient.radial(tan.position, r, [Colors.white.withValues(alpha: alpha.clamp(0.0, 1.0)), glow.withValues(alpha: 0)]));
      }
    }
    if (planet > 0) {
      final col = Color.lerp(party?.planet ?? (noel ? const Color(0xFFE8394C) : const Color(0xFF7E6CF2)), warm, 0.5 * light)!.withValues(alpha: alpha);
      canvas.translate(0.5 * b, 0.32 * b);
      canvas.scale(planet.clamp(0.0, 1.3));
      canvas.drawCircle(Offset.zero, 0.06 * b, Paint()..color = col);
      canvas.rotate(0.5 * (1 - planet.clamp(0.0, 1.0)));
      canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 0.23 * b, height: 0.06 * b),
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.012 * b);
    }
    canvas.restore();
  }

  static TextPainter _text(String s, double font, [Shader? shader]) => TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: font,
            fontWeight: FontWeight.w900,
            letterSpacing: font * 0.05,
            height: 1,
            color: shader == null ? Colors.white : null,
            foreground: shader == null ? null : (Paint()..shader = shader),
          ),
        ),
        textDirection: TextDirection.ltr,
      );

  static void _paintText(Canvas canvas, String s, double font, Shader shader) {
    final tp = _text(s, font, shader)..layout();
    tp.paint(canvas, Offset.zero);
    tp.dispose();
  }

  @override
  bool shouldRepaint(_IntroPainter o) => o.clock != clock || o.energy != energy || o.noel != noel;
}
