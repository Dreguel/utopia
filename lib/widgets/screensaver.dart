import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/fluidity.dart';
import '../core/native.dart';
import '../core/theme.dart';
import '../core/tmdb.dart' show showTitle;
import '../core/tv_link.dart';
import 'common.dart';

/// Écran de veille des TV : après quelques minutes sans toucher à rien, les images de tes films et l'heure.
class IdleWatch extends StatefulWidget {
  final Widget child;
  const IdleWatch({super.key, required this.child});

  /// Minutes avant la veille (0 : jamais).
  static int get delay => AppState.I.optInt('veille', Native.isTv ? 5 : 0);

  @override
  State<IdleWatch> createState() => _IdleWatchState();
}

class _IdleWatchState extends State<IdleWatch> {
  Timer? _t;
  DateTime _last = DateTime.now();

  @override
  void initState() {
    super.initState();
    if (!Native.isTv) return; // les téléphones ont déjà leur propre veille
    HardwareKeyboard.instance.addHandler(_key);
    _t = Timer.periodic(const Duration(seconds: 20), (_) => _look());
  }

  bool _key(KeyEvent e) {
    _last = DateTime.now();
    return false;
  }

  void _look() {
    final d = IdleWatch.delay, s = AppState.I, nav = TvLink.navigator.currentState;
    if (d <= 0 || nav == null || !s.profileChosen || !s.hasCatalog) return;
    if (WidgetsBinding.instance.lifecycleState case final st? when st != AppLifecycleState.resumed) _last = DateTime.now();
    // Un film ou une chaîne joue : jamais de veille
    if (Fluidity.busy > 0 || Native.playing || Screensaver.showing) _last = DateTime.now();
    if (DateTime.now().difference(_last) < Duration(minutes: d)) return;
    _last = DateTime.now();
    Screensaver.show(nav.context);
  }

  @override
  void dispose() {
    _t?.cancel();
    if (Native.isTv) HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class Screensaver extends StatefulWidget {
  final List<(String, String)> pictures; // image, titre
  const Screensaver({super.key, required this.pictures});

  static bool showing = false;

  /// Grandes images paysage du catalogue : ce qu'il regarde d'abord, puis au hasard.
  static List<(String, String)> pick([math.Random? r]) {
    final s = AppState.I, rnd = r ?? math.Random(), out = <(String, String)>[];
    for (final e in s.movieArt.entries) {
      final m = s.movieById[e.key];
      if (m != null && e.value.isNotEmpty) out.add((e.value, showTitle(m.name)));
    }
    out.shuffle(rnd);
    if (out.length > 30) out.removeRange(30, out.length);
    final l = s.series;
    for (var i = 0; i < 400 && out.length < 60 && l.isNotEmpty; i++) {
      final x = l[rnd.nextInt(l.length)];
      if (x.backdrop.isNotEmpty && x.rating >= 6 && !out.any((p) => p.$1 == x.backdrop)) out.add((x.backdrop, showTitle(x.name)));
    }
    return out..shuffle(rnd);
  }

  static Future<void> show(BuildContext context) async {
    if (showing) return;
    final l = pick();
    if (l.length < 3) return;
    showing = true;
    try {
      await Navigator.of(context).push(PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 900),
        reverseTransitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (_, __, ___) => Screensaver(pictures: l),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ));
    } finally {
      showing = false;
    }
  }

  @override
  State<Screensaver> createState() => _ScreensaverState();
}

class _ScreensaverState extends State<Screensaver> with TickerProviderStateMixin {
  static const _each = Duration(seconds: 14);
  int at = 0, _tries = 0;
  Timer? _next;
  final _focus = FocusNode(debugLabel: 'veille');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _advance(first: true));
  }

  @override
  void dispose() {
    _next?.cancel();
    _focus.dispose();
    super.dispose();
  }

  /// L'image suivante est préparée avant d'être montrée : jamais d'écran noir entre deux.
  Future<void> _advance({bool first = false}) async {
    if (!mounted) return;
    final i = first ? 0 : (at + 1) % widget.pictures.length;
    final ok = await NetImage.precache(context, widget.pictures[i].$1, 1280);
    if (!mounted) return;
    setState(() => at = i);
    // Une image introuvable passe vite, sans tourner en rond si plus rien ne répond
    _next = Timer(ok || NetImage.offline || ++_tries > 8 ? _each : const Duration(milliseconds: 600), _advance);
    if (ok) _tries = 0;
  }

  void _close() {
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final (image, title) = widget.pictures[at];
    // L'heure change de coin à chaque image : rien ne reste gravé sur un écran OLED
    final corner = const [Alignment.bottomLeft, Alignment.topRight, Alignment.bottomRight, Alignment.topLeft][at % 4];
    final right = corner.x > 0;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (_, e) {
        // La touche qui réveille ne fait rien d'autre
        if (e is KeyDownEvent) _close();
        return e.logicalKey == LogicalKeyboardKey.goBack || e.logicalKey == LogicalKeyboardKey.escape ? KeyEventResult.ignored : KeyEventResult.handled;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _close,
        child: Material(
          color: Colors.black,
          child: Stack(fit: StackFit.expand, children: [
            AnimatedSwitcher(
              duration: Duration(milliseconds: AppState.I.fades ? 1600 : 700),
              layoutBuilder: (now, before) => Stack(fit: StackFit.expand, children: [...before, if (now != null) now]),
              child: _Slide(key: ValueKey(at), image: image, title: title, still: !AppState.I.fades, left: at.isEven),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x80000000), Color(0x00000000), Color(0x00000000), Color(0xB3000000)], stops: [0, .3, .62, 1])),
            ),
            Align(
              alignment: corner,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 36),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
                  const _Clock(),
                  const SizedBox(height: 2),
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, color: Color(0xCCFFFFFF), fontWeight: FontWeight.w600))),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Clock extends StatefulWidget {
  const _Clock();
  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 5), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(fmtHour(DateTime.now()),
      style: const TextStyle(fontSize: 76, height: 1, fontWeight: FontWeight.w800, letterSpacing: -3, color: Colors.white, fontFeatures: [FontFeature.tabularFigures()]));
}

/// Une image qui avance très lentement (immobile sur les appareils modestes).
class _Slide extends StatefulWidget {
  final String image, title;
  final bool still, left;
  const _Slide({super.key, required this.image, required this.title, required this.still, required this.left});
  @override
  State<_Slide> createState() => _SlideState();
}

class _SlideState extends State<_Slide> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 17));
  @override
  void initState() {
    super.initState();
    if (!widget.still) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final img = RepaintBoundary(child: NetImage(widget.image, label: widget.title, cacheWidth: 1280, quiet: true));
    if (widget.still) return img;
    return ClipRect(
      child: AnimatedBuilder(
        animation: _c,
        child: img,
        builder: (_, child) => Transform.scale(scale: 1.02 + .07 * _c.value, alignment: widget.left ? Alignment.centerLeft : Alignment.centerRight, child: child),
      ),
    );
  }
}
