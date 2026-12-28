import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/badges.dart';
import '../core/launcher.dart';
import '../core/look.dart';
import '../core/native.dart';
import '../core/platforms.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// Vignette d'une plateforme. Quand la télécommande arrive dessus : petite
/// « signature » animée (le nom se resserre puis s'ouvre, un éclat lumineux
/// traverse la carte, des traits de couleur jaillissent derrière). Sans son.
/// Seulement des déplacements et des fondus : fluide même sur un petit appareil.
class PlatformTile extends StatefulWidget {
  final StreamPlatform platform;
  final double width;
  final bool autofocus;
  final VoidCallback onTap;
  final ValueChanged<bool>? onFocus;
  final double scrollAlignment;
  const PlatformTile({
    super.key,
    required this.platform,
    required this.width,
    required this.onTap,
    this.autofocus = false,
    this.onFocus,
    this.scrollAlignment = 0.5,
  });

  @override
  State<PlatformTile> createState() => _PlatformTileState();
}

class _PlatformTileState extends State<PlatformTile> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 950), value: 1);

  @override
  void initState() {
    super.initState();
    // Téléphone / tablette (pas de télécommande) : l'animation se joue une fois à l'apparition
    if (!Native.isTv && Look.cur.animations) {
      Future.delayed(const Duration(milliseconds: 350), () {
        if (mounted) _c.forward(from: 0);
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _focus(bool f) {
    widget.onFocus?.call(f);
    if (f && Look.cur.animations) _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.platform;
    final h = widget.width * 9 / 16;
    final n = Platforms.I.countOf(p.id);
    return SizedBox(
      width: widget.width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Focusable(
            card: true,
            autofocus: widget.autofocus,
            onTap: widget.onTap,
            onFocus: _focus,
            scrollAlignment: widget.scrollAlignment,
            child: SizedBox(
              width: widget.width,
              height: h,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Look.cur.cardRadius),
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (context, _) => _art(p, widget.width, h, _c.value),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text('$n titres', style: TextStyle(color: C.muted, fontSize: 12)),
        ],
      ),
    );
  }

  static double _seg(double t, double a, double b, [Curve c = Curves.easeOutCubic]) =>
      c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  Widget _art(StreamPlatform p, double w, double h, double t) {
    final idle = t >= 1;
    // 1. Traits de couleur qui jaillissent du centre (0 → 0,55), puis s'effacent
    final burst = idle ? 0.0 : _seg(t, 0, 0.55);
    final burstFade = idle ? 0.0 : 1 - _seg(t, 0.45, 0.9);
    // 2. Le nom : resserré puis s'ouvre avec un léger rebond
    final word = idle ? 1.0 : _seg(t, 0.1, 0.7, Curves.easeOutBack);
    // 3. Éclat lumineux qui traverse la carte (0,35 → 0,85)
    final shine = idle ? -1.0 : _seg(t, 0.35, 0.85, Curves.easeInOut);
    final light = p.colors.first;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(colors: [p.colors.first, p.colors.last], radius: 1.1, center: const Alignment(0, -0.2)),
          ),
        ),
        if (burstFade > 0)
          Opacity(
            opacity: burstFade,
            child: Stack(
              children: [
                for (var i = 0; i < 7; i++)
                  Positioned(
                    left: w / 2 - 3,
                    top: h / 2 - (h * 0.9 * burst) / 2,
                    width: 6,
                    height: h * 0.9 * burst,
                    child: Transform.translate(
                      offset: Offset((i - 3) * w * 0.07 * burst, 0),
                      child: Transform.rotate(
                        angle: (i - 3) * 0.12,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [light.withAlpha(0), Color.lerp(light, Colors.white, 0.45)!, light.withAlpha(0)],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Center(
          child: Transform.scale(
            scale: 0.86 + 0.14 * word,
            child: Opacity(
              opacity: (0.35 + 0.65 * word).clamp(0.0, 1.0),
              child: Platforms.I.logos[p.id] != null && p.id == 'marvel'
                  // Logo Marvel Studios : un bandeau, pas une icône carrée
                  ? SizedBox(
                      width: w * 0.72,
                      height: h * 0.42,
                      child: NetImage(Platforms.I.logos[p.id]!, fit: BoxFit.contain, quiet: true, cacheWidth: (w * 1.5).round()),
                    )
                  : Platforms.I.logos[p.id] != null
                  ? Container(
                      width: h * 0.6,
                      height: h * 0.6,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(h * 0.14),
                        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 4))],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: NetImage(Platforms.I.logos[p.id]!, fit: BoxFit.cover, quiet: true, cacheWidth: (h * 1.5).round()),
                    )
                  : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    p.name.toUpperCase(),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: h * 0.2,
                      fontWeight: FontWeight.w900,
                      letterSpacing: h * 0.02 * (0.3 + 0.7 * word),
                      color: Colors.white,
                      shadows: const [Shadow(color: Colors.black54, blurRadius: 8)],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (shine > -1 && shine < 1)
          Transform.translate(
            offset: Offset((shine * 2 - 1) * w, 0),
            child: Transform.rotate(
              angle: math.pi / 10,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    Colors.white.withAlpha(0),
                    Colors.white.withAlpha(70),
                    Colors.white.withAlpha(0),
                  ], stops: const [0.4, 0.5, 0.6]),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Page d'une plateforme : ses films et ses séries disponibles sur ton serveur.
class PlatformScreen extends StatefulWidget {
  final StreamPlatform platform;
  const PlatformScreen({super.key, required this.platform});

  static Future<void> open(BuildContext context, StreamPlatform p) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlatformScreen(platform: p)));

  @override
  State<PlatformScreen> createState() => _PlatformScreenState();
}

class _PlatformScreenState extends State<PlatformScreen> {
  bool series = false;

  // (« Vu », listes et nouveaux épisodes à jour en revenant d'un film)
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: AppState.I, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final p = widget.platform;
    final content = Platforms.I.of(p.id);
    final wide = isWide(context);
    final pw = posterWidth(context);
    final s = AppState.I;
    if (content.movies.isEmpty && content.series.isNotEmpty) series = true;
    final count = series ? content.series.length : content.movies.length;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: EdgeInsets.fromLTRB(wide ? 28 : 16, MediaQuery.paddingOf(context).top + 16, 16, 18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [p.colors.first.withAlpha(0xB0), C.bg],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    if (!Native.isTv) BackButton(onPressed: () => Navigator.of(context).maybePop()),
                    if (Platforms.I.logos[p.id] != null) ...[
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: NetImage(Platforms.I.logos[p.id]!, quiet: true, cacheWidth: 120),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Flexible(
                      child: Text(p.name.toUpperCase(),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text('Disponible sur ton serveur', style: TextStyle(color: C.muted)),
                  const SizedBox(height: 14),
                  Wrap(spacing: 10, children: [
                    if (content.movies.isNotEmpty)
                      PillButton(
                        label: 'Films (${content.movies.length})',
                        primary: !series,
                        autofocus: !series,
                        onTap: () => setState(() => series = false),
                      ),
                    if (content.series.isNotEmpty)
                      PillButton(
                        label: 'Séries (${content.series.length})',
                        primary: series,
                        autofocus: series && content.movies.isEmpty,
                        onTap: () => setState(() => series = true),
                      ),
                  ]),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(wide ? 28 : 16, 4, wide ? 28 : 16, 40),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: pw + 16,
                mainAxisSpacing: Look.cur.cardGap,
                crossAxisSpacing: Look.cur.cardGap,
                childAspectRatio: pw / (pw * 1.5 + (Look.cur.showTitles ? 50 : 14)),
              ),
              delegate: SliverChildBuilderDelegate(
                childCount: count,
                (_, i) {
                  if (series) {
                    final x = content.series[i];
                    return PosterCard(
                      width: pw,
                      title: x.name,
                      image: x.poster,
                      badge: x.rating > 0 ? '★ ${x.rating.toStringAsFixed(1)}' : '',
                      tag: seriesTag(x),
                      onTap: () => Menus.openSeries(context, x),
                      onLongPress: () => Menus.series(context, x),
                    );
                  }
                  final m = content.movies[i];
                  return PosterCard(
                    width: pw,
                    title: m.name,
                    image: m.poster,
                    badge: m.rating > 0 ? '★ ${m.rating.toStringAsFixed(1)}' : '',
                    watched: s.isWatched('movie:${m.id}'),
                    tag: movieTag(m),
                    onTap: () => Menus.openMovie(context, m),
                    onLongPress: () => Menus.movie(context, m),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
