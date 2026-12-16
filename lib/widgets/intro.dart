import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/look.dart';

/// Ouverture de l'appli : le « U » apparaît, glisse à gauche et les lettres
/// T-O-P-I-A se déploient pour former UTOPIA, puis tout s'efface.
/// Uniquement des déplacements / fondus (aucun flou calculé) : fluide même sur
/// un petit Fire TV. Un appui (écran, OK, n'importe quelle touche) la passe.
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
  AnimationController? _c;

  static const bg = Color(0xFF08080E); // exactement le fond de l'icône : pas de carré visible
  static const brand = [Color(0xFF6FA8E8), Color(0xFF8B5CF6), Color(0xFFC056D0)];

  @override
  void initState() {
    super.initState();
    final testing = Platform.environment.containsKey('FLUTTER_TEST');
    _show = (UtopiaIntro.force || !UtopiaIntro._played && !testing) && Look.cur.animations;
    UtopiaIntro._played = true;
    if (_show) {
      final lite = AppState.I.lite;
      _c = AnimationController(vsync: this, duration: Duration(milliseconds: lite ? 1500 : 2100))
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed && mounted) setState(() {});
        })
        ..forward();
      // Les touches de la télécommande passent l'intro, sans toucher au focus de l'accueil
      HardwareKeyboard.instance.addHandler(_onKey);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // L'icône est décodée tout de suite : le U est là dès la première image
    if (_show) precacheImage(const AssetImage('assets/icon.png'), context);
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
    // Saute directement au fondu de sortie
    if (c.value < 0.84) c.value = 0.84;
    c.duration = Duration(milliseconds: (c.duration!.inMilliseconds * 0.45).round());
    c.forward();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (!_show || c == null || c.isCompleted) return widget.child;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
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

  static double _seg(double t, double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  Widget _frame(BuildContext context, double t) {
    final size = MediaQuery.sizeOf(context);
    final s = math.min(size.width, size.height);
    final icon = (s * 0.30).clamp(110.0, 260.0); // boîte de l'icône (le U en occupe ~65 %)
    final font = icon * 0.62; // les lettres font la hauteur du U réduit
    final small = 0.74; // taille finale du U à côté des lettres
    const word = 'TOPIA';

    // Largeur des lettres, pour centrer le mot entier à la fin
    final tp = TextPainter(
      text: TextSpan(text: word, style: _style(font)),
      textDirection: TextDirection.ltr,
    )..layout();
    final wordW = tp.width, wordH = tp.height;
    tp.dispose();
    final glyph = icon * small * 0.56; // largeur visible du U une fois réduit
    final gap = font * 0.06;
    final total = glyph + gap + wordW;

    // 1. Le U arrive (0 → 0,28)
    final appear = _seg(t, 0, 0.28, Curves.easeOutBack);
    final fadeIn = _seg(t, 0, 0.18);
    // 2. Il rétrécit et glisse à gauche (0,30 → 0,52)
    final move = _seg(t, 0.30, 0.52);
    // 4. Tout s'efface (0,84 → 1)
    final out = _seg(t, 0.84, 1, Curves.easeInCubic);

    final iconScale = (0.72 + 0.28 * appear) * (1 - (1 - small) * move);
    final dxIcon = -(total / 2 - glyph / 2) * move; // centre → place de la 1re lettre
    final lettersLeft = size.width / 2 - total / 2 + glyph + gap;

    return Opacity(
      opacity: 1 - out,
      child: ColoredBox(
        color: bg,
        child: Stack(
          children: [
            // Le U (icône de l'appli, déjà lumineuse : pas de flou à calculer)
            Positioned(
              left: size.width / 2 - icon / 2 + dxIcon,
              top: size.height / 2 - icon / 2,
              width: icon,
              height: icon,
              child: Opacity(
                opacity: fadeIn,
                child: Transform.scale(
                  scale: iconScale * (1 + 0.04 * out),
                  child: Image.asset('assets/icon.png', width: icon, height: icon, cacheWidth: (icon * 2).round()),
                ),
              ),
            ),
            // 3. T-O-P-I-A, une lettre après l'autre (0,42 → 0,78)
            Positioned(
              left: lettersLeft,
              top: size.height / 2 - wordH / 2 + icon * 0.035,
              child: ShaderMask(
                shaderCallback: (r) => const LinearGradient(colors: brand).createShader(Rect.fromLTWH(0, 0, wordW, r.height)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < word.length; i++)
                      Builder(builder: (_) {
                        final a = 0.42 + i * 0.065;
                        final k = _seg(t, a, a + 0.16);
                        return Opacity(
                          opacity: k,
                          child: Transform.translate(
                            offset: Offset(-18 * (1 - k), 0),
                            child: Text(word[i], style: _style(font)),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  TextStyle _style(double font) => TextStyle(
        fontFamily: 'Inter',
        fontSize: font,
        fontWeight: FontWeight.w900,
        letterSpacing: font * 0.04,
        color: Colors.white,
        height: 1,
        decoration: TextDecoration.none,
      );
}
