import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/badges.dart';
import '../core/image_cache.dart';
import '../core/look.dart';
import '../core/native.dart';
import '../core/theme.dart';
import 'panels.dart';

bool _isOkKey(LogicalKeyboardKey k) =>
    k == LogicalKeyboardKey.select ||
    k == LogicalKeyboardKey.enter ||
    k == LogicalKeyboardKey.numpadEnter ||
    k == LogicalKeyboardKey.gameButtonA;

bool _isMenuKey(LogicalKeyboardKey k) =>
    k == LogicalKeyboardKey.contextMenu || k == LogicalKeyboardKey.gameButtonY || k == LogicalKeyboardKey.info;

/// Élément cliquable au doigt ET sélectionnable à la télécommande,
/// avec effet de zoom + contour quand il a le focus.
/// Si [onLongPress] est fourni : appui long (doigt), OK maintenu ou touche ☰ (télécommande).
/// Sous ce widget, un élément qui prend le focus ne fait défiler que la liste qui le contient
/// directement (pas la page autour).
class NearestScrollOnly extends InheritedWidget {
  const NearestScrollOnly({super.key, required super.child});

  static bool of(BuildContext context) => context.getInheritedWidgetOfExactType<NearestScrollOnly>() != null;

  @override
  bool updateShouldNotify(NearestScrollOnly oldWidget) => false;
}

class Focusable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool autofocus;
  final double radius;
  final double focusScale;
  final FocusNode? focusNode;
  final ValueChanged<bool>? onFocus;
  final bool showBorder;
  /// Où placer l'élément quand il prend le focus (0 = en haut/à gauche, 0.5 = centré).
  final double scrollAlignment;
  /// Carte de film / série / chaîne : arrondi, contour et ombre suivent « Cartes et affiches ».
  final bool card;

  const Focusable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.autofocus = false,
    this.radius = 10,
    this.focusScale = 1.07,
    this.focusNode,
    this.onFocus,
    this.showBorder = true,
    this.scrollAlignment = 0.5,
    this.card = false,
  });

  /// Dernier élément marqué « focus par défaut » : là où le menu TV envoie le focus en arrivant sur une page.
  static FocusNode? preferred;

  /// Moment du dernier déplacement : si on enchaîne vite (touche maintenue), on ne fait plus d'animation.
  static DateTime _lastMove = DateTime(2000);

  @override
  State<Focusable> createState() => _FocusableState();
}

class _FocusableState extends State<Focusable> {
  final _own = FocusNode();
  FocusNode get _node => widget.focusNode ?? _own;
  bool _focused = false;
  bool _pressed = false;
  bool _okDown = false;
  bool _longFired = false;
  Timer? _holdTimer;
  DateTime _lastTap = DateTime(2000);

  @override
  void initState() {
    super.initState();
    _node.onKeyEvent = _onKey;
    if (widget.autofocus) Focusable.preferred = _node;
  }

  @override
  void didUpdateWidget(Focusable old) {
    super.didUpdateWidget(old);
    _node.onKeyEvent = _onKey;
    if (widget.autofocus && !old.autofocus) Focusable.preferred = _node;
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    if (Focusable.preferred == _own) Focusable.preferred = null;
    _own.dispose();
    super.dispose();
  }

  void _tap() {
    // Anti double-déclenchement (double appui très rapide = une seule ouverture)
    final now = DateTime.now();
    if (now.difference(_lastTap) < const Duration(milliseconds: 450)) return;
    _lastTap = now;
    widget.onTap?.call();
  }

  /// Amène l'élément à l'écran.
  void _reveal(Duration d) {
    final ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize) {
      // Sélectionné avant même d'être affiché (ouverture de l'appli) : juste après
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _focused && (context.findRenderObject() as RenderBox?)?.hasSize == true) _reveal(Duration.zero);
      });
      return;
    }
    final pos = NearestScrollOnly.of(context) ? Scrollable.maybeOf(context)?.position : null;
    if (pos != null) {
      // Dans une ligne de l'accueil TV : seulement le défilement gauche/droite de la ligne
      // (le haut/bas est géré par la page, qui cale la ligne entière avec son titre)
      pos.ensureVisible(ro, alignment: widget.scrollAlignment, duration: d, curve: Curves.easeOutCubic);
    } else {
      Scrollable.ensureVisible(context, alignment: widget.scrollAlignment, duration: d, curve: Curves.easeOutCubic);
    }
  }

  void _setPressed(bool v) {
    if (mounted && _pressed != v) setState(() => _pressed = v);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final k = e.logicalKey;
    if (widget.onLongPress != null && _isMenuKey(k)) {
      if (e is KeyDownEvent) widget.onLongPress!();
      return KeyEventResult.handled;
    }
    if (!_isOkKey(k)) return KeyEventResult.ignored;
    if (widget.onLongPress == null) {
      // Effet « enfoncé » uniquement ; l'action reste gérée par les raccourcis (ActivateIntent)
      if (e is KeyDownEvent) _setPressed(true);
      if (e is KeyUpEvent) _setPressed(false);
      return KeyEventResult.ignored;
    }
    // Avec un menu : appui court = ouvrir, OK maintenu ~0,6 s = menu d'options.
    // Chronométré (certaines télécommandes Android TV n'envoient pas d'appuis répétés).
    if (e is KeyDownEvent) {
      _okDown = true;
      _longFired = false;
      _setPressed(true);
      _holdTimer?.cancel();
      _holdTimer = Timer(const Duration(milliseconds: 600), () {
        if (_okDown && !_longFired && mounted) {
          _longFired = true;
          _setPressed(false);
          HapticFeedback.mediumImpact();
          widget.onLongPress!();
        }
      });
    } else if (e is KeyUpEvent) {
      _holdTimer?.cancel();
      _setPressed(false);
      if (_okDown && !_longFired) _tap();
      _okDown = false;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    // Au doigt, pas de contour de focus (seulement à la télécommande / au clavier)
    final focusVisible = _focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final l = Look.cur;
    final scale = _pressed ? 0.95 : (focusVisible ? l.zoom(widget.focusScale) : 1.0);
    // Arrondi : celui des cartes (Cartes et affiches) ou celui de l'interface (× réglage)
    final radius = widget.card ? l.cardRadius * widget.radius / 12 : widget.radius * l.radius;
    final showBorder = widget.showBorder && (!widget.card || l.cardBorder);
    final shadow = !AppState.I.lite && (!widget.card || l.cardShadow) ? l.shadows : 0.0;
    final focus = Focus(
        focusNode: _node,
        autofocus: widget.autofocus,
        onFocusChange: (f) {
          if (!mounted) return;
          setState(() {
            _focused = f;
            // Parti pendant l'appui (page ouverte) : la carte ne reste pas « enfoncée »
            if (!f) _pressed = _okDown = false;
          });
          if (!f) _holdTimer?.cancel();
          // Au doigt, on ne fait pas défiler la page toute seule (seulement à la télécommande)
          if (f && FocusManager.instance.highlightMode == FocusHighlightMode.traditional) {
            final now = DateTime.now();
            final rapid = now.difference(Focusable._lastMove) < const Duration(milliseconds: 170);
            Focusable._lastMove = now;
            // Navigation rapide : on saute directement (comme Netflix) ; sinon petit glissement court
            final d = rapid ? Duration.zero : Look.cur.dur(170);
            _reveal(d);
          }
          widget.onFocus?.call(f);
        },
        child: Listener(
          onPointerDown: (_) => _setPressed(true),
          onPointerUp: (_) => _setPressed(false),
          onPointerCancel: (_) => _setPressed(false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap == null ? null : _tap,
            onLongPress: widget.onLongPress == null
                ? null
                : () {
                    _setPressed(false);
                    HapticFeedback.mediumImpact();
                    widget.onLongPress!();
                  },
            child: _FocusFx(
              scale: scale,
              ms: _pressed ? 80 : 150,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius + 2),
                border: Border.all(
                  color: focusVisible && showBorder ? C.focus : Colors.transparent,
                  width: l.borderWidth,
                ),
                boxShadow: focusVisible && shadow > 0
                    ? [
                        BoxShadow(
                            color: Color.fromARGB((0x8C * shadow).round().clamp(0, 255), 0, 0, 0),
                            blurRadius: 14 * (shadow < 1 ? 1 : shadow),
                            offset: const Offset(0, 6)),
                      ]
                    : const [],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: l.focusGlow
                    ? DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                            color: focusVisible ? const Color(0x14FFFFFF) : const Color(0x00FFFFFF)),
                        child: widget.child,
                      )
                    : widget.child,
              ),
            ),
          ),
        ),
    );
    // Les cartes (appui long possible) gèrent OK elles-mêmes : un composant de moins par affiche
    if (widget.onLongPress != null) return focus;
    return Actions(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          _tap();
          return null;
        }),
      },
      child: focus,
    );
  }
}

/// Zoom + contour + ombre d'un élément sélectionné. Une seule animation, créée seulement quand
/// l'élément est sélectionné pour la première fois : une ligne de 15 affiches ne coûte presque rien.
class _FocusFx extends StatefulWidget {
  final double scale;
  final int ms;
  final BoxDecoration decoration;
  final Widget child;
  const _FocusFx({required this.scale, required this.ms, required this.decoration, required this.child});

  @override
  State<_FocusFx> createState() => _FocusFxState();
}

class _FocusFxState extends State<_FocusFx> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  late double _s0 = widget.scale;
  late BoxDecoration _d0 = widget.decoration;

  double _t() => Curves.easeOutCubic.transform(_c?.value ?? 1);
  double _scale(double t) => _s0 + (widget.scale - _s0) * t;
  BoxDecoration _deco(double t) => t >= 1 ? widget.decoration : BoxDecoration.lerp(_d0, widget.decoration, t)!;

  @override
  void didUpdateWidget(_FocusFx old) {
    super.didUpdateWidget(old);
    if (old.scale == widget.scale && old.decoration == widget.decoration) return;
    final t = _t();
    final s = _s0 + (old.scale - _s0) * t;
    final d = t >= 1 ? old.decoration : BoxDecoration.lerp(_d0, old.decoration, t)!;
    _s0 = s;
    _d0 = d;
    final c = _c ??= AnimationController(vsync: this);
    c
      ..duration = Look.cur.dur(widget.ms)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c ?? kAlwaysCompleteAnimation,
        child: widget.child,
        builder: (_, child) {
          final t = _t();
          return Transform.scale(
            scale: _scale(t),
            child: DecoratedBox(
              decoration: _deco(t),
              child: Padding(padding: widget.decoration.padding, child: child),
            ),
          );
        },
      );
}

class NetImage extends StatelessWidget {
  /// Tests automatiques : pas de réseau, on affiche le visuel de remplacement.
  static bool offline = false;

  /// Tests / captures d'écran : fournit des images locales à la place du réseau.
  static ImageProvider Function(String url)? resolver;

  final String url;
  final BoxFit fit;
  final String label;
  final int? cacheWidth;
  final Alignment alignment;
  final double opacity;
  final bool quiet; // rien pendant le chargement (pas de vignette « lettres ») : grandes images du haut

  const NetImage(this.url,
      {super.key,
      this.fit = BoxFit.cover,
      this.label = '',
      this.cacheWidth,
      this.alignment = Alignment.center,
      this.opacity = 1,
      this.quiet = false});

  static int? _decodeWidth(int? cacheWidth) =>
      cacheWidth == null ? null : (AppState.I.smallImages && cacheWidth < 800 ? (cacheWidth * 0.8).round() : cacheWidth);

  /// Prépare une image (téléchargée + décodée) avant de l'afficher, exactement comme NetImage
  /// la demandera : elle apparaît ensuite instantanément, sans étape intermédiaire.
  static Future<bool> precache(BuildContext context, String url, int cacheWidth) async {
    if (url.isEmpty || offline) return false;
    final r = resolver;
    if (r != null) return true;
    var u = hiRes(url, cacheWidth);
    if (u.contains(' ')) u = u.replaceAll(' ', '%20');
    final provider = ResizeImage.resizeIfNeeded(
        _decodeWidth(cacheWidth), null, CachedNetworkImageProvider(u, headers: _headers, cacheManager: Posters.cache));
    var ok = true;
    try {
      await precacheImage(provider, context, onError: (_, __) => ok = false);
    } catch (_) {
      ok = false;
    }
    return ok;
  }

  static const _placeholderColors = [
    [Color(0xFF2A1F4D), Color(0xFF15151F)],
    [Color(0xFF123C3A), Color(0xFF111418)],
    [Color(0xFF3D1730), Color(0xFF141018)],
    [Color(0xFF1C2E52), Color(0xFF10131B)],
    [Color(0xFF3B2A12), Color(0xFF15120F)],
  ];

  Widget _placeholder() {
    final words = label.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty && w.length > 1).toList();
    final initials = words.take(2).map((w) => w.characters.first.toUpperCase()).join();
    final colors = _placeholderColors[label.hashCode.abs() % _placeholderColors.length];
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: initials.isEmpty
          ? const Icon(Icons.movie_outlined, color: Colors.white24)
          : Text(initials,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white38, letterSpacing: 1)),
    );
  }

  static final _tmdb = RegExp(r'(image\.tmdb\.org/t/p/)(w\d+|original)/');

  static const _tmdbSizes = [185, 342, 500, 780, 1280];

  /// Images TMDB : on demande la taille juste nécessaire. Beaucoup de serveurs donnent l'image
  /// « original » (2000 px, 1 Mo) même pour une petite affiche : bien plus lent à télécharger
  /// et à décoder. Et à l'inverse, les petites versions sont agrandies pour les grandes bannières.
  static String hiRes(String url, int? cacheWidth) {
    if (cacheWidth == null || !url.contains('image.tmdb.org')) return url;
    final want = _tmdbSizes.firstWhere((w) => w >= cacheWidth, orElse: () => 1280);
    return url.replaceFirstMapped(_tmdb, (m) => '${m[1]}w$want/');
  }

  @override
  Widget build(BuildContext context) {
    // Opacité par modulation de couleur : bien moins coûteux qu'un widget Opacity
    final tint = opacity < 1 ? Color.fromRGBO(255, 255, 255, opacity) : null;
    final url = hiRes(this.url, cacheWidth);
    final lite = AppState.I.lite;
    // Mode léger : les affiches sont décodées un peu plus petites (toujours nettes à l'écran),
    // ce qui laisse 2× plus d'images en mémoire → plus de « recalcul » quand on revient en arrière.
    final cw = _decodeWidth(cacheWidth);
    final r = resolver;
    if (r != null && url.isNotEmpty) {
      return Image(
        image: r(url),
        fit: fit,
        alignment: alignment,
        color: tint,
        colorBlendMode: tint == null ? null : BlendMode.modulate,
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    }
    if (url.isEmpty || offline) return opacity < 1 || quiet ? const SizedBox.shrink() : _placeholder();
    return _net(url.contains(' ') ? url.replaceAll(' ', '%20') : url, cw, tint, lite, retry: url != this.url);
  }

  // Les images passent avec le même « navigateur » que l'appli : certains serveurs d'images
  // refusent les requêtes sans identification (affiches qui ne s'affichaient jamais).
  static Map<String, String> get _headers => {'User-Agent': AppState.I.userAgent};

  Widget _net(String url, int? cw, Color? tint, bool lite, {required bool retry}) {
    return CachedNetworkImage(
      imageUrl: url,
      httpHeaders: _headers,
      cacheManager: Posters.cache,
      fit: fit,
      alignment: alignment,
      color: tint,
      colorBlendMode: tint == null ? null : BlendMode.modulate,
      memCacheWidth: cw,
      // Fondus courts (par défaut, l'ancienne image s'efface en 1 s : des dizaines d'animations
      // en même temps quand on fait défiler) ; aucun fondu en mode léger.
      fadeInDuration: lite ? Duration.zero : const Duration(milliseconds: 180),
      fadeOutDuration: lite ? Duration.zero : const Duration(milliseconds: 120),
      placeholderFadeInDuration: Duration.zero,
      placeholder: (_, __) => quiet ? const SizedBox.shrink() : _placeholder(),
      // Taille TMDB introuvable : on retente avec l'adresse d'origine
      errorWidget: (_, __, ___) => retry
          ? _net(this.url.replaceAll(' ', '%20'), cw, tint, lite, retry: false)
          : (quiet ? const SizedBox.shrink() : _placeholder()),
    );
  }
}

/// Fond d'ambiance : une image minuscule étirée = flou gratuit (aucun calcul GPU, parfait pour Fire TV).
class AmbientBackground extends StatelessWidget {
  final String image;
  final double opacity;
  const AmbientBackground({super.key, required this.image, this.opacity = 0.45});

  @override
  Widget build(BuildContext context) {
    // TV et appareil modeste : pas de fond d'ambiance (un plein écran de moins à mélanger à chaque image)
    final l = Look.cur;
    if (image.isEmpty || !AppState.I.fades || !l.glow) return const SizedBox.shrink();
    // Intensité réglable (Animations et effets) ; 0,45 = origine
    final o = l.glowIntensity == 0.45 ? opacity : (opacity * l.glowIntensity / 0.45).clamp(0.05, 1.0);
    return IgnorePointer(
      child: RepaintBoundary(child: NetImage(image, cacheWidth: 48, fit: BoxFit.cover, opacity: o)),
    );
  }
}

/// Style des titres de rubriques (Typographie : graisse, majuscules).
TextStyle get sectionStyle => TextStyle(
    fontSize: Look.cur.titleCaps ? 16 : 19,
    fontWeight: Look.cur.sectionWeight,
    letterSpacing: Look.cur.titleCaps ? 1.2 : -0.3);

String sectionText(String t) => Look.cur.titleCaps ? t.toUpperCase() : t;

class SectionTitle extends StatelessWidget {
  final String text;
  final EdgeInsets padding;
  const SectionTitle(this.text, {super.key, this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 6)});

  @override
  Widget build(BuildContext context) => Padding(
        padding: Look.cur.density == 1
            ? padding
            : EdgeInsets.fromLTRB(padding.left * Look.cur.density, padding.top * Look.cur.density, padding.right,
                padding.bottom * Look.cur.density),
        child: Text(sectionText(text), style: sectionStyle),
      );
}

double posterWidth(BuildContext context) => (isWide(context) ? 136 : 112) * Look.cur.posterScale;

/// Petit badge en « verre » posé sur une image.
class GlassBadge extends StatelessWidget {
  final Widget child;
  const GlassBadge({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xB3101018),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white12),
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
          child: child,
        ),
      );
}

/// Zone tactile autour d'une carte (inutile sur TV : l'image réagit déjà).
Widget _touch(VoidCallback onTap, VoidCallback? onLongPress, Widget child) => Native.isTv
    ? child
    : GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, onLongPress: onLongPress, child: child);

class PosterCard extends StatelessWidget {
  final String title;
  final String image;
  final VoidCallback onTap;
  final double? progress;
  final double width;
  final bool autofocus;
  final String badge;
  final VoidCallback? onLongPress;
  final bool watched;
  final ValueChanged<bool>? onFocus;
  final double scrollAlignment;
  final Tag? tag;

  const PosterCard({
    super.key,
    required this.title,
    required this.image,
    required this.onTap,
    required this.width,
    this.progress,
    this.autofocus = false,
    this.badge = '',
    this.onLongPress,
    this.watched = false,
    this.onFocus,
    this.scrollAlignment = 0.5,
    this.tag,
  });

  @override
  Widget build(BuildContext context) {
    // Toute la vignette (image + titre) réagit au doigt
    return _touch(
      onTap,
      onLongPress,
      SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Focusable(
              onTap: onTap,
              onLongPress: onLongPress,
              onFocus: onFocus,
              autofocus: autofocus,
              scrollAlignment: scrollAlignment,
              radius: 12,
              card: true,
              child: AspectRatio(
                aspectRatio: 2 / 3,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Look.cur.cardRadius),
                    border: Border.all(color: C.border),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      NetImage(image, label: title, cacheWidth: 360),
                      if (badge.isNotEmpty && (Look.cur.showRatings || !badge.startsWith('★')))
                        Positioned(
                            top: 7,
                            right: 7,
                            child: GlassBadge(
                                child: Text(badge, style: badge.startsWith('★') ? TextStyle(color: C.rating) : null))),
                      if (tag != null)
                        Positioned(
                          left: 0,
                          bottom: progress != null && progress! > 0 ? 16 : 10,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(7, 3, 8, 3),
                            decoration: BoxDecoration(
                              color: tag!.bg,
                              borderRadius: const BorderRadius.horizontal(right: Radius.circular(6)),
                            ),
                            child: Text(tag!.text,
                                style: TextStyle(
                                    color: tag!.fg, shadows: const [], fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 0.6)),
                          ),
                        ),
                      if (watched)
                        Positioned(
                          left: 7,
                          top: 7,
                          child: GlassBadge(child: Icon(Icons.check_rounded, size: 13, color: C.watched)),
                        ),
                      if (progress != null && progress! > 0)
                        Positioned(
                          left: 8,
                          right: 8,
                          bottom: 8,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 3,
                              backgroundColor: Colors.white24,
                              color: C.progress,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (Look.cur.showTitles) const SizedBox(height: 7),
            if (Look.cur.showTitles)
            Flexible(
              child: Text(title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFFB8B8C6), fontWeight: FontWeight.w500, height: 1.25)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Vignette 16:9 (Continuer à regarder, chaînes) : titre posé sur l'image.
class WideCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String image;
  final VoidCallback onTap;
  final double? progress;
  final double width;
  final BoxFit fit;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onFocus;
  final bool autofocus;
  final double scrollAlignment;
  /// Image en portrait (affiche) : fond coloré + affiche nette à droite, au lieu d'un recadrage flou.
  final bool portrait;

  const WideCard({
    super.key,
    required this.title,
    required this.image,
    required this.onTap,
    required this.width,
    this.subtitle = '',
    this.progress,
    this.fit = BoxFit.cover,
    this.onLongPress,
    this.onFocus,
    this.autofocus = false,
    this.scrollAlignment = 0.5,
    this.portrait = false,
  });

  @override
  Widget build(BuildContext context) {
    final logo = fit == BoxFit.contain;
    return _touch(
      onTap,
      onLongPress,
      SizedBox(
        width: width,
        child: Focusable(
          onTap: onTap,
          onLongPress: onLongPress,
          onFocus: onFocus,
          autofocus: autofocus,
          scrollAlignment: scrollAlignment,
          radius: 12,
          card: true,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (logo)
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF232335), Color(0xFF14141E)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(22, 12, 22, 30),
                    child: NetImage(image, label: title, fit: BoxFit.contain, cacheWidth: 240),
                  )
                else if (portrait && image.isNotEmpty) ...[
                  NetImage(image, cacheWidth: 48, opacity: 0.55),
                  const ColoredBox(color: Color(0x33000000)),
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: 0,
                    child: AspectRatio(aspectRatio: 2 / 3, child: NetImage(image, label: title, cacheWidth: 300)),
                  ),
                ] else
                  NetImage(image, label: title, fit: fit, cacheWidth: 520),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0x00000000), Color(0xE6000000)],
                      stops: [0, 0.4, 1],
                    ),
                  ),
                ),
                if (!logo)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: const BoxDecoration(color: Color(0xB3101018), shape: BoxShape.circle),
                      child: const Icon(Icons.play_arrow_rounded, size: 18),
                    ),
                  ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: progress != null ? 13 : 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, letterSpacing: -0.1)),
                      if (subtitle.isNotEmpty)
                        Text(subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
                    ],
                  ),
                ),
                if (progress != null)
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 6,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 3,
                        backgroundColor: Colors.white24,
                        color: C.progress,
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

/// Rangée horizontale façon Netflix.
class Rail extends StatelessWidget {
  final String title;
  final int count;
  final double itemWidth;
  final double height;
  final IndexedWidgetBuilder builder;
  final String? actionLabel;
  final VoidCallback? onAction;
  final FocusNode? actionNode;
  final IconData actionIcon;
  /// Rubrique de l'accueil à laquelle appartient la ligne (pour l'ordre choisi par l'utilisateur).
  final String group;

  const Rail({
    super.key,
    required this.title,
    required this.count,
    required this.itemWidth,
    required this.height,
    required this.builder,
    this.actionLabel,
    this.onAction,
    this.actionNode,
    this.actionIcon = Icons.tune_rounded,
    this.group = '',
  });

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    return Appear(
      dy: 18,
      once: group.isEmpty ? null : '$group/$title',
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (actionLabel == null)
          SectionTitle(title)
        else
          Padding(
            padding: EdgeInsets.fromLTRB(20 * Look.cur.density, 14 * Look.cur.density, 14, 2),
            child: Row(
              children: [
                Expanded(child: Text(sectionText(title), style: sectionStyle)),
                Focusable(
                  focusNode: actionNode,
                  onTap: onAction,
                  radius: 16,
                  focusScale: 1.05,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    color: Colors.white.withValues(alpha: 0.08),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(actionIcon, size: 16, color: C.muted),
                        const SizedBox(width: 6),
                        Text(actionLabel!, maxLines: 1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          height: height,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            addAutomaticKeepAlives: false,
            // Prépare quelques cartes d'avance : les images sont déjà prêtes quand on avance
            cacheExtent: AppState.I.fades ? 640 : 300,
            padding: EdgeInsets.symmetric(horizontal: 20 * Look.cur.density, vertical: 8),
            itemCount: count,
            itemBuilder: (c, i) => Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : Look.cur.cardGap), child: builder(c, i)),
          ),
        ),
      ],
      ),
    );
  }
}

class PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool primary;
  final bool autofocus;
  final bool expand;
  final FocusNode? focusNode;

  const PillButton({
    super.key,
    this.focusNode,
    required this.label,
    required this.onTap,
    this.icon,
    this.primary = false,
    this.autofocus = false,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    return Focusable(
      onTap: onTap,
      focusNode: focusNode,
      autofocus: autofocus,
      radius: 10,
      focusScale: 1.06,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: expand ? 10 : 20, vertical: 12),
        color: primary ? C.button : Colors.white.withValues(alpha: 0.14),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Place trop étroite (petit téléphone, interface « Grande ») : tout rétrécit ensemble
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, color: primary ? C.buttonText : Colors.white, size: 22),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: primary ? C.buttonText : Colors.white,
                        shadows: primary ? const [] : null,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CategoryChips extends StatelessWidget {
  final List<MapEntry<String, String>> items; // id -> nom
  final String selected;
  final ValueChanged<String> onSelect;

  const CategoryChips({super.key, required this.items, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        clipBehavior: Clip.none,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final e = items[i];
          final sel = e.key == selected;
          return Focusable(
            radius: 18,
            focusScale: 1.05,
            onTap: () => onSelect(e.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              color: sel ? Colors.white : C.surface2,
              child: Text(
                e.value,
                style: TextStyle(shadows: sel ? const [] : null, color: sel ? Colors.black : C.text, fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          );
        },
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState(this.icon, this.text, {super.key});

  @override
  Widget build(BuildContext context) => Center(
        // Défile si la place manque (téléphone couché, clavier ouvert)
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 48, color: C.muted),
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center, style: TextStyle(color: C.muted)),
            ],
          ),
        ),
      );
}


/// Bouton « Catégorie ▾ » (mobile) qui ouvre une liste avec recherche.
class CategoryButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const CategoryButton({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Focusable(
      onTap: onTap,
      radius: 20,
      focusScale: 1.03,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 9, 10, 9),
        decoration: BoxDecoration(
          color: C.surface2,
          border: Border.all(color: Colors.white24),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.expand_more_rounded, size: 22),
          ],
        ),
      ),
    );
  }
}

Future<String?> pickFromList(
  BuildContext context, {
  required String title,
  required List<MapEntry<String, String>> items,
  required String selected,
  Map<String, int> counts = const {},
}) =>
    showPickPanel(context, title: title, items: items, selected: selected, counts: counts);

/// Logo UTOPIA (image + texte en dégradé).
class BrandLogo extends StatelessWidget {
  final double size;
  final bool withText;
  const BrandLogo({super.key, this.size = 32, this.withText = true});

  @override
  Widget build(BuildContext context) {
    // Petit écran + interface « Grande » : le logo rétrécit au lieu de déborder
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.22),
          child: Image.asset('assets/icon.png', width: size, height: size, cacheWidth: (size * 3).round()),
        ),
        if (withText) ...[
          SizedBox(width: size * 0.3),
          ShaderMask(
            shaderCallback: (r) => LinearGradient(colors: Look.cur.snow ? const [Color(0xFFFFC861), Color(0xFFFFF8EA), Color(0xFFFFD27A)] : [C.accent2, C.accent, C.pink]).createShader(r),
            child: Text(
              'UTOPIA',
              style: TextStyle(
                fontSize: size * 0.72,
                fontWeight: FontWeight.w900,
                letterSpacing: size * 0.08,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ],
      ),
    );
  }
}

/// Apparition légère (fondu + petite montée), une seule fois. Aucun flou : fluide même
/// sur un petit appareil. Désactivée si les animations sont coupées dans l'apparence.
class Appear extends StatefulWidget {
  final Widget child;
  final int delayMs;
  final double dy;
  final int durationMs;

  /// Si donné : l'animation ne se joue qu'une fois par lancement (pas à chaque retour en arrière dans une liste).
  final String? once;
  static final _done = <String>{};
  const Appear({super.key, required this.child, this.delayMs = 0, this.dy = 14, this.durationMs = 320, this.once});

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  Animation<double>? _a;
  // TV et appareil modeste : montée seule, sans fondu (il oblige à recopier toute la zone à chaque image)
  final _fade = AppState.I.fades;

  @override
  void initState() {
    super.initState();
    if (!Look.cur.animations || widget.once != null && !Appear._done.add(widget.once!)) return;
    final c = AnimationController(vsync: this, duration: Look.cur.dur(widget.durationMs));
    _c = c;
    _a = CurvedAnimation(parent: c, curve: Curves.easeOutCubic);
    if (widget.delayMs <= 0) {
      c.forward();
    } else {
      Future.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    if (a == null) return widget.child;
    return AnimatedBuilder(
      animation: a,
      child: widget.child,
      // Toujours la même structure (sinon le contenu serait recréé à la fin : focus perdu)
      builder: (_, child) => Opacity(
        opacity: _fade || a.value == 0 ? a.value : 1,
        child: Transform.translate(offset: Offset(0, widget.dy * (1 - a.value)), child: child),
      ),
    );
  }
}

/// Changement de texte animé : fondu + glissement. Sur TV et appareil modeste, le nouveau glisse et
/// l'ancien part aussitôt (aucun mélange à calculer).
class SoftSwitcher extends StatelessWidget {
  final Widget child; // avec une clé
  final int ms;
  final Alignment alignment;
  const SoftSwitcher({super.key, required this.child, this.ms = 300, this.alignment = Alignment.bottomLeft});

  @override
  Widget build(BuildContext context) {
    final fades = AppState.I.fades;
    return AnimatedSwitcher(
      duration: Look.cur.dur(ms),
      layoutBuilder: (cur, old) => Stack(alignment: alignment, children: [if (fades) ...old, if (cur != null) cur]),
      transitionBuilder: (child, a) {
        final slide = SlideTransition(
          position: Tween(begin: Offset(0, fades ? 0.04 : 0.09), end: Offset.zero)
              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        );
        return fades ? FadeTransition(opacity: a, child: slide) : slide;
      },
      child: child,
    );
  }
}

/// Voile de la couleur du fond qui se dissipe : remplace le fondu enchaîné de deux grandes images.
class VeilIn extends StatelessWidget {
  final int ms;
  const VeilIn({super.key, this.ms = 260});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: 0),
        duration: Look.cur.dur(ms),
        builder: (_, t, __) => t == 0 ? const SizedBox.shrink() : ColoredBox(color: C.bg.withValues(alpha: t)),
      );
}

/// Colonne des catégories (films, séries, direct sur grand écran).
class CategoryList extends StatelessWidget {
  final List<MapEntry<String, String>> cats;
  final String selected;
  final ValueChanged<String> onSelect;

  const CategoryList({required this.cats, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: C.panel,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
        itemCount: cats.length,
        itemBuilder: (_, i) {
          final c = cats[i];
          final sel = c.key == selected;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Focusable(
              radius: 8,
              focusScale: 1.02,
              autofocus: sel,
              onTap: () => onSelect(c.key),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                color: sel ? C.accent.withValues(alpha: 0.22) : Colors.transparent,
                child: Text(
                  c.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: sel ? Colors.white : C.muted, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Zone cliquable au doigt, à la souris ou avec OK ; `builder` reçoit « sélectionné ou non ».
class Pressable extends StatefulWidget {
  final VoidCallback onTap;
  final FocusNode? focusNode;
  final Widget Function(bool focused) builder;
  const Pressable({super.key, required this.onTap, required this.builder, this.focusNode});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
        focusNode: widget.focusNode,
        onFocusChange: (f) => setState(() => _focused = f),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            widget.onTap();
            return null;
          }),
        },
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: widget.builder(_focused),
        ),
      );
}
