import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'look.dart';
import '../widgets/snow.dart';

/// Couleurs en vigueur, tirées de l'apparence du profil (`Look`). Lues partout dans l'appli :
/// changer d'apparence = `C.apply(look)` puis tout reconstruire.
class C {
  static Color bg = const Color(0xFF08080E);
  static Color surface = const Color(0xFF15151C);
  static Color surface2 = const Color(0xFF1F1F29);
  static Color accent = const Color(0xFF8B5CF6);
  static Color accent2 = const Color(0xFF2DD4BF);
  static Color pink = const Color(0xFFEC4899);
  static Color text = const Color(0xFFF5F5F7);
  static Color muted = const Color(0xFF9A9AA8);
  static Color danger = const Color(0xFFEF4444);
  static Color disabled = const Color(0x62FFFFFF);
  static Color focus = const Color(0xF2FFFFFF);
  static Color button = const Color(0xFFFFFFFF);
  static Color buttonText = const Color(0xFF000000);
  static Color icon = const Color(0xFFFFFFFF);
  static Color panel = const Color(0xFF101016);
  static Color navBg = const Color(0xFF0B0B13);
  static Color navOpen = const Color(0xFF08080E);
  static Color navSelected = const Color(0xFF8B5CF6);
  static Color sheet = const Color(0xF7111118);
  static Color rowA = const Color(0xFF181824);
  static Color rowB = const Color(0xFF111119);
  static Color tileA = const Color(0xFF2A2A3D);
  static Color tileB = const Color(0xFF1B1B28);
  static Color border = const Color(0x12FFFFFF);
  static Color divider = const Color(0x1FFFFFFF);
  static Color progress = const Color(0xFF8B5CF6);
  static Color toast = const Color(0xF2202030);
  static Color badgeNew = const Color(0xFF8B5CF6);
  static Color badgeEpisode = const Color(0xFF2DD4BF);
  static Color badgeQuality = const Color(0xFFFFFFFF);
  static Color rating = const Color(0xFFFFFFFF);
  static Color watched = const Color(0xFF2DD4BF);
  static Gradient? gradient;

  /// Fond des pages : transparent quand un dégradé est peint derrière chaque page.
  static Color get scaffold => gradient == null ? bg : Colors.transparent;

  static void apply(Look l) {
    Look.cur = l;
    bg = l.c('bg');
    surface = l.c('surface');
    surface2 = l.c('surface2');
    accent = l.c('primary');
    accent2 = l.c('secondary');
    pink = l.c('tertiary');
    text = l.c('text');
    // Contraste : rapproche les textes secondaires des textes principaux
    muted = Color.lerp(l.c('muted'), text, l.contrast * 0.65)!;
    danger = l.c('error');
    disabled = l.c('disabled');
    focus = l.c('focus');
    button = l.c('button');
    buttonText = l.c('buttonText');
    icon = l.c('icon');
    panel = l.c('panel');
    navBg = l.c('nav');
    navOpen = l.c('navOpen');
    navSelected = l.c('navSelected');
    final sh = l.c('sheet');
    sheet = sh.withValues(alpha: sh.a * l.panelOpacity);
    rowA = l.c('card');
    rowB = l.c('card2');
    tileA = l.c('tile');
    tileB = l.c('tile2');
    border = l.c('border');
    divider = l.c('divider');
    progress = l.c('progress');
    toast = l.c('toast');
    badgeNew = l.c('badgeNew');
    badgeEpisode = l.c('badgeEpisode');
    badgeQuality = l.c('badgeQuality');
    rating = l.c('rating');
    watched = l.c('watched');
    gradient = l.backgroundGradient;
  }

  /// Texte lisible (noir ou blanc) sur une couleur de fond donnée.
  static Color on(Color bg) => bg.computeLuminance() > 0.45 ? Colors.black : Colors.white;
}

/// Anciennes apparences (avant le centre de personnalisation) : servent seulement à reprendre
/// les choix déjà faits par un profil.
class AppTheme {
  final String name;
  final Color a, b, c;
  const AppTheme(this.name, this.a, this.b, this.c);
}

class AppBackground {
  final String name;
  final Color bg, surface, surface2;
  final bool tinted;
  const AppBackground(this.name, this.bg, this.surface, this.surface2, {this.tinted = false});
}

const appBackgrounds = [
  AppBackground('Nuit', Color(0xFF08080E), Color(0xFF15151C), Color(0xFF1F1F29)),
  AppBackground('Noir total', Color(0xFF000000), Color(0xFF0F0F13), Color(0xFF1A1A20)),
  AppBackground('Bleu nuit', Color(0xFF060B18), Color(0xFF111A2C), Color(0xFF1A2439)),
  AppBackground('Ardoise', Color(0xFF0D0F13), Color(0xFF1A1D23), Color(0xFF252931)),
  AppBackground('Teinté', Color(0xFF08080E), Color(0xFF15151C), Color(0xFF1F1F29), tinted: true),
  AppBackground('Graphite', Color(0xFF121212), Color(0xFF1E1E1E), Color(0xFF2A2A2A)),
  AppBackground('Minuit violet', Color(0xFF0B0718), Color(0xFF17112B), Color(0xFF21183A)),
  AppBackground('Prune', Color(0xFF110813), Color(0xFF1F1222), Color(0xFF2B1A2F)),
  AppBackground('Bordeaux', Color(0xFF10060A), Color(0xFF1F1015), Color(0xFF2B171E)),
  AppBackground('Forêt', Color(0xFF060E0A), Color(0xFF111D17), Color(0xFF1A2921)),
  AppBackground('Océan', Color(0xFF041015), Color(0xFF0E1E25), Color(0xFF162A33)),
  AppBackground('Café', Color(0xFF0F0B08), Color(0xFF1E1713), Color(0xFF2A211B)),
];

const appThemes = [
  AppTheme('Violet', Color(0xFF8B5CF6), Color(0xFF2DD4BF), Color(0xFFEC4899)),
  AppTheme('Rouge ciné', Color(0xFFE50914), Color(0xFFF97316), Color(0xFFF43F5E)),
  AppTheme('Bleu', Color(0xFF3B82F6), Color(0xFF22D3EE), Color(0xFF818CF8)),
  AppTheme('Vert', Color(0xFF10B981), Color(0xFFA3E635), Color(0xFF14B8A6)),
  AppTheme('Orange', Color(0xFFF97316), Color(0xFFFACC15), Color(0xFFEF4444)),
  AppTheme('Rose', Color(0xFFEC4899), Color(0xFFF9A8D4), Color(0xFFA855F7)),
  AppTheme('Or', Color(0xFFEAB308), Color(0xFFFDE68A), Color(0xFFF59E0B)),
  AppTheme('Glacier', Color(0xFF94A3B8), Color(0xFFE2E8F0), Color(0xFF64748B)),
  AppTheme('Cyan', Color(0xFF06B6D4), Color(0xFF67E8F9), Color(0xFF3B82F6)),
  AppTheme('Indigo', Color(0xFF6366F1), Color(0xFFA5B4FC), Color(0xFFEC4899)),
  AppTheme('Corail', Color(0xFFFB7185), Color(0xFFFDBA74), Color(0xFFF43F5E)),
  AppTheme('Menthe', Color(0xFF34D399), Color(0xFF99F6E4), Color(0xFF22D3EE)),
  AppTheme('Lavande', Color(0xFFA78BFA), Color(0xFFF0ABFC), Color(0xFF818CF8)),
  AppTheme('Océan', Color(0xFF0EA5E9), Color(0xFF2DD4BF), Color(0xFF6366F1)),
  AppTheme('Crépuscule', Color(0xFFF43F5E), Color(0xFFFB923C), Color(0xFFA855F7)),
  AppTheme('Citron', Color(0xFF84CC16), Color(0xFFFDE047), Color(0xFF22C55E)),
];

/// Reconstruit tout l'écran (après un changement de couleur), sans perdre l'état.
void rebuildEverything() {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

/// Fond de Noël : une ombre sous les textes de la page, pour lire du blanc posé sur la neige.
/// Sans flou : un flou par texte, recalculé à chaque flocon, ralentissait toute l'appli.
TextTheme _onSnow(TextTheme t) => !Look.cur.snow
    ? t
    : t.copyWith(bodyMedium: t.bodyMedium?.copyWith(shadows: [
        for (final o in const [Offset(0.8, 0.8), Offset(-0.8, 0.8), Offset(0.8, -0.8), Offset(-0.8, -0.8)]) Shadow(color: const Color(0xE61C0207), offset: o),
      ]));

/// Transition d'écran : zoom habituel, mais sur TV et appareil modeste un voile
/// uni se dissipe pendant que la page monte (aucun calque transparent plein écran). Peint aussi le dégradé d'arrière-plan derrière chaque page
/// quand le profil en a choisi un.
class FastPageTransitions extends PageTransitionsBuilder {
  final bool ios;
  const FastPageTransitions({this.ios = false});

  static bool Function() fades = () => true;
  static const _zoom = ZoomPageTransitionsBuilder();
  static const _cupertino = CupertinoPageTransitionsBuilder();
  static const _in = Threshold(0.0);
  static const _out = Threshold(0.999);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final g = C.gradient;
    final l = Look.cur;
    final page = g == null
        ? child
        : DecoratedBox(
            decoration: BoxDecoration(gradient: g),
            child: l.falling ? Stack(fit: StackFit.expand, children: [const SnowLayer(), child]) : child,
          );
    if (!l.animations) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: _in, reverseCurve: _out),
        child: page,
      );
    }
    if (!fades()) return _veil(animation, secondaryAnimation, page);
    // Transitions rapides : l'animation se termine plus tôt
    final a = l.speed == 0 ? CurvedAnimation(parent: animation, curve: const Interval(0, 0.6)) : animation;
    final b = l.speed == 0 ? CurvedAnimation(parent: secondaryAnimation, curve: const Interval(0, 0.6)) : secondaryAnimation;
    return (ios ? _cupertino : _zoom).buildTransitions(route, context, a, b, page);
  }

  /// [a] : cette page arrive / s'en va. [b] : une autre page arrive par-dessus / s'en va.
  static Widget _veil(Animation<double> a, Animation<double> b, Widget page) => AnimatedBuilder(
        animation: Listenable.merge([a, b]),
        child: RepaintBoundary(child: page),
        builder: (_, child) {
          final leaving = a.status == AnimationStatus.reverse;
          final v = b.status == AnimationStatus.reverse ? 1 - b.value : a.value;
          final t = leaving ? 1.0 : Curves.easeOutCubic.transform(v.clamp(0.0, 1.0));
          return Stack(
            fit: StackFit.expand,
            children: [
              // (opacité 0 ou 1 seulement : rien à mélanger, la page qui part n'est plus dessinée)
              Opacity(
                opacity: leaving ? 0 : 1,
                child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: child),
              ),
              if (t < 1) IgnorePointer(child: ColoredBox(color: C.bg.withValues(alpha: 1 - t))),
            ],
          );
        },
      );
}

ThemeData buildTheme() {
  final l = Look.cur;
  final font = l.fontFamily;
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: font);
  // Les réglages seulement touchés par l'utilisateur sont appliqués : UTOPIA ORIGINAL garde
  // exactement les valeurs Flutter d'origine pour tout le reste.
  return base.copyWith(
    pageTransitionsTheme: PageTransitionsTheme(builders: {
      TargetPlatform.android: const FastPageTransitions(),
      TargetPlatform.linux: const FastPageTransitions(),
      if (C.gradient != null || !l.animations) TargetPlatform.iOS: const FastPageTransitions(ios: true),
    }),
    iconTheme: l.isSet('icon') ? base.iconTheme.copyWith(color: C.icon) : null,
    dividerColor: l.isSet('divider') ? C.divider : null,
    disabledColor: l.isSet('disabled') ? C.disabled : null,
    listTileTheme: const ListTileThemeData(
      iconColor: Colors.white,
      selectedColor: Colors.white,
      contentPadding: EdgeInsets.symmetric(horizontal: 20),
    ),
    // Barre du bas : l'icône choisie était noire sur fond sombre
    navigationBarTheme: NavigationBarThemeData(
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? Colors.white : C.muted)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : C.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.accent : C.surface2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.button,
        foregroundColor: C.buttonText,
        textStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        textStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w600),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      dragHandleColor: Colors.white24,
    ),
    scaffoldBackgroundColor: C.scaffold,
    colorScheme: ColorScheme.dark(
      primary: C.accent,
      secondary: C.accent2,
      surface: C.surface,
      error: C.danger,
    ),
    focusColor: Colors.white24,
    splashFactory: InkRipple.splashFactory,
    textTheme: _onSnow(base.textTheme.apply(bodyColor: C.text, displayColor: C.text, fontFamily: font)),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, elevation: 0),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface2,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: C.accent, width: 2),
      ),
      labelStyle: TextStyle(color: C.muted),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: TextStyle(fontFamily: font, fontSize: 20, fontWeight: FontWeight.w800, color: C.text),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.toast,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0x1FFFFFFF))),
      contentTextStyle: TextStyle(fontFamily: font, color: C.text, fontWeight: FontWeight.w600),
    ),
  );
}

/// Raccourcis télécommande : OK / Entrée / bouton A = activer.
final Map<ShortcutActivator, Intent> tvShortcuts = {
  // (sans les raccourcis d'origine de OK : ils se répètent tant qu'on appuie, et la page ou le menu qui
  //  venait de s'ouvrir était validé aussitôt)
  for (final e in WidgetsApp.defaultShortcuts.entries)
    if (e.value is! ActivateIntent) e.key: e.value,
  // includeRepeats: false => garder OK appuyé n'ouvre pas 10 fois la même page
  const SingleActivator(LogicalKeyboardKey.select, includeRepeats: false): const ActivateIntent(),
  const SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false): const ActivateIntent(),
  const SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false): const ActivateIntent(),
  const SingleActivator(LogicalKeyboardKey.gameButtonA, includeRepeats: false): const ActivateIntent(),
  const SingleActivator(LogicalKeyboardKey.space, includeRepeats: false): const ActivateIntent(),
};

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

String fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

String fmtHour(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
