import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/launcher.dart' show showToast;
import '../core/watch_log.dart';
import '../widgets/common.dart';

/// L'année à raconter : celle qui se termine, ou celle qui vient de finir (début janvier).
int yearToTell([DateTime? now]) {
  final d = now ?? (AppState.clock ?? DateTime.now)();
  return d.month == 1 && d.day <= 15 ? d.year - 1 : d.year;
}

/// La carte de l'accueil : entre Noël et la mi-janvier seulement.
bool yearSeason([DateTime? now]) {
  if (now == null && AppState.clock == null && Platform.environment.containsKey('FLUTTER_TEST')) return false;
  final d = now ?? (AppState.clock ?? DateTime.now)();
  return d.month == 12 && d.day >= 26 || d.month == 1 && d.day <= 15;
}

Future<void> openYear(BuildContext context) async {
  final stats = await WatchLog.I.year(yearToTell());
  if (!context.mounted) return;
  if (!stats.enough) return showToast(context, 'Regarde encore un peu : il faut au moins 1 heure de films ou de séries.');
  await Navigator.of(context).push(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, __, ___) => YearScreen(stats: stats),
    transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
  ));
}

String _s(int n) => n > 1 ? 's' : '';
String hoursText(int seconds) {
  final h = seconds ~/ 3600, m = seconds % 3600 ~/ 60;
  return h == 0 ? '$m min' : m == 0 || h >= 10 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')}';
}

const _days = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const _months = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
String _dayText(DateTime d) => '${_days[d.weekday - 1]} ${d.day == 1 ? '1er' : d.day} ${_months[d.month - 1]}';

/// « Ton année UTOPIA » : une page par chiffre, qui s'enchaînent toutes seules.
class YearScreen extends StatefulWidget {
  final YearStats stats;
  const YearScreen({super.key, required this.stats});

  @override
  State<YearScreen> createState() => _YearScreenState();
}

class _YearScreenState extends State<YearScreen> with TickerProviderStateMixin {
  static const _pageTime = Duration(milliseconds: 7500);
  late final AnimationController _time = AnimationController(vsync: this, duration: _pageTime, animationBehavior: AnimationBehavior.preserve)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _go(1);
    });
  final _keys = FocusNode(debugLabel: 'année');
  final _replay = FocusNode(debugLabel: 'année-revoir');
  int _page = 0;
  late final List<_Page> _pages = _build(widget.stats);

  @override
  void initState() {
    super.initState();
    _time.forward();
  }

  @override
  void dispose() {
    _time.dispose();
    _keys.dispose();
    _replay.dispose();
    super.dispose();
  }

  bool get _last => _page == _pages.length - 1;

  void _go(int by) {
    if (!mounted) return;
    final to = (_page + by).clamp(0, _pages.length - 1);
    if (to == _page && by > 0) return;
    setState(() => _page = to);
    _time.stop();
    _time.value = 0;
    _keys.skipTraversal = _last; // plein écran : la flèche droite tomberait dessus au lieu de « Revoir »
    if (_last) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _replay.requestFocus();
      });
    } else {
      _keys.requestFocus();
      _time.forward();
    }
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent || _last && e.logicalKey != LogicalKeyboardKey.arrowUp) return KeyEventResult.ignored;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.select || LogicalKeyboardKey.enter || LogicalKeyboardKey.gameButtonA:
        _go(1);
      case LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowUp:
        _go(-1);
      case LogicalKeyboardKey.arrowDown:
        break;
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  List<_Page> _build(YearStats y) {
    final name = AppState.I.profile.name;
    final h = y.hour;
    final (mood, moodText) = h == null
        ? ('', '')
        : h < 5 || h == 23
            ? ('Oiseau de nuit', 'Quand tout le monde dort, toi tu lances un épisode.')
            : h < 11
                ? ('Lève-tôt', 'Le café, et déjà un film.')
                : h < 15
                    ? ('Pause de midi', 'Le meilleur dessert, c’est un épisode.')
                    : h < 19
                        ? ('Fin de journée', 'À peine rentré, déjà sur le canapé.')
                        : ('Soirée ciné', 'Le soir venu, la télé est à toi.');
    return [
      _Page(const Color(0xFF14121F), const Color(0xFF8B5CF6), (p) => [
            _Line('$name,', 30, FontWeight.w600),
            const _Line('voici ton année', 30, FontWeight.w600),
            _Line('${y.year}', 120, FontWeight.w900),
          ]),
      _Page(const Color(0xFF0E2A27), const Color(0xFF2DD4BF), (p) => [
            const _Line('Tu as passé', 26, FontWeight.w600),
            _Count(y.seconds >= 7200 ? y.seconds ~/ 3600 : y.seconds ~/ 60, y.seconds >= 7200 ? 'heures' : 'minutes', p),
            const _Line('avec UTOPIA', 26, FontWeight.w600),
            _Note(y.seconds >= 172800
                ? 'Soit ${y.seconds ~/ 86400} jours et ${y.seconds % 86400 ~/ 3600} h sans dormir, sur ${y.days} jour${_s(y.days)} différent${_s(y.days)}.'
                : 'Sur ${y.days} jour${_s(y.days)} différent${_s(y.days)}.'),
          ]),
      if (y.movies.isNotEmpty)
        _Page(const Color(0xFF2B1210), const Color(0xFFFF6B4A), (p) => [
              if (y.moviesDone > 0) ...[
                _Count(y.moviesDone, 'film${_s(y.moviesDone)} fini${_s(y.moviesDone)}', p),
              ] else
                const _Line('Côté films', 44, FontWeight.w900),
              const _Note('Ceux qui t’ont pris le plus de temps'),
              _Posters(y.movies.take(3).toList(), p),
            ]),
      if (y.series.isNotEmpty)
        _Page(const Color(0xFF10203A), const Color(0xFF4CA3FF), (p) => [
              const _Line('Ta série de l’année', 26, FontWeight.w600),
              _Line(y.series.first.title, 46, FontWeight.w900),
              _Note('${hoursText(y.series.first.seconds)} ensemble${y.episodesDone > 0 ? ' · ${y.episodesDone} épisode${_s(y.episodesDone)} fini${_s(y.episodesDone)} en tout' : ''}'),
              _Posters(y.series.take(3).toList(), p),
            ]),
      if (y.genres.isNotEmpty)
        _Page(const Color(0xFF2A1030), const Color(0xFFFF5FB7), (p) => [
              const _Line('Ton genre préféré', 26, FontWeight.w600),
              _Line(y.genres.first.$1, 58, FontWeight.w900),
              _Bars(y.genres.take(5).toList(), p, const Color(0xFFFF5FB7)),
            ]),
      if (y.bestDay != null || y.marathon != null)
        _Page(const Color(0xFF2B2208), const Color(0xFFFFC53D), (p) => [
              const _Line('Ton record', 26, FontWeight.w600),
              if (y.bestDay != null) ...[
                _Line(hoursText(y.bestDay!.$2), 84, FontWeight.w900),
                _Line('le ${_dayText(y.bestDay!.$1)}', 26, FontWeight.w700),
              ],
              if (y.marathon != null)
                _Note('Plus gros marathon : ${y.marathon!.$3} épisodes de ${y.marathon!.$2} le ${_dayText(y.marathon!.$1)}.'),
            ]),
      if (h != null && y.weekday != null)
        _Page(const Color(0xFF0B1730), const Color(0xFF7C8CFF), (p) => [
              _Line(mood, 60, FontWeight.w900),
              _Line('Plutôt le ${_days[y.weekday! - 1]}, vers $h h', 26, FontWeight.w700),
              _Note(moodText),
            ]),
      if (y.channels.isNotEmpty && y.channels.first.seconds >= 3600)
        _Page(const Color(0xFF0D2616), const Color(0xFF4ADE80), (p) => [
              const _Line('Ta chaîne', 26, FontWeight.w600),
              _Line(y.channels.first.title, 54, FontWeight.w900),
              _Note('${hoursText(y.channels.first.seconds)} de direct depuis que UTOPIA compte.'),
            ]),
      _Page(const Color(0xFF14121F), const Color(0xFF8B5CF6), (p) => [_Summary(y, p)], last: true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final page = _pages[_page];
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > size.height;
    return PopScope(
      child: Scaffold(
        backgroundColor: page.back,
        body: Focus(
          focusNode: _keys,
          autofocus: true,
          onKeyEvent: _onKey,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _last ? null : (d) => _go(d.globalPosition.dx < size.width * .3 ? -1 : 1),
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() > 200) _go(v < 0 ? 1 : -1);
            },
            onLongPressStart: (_) => _time.stop(),
            onLongPressEnd: (_) => _last ? null : _time.forward(),
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedContainer(duration: const Duration(milliseconds: 420), color: page.back),
                RepaintBoundary(child: _Rings(color: page.tone, seed: _page)),
                SafeArea(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(wide ? 72 : 26, 14, wide ? 72 : 26, 22),
                    child: Column(
                      children: [
                        AnimatedBuilder(
                          animation: _time,
                          builder: (_, __) => Row(children: [
                            for (var i = 0; i < _pages.length; i++)
                              Expanded(
                                child: Container(
                                  height: 3,
                                  margin: const EdgeInsets.symmetric(horizontal: 2),
                                  alignment: Alignment.centerLeft,
                                  color: Colors.white24,
                                  child: FractionallySizedBox(
                                    widthFactor: i < _page || _last ? 1 : i == _page ? _time.value : 0,
                                    child: Container(color: Colors.white),
                                  ),
                                ),
                              ),
                          ]),
                        ),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 420),
                            layoutBuilder: (now, before) => Stack(fit: StackFit.expand, children: [...before, if (now != null) now]),
                            child: _PageView(key: ValueKey(_page), page: page),
                          ),
                        ),
                        if (_last)
                          Wrap(spacing: 12, runSpacing: 10, alignment: WrapAlignment.center, children: [
                            PillButton(label: 'Fermer', icon: Icons.check_rounded, primary: true, focusNode: _replay, onTap: () => Navigator.of(context).pop()),
                            PillButton(label: 'Revoir', icon: Icons.replay_rounded, onTap: () => _go(-_pages.length)),
                          ]),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Page {
  final Color back, tone;
  final List<Widget> Function(Animation<double> enter) lines;
  final bool last;
  const _Page(this.back, this.tone, this.lines, {this.last = false});
}

/// Chaque ligne arrive l'une après l'autre.
class _PageView extends StatefulWidget {
  final _Page page;
  const _PageView({super.key, required this.page});
  @override
  State<_PageView> createState() => _PageViewState();
}

class _PageViewState extends State<_PageView> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))..forward();
  late final _lines = widget.page.lines(_c);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) => Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: math.min(box.maxWidth, 900),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, l) in _lines.indexed)
                    AnimatedBuilder(
                      animation: _c,
                      child: l,
                      builder: (_, child) {
                        final t = Curves.easeOutCubic.transform(((_c.value * 1.9 - .16 * i) / .6).clamp(0.0, 1.0));
                        return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 26 * (1 - t)), child: child));
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _Line extends StatelessWidget {
  final String text;
  final double size;
  final FontWeight weight;
  const _Line(this.text, this.size, this.weight);
  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).width < 600;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text(text,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: small && size > 40 ? size * .8 : size, height: 1.06, letterSpacing: size > 40 ? -1.5 : -.3, fontWeight: weight, color: Colors.white)),
    );
  }
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Text(text, style: const TextStyle(fontSize: 18, height: 1.35, fontWeight: FontWeight.w500, color: Color(0xCCFFFFFF))),
      );
}

/// Un nombre qui monte.
class _Count extends StatelessWidget {
  final int value;
  final String unit;
  final Animation<double> enter;
  const _Count(this.value, this.unit, this.enter);
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: enter,
        builder: (_, __) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '${(value * Curves.easeOutQuart.transform(enter.value)).round()}', style: const TextStyle(fontSize: 128, letterSpacing: -5, fontFeatures: [FontFeature.tabularFigures()])),
              TextSpan(text: '  $unit', style: const TextStyle(fontSize: 38, letterSpacing: -.6)),
            ]),
            maxLines: 1,
            style: const TextStyle(fontWeight: FontWeight.w900, height: 1.05, color: Colors.white),
          ),
        ),
      );
}

class _Posters extends StatelessWidget {
  final List<YearTitle> titles;
  final Animation<double> enter;
  const _Posters(this.titles, this.enter);
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width < 600 ? math.min(120.0, (size.width - 77) / 3) : 150.0;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, t) in titles.indexed)
            Padding(
              padding: EdgeInsets.only(left: i == 0 ? 0 : 12),
              child: SizedBox(
                width: w,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: w, height: w * 1.5, child: NetImage(t.image, label: t.title))),
                    const SizedBox(height: 8),
                    Text('${i + 1}. ${t.title}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white)),
                    Text(hoursText(t.seconds), style: const TextStyle(fontSize: 12.5, color: Color(0xB3FFFFFF))),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  final List<(String, int)> items;
  final Animation<double> enter;
  final Color color;
  const _Bars(this.items, this.enter, this.color);
  @override
  Widget build(BuildContext context) {
    final most = math.max(1, items.first.$2);
    return Padding(
      padding: EdgeInsets.only(top: 22, right: MediaQuery.sizeOf(context).width < 600 ? 0 : 200),
      child: Column(
        children: [
          for (final (i, g) in items.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                SizedBox(width: 130, child: Text(g.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white))),
                Expanded(
                  child: AnimatedBuilder(
                    animation: enter,
                    builder: (_, __) => FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: math.max(.02, g.$2 / most * Curves.easeOutCubic.transform(((enter.value - .1 * i) / .6).clamp(0.0, 1.0))),
                      child: Container(height: 16, decoration: BoxDecoration(color: i == 0 ? color : Colors.white38, borderRadius: BorderRadius.circular(3))),
                    ),
                  ),
                ),
                SizedBox(width: 62, child: Text(hoursText(g.$2), textAlign: TextAlign.right, style: const TextStyle(fontSize: 13.5, color: Color(0xCCFFFFFF)))),
              ]),
            ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final YearStats y;
  final Animation<double> enter;
  const _Summary(this.y, this.enter);

  @override
  Widget build(BuildContext context) {
    final cells = [
      (hoursText(y.seconds), 'devant l’écran'),
      if (y.moviesDone > 0) ('${y.moviesDone}', 'film${_s(y.moviesDone)} fini${_s(y.moviesDone)}'),
      if (y.episodesDone > 0) ('${y.episodesDone}', 'épisode${_s(y.episodesDone)} fini${_s(y.episodesDone)}'),
      if (y.genres.isNotEmpty) (y.genres.first.$1, 'genre préféré'),
    ];
    final best = [...y.series.take(2), ...y.movies.take(2)];
    final screen = MediaQuery.sizeOf(context).width;
    final w = screen < 600 ? math.min(80.0, (screen - 53) / 4 - 8) : 104.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Ton année ${y.year}', style: const TextStyle(fontSize: 40, height: 1.1, letterSpacing: -1, fontWeight: FontWeight.w900, color: Colors.white)),
        const SizedBox(height: 18),
        Wrap(spacing: 34, runSpacing: 14, children: [
          for (final (n, l) in cells)
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n, style: const TextStyle(fontSize: 34, letterSpacing: -1, fontWeight: FontWeight.w900, color: Colors.white)),
              Text(l, style: const TextStyle(fontSize: 14, color: Color(0xB3FFFFFF))),
            ]),
        ]),
        const SizedBox(height: 20),
        Row(children: [
          for (final t in best)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(width: w, height: w * 1.5, child: NetImage(t.image, label: t.title)),
              ),
            ),
        ]),
        const _Note('Avant le 28 décembre 2026, les durées viennent de ton historique : c’est une estimation.'),
      ],
    );
  }
}

/// Grands cercles qui tournent lentement dans un coin : la marque de l'éclipse d'UTOPIA.
class _Rings extends StatefulWidget {
  final Color color;
  final int seed;
  const _Rings({required this.color, required this.seed});
  @override
  State<_Rings> createState() => _RingsState();
}

class _RingsState extends State<_Rings> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 40))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _RingsPainter(_c, widget.color, widget.seed));
}

class _RingsPainter extends CustomPainter {
  final Animation<double> t;
  final Color color;
  final int seed;
  _RingsPainter(this.t, this.color, this.seed) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.longestSide, right = seed.isEven;
    final c = Offset(right ? size.width * .98 : size.width * .9, size.width > size.height ? size.height * (right ? .85 : .1) : size.height * (right ? .93 : .08));
    canvas.drawCircle(c, side * .17, Paint()..color = color);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 5; i++) {
      final r = side * (.225 + i * .055), a = t.value * 2 * math.pi * (i.isEven ? 1 : -1) * (1 + i % 3) + seed + i * 1.7;
      p
        ..strokeWidth = side * (.012 - i * .0018)
        ..color = color.withValues(alpha: .5 - i * .085);
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), a, math.pi * (1.1 - i * .13), false, p);
    }
  }

  @override
  bool shouldRepaint(_RingsPainter o) => o.color != color || o.seed != seed;
}

/// La carte de l'accueil.
class YearCard extends StatelessWidget {
  final YearStats stats;
  final double width;
  final bool autofocus;
  final double scrollAlignment;
  const YearCard({super.key, required this.stats, required this.width, this.autofocus = false, this.scrollAlignment = .5});

  @override
  Widget build(BuildContext context) => Focusable(
        card: true,
        autofocus: autofocus,
        scrollAlignment: scrollAlignment,
        onTap: () => openYear(context),
        child: SizedBox(
          width: width * 1.35,
          height: width * 9 / 16,
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Color(0xFF14121F)),
            const RepaintBoundary(child: CustomPaint(painter: _RingsPainter2())),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('${stats.year}', style: const TextStyle(fontSize: 46, height: 1, letterSpacing: -2, fontWeight: FontWeight.w900, color: Colors.white)),
                  const SizedBox(height: 4),
                  Text('${hoursText(stats.seconds)} de films et séries', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xCCFFFFFF))),
                ],
              ),
            ),
          ]),
        ),
      );
}

class _RingsPainter2 extends CustomPainter {
  const _RingsPainter2();
  @override
  void paint(Canvas canvas, Size size) => _RingsPainter(const AlwaysStoppedAnimation(.12), const Color(0xFF8B5CF6), 0).paint(canvas, size);
  @override
  bool shouldRepaint(_) => false;
}
