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
    'myvideos',
    'platforms',
    'top10',
    'newepisodes',
    'mychannels',
    'recents',
    'mylist',
    'newmovies',
    'newseries',
    'categories',
  ];

  /// Apparence en vigueur (le brouillon pendant un aperçu, sinon celle du profil).
  static Look cur = const Look();

  /// Couleur d'un jeton : celle choisie, sinon la valeur d'origine (ou celle qu'elle suit).
  Color c(String key) {
    final v = colors[key];
    if (v != null) return Color(v);
    final t = colorTokens[key]!;
    if (t.follows != null) return c(t.follows!);
    return Color(t.original!);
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
        if (colorTokens.containsKey(e.key) && e.value is num) cols[e.key as String] = (e.value as num).toInt();
      }
    }
    final order = <String>[];
    final rawOrder = j['railOrder'];
    if (rawOrder is List) {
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

  /// Code à partager (copier / coller) : « UTOPIA1: » + JSON en base64.
  String shareCode() => 'UTOPIA1:${base64Url.encode(utf8.encode(encode()))}';

  static Look? fromShareCode(String code) {
    final t = code.trim();
    if (!t.startsWith('UTOPIA1:')) return null;
    try {
      final j = jsonDecode(utf8.decode(base64Url.decode(t.substring(8))));
      return j is Map<String, dynamic> ? Look.fromJson(j) : null;
    } catch (_) {
      return null;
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

  String? get fontFamily => font == 0 ? 'Inter' : null;

  /// Dégradé d'arrière-plan (null = fond uni d'origine).
  Gradient? get backgroundGradient {
    if (bgType == 0) return null;
    final base = c('bg');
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

/// Un jeton de couleur : nom affiché, catégorie, valeur d'origine ou jeton qu'il suit par défaut.
class ColorToken {
  final String label;
  final String group;
  final int? original;
  final String? follows; // ex. la barre de progression suit la couleur principale
  final String hint;
  const ColorToken(this.label, this.group, {this.original, this.follows, this.hint = ''});
}

/// Tous les jetons de couleur, dans l'ordre d'affichage. Les valeurs d'origine sont celles
/// d'UTOPIA ORIGINAL (relevées dans le code avant la refonte).
const colorTokens = <String, ColorToken>{
  // Couleurs générales
  'primary': ColorToken('Couleur principale', 'Générales', original: 0xFF8B5CF6, hint: 'Boutons actifs, sélection du menu, interrupteurs'),
  'secondary': ColorToken('Couleur secondaire', 'Générales', original: 0xFF2DD4BF, hint: 'Coches, détails, badge « Nouvel épisode »'),
  'tertiary': ColorToken('Couleur tertiaire', 'Générales', original: 0xFFEC4899, hint: 'Dégradé du logo, détails'),
  'focus': ColorToken('Couleur de sélection', 'Générales', original: 0xF2FFFFFF, hint: 'Contour de ce qui est sélectionné à la télécommande'),
  'button': ColorToken('Boutons principaux', 'Générales', original: 0xFFFFFFFF, hint: 'Fond des boutons « Lecture », « Valider »…'),
  'buttonText': ColorToken('Texte des boutons principaux', 'Générales', original: 0xFF000000),
  'icon': ColorToken('Icônes', 'Générales', original: 0xFFFFFFFF),
  'text': ColorToken('Textes principaux', 'Générales', original: 0xFFF5F5F7),
  'muted': ColorToken('Textes secondaires', 'Générales', original: 0xFF9A9AA8),
  'disabled': ColorToken('Textes désactivés', 'Générales', original: 0x62FFFFFF),
  // Arrière-plans
  'bg': ColorToken('Fond principal', 'Arrière-plans', original: 0xFF08080E),
  'surface': ColorToken('Fond des fenêtres', 'Arrière-plans', original: 0xFF15151C, hint: 'Fenêtres, menus du bas'),
  'surface2': ColorToken('Fond secondaire', 'Arrière-plans', original: 0xFF1F1F29, hint: 'Champs de saisie, interrupteurs, pastilles'),
  'nav': ColorToken('Fond du menu', 'Arrière-plans', original: 0xFF0B0B13, hint: 'Menu de gauche fermé (TV)'),
  'navOpen': ColorToken('Fond du menu ouvert', 'Arrière-plans', follows: 'bg'),
  'panel': ColorToken('Fond des panneaux', 'Arrière-plans', original: 0xFF101016, hint: 'Colonne des catégories du Direct'),
  'sheet': ColorToken('Fond des menus contextuels', 'Arrière-plans', original: 0xF7111118, hint: 'Menus et choix qui glissent sur le côté'),
  'card': ColorToken('Fond des cartes (haut)', 'Arrière-plans', original: 0xFF181824, hint: 'Lignes de chaînes, paquets'),
  'card2': ColorToken('Fond des cartes (bas)', 'Arrière-plans', original: 0xFF111119),
  'tile': ColorToken('Fond des logos (haut)', 'Arrière-plans', original: 0xFF2A2A3D),
  'tile2': ColorToken('Fond des logos (bas)', 'Arrière-plans', original: 0xFF1B1B28),
  'bgGrad1': ColorToken('Dégradé : couleur 1', 'Dégradé', original: 0xFF1A1035),
  'bgGrad2': ColorToken('Dégradé : couleur 2', 'Dégradé', original: 0xFF08080E),
  'bgGrad3': ColorToken('Dégradé : couleur 3', 'Dégradé', original: 0xFF0A2A2A),
  // Éléments interactifs
  'navSelected': ColorToken('Indicateur du menu', 'Éléments interactifs', follows: 'primary'),
  'border': ColorToken('Bordures des affiches', 'Éléments interactifs', original: 0x12FFFFFF),
  'divider': ColorToken('Séparateurs', 'Éléments interactifs', original: 0x1FFFFFFF),
  'progress': ColorToken('Barres de progression', 'Éléments interactifs', follows: 'primary'),
  'toast': ColorToken('Notifications', 'Éléments interactifs', original: 0xF2202030, hint: 'Petits messages en bas de l\'écran'),
  // Couleurs complémentaires
  'badgeNew': ColorToken('Badge « Nouveau »', 'Complémentaires', follows: 'primary'),
  'badgeEpisode': ColorToken('Badge « Nouvel épisode »', 'Complémentaires', follows: 'secondary'),
  'badgeQuality': ColorToken('Badges 4K / HDR', 'Complémentaires', original: 0xFFFFFFFF),
  'rating': ColorToken('Notes (étoiles)', 'Complémentaires', original: 0xFFFFFFFF),
  'watched': ColorToken('Coche « Vu »', 'Complémentaires', follows: 'secondary'),
  'error': ColorToken('Erreur / suppression', 'Complémentaires', original: 0xFFEF4444),
};

/// Un thème : un nom et une apparence complète.
class LookTheme {
  final String id;
  final String name;
  final String description;
  final Look look;
  final bool builtIn;
  const LookTheme(this.id, this.name, this.look, {this.description = '', this.builtIn = false});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'look': look.toJson()};

  static LookTheme? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], name = j['name'], look = j['look'];
    if (id is! String || name is! String || look is! Map<String, dynamic>) return null;
    return LookTheme(id, name, Look.fromJson(look));
  }
}

Look _palette(Map<String, int> c, {Look base = const Look()}) => base.copyWith(colors: c);

/// Thèmes prêts à l'emploi. UTOPIA ORIGINAL est toujours le premier et ne change jamais.
final builtInThemes = <LookTheme>[
  const LookTheme('original', 'UTOPIA ORIGINAL', Look(),
      description: "L'apparence officielle d'UTOPIA", builtIn: true),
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
      )),
      description: 'Bleu nuit et cyan · grandes affiches · sélection lumineuse',
      builtIn: true),
  LookTheme(
      'midnight',
      'UTOPIA MIDNIGHT',
      _palette({
        'bg': 0xFF000000, 'surface': 0xFF0E0E12, 'surface2': 0xFF18181E, 'nav': 0xFF050507, 'panel': 0xFF08080B,
        'sheet': 0xF708080B, 'card': 0xFF121218, 'card2': 0xFF0A0A0E, 'tile': 0xFF202028, 'tile2': 0xFF141419,
        'primary': 0xFF6D6AF5, 'secondary': 0xFF8FA3FF, 'tertiary': 0xFFB18CFF,
        'bgGrad1': 0xFF0A0A1A, 'bgGrad2': 0xFF000000,
      }, base: const Look(navStyle: 2, cardRadius: 6, radius: 0.6, focusZoom: 1, glow: false, titleWeight: 2, shadows: 1.5, bgType: 1, bgDirection: 0, bgIntensity: 0.5)),
      description: 'Noir profond · menu en icônes seules · coins nets',
      builtIn: true),
  LookTheme(
      'ocean',
      'UTOPIA OCEAN',
      _palette({
        'bg': 0xFF04101A, 'surface': 0xFF0C1E2C, 'surface2': 0xFF15293A, 'nav': 0xFF061420, 'panel': 0xFF0A1824,
        'sheet': 0xF70A1824, 'card': 0xFF10263A, 'card2': 0xFF0A1A28, 'tile': 0xFF1B3550, 'tile2': 0xFF112538,
        'primary': 0xFF0EA5E9, 'secondary': 0xFF22D3EE, 'tertiary': 0xFF38BDF8, 'muted': 0xFF8FA9BF,
        'bgGrad1': 0xFF0B2A44, 'bgGrad2': 0xFF04101A,
      }, base: const Look(radius: 1.6, cardRadius: 18, navIndicator: 1, cardGap: 18, posterScale: 1.1, density: 1.1, bgType: 1, bgDirection: 0, bgIntensity: 0.8, focusGlow: true)),
      description: 'Bleus · formes très arrondies · affiches plus grandes',
      builtIn: true),
  LookTheme(
      'purple',
      'UTOPIA PURPLE',
      _palette({
        'bg': 0xFF0C0618, 'surface': 0xFF1A1030, 'surface2': 0xFF251840, 'nav': 0xFF100820, 'panel': 0xFF140C26,
        'sheet': 0xF7140C26, 'card': 0xFF22163A, 'card2': 0xFF170F2A, 'tile': 0xFF34245A, 'tile2': 0xFF221840,
        'primary': 0xFFA855F7, 'secondary': 0xFFE879F9, 'tertiary': 0xFFC084FC, 'muted': 0xFFA898C0,
        'bgGrad1': 0xFF2A1050, 'bgGrad2': 0xFF0C0618, 'bgGrad3': 0xFF1A0830,
      }, base: const Look(titleCaps: true, navIndicator: 3, focusGlow: true, cardRadius: 14, bgType: 2, bgDirection: 1, bgIntensity: 0.7, glowIntensity: 0.6)),
      description: 'Violet · dégradé 3 couleurs · titres en majuscules',
      builtIn: true),
  LookTheme(
      'neon',
      'UTOPIA NEON',
      _palette({
        'bg': 0xFF05040C, 'surface': 0xFF110F22, 'surface2': 0xFF1B1834, 'nav': 0xFF08061A, 'panel': 0xFF0D0B1E,
        'sheet': 0xF70D0B1E, 'card': 0xFF15122C, 'card2': 0xFF0C0A1C, 'tile': 0xFF241F48, 'tile2': 0xFF16132E,
        'primary': 0xFFFF2BD6, 'secondary': 0xFF00F0FF, 'tertiary': 0xFFB6FF00, 'focus': 0xFF00F0FF,
        'navSelected': 0xFF00F0FF,
      }, base: const Look(borderWidth: 3, focusZoom: 3, glowIntensity: 0.7, titleCaps: true, navIndicator: 1, cardRadius: 10, bgType: 1, bgDirection: 1, bgIntensity: 0.7)).withColor('bgGrad1', const Color(0xFF1D0638))
          .withColor('bgGrad2', const Color(0xFF05040C)),
      description: 'Néon · gros contours · sélection très marquée',
      builtIn: true),
  LookTheme(
      'luxury',
      'UTOPIA LUXURY',
      _palette({
        'bg': 0xFF070605, 'surface': 0xFF15120D, 'surface2': 0xFF201B14, 'nav': 0xFF0B0907, 'panel': 0xFF100D0A,
        'sheet': 0xF7100D0A, 'card': 0xFF1B1711, 'card2': 0xFF110E0A, 'tile': 0xFF2C2519, 'tile2': 0xFF1C1810,
        'primary': 0xFFD4AF37, 'secondary': 0xFFF0D78C, 'tertiary': 0xFFB8860B, 'focus': 0xFFD4AF37,
        'button': 0xFFD4AF37, 'muted': 0xFFA79C86, 'rating': 0xFFF0D78C,
        'bgGrad1': 0xFF1E170A, 'bgGrad2': 0xFF070605,
      }, base: const Look(navStyle: 3, titleCaps: true, titleWeight: 0, cardRadius: 4, radius: 0.5, cardGap: 22, posterScale: 1.15, focusZoom: 1, density: 1.2, bgType: 1, bgDirection: 0, bgIntensity: 0.6)),
      description: 'Noir et or · menu toujours ouvert · affiches XL espacées',
      builtIn: true),
  LookTheme(
      'emerald',
      'UTOPIA EMERALD',
      _palette({
        'bg': 0xFF03100B, 'surface': 0xFF0B1F17, 'surface2': 0xFF132B21, 'nav': 0xFF05150F, 'panel': 0xFF081A13,
        'sheet': 0xF7081A13, 'card': 0xFF0F261C, 'card2': 0xFF091A13, 'tile': 0xFF18392B, 'tile2': 0xFF10281E,
        'primary': 0xFF10B981, 'secondary': 0xFF2DD4BF, 'tertiary': 0xFF34D399, 'muted': 0xFF8CAA9C,
        'bgGrad1': 0xFF0B2A1E, 'bgGrad2': 0xFF03100B,
      }, base: const Look(navStyle: 1, cardRadius: 16, radius: 1.3, focusGlow: true, density: 1.1, cardGap: 16, bgType: 1, bgDirection: 3, bgIntensity: 0.6)),
      description: 'Verts · menu compact · coins arrondis',
      builtIn: true),
  LookTheme(
      'crimson',
      'UTOPIA CRIMSON',
      _palette({
        'bg': 0xFF0A0405, 'surface': 0xFF1A0C0E, 'surface2': 0xFF261215, 'nav': 0xFF0E0506, 'panel': 0xFF13080A,
        'sheet': 0xF713080A, 'card': 0xFF200E11, 'card2': 0xFF15090B, 'tile': 0xFF34161B, 'tile2': 0xFF220E12,
        'primary': 0xFFE11D48, 'secondary': 0xFFF87171, 'tertiary': 0xFFBE123C, 'focus': 0xFFFFFFFF,
        'muted': 0xFFB0989B,
        'bgGrad1': 0xFF2A0A10, 'bgGrad2': 0xFF0A0405,
      }, base: const Look(cardRadius: 0, radius: 0.3, focusZoom: 3, borderWidth: 3, titleWeight: 2, titleCaps: true, shadows: 1.5, bgType: 1, bgDirection: 0, bgIntensity: 0.6)),
      description: 'Rouge et noir · coins carrés · effet de sélection fort',
      builtIn: true),
  LookTheme(
      'minimal',
      'UTOPIA MINIMAL',
      _palette({
        'primary': 0xFFE5E5E5, 'secondary': 0xFFBDBDBD, 'tertiary': 0xFF9E9E9E, 'progress': 0xFFFFFFFF,
        'badgeNew': 0xFF3F3F46, 'badgeEpisode': 0xFF52525B,
      }, base: const Look(shadows: 0, glow: false, focusZoom: 1, cardRadius: 6, radius: 0.6, navIndicator: 2, navStyle: 2, showRatings: false, showBadges: false, titleWeight: 0, cardGap: 18, showBanner: false)),
      description: 'Épuré · sans bannière, ombres, notes ni badges',
      builtIn: true),
  LookTheme(
      'monochrome',
      'UTOPIA MONOCHROME',
      _palette({
        'bg': 0xFF0D0D0D, 'surface': 0xFF1A1A1A, 'surface2': 0xFF262626, 'nav': 0xFF111111, 'panel': 0xFF141414,
        'sheet': 0xF7141414, 'card': 0xFF1E1E1E, 'card2': 0xFF151515, 'tile': 0xFF2E2E2E, 'tile2': 0xFF202020,
        'primary': 0xFF9CA3AF, 'secondary': 0xFFD1D5DB, 'tertiary': 0xFF6B7280, 'muted': 0xFF9E9E9E,
        'badgeNew': 0xFF4B5563, 'badgeEpisode': 0xFF6B7280,
      }, base: const Look(cardRadius: 8, glow: false, focusGlow: true, focusZoom: 1, shadows: 0.5, titleWeight: 0)),
      description: 'Gris · sans halo lumineux · sobre',
      builtIn: true),
  LookTheme(
      'softdark',
      'UTOPIA SOFT',
      _palette({
        'bg': 0xFF1B1E26, 'surface': 0xFF262A35, 'surface2': 0xFF313643, 'nav': 0xFF1F222B, 'panel': 0xFF22252F,
        'sheet': 0xF722252F, 'card': 0xFF2B2F3B, 'card2': 0xFF232631, 'tile': 0xFF3A3F4E, 'tile2': 0xFF2C303C,
        'primary': 0xFF7C9CFF, 'secondary': 0xFF7FE0C8, 'tertiary': 0xFFF0A6CA, 'muted': 0xFFA9AFBF,
      }, base: const Look(radius: 1.4, cardRadius: 20, posterScale: 1.05, density: 1.15, navStyle: 3, cardGap: 18, focusGlow: true, bannerShade: 0.3)),
      description: 'Gris doux · très arrondi · menu toujours ouvert',
      builtIn: true),
];

/// Familles de couleurs pour le sélecteur (plusieurs nuances chacune).
const colorFamilies = <String, List<int>>{
  'Bleus': [0xFFDBEAFE, 0xFF93C5FD, 0xFF60A5FA, 0xFF3B82F6, 0xFF2563EB, 0xFF1D4ED8, 0xFF1E3A8A, 0xFF0B1A3F],
  'Violets': [0xFFEDE9FE, 0xFFC4B5FD, 0xFFA78BFA, 0xFF8B5CF6, 0xFF7C3AED, 0xFF6D28D9, 0xFF4C1D95, 0xFF1E0B3F],
  'Roses': [0xFFFCE7F3, 0xFFF9A8D4, 0xFFF472B6, 0xFFEC4899, 0xFFDB2777, 0xFFBE185D, 0xFF831843, 0xFF3A0A1F],
  'Rouges': [0xFFFEE2E2, 0xFFFCA5A5, 0xFFF87171, 0xFFEF4444, 0xFFDC2626, 0xFFB91C1C, 0xFF7F1D1D, 0xFF2E0A0A],
  'Oranges': [0xFFFFEDD5, 0xFFFDBA74, 0xFFFB923C, 0xFFF97316, 0xFFEA580C, 0xFFC2410C, 0xFF7C2D12, 0xFF2E1208],
  'Jaunes': [0xFFFEF9C3, 0xFFFDE047, 0xFFFACC15, 0xFFEAB308, 0xFFCA8A04, 0xFFA16207, 0xFF713F12, 0xFF2B1A06],
  'Verts': [0xFFDCFCE7, 0xFF86EFAC, 0xFF4ADE80, 0xFF22C55E, 0xFF16A34A, 0xFF15803D, 0xFF14532D, 0xFF06200F],
  'Turquoises': [0xFFCCFBF1, 0xFF5EEAD4, 0xFF2DD4BF, 0xFF14B8A6, 0xFF0D9488, 0xFF0F766E, 0xFF134E4A, 0xFF062420],
  'Cyans': [0xFFCFFAFE, 0xFF67E8F9, 0xFF22D3EE, 0xFF06B6D4, 0xFF0891B2, 0xFF0E7490, 0xFF164E63, 0xFF07222C],
  'Blancs': [0xFFFFFFFF, 0xFFFAFAFA, 0xFFF5F5F7, 0xFFF1F0EC, 0xFFFFF8E7, 0xFFF0F4FF, 0xFFF0FFF8, 0xFFFFF0F5],
  'Gris': [0xFFE5E7EB, 0xFFD1D5DB, 0xFF9CA3AF, 0xFF9A9AA8, 0xFF6B7280, 0xFF4B5563, 0xFF374151, 0xFF1F2937],
  'Noirs': [0xFF000000, 0xFF050507, 0xFF08080E, 0xFF0B0B13, 0xFF101016, 0xFF15151C, 0xFF1F1F29, 0xFF111827],
  'Pastel': [0xFFFFB3BA, 0xFFFFDFBA, 0xFFFFFFBA, 0xFFBAFFC9, 0xFFBAE1FF, 0xFFD7BAFF, 0xFFFFC8E8, 0xFFC9F2EE],
  'Néon': [0xFFFF2BD6, 0xFF00F0FF, 0xFFB6FF00, 0xFFFFF200, 0xFFFF6B00, 0xFF7B2BFF, 0xFF00FF85, 0xFFFF0055],
  'Métalliques': [0xFFD4AF37, 0xFFF0D78C, 0xFFC0C0C0, 0xFFE5E4E2, 0xFFB87333, 0xFFCD7F32, 0xFF8C7853, 0xFF71797E],
};
