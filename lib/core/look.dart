import 'dart:convert';

import 'package:flutter/material.dart';

/// Apparence complète de l'appli (« design tokens ») : toutes les couleurs, formes, tailles,
/// navigation, cartes, typographie et effets. Les composants lisent ces valeurs (via `C` et
/// `Look.cur`) au lieu d'avoir leurs styles codés en dur.
///
/// Les valeurs par défaut sont exactement celles d'UTOPIA ORIGINAL : un profil qui ne change
/// rien a l'apparence d'origine, au pixel près.
class Look {
  // ---------------- Couleurs (ARGB) ----------------
  final Map<String, int> colors;

  // ---------------- Arrière-plan ----------------
  final int bgType; // 0 uni, 1 dégradé 2 couleurs, 2 dégradé 3 couleurs
  final int bgDirection; // 0..7 : ↓ ↘ → ↗ ↑ ↖ ← ↙
  final double bgIntensity; // 0..1 : force du dégradé par rapport au fond uni
  final String fall; // saison : 'coeurs', 'fleurs', 'ete', 'halloween' (rien : '')
  final bool snow; // neige qui tombe et s'accumule (fond de Noël)

  // ---------------- Interface ----------------
  final double radius; // multiplicateur des arrondis (1 = origine)
  final double borderWidth; // épaisseur du contour de sélection
  final double shadows; // intensité des ombres (0 = aucune, 1 = origine)
  final double panelOpacity; // opacité des panneaux et menus (1 = origine)
  final double density; // espacement général (1 = origine)
  final int uiSize; // 0 normale, 1 petite, 2 grande, 3 très petite, 4 très grande
  final double contrast; // 0 = origine ; >0 rapproche les textes secondaires du blanc

  // ---------------- Navigation (TV / tablette) ----------------
  final int navStyle; // 0 classique, 1 compacte, 2 icônes seules, 3 toujours ouverte
  final double navIcon; // taille des icônes
  final double navGap; // espace entre les entrées
  final double navWidth; // largeur une fois ouverte
  final int navIndicator; // 0 barre, 1 fond, 2 aucun, 3 barre + fond

  // ---------------- Cartes et affiches ----------------
  final double posterScale; // taille des affiches
  final double cardGap; // espace entre cartes
  final double cardRadius; // arrondi des cartes
  final bool cardBorder; // contour quand la carte est sélectionnée
  final bool cardShadow;
  final int focusZoom; // 0 aucun, 1 léger, 2 normal, 3 fort
  final bool focusGlow; // fond légèrement éclairci sous l'élément sélectionné
  final bool showTitles;
  final bool showRatings;
  final bool showBadges;

  // ---------------- Typographie ----------------
  final double textScale;
  final int font; // 0 Inter (UTOPIA), 1 police du système
  final int titleWeight; // 0 normal, 1 gras (origine), 2 très gras
  final bool titleCaps; // titres des rubriques en majuscules

  // ---------------- Animations et effets ----------------
  final bool animations;
  final int speed; // 0 rapide, 1 normale, 2 lente
  final bool glow; // fond d'ambiance lumineux (couleurs de l'image)
  final double glowIntensity;

  // ---------------- Accueil ----------------
  final bool showBanner; // grande image du haut (TV)
  final double bannerShade; // dégradé sombre en plus derrière les textes de la bannière (0 = origine)
  final List<String> railOrder; // ordre des rubriques

  const Look({
    this.colors = const {},
    this.bgType = 0,
    this.bgDirection = 0,
    this.bgIntensity = 1,
    this.snow = false,
    this.fall = '',
    this.radius = 1,
    this.borderWidth = 2,
    this.shadows = 1,
    this.panelOpacity = 1,
    this.density = 1,
    this.uiSize = 0,
    this.contrast = 0,
    this.navStyle = 0,
    this.navIcon = 24,
    this.navGap = 2,
    this.navWidth = 230,
    this.navIndicator = 0,
    this.posterScale = 1,
    this.cardGap = 14,
    this.cardRadius = 12,
    this.cardBorder = true,
    this.cardShadow = true,
    this.focusZoom = 2,
    this.focusGlow = false,
    this.showTitles = true,
    this.showRatings = true,
    this.showBadges = true,
    this.textScale = 1,
    this.font = 0,
    this.titleWeight = 1,
    this.titleCaps = false,
    this.animations = true,
    this.speed = 1,
    this.glow = true,
    this.glowIntensity = 0.45,
    this.showBanner = true,
    this.bannerShade = 0,
    this.railOrder = defaultRailOrder,
  });

  static const defaultRailOrder = [
    'continue',
    'teams',
    'top10',
    'foryou',
    'newepisodes',
    'mychannels',
    'recents',
    'mylist',
    'newmovies',
    'newseries',
    'platforms',
    'categories',
    'games',
    'anime',
  ];

  /// L'ancien ordre d'origine, enregistré tel quel dans les profils : personne ne l'avait choisi.
  static const _oldRailOrder = 'continue,top10,platforms,anime,newepisodes,mychannels,recents,mylist,newmovies,newseries,categories';

  /// Apparence en vigueur (le brouillon pendant un aperçu, sinon celle du profil).
  static Look cur = const Look();

  /// Couleur d'un jeton : celle choisie, sinon la valeur d'origine (ou celle qu'elle suit).
  Color c(String key) {
    final v = colors[key];
    if (v != null) return Color(v);
    final f = _follows[key];
    return f != null ? c(f) : Color(_originals[key]!);
  }

  bool isSet(String key) => colors.containsKey(key);

  Look withColor(String key, Color? v) {
    final m = Map<String, int>.from(colors);
    if (v == null) {
      m.remove(key);
    } else {
      m[key] = v.toARGB32();
    }
    return copyWith(colors: m);
  }

  Look copyWith({
    Map<String, int>? colors,
    int? bgType,
    int? bgDirection,
    double? bgIntensity,
    bool? snow,
    String? fall,
    double? radius,
    double? borderWidth,
    double? shadows,
    double? panelOpacity,
    double? density,
    int? uiSize,
    double? contrast,
    int? navStyle,
    double? navIcon,
    double? navGap,
    double? navWidth,
    int? navIndicator,
    double? posterScale,
    double? cardGap,
    double? cardRadius,
    bool? cardBorder,
    bool? cardShadow,
    int? focusZoom,
    bool? focusGlow,
    bool? showTitles,
    bool? showRatings,
    bool? showBadges,
    double? textScale,
    int? font,
    int? titleWeight,
    bool? titleCaps,
    bool? animations,
    int? speed,
    bool? glow,
    double? glowIntensity,
    bool? showBanner,
    double? bannerShade,
    List<String>? railOrder,
  }) =>
      Look(
        colors: colors ?? this.colors,
        bgType: bgType ?? this.bgType,
        bgDirection: bgDirection ?? this.bgDirection,
        bgIntensity: bgIntensity ?? this.bgIntensity,
        snow: snow ?? this.snow,
        fall: fall ?? this.fall,
        radius: radius ?? this.radius,
        borderWidth: borderWidth ?? this.borderWidth,
        shadows: shadows ?? this.shadows,
        panelOpacity: panelOpacity ?? this.panelOpacity,
        density: density ?? this.density,
        uiSize: uiSize ?? this.uiSize,
        contrast: contrast ?? this.contrast,
        navStyle: navStyle ?? this.navStyle,
        navIcon: navIcon ?? this.navIcon,
        navGap: navGap ?? this.navGap,
        navWidth: navWidth ?? this.navWidth,
        navIndicator: navIndicator ?? this.navIndicator,
        posterScale: posterScale ?? this.posterScale,
        cardGap: cardGap ?? this.cardGap,
        cardRadius: cardRadius ?? this.cardRadius,
        cardBorder: cardBorder ?? this.cardBorder,
        cardShadow: cardShadow ?? this.cardShadow,
        focusZoom: focusZoom ?? this.focusZoom,
        focusGlow: focusGlow ?? this.focusGlow,
        showTitles: showTitles ?? this.showTitles,
        showRatings: showRatings ?? this.showRatings,
        showBadges: showBadges ?? this.showBadges,
        textScale: textScale ?? this.textScale,
        font: font ?? this.font,
        titleWeight: titleWeight ?? this.titleWeight,
        titleCaps: titleCaps ?? this.titleCaps,
        animations: animations ?? this.animations,
        speed: speed ?? this.speed,
        glow: glow ?? this.glow,
        glowIntensity: glowIntensity ?? this.glowIntensity,
        showBanner: showBanner ?? this.showBanner,
        bannerShade: bannerShade ?? this.bannerShade,
        railOrder: railOrder ?? this.railOrder,
      );

  Map<String, dynamic> toJson() => {
        'v': 1,
        'colors': colors,
        'bgType': bgType,
        'bgDirection': bgDirection,
        'bgIntensity': bgIntensity,
        'snow': snow,
        if (fall.isNotEmpty) 'fall': fall,
        'radius': radius,
        'borderWidth': borderWidth,
        'shadows': shadows,
        'panelOpacity': panelOpacity,
        'density': density,
        'uiSize': uiSize,
        'contrast': contrast,
        'navStyle': navStyle,
        'navIcon': navIcon,
        'navGap': navGap,
        'navWidth': navWidth,
        'navIndicator': navIndicator,
        'posterScale': posterScale,
        'cardGap': cardGap,
        'cardRadius': cardRadius,
        'cardBorder': cardBorder,
        'cardShadow': cardShadow,
        'focusZoom': focusZoom,
        'focusGlow': focusGlow,
        'showTitles': showTitles,
        'showRatings': showRatings,
        'showBadges': showBadges,
        'textScale': textScale,
        'font': font,
        'titleWeight': titleWeight,
        'titleCaps': titleCaps,
        'animations': animations,
        'speed': speed,
        'glow': glow,
        'glowIntensity': glowIntensity,
        'showBanner': showBanner,
        'bannerShade': bannerShade,
        'railOrder': railOrder,
      };

  /// Lecture tolérante : une valeur absente, d'un mauvais type ou hors limites reprend celle
  /// d'origine (anciennes versions, code de thème modifié à la main…).
  factory Look.fromJson(Map<String, dynamic> j) {
    const d = Look();
    double n(String k, double def, double lo, double hi) {
      final v = j[k];
      return v is num ? v.toDouble().clamp(lo, hi) : def;
    }

    int i(String k, int def, int lo, int hi) {
      final v = j[k];
      return v is num ? v.toInt().clamp(lo, hi) : def;
    }

    bool b(String k, bool def) {
      final v = j[k];
      return v is bool ? v : def;
    }

    final cols = <String, int>{};
    final rawCols = j['colors'];
    if (rawCols is Map) {
      for (final e in rawCols.entries) {
        if ((_originals.containsKey(e.key) || _follows.containsKey(e.key)) && e.value is num) cols[e.key as String] = (e.value as num).toInt();
      }
    }
    final order = <String>[];
    final rawOrder = j['railOrder'];
    if (rawOrder is List && rawOrder.join(',') != _oldRailOrder) {
      for (final r in rawOrder) {
        if (r is String && defaultRailOrder.contains(r) && !order.contains(r)) order.add(r);
      }
    }
    for (final r in defaultRailOrder) {
      if (order.contains(r)) continue;
      // Rubrique ajoutée depuis : à sa place par défaut (après celle qui la précède)
      final before = defaultRailOrder.indexOf(r) - 1;
      final at = before >= 0 ? order.indexOf(defaultRailOrder[before]) : -1;
      if (at >= 0) {
        order.insert(at + 1, r);
      } else {
        order.add(r);
      }
    }
    return Look(
      colors: cols,
      bgType: i('bgType', d.bgType, 0, 2),
      bgDirection: i('bgDirection', d.bgDirection, 0, 7),
      bgIntensity: n('bgIntensity', d.bgIntensity, 0.2, 1),
      snow: b('snow', d.snow),
      fall: const {'coeurs', 'fleurs', 'ete', 'halloween'}.contains(j['fall']) ? j['fall'] as String : '',
      radius: n('radius', d.radius, 0, 2),
      borderWidth: n('borderWidth', d.borderWidth, 1, 5),
      shadows: n('shadows', d.shadows, 0, 2),
      panelOpacity: n('panelOpacity', d.panelOpacity, 0.6, 1),
      density: n('density', d.density, 0.7, 1.4),
      uiSize: i('uiSize', d.uiSize, 0, 4),
      contrast: n('contrast', d.contrast, 0, 1),
      navStyle: i('navStyle', d.navStyle, 0, 3),
      navIcon: n('navIcon', d.navIcon, 18, 32),
      navGap: n('navGap', d.navGap, 0, 8),
      navWidth: n('navWidth', d.navWidth, 190, 300),
      navIndicator: i('navIndicator', d.navIndicator, 0, 3),
      posterScale: n('posterScale', d.posterScale, 0.75, 1.35),
      cardGap: n('cardGap', d.cardGap, 6, 28),
      cardRadius: n('cardRadius', d.cardRadius, 0, 24),
      cardBorder: b('cardBorder', d.cardBorder),
      cardShadow: b('cardShadow', d.cardShadow),
      focusZoom: i('focusZoom', d.focusZoom, 0, 3),
      focusGlow: b('focusGlow', d.focusGlow),
      showTitles: b('showTitles', d.showTitles),
      showRatings: b('showRatings', d.showRatings),
      showBadges: b('showBadges', d.showBadges),
      textScale: n('textScale', d.textScale, 0.85, 1.3),
      font: i('font', d.font, 0, 1),
      titleWeight: i('titleWeight', d.titleWeight, 0, 2),
      titleCaps: b('titleCaps', d.titleCaps),
      animations: b('animations', d.animations),
      speed: i('speed', d.speed, 0, 2),
      glow: b('glow', d.glow),
      glowIntensity: n('glowIntensity', d.glowIntensity, 0.1, 0.8),
      showBanner: b('showBanner', d.showBanner),
      bannerShade: n('bannerShade', d.bannerShade, 0, 1),
      railOrder: order,
    );
  }

  String encode() => jsonEncode(toJson());

  static Look decode(String? s) {
    if (s == null || s.isEmpty) return const Look();
    try {
      final j = jsonDecode(s);
      return j is Map<String, dynamic> ? Look.fromJson(j) : const Look();
    } catch (_) {
      return const Look();
    }
  }

  bool sameAs(Look o) => encode() == o.encode();

  // ---------------- Valeurs dérivées utilisées par les composants ----------------

  double get uiScale => const [1.0, 0.9, 1.1, 0.82, 1.2][uiSize];

  /// Multiplicateur des durées d'animation (0 = instantané).
  double get timeScale => !animations ? 0 : const [0.6, 1.0, 1.5][speed];

  Duration dur(int ms) => Duration(milliseconds: (ms * timeScale).round());

  /// Agrandissement au focus : origine 1.07 → 0 / 0,55 / 1 / 1,7 fois l'écart.
  double zoom(double origin) => 1 + (origin - 1) * const [0.0, 0.55, 1.0, 1.7][focusZoom];

  FontWeight get sectionWeight => const [FontWeight.w600, FontWeight.w800, FontWeight.w900][titleWeight];

  /// Quelque chose tombe derrière la page (neige ou saison).
  bool get falling => snow || fall.isNotEmpty;

  String? get fontFamily => font == 0 ? 'Inter' : null;

  /// Dégradé d'arrière-plan (null = fond uni d'origine).
  Gradient? get backgroundGradient {
    final base = c('bg');
    // Neige sur un fond uni : le fond passe quand même derrière la page, la neige se glisse entre les deux
    if (bgType == 0) return falling ? LinearGradient(colors: [base, base]) : null;
    Color mix(Color x) => Color.lerp(base, x, bgIntensity)!;
    final cols = [mix(c('bgGrad1')), mix(c('bgGrad2')), if (bgType == 2) mix(c('bgGrad3'))];
    const dirs = [
      (Alignment.topCenter, Alignment.bottomCenter),
      (Alignment.topLeft, Alignment.bottomRight),
      (Alignment.centerLeft, Alignment.centerRight),
      (Alignment.bottomLeft, Alignment.topRight),
      (Alignment.bottomCenter, Alignment.topCenter),
      (Alignment.bottomRight, Alignment.topLeft),
      (Alignment.centerRight, Alignment.centerLeft),
      (Alignment.topRight, Alignment.bottomLeft),
    ];
    final d = dirs[bgDirection];
    return LinearGradient(begin: d.$1, end: d.$2, colors: cols);
  }
}

/// Couleurs d'origine (UTOPIA ORIGINAL).
const _originals = <String, int>{
  'primary': 0xFF8B5CF6, 'secondary': 0xFF2DD4BF, 'tertiary': 0xFFEC4899, 'focus': 0xF2FFFFFF,
  'button': 0xFFFFFFFF, 'buttonText': 0xFF000000, 'icon': 0xFFFFFFFF, 'text': 0xFFF5F5F7, 'muted': 0xFF9A9AA8,
  'disabled': 0x62FFFFFF, 'bg': 0xFF08080E, 'surface': 0xFF15151C, 'surface2': 0xFF1F1F29, 'nav': 0xFF0B0B13,
  'panel': 0xFF101016, 'sheet': 0xF7111118, 'card': 0xFF181824, 'card2': 0xFF111119, 'tile': 0xFF2A2A3D,
  'tile2': 0xFF1B1B28, 'bgGrad1': 0xFF1A1035, 'bgGrad2': 0xFF08080E, 'bgGrad3': 0xFF0A2A2A,
  'border': 0x12FFFFFF, 'divider': 0x1FFFFFFF, 'toast': 0xF2202030, 'badgeQuality': 0xFFFFFFFF,
  'rating': 0xFFFFFFFF, 'error': 0xFFEF4444,
};

/// Couleurs qui en suivent une autre tant qu'on ne les change pas.
const _follows = <String, String>{
  'navOpen': 'bg', 'navSelected': 'primary', 'progress': 'primary', 'badgeNew': 'primary', 'badgeEpisode': 'secondary', 'watched': 'secondary',
};

/// Un thème : un nom et une apparence complète.
class LookTheme {
  final String id;
  final String name;
  final Look look;
  const LookTheme(this.id, this.name, this.look);
}

Look _palette(Map<String, int> c, {Look base = const Look()}) => base.copyWith(colors: c);

/// Thèmes prêts à l'emploi. UTOPIA ORIGINAL est toujours le premier et ne change jamais.
final builtInThemes = <LookTheme>[
  const LookTheme('original', 'UTOPIA ORIGINAL', Look()),
  LookTheme(
      'noel',
      'UTOPIA NOËL',
      _palette({
        'bg': 0xFF4A0911, 'surface': 0xFF5A0F19, 'surface2': 0xFF6F1824, 'nav': 0xFF3C060D, 'navOpen': 0xFF3C060D,
        'panel': 0xFF4F0B14, 'sheet': 0xF74A0911, 'card': 0xFF641521, 'card2': 0xFF520E18, 'tile': 0xFF7E2230,
        'tile2': 0xFF5E1420, 'primary': 0xFF1E9E5A, 'secondary': 0xFFFFD27A, 'tertiary': 0xFFFF8A80,
        'navSelected': 0xFFFFD27A, 'progress': 0xFFFFD27A, 'badgeNew': 0xFF1E9E5A, 'muted': 0xFFE6BFC2, 'toast': 0xF25A0F19,
        'bgGrad1': 0xFF7C1020, 'bgGrad2': 0xFF40070E,
      }, base: const Look(bgType: 1, bgDirection: 0, bgIntensity: 1, snow: true))),
  LookTheme(
      'valentin',
      'UTOPIA SAINT-VALENTIN',
      _palette({
        'bg': 0xFF2A0716, 'surface': 0xFF3B0E22, 'surface2': 0xFF4E172F, 'nav': 0xFF210511, 'navOpen': 0xFF210511,
        'panel': 0xFF300A1A, 'sheet': 0xF72C0818, 'card': 0xFF451229, 'card2': 0xFF350C1F, 'tile': 0xFF5C1F39,
        'tile2': 0xFF43132A, 'primary': 0xFFE8336D, 'secondary': 0xFFFFA9C1, 'tertiary': 0xFFFFC9A8,
        'navSelected': 0xFFFF8FB0, 'progress': 0xFFFF5C8A, 'badgeNew': 0xFFE8336D, 'muted': 0xFFD9AEBC, 'toast': 0xF23B0E22,
        'bgGrad1': 0xFF5A1030, 'bgGrad2': 0xFF22050F,
      }, base: const Look(bgType: 1, bgDirection: 0, bgIntensity: 1, fall: 'coeurs'))),
  LookTheme(
      'paques',
      'UTOPIA PÂQUES',
      _palette({
        'bg': 0xFF0E2119, 'surface': 0xFF173126, 'surface2': 0xFF224234, 'nav': 0xFF0A1A13, 'navOpen': 0xFF0A1A13,
        'panel': 0xFF11271D, 'sheet': 0xF70F231A, 'card': 0xFF1C3A2D, 'card2': 0xFF142C21, 'tile': 0xFF2B5141,
        'tile2': 0xFF1C3A2D, 'primary': 0xFF4FB37C, 'secondary': 0xFFFFE08A, 'tertiary': 0xFFF7B2CF,
        'navSelected': 0xFFFFE08A, 'progress': 0xFFFFE08A, 'badgeNew': 0xFF4FB37C, 'muted': 0xFFAFC9BA, 'toast': 0xF2173126,
        'bgGrad1': 0xFF24543D, 'bgGrad2': 0xFF0A1A13,
      }, base: const Look(bgType: 1, bgDirection: 0, bgIntensity: 1, fall: 'fleurs'))),
  LookTheme(
      'ete',
      'UTOPIA ÉTÉ',
      _palette({
        'bg': 0xFF0A2136, 'surface': 0xFF11304B, 'surface2': 0xFF1A4060, 'nav': 0xFF07192A, 'navOpen': 0xFF07192A,
        'panel': 0xFF0C2740, 'sheet': 0xF70A2339, 'card': 0xFF153854, 'card2': 0xFF0E2A42, 'tile': 0xFF215073,
        'tile2': 0xFF153854, 'primary': 0xFFFF8A3D, 'secondary': 0xFFFFD36B, 'tertiary': 0xFFFF6F61,
        'navSelected': 0xFFFFD36B, 'progress': 0xFFFFC24A, 'badgeNew': 0xFFFF8A3D, 'muted': 0xFFA9C3D6, 'toast': 0xF211304B,
        'bgGrad1': 0xFF1C5A7D, 'bgGrad2': 0xFF07192A,
      }, base: const Look(bgType: 1, bgDirection: 0, bgIntensity: 1, fall: 'ete'))),
  LookTheme(
      'halloween',
      'UTOPIA HALLOWEEN',
      _palette({
        'bg': 0xFF100818, 'surface': 0xFF1D1129, 'surface2': 0xFF2B1A3B, 'nav': 0xFF0B0511, 'navOpen': 0xFF0B0511,
        'panel': 0xFF150B1F, 'sheet': 0xF712091B, 'card': 0xFF24152F, 'card2': 0xFF190E23, 'tile': 0xFF38234B,
        'tile2': 0xFF24152F, 'primary': 0xFFFF7A1A, 'secondary': 0xFFFFB347, 'tertiary': 0xFFA66BFF,
        'navSelected': 0xFFFF9A3D, 'progress': 0xFFFF7A1A, 'badgeNew': 0xFFFF7A1A, 'muted': 0xFFB6A3C6, 'toast': 0xF21D1129,
        'bgGrad1': 0xFF38164F, 'bgGrad2': 0xFF0B0511,
      }, base: const Look(bgType: 1, bgDirection: 0, bgIntensity: 1, fall: 'halloween'))),
  LookTheme(
      'premium',
      'UTOPIA PREMIUM',
      _palette({
        'bg': 0xFF080D19, 'surface': 0xFF111B30, 'surface2': 0xFF1A2740, 'nav': 0xFF0A1120, 'navOpen': 0xFF080D19,
        'panel': 0xFF0D1628, 'sheet': 0xF70D1628, 'card': 0xFF14213A, 'card2': 0xFF0E182C, 'tile': 0xFF1E2E4D,
        'tile2': 0xFF132038, 'primary': 0xFF38CFFF, 'secondary': 0xFF7DE3FF, 'tertiary': 0xFF6B8CFF,
        'focus': 0xFF38CFFF, 'navSelected': 0xFF38CFFF, 'progress': 0xFF38CFFF, 'border': 0x1F38CFFF,
        'muted': 0xFF8FA0BC, 'bgGrad1': 0xFF0F1D38, 'bgGrad2': 0xFF080D19, 'badgeEpisode': 0xFF7DE3FF,
      }, base: const Look(
        bgType: 1, bgDirection: 1, bgIntensity: 0.6, posterScale: 1.1, cardGap: 18, focusZoom: 1, focusGlow: true,
        navIndicator: 3, navGap: 3, bannerShade: 0.5, glowIntensity: 0.3,
      ))),
  LookTheme(
      'midnight',
      'UTOPIA MIDNIGHT',
      _palette({
        'bg': 0xFF000000, 'surface': 0xFF0E0E12, 'surface2': 0xFF18181E, 'nav': 0xFF050507, 'panel': 0xFF08080B,
        'sheet': 0xF708080B, 'card': 0xFF121218, 'card2': 0xFF0A0A0E, 'tile': 0xFF202028, 'tile2': 0xFF141419,
        'primary': 0xFF6D6AF5, 'secondary': 0xFF8FA3FF, 'tertiary': 0xFFB18CFF,
        'bgGrad1': 0xFF0A0A1A, 'bgGrad2': 0xFF000000,
      }, base: const Look(navStyle: 2, cardRadius: 6, radius: 0.6, focusZoom: 1, glow: false, titleWeight: 2, shadows: 1.5, bgType: 1, bgDirection: 0, bgIntensity: 0.5))),
  LookTheme(
      'ocean',
      'UTOPIA OCEAN',
      _palette({
        'bg': 0xFF04101A, 'surface': 0xFF0C1E2C, 'surface2': 0xFF15293A, 'nav': 0xFF061420, 'panel': 0xFF0A1824,
        'sheet': 0xF70A1824, 'card': 0xFF10263A, 'card2': 0xFF0A1A28, 'tile': 0xFF1B3550, 'tile2': 0xFF112538,
        'primary': 0xFF0EA5E9, 'secondary': 0xFF22D3EE, 'tertiary': 0xFF38BDF8, 'muted': 0xFF8FA9BF,
        'bgGrad1': 0xFF0B2A44, 'bgGrad2': 0xFF04101A,
      }, base: const Look(radius: 1.6, cardRadius: 18, navIndicator: 1, cardGap: 18, posterScale: 1.1, density: 1.1, bgType: 1, bgDirection: 0, bgIntensity: 0.8, focusGlow: true))),
  LookTheme(
      'purple',
      'UTOPIA PURPLE',
      _palette({
        'bg': 0xFF0C0618, 'surface': 0xFF1A1030, 'surface2': 0xFF251840, 'nav': 0xFF100820, 'panel': 0xFF140C26,
        'sheet': 0xF7140C26, 'card': 0xFF22163A, 'card2': 0xFF170F2A, 'tile': 0xFF34245A, 'tile2': 0xFF221840,
        'primary': 0xFFA855F7, 'secondary': 0xFFE879F9, 'tertiary': 0xFFC084FC, 'muted': 0xFFA898C0,
        'bgGrad1': 0xFF2A1050, 'bgGrad2': 0xFF0C0618, 'bgGrad3': 0xFF1A0830,
      }, base: const Look(titleCaps: true, navIndicator: 3, focusGlow: true, cardRadius: 14, bgType: 2, bgDirection: 1, bgIntensity: 0.7, glowIntensity: 0.6))),
  LookTheme(
      'neon',
      'UTOPIA NEON',
      _palette({
        'bg': 0xFF05040C, 'surface': 0xFF110F22, 'surface2': 0xFF1B1834, 'nav': 0xFF08061A, 'panel': 0xFF0D0B1E,
        'sheet': 0xF70D0B1E, 'card': 0xFF15122C, 'card2': 0xFF0C0A1C, 'tile': 0xFF241F48, 'tile2': 0xFF16132E,
        'primary': 0xFFFF2BD6, 'secondary': 0xFF00F0FF, 'tertiary': 0xFFB6FF00, 'focus': 0xFF00F0FF,
        'navSelected': 0xFF00F0FF,
      }, base: const Look(borderWidth: 3, focusZoom: 3, glowIntensity: 0.7, titleCaps: true, navIndicator: 1, cardRadius: 10, bgType: 1, bgDirection: 1, bgIntensity: 0.7)).withColor('bgGrad1', const Color(0xFF1D0638))
          .withColor('bgGrad2', const Color(0xFF05040C))),
  LookTheme(
      'luxury',
      'UTOPIA LUXURY',
      _palette({
        'bg': 0xFF070605, 'surface': 0xFF15120D, 'surface2': 0xFF201B14, 'nav': 0xFF0B0907, 'panel': 0xFF100D0A,
        'sheet': 0xF7100D0A, 'card': 0xFF1B1711, 'card2': 0xFF110E0A, 'tile': 0xFF2C2519, 'tile2': 0xFF1C1810,
        'primary': 0xFFD4AF37, 'secondary': 0xFFF0D78C, 'tertiary': 0xFFB8860B, 'focus': 0xFFD4AF37,
        'button': 0xFFD4AF37, 'muted': 0xFFA79C86, 'rating': 0xFFF0D78C,
        'bgGrad1': 0xFF1E170A, 'bgGrad2': 0xFF070605,
      }, base: const Look(navStyle: 3, titleCaps: true, titleWeight: 0, cardRadius: 4, radius: 0.5, cardGap: 22, posterScale: 1.15, focusZoom: 1, density: 1.2, bgType: 1, bgDirection: 0, bgIntensity: 0.6))),
  LookTheme(
      'emerald',
      'UTOPIA EMERALD',
      _palette({
        'bg': 0xFF03100B, 'surface': 0xFF0B1F17, 'surface2': 0xFF132B21, 'nav': 0xFF05150F, 'panel': 0xFF081A13,
        'sheet': 0xF7081A13, 'card': 0xFF0F261C, 'card2': 0xFF091A13, 'tile': 0xFF18392B, 'tile2': 0xFF10281E,
        'primary': 0xFF10B981, 'secondary': 0xFF2DD4BF, 'tertiary': 0xFF34D399, 'muted': 0xFF8CAA9C,
        'bgGrad1': 0xFF0B2A1E, 'bgGrad2': 0xFF03100B,
      }, base: const Look(navStyle: 1, cardRadius: 16, radius: 1.3, focusGlow: true, density: 1.1, cardGap: 16, bgType: 1, bgDirection: 3, bgIntensity: 0.6))),
  LookTheme(
      'crimson',
      'UTOPIA CRIMSON',
      _palette({
        'bg': 0xFF0A0405, 'surface': 0xFF1A0C0E, 'surface2': 0xFF261215, 'nav': 0xFF0E0506, 'panel': 0xFF13080A,
        'sheet': 0xF713080A, 'card': 0xFF200E11, 'card2': 0xFF15090B, 'tile': 0xFF34161B, 'tile2': 0xFF220E12,
        'primary': 0xFFE11D48, 'secondary': 0xFFF87171, 'tertiary': 0xFFBE123C, 'focus': 0xFFFFFFFF,
        'muted': 0xFFB0989B,
        'bgGrad1': 0xFF2A0A10, 'bgGrad2': 0xFF0A0405,
      }, base: const Look(cardRadius: 0, radius: 0.3, focusZoom: 3, borderWidth: 3, titleWeight: 2, titleCaps: true, shadows: 1.5, bgType: 1, bgDirection: 0, bgIntensity: 0.6))),
  LookTheme(
      'minimal',
      'UTOPIA MINIMAL',
      _palette({
        'primary': 0xFFE5E5E5, 'secondary': 0xFFBDBDBD, 'tertiary': 0xFF9E9E9E, 'progress': 0xFFFFFFFF,
        'badgeNew': 0xFF3F3F46, 'badgeEpisode': 0xFF52525B,
      }, base: const Look(shadows: 0, glow: false, focusZoom: 1, cardRadius: 6, radius: 0.6, navIndicator: 2, navStyle: 2, showRatings: false, showBadges: false, titleWeight: 0, cardGap: 18, showBanner: false))),
  LookTheme(
      'monochrome',
      'UTOPIA MONOCHROME',
      _palette({
        'bg': 0xFF0D0D0D, 'surface': 0xFF1A1A1A, 'surface2': 0xFF262626, 'nav': 0xFF111111, 'panel': 0xFF141414,
        'sheet': 0xF7141414, 'card': 0xFF1E1E1E, 'card2': 0xFF151515, 'tile': 0xFF2E2E2E, 'tile2': 0xFF202020,
        'primary': 0xFF9CA3AF, 'secondary': 0xFFD1D5DB, 'tertiary': 0xFF6B7280, 'muted': 0xFF9E9E9E,
        'badgeNew': 0xFF4B5563, 'badgeEpisode': 0xFF6B7280,
      }, base: const Look(cardRadius: 8, glow: false, focusGlow: true, focusZoom: 1, shadows: 0.5, titleWeight: 0))),
  LookTheme(
      'softdark',
      'UTOPIA SOFT',
      _palette({
        'bg': 0xFF1B1E26, 'surface': 0xFF262A35, 'surface2': 0xFF313643, 'nav': 0xFF1F222B, 'panel': 0xFF22252F,
        'sheet': 0xF722252F, 'card': 0xFF2B2F3B, 'card2': 0xFF232631, 'tile': 0xFF3A3F4E, 'tile2': 0xFF2C303C,
        'primary': 0xFF7C9CFF, 'secondary': 0xFF7FE0C8, 'tertiary': 0xFFF0A6CA, 'muted': 0xFFA9AFBF,
      }, base: const Look(radius: 1.4, cardRadius: 20, posterScale: 1.05, density: 1.15, navStyle: 3, cardGap: 18, focusGlow: true, bannerShade: 0.3))),
];
