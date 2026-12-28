import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:math' as math;
import 'dart:async';

import '../core/app_state.dart';
import '../core/tv_link.dart';
import '../core/look.dart';
import '../core/backup.dart';
import '../core/airdates.dart';
import '../core/epg_cache.dart';
import '../core/launcher.dart';
import '../core/native.dart';
import '../core/theme.dart';
import '../core/tmdb.dart';
import '../core/updater.dart';
import '../widgets/common.dart';
import '../widgets/look_panel.dart';
import 'catalog_screen.dart';
import 'home_screen.dart';
import 'live_screen.dart';
import 'profiles_screen.dart';
import 'replay_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class _NavItem {
  final IconData icon;
  final IconData iconOn;
  final String label;
  const _NavItem(this.icon, this.iconOn, this.label);
}

// TV / tablette : menu latéral avec tout. Téléphone : 4 onglets + icônes en haut.
const _items = [
  _NavItem(Icons.home_outlined, Icons.home_rounded, 'Accueil'),
  _NavItem(Icons.live_tv_outlined, Icons.live_tv_rounded, 'Direct'),
  _NavItem(Icons.history_rounded, Icons.history_rounded, 'Replay'),
  _NavItem(Icons.movie_outlined, Icons.movie_rounded, 'Films'),
  _NavItem(Icons.video_library_outlined, Icons.video_library_rounded, 'Séries'),
  _NavItem(Icons.search_rounded, Icons.search_rounded, 'Recherche'),
  _NavItem(Icons.settings_outlined, Icons.settings_rounded, 'Réglages'),
];

class Shell extends StatefulWidget {
  const Shell({super.key});

  /// Un écran peut intercepter « Retour » (ex. : sortir d'un paquet de Sport) ; true = géré.
  static bool Function()? backHandler;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  Timer? _daily;
  bool _scrolled = false; // la barre du haut devient opaque quand on fait défiler l'accueil
  final _content = FocusNode(debugLabel: 'contenu', canRequestFocus: false, skipTraversal: true);
  DateTime? _exitArmed; // 1er appui sur Retour : « appuie encore pour quitter »

  Timer? _alerts;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!AppState.I.hasCatalog) AppState.I.loadCatalog();
    });
    _scheduleDaily();
    AppState.I.rescheduleRefresh = _scheduleDaily;
    // Une fois l'accueil installé : épisodes sortis, et ceux à venir
    _alerts = Timer(const Duration(seconds: 25), () async {
      if (!mounted) return;
      final l = await AirDates.fresh();
      if (mounted && l.isNotEmpty && (ModalRoute.of(context)?.isCurrent ?? true)) {
        final n = l.take(2).map((x) => showTitle(x.name)).join(' et ');
        showToast(context, l.length > 2 ? 'Nouveaux épisodes : $n, et ${l.length - 2} autre${l.length > 3 ? 's' : ''}' : 'Nouvel épisode : $n', icon: Icons.fiber_new_rounded);
      }
      await AirDates.refresh();
    });
    // Vérifie s'il existe une nouvelle version (Android uniquement)
    if (Updater.supported && AppState.I.autoUpdate) {
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) Updater.checkOnLaunch(context);
      });
    }
  }

  /// Recharge automatique des chaînes, films et séries chaque nuit à 1 h
  /// (en plus de la mise à jour faite à chaque ouverture de l'appli).
  void _scheduleDaily() {
    _daily?.cancel();
    final hour = AppState.I.refreshHour;
    if (hour < 0) return;
    final now = DateTime.now();
    var next = DateTime(now.year, now.month, now.day, hour);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    _daily = Timer(next.difference(now), () {
      EpgCache.I.clear();
      EpgCache.day.clear();
      Tmdb.reset(); // Top 10 et tendances du jour (la TV peut rester allumée des semaines)
      AppState.I.loadCatalog();
      Backup.autoSave();
      _scheduleDaily();
    });
  }

  @override
  void dispose() {
    _alerts?.cancel();
    _daily?.cancel();
    if (AppState.I.rescheduleRefresh == _scheduleDaily) AppState.I.rescheduleRefresh = null;
    _content.dispose();
    super.dispose();
  }

  /// Retour sur l'écran principal.
  /// TV : 1er appui = menu de gauche (+ message), 2e appui = on quitte.
  /// Téléphone : retour à l'accueil, puis 2 appuis rapides = on quitte.
  void _onBack() {
    if (Shell.backHandler?.call() == true) return;
    final now = DateTime.now();
    if (now.difference(TvLink.phoneBack) < const Duration(seconds: 1)) {
      if (isWide(context) && !_SideNav.isOpen.value) _SideNav.focusMenu();
      return;
    }
    final armed = _exitArmed != null && now.difference(_exitArmed!) < const Duration(milliseconds: 2500);
    if (armed) {
      Native.exitApp();
      return;
    }
    if (isWide(context)) {
      if (!_SideNav.isOpen.value) _SideNav.focusMenu();
    } else if (tab != 0) {
      setState(() {
        tab = 0;
        _scrolled = false;
      });
      return;
    }
    _exitArmed = now;
    showToast(context, 'Appuie encore sur Retour pour quitter UTOPIA', icon: Icons.logout_rounded);
  }

  Widget _page() {
    switch (tab) {
      case 1:
        return const LiveScreen();
      case 2:
        return const ReplayScreen();
      case 3:
        return const CatalogScreen(kind: CatalogKind.movies);
      case 4:
        return const CatalogScreen(kind: CatalogKind.series);
      case 5:
        return const SearchScreen();
      case 6:
        return const SettingsScreen();
      default:
        return const HomeScreen();
    }
  }

  void _push(Widget page, String title) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title), backgroundColor: C.scaffold),
        body: page,
      ),
    ));
  }

  Widget _body(AppState s) {
    if (s.loading && !s.hasCatalog) return const _Loading();
    if (!s.hasCatalog && s.loadError != null) return _LoadError(error: s.loadError!);
    return Appear(key: ValueKey(tab), dy: 12, durationMs: 220, child: _page());
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    // Le téléphone n'a que 4 onglets : Recherche et Réglages passent en haut
    if (!wide && tab > 4) tab = 0;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final s = AppState.I;
          final body = _body(s);
          if (wide) {
            // TV : menu compact (icônes) posé par-dessus le contenu, qui s'ouvre au focus
            return Scaffold(
              body: Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.only(left: _SideNav.contentInset + MediaQuery.paddingOf(context).left),
                    // (l'encoche de gauche est déjà comptée par le menu)
                    child: MediaQuery.removePadding(
                      context: context,
                      removeLeft: true,
                      child: Focus(focusNode: _content, child: body),
                    ),
                  ),
                  // Menu ouvert : voile dégradé sur le contenu (comme Netflix)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _SideNav.isOpen,
                        builder: (context, o, child) => AnimatedOpacity(
                          opacity: o ? 1 : 0,
                          duration: const Duration(milliseconds: 260),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                stops: [0, 0.35, 0.8],
                                colors: [C.bg.withAlpha(0xF2), C.bg.withAlpha(0xB3), C.bg.withAlpha(0x00)],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    child: _SideNav(
                      selected: tab,
                      content: _content,
                      onSelect: (i) => setState(() {
                        tab = i;
                        _exitArmed = null;
                      }),
                    ),
                  ),
                ],
              ),
            );
          }
          final isHome = tab == 0;
          final clear = isHome && !_scrolled;
          return Scaffold(
            extendBodyBehindAppBar: isHome,
            appBar: AppBar(
              backgroundColor: clear ? Colors.transparent : C.bg.withAlpha(0xF5),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              flexibleSpace: clear
                  ? const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xCC000000), Color(0x00000000)],
                        ),
                      ),
                    )
                  : null,
              titleSpacing: 16,
              title: isHome
                  ? const BrandLogo(size: 28)
                  : Text(_items[tab].label, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
              actions: [
                if (s.refreshing)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                IconButton(
                  tooltip: 'Recherche',
                  icon: const Icon(Icons.search_rounded, size: 26),
                  onPressed: () => _push(const SearchScreen(), 'Recherche'),
                ),
                // (très petits écrans : pas la place, l'apparence reste dans les réglages)
                if (MediaQuery.sizeOf(context).width >= 360)
                  IconButton(
                    tooltip: 'Apparence',
                    icon: const Icon(Icons.palette_outlined, size: 24),
                    onPressed: () => showLookPanel(context),
                  ),
                IconButton(
                  tooltip: 'Changer de profil',
                  onPressed: s.askProfile,
                  icon: ProfileAvatar(profile: s.profile, size: 28),
                ),
                IconButton(
                  tooltip: 'Réglages',
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () => _push(const SettingsScreen(showHeader: false), 'Réglages'),
                ),
                const SizedBox(width: 4),
              ],
            ),
            body: NotificationListener<ScrollUpdateNotification>(
              onNotification: (n) {
                if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
                  final v = n.metrics.pixels > 80;
                  if (v != _scrolled) setState(() => _scrolled = v);
                }
                return false;
              },
              child: body,
            ),
            bottomNavigationBar: NavigationBar(
              backgroundColor: Look.cur.snow ? C.navBg : const Color(0xF20E0E16),
              indicatorColor: C.accent.withValues(alpha: 0.28),
              selectedIndex: tab,
              height: 64,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (i) => setState(() {
                tab = i;
                _scrolled = false;
              }),
              destinations: [
                for (final it in _items.take(5))
                  NavigationDestination(icon: Icon(it.icon), selectedIcon: Icon(it.iconOn), label: it.label),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Menu latéral pour la TV : colonne d'icônes qui s'élargit quand on y navigue.
class _SideNav extends StatefulWidget {
  // Dimensions selon Navigation (Personnalisation) : classique 76, compacte 64, toujours ouverte
  static double get collapsed => Look.cur.navStyle == 1 ? 64 : 76;
  static double get expanded => Look.cur.navWidth;

  /// Marge à gauche du contenu : le menu fermé, ou ouvert en permanence (style « toujours ouvert »).
  static double get contentInset => Look.cur.navStyle == 3 ? expanded : collapsed;

  final int selected;
  final ValueChanged<int> onSelect;
  final FocusNode content;
  const _SideNav({required this.selected, required this.onSelect, required this.content});

  static VoidCallback? _focusMenu;

  /// Place le focus sur l'onglet actif du menu (touche Retour).
  static void focusMenu() {
    _allowEnter = DateTime.now();
    _focusMenu?.call();
  }

  static DateTime? _allowEnter;

  /// Menu ouvert ou non (pour le voile posé sur le contenu)
  static final isOpen = ValueNotifier<bool>(false);

  @override
  State<_SideNav> createState() => _SideNavState();
}

class _SideNavState extends State<_SideNav> {
  bool open = false;
  final _navNode = FocusNode(debugLabel: 'menu', canRequestFocus: false, skipTraversal: true);
  final _itemNodes = List.generate(_items.length, (i) => FocusNode(debugLabel: 'menu-$i'));
  FocusNode? _lastOutside; // dernier élément du contenu qui avait le focus
  final _profileNode = FocusNode(debugLabel: 'menu-profil');
  final _lookNode = FocusNode(debugLabel: 'menu-apparence');

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_track);
    HardwareKeyboard.instance.addHandler(_spyKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_SideNav.isOpen.value && !_navNode.hasFocus) _SideNav.isOpen.value = false;
    });
    _SideNav._focusMenu = () => _itemNodes[widget.selected.clamp(0, _itemNodes.length - 1)].requestFocus();
  }

  // Dernière touche pressée : le menu ne s'ouvre que si on y va exprès (← ou Retour)
  LogicalKeyboardKey? _lastKey;
  DateTime _lastKeyAt = DateTime(2000);
  bool _spyKey(KeyEvent e) {
    if (e is KeyDownEvent) {
      _lastKey = e.logicalKey;
      _lastKeyAt = DateTime.now();
    }
    return false;
  }

  bool get _wantedEntry {
    final now = DateTime.now();
    final allow = _SideNav._allowEnter;
    if (allow != null && now.difference(allow) < const Duration(milliseconds: 800)) return true;
    // Au doigt / à la souris : pas de garde
    if (FocusManager.instance.highlightMode == FocusHighlightMode.touch) return true;
    return _lastKey == LogicalKeyboardKey.arrowLeft && now.difference(_lastKeyAt) < const Duration(milliseconds: 600);
  }

  @override
  void dispose() {
    _SideNav._focusMenu = null;
    HardwareKeyboard.instance.removeHandler(_spyKey);
    FocusManager.instance.removeListener(_track);
    _navNode.dispose();
    _profileNode.dispose();
    _lookNode.dispose();
    for (final n in _itemNodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _track() {
    final pf = FocusManager.instance.primaryFocus;
    if (pf != null && !_navNode.hasFocus) _lastOutside = pf;
  }

  void _onFocusChange(bool f) {
    if (f && !open && !_wantedEntry) {
      // Le focus est tombé dans le menu tout seul (élément disparu, ↑ tout en haut…) :
      // on le renvoie dans la page au lieu d'ouvrir le menu.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_navNode.hasFocus) return;
        _leave();
      });
      return;
    }
    if (f && !open) {
      // On entre dans le menu : directement sur l'onglet actif
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _itemNodes[widget.selected.clamp(0, _itemNodes.length - 1)];
        if (mounted && _navNode.hasFocus && !target.hasFocus) {
          final pf = FocusManager.instance.primaryFocus;
          // Sauf si on vient de cliquer exprès sur le profil
          if (pf?.debugLabel != 'menu-profil') target.requestFocus();
        }
      });
    }
    setState(() => open = f);
    // Voile sur le contenu seulement quand le menu s'ouvre par-dessus
    _SideNav.isOpen.value = f && Look.cur.navStyle <= 1;
  }

  /// Flèches gérées à la main dans le menu : sinon la TV pouvait « sauter » dans
  /// le contenu caché derrière le menu ouvert (impossible d'aller de Séries à Films).
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowRight) {
      if (e is KeyDownEvent) _leave();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) return KeyEventResult.handled;
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      final order = [_profileNode, ..._itemNodes, _lookNode];
      final cur = order.indexWhere((n) => n.hasPrimaryFocus);
      if (cur < 0) return KeyEventResult.ignored;
      final next = (cur + (k == LogicalKeyboardKey.arrowDown ? 1 : -1)).clamp(0, order.length - 1);
      order[next].requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _inContent(FocusNode? n) => n != null && n.context != null && n.canRequestFocus && widget.content.descendants.contains(n);

  /// Sort du menu : retour à l'élément du contenu qu'on avait quitté.
  void _leave() {
    final back = _lastOutside;
    if (_inContent(back)) {
      back!.requestFocus();
    } else {
      _focusContent();
    }
  }

  /// Premier élément de la page : celui marqué par défaut, sinon le premier trouvé.
  void _focusContent() {
    final pref = Focusable.preferred;
    if (_inContent(pref)) {
      pref!.requestFocus();
      return;
    }
    for (final n in widget.content.traversalDescendants) {
      if (n.canRequestFocus && n.context != null) {
        n.requestFocus();
        return;
      }
    }
  }

  void _select(int i) {
    final changed = i != widget.selected;
    widget.onSelect(i);
    if (!changed) {
      _leave();
      return;
    }
    _lastOutside = null;
    // Une fois la nouvelle page construite, on place le focus dans son contenu
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Plusieurs essais : la nouvelle page peut mettre un peu de temps à se construire (Fire TV)
      var landed = false;
      for (final ms in [80, 300, 800, 1600]) {
        Future.delayed(Duration(milliseconds: ms), () {
          if (landed || !mounted) return;
          if (!_navNode.hasFocus) {
            landed = true;
            return;
          }
          _focusContent();
          landed = !_navNode.hasFocus || FocusManager.instance.primaryFocus == null;
        });
      }
    });
  }

  // Écran peu haut (TV en 960×540) : lignes un peu plus serrées pour que tout tienne
  bool _tight = false;

  /// Libellés visibles : selon le style (icônes seules = jamais, toujours ouvert = toujours).
  bool get _shown => switch (Look.cur.navStyle) { 2 => false, 3 => true, _ => open };

  Widget _row({required Widget leading, required Widget label, bool selected = false}) {
    return SizedBox(
      height: _tight ? 40 : 46,
      child: LayoutBuilder(builder: (_, box) => Row(
        children: [
          AnimatedContainer(
            duration: Look.cur.dur(220),
            width: 3,
            height: selected && (Look.cur.navIndicator == 0 || Look.cur.navIndicator == 3) ? 22 : 0,
            decoration: BoxDecoration(color: C.navSelected, borderRadius: BorderRadius.circular(2)),
          ),
          // 66 px : rentre aussi dans un élément focusable avec bordure (76 − 4 px de marge intérieure)
          SizedBox(
            width: math.min(_SideNav.collapsed - 10, box.maxWidth - 3), // bordure de sélection épaisse : un peu moins
            child: Center(
              child: selected && (Look.cur.navIndicator == 1 || Look.cur.navIndicator == 3)
                  ? Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                          color: C.navSelected.withValues(alpha: 0.28), borderRadius: BorderRadius.circular(10 * Look.cur.radius)),
                      child: leading,
                    )
                  : leading,
            ),
          ),
          // Le libellé est mis en page sur 200 px puis découpé : la ligne garde la largeur réelle du menu
          Expanded(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                minWidth: 0,
                maxWidth: 200,
                child: AnimatedOpacity(
                  opacity: _shown ? 1 : 0,
                  duration: Look.cur.dur(180),
                  child: Align(alignment: Alignment.centerLeft, child: label),
                ),
              ),
            ),
          ),
        ],
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    _tight = MediaQuery.sizeOf(context).height < 620;
    return Focus(
      focusNode: _navNode,
      onFocusChange: _onFocusChange,
      onKeyEvent: _onKey,
      child: AnimatedContainer(
        duration: Look.cur.dur(260),
        curve: Curves.easeOutCubic,
        // + l'encoche du téléphone couché, sinon elle mangeait la place des icônes
        width: (_shown ? _SideNav.expanded : _SideNav.collapsed) + MediaQuery.paddingOf(context).left,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: _shown && Look.cur.navStyle != 3
                ? [C.navOpen, C.navOpen.withAlpha(0xF5)]
                : [C.navBg, C.navBg],
          ),
        ),
        child: ClipRect(
          child: SafeArea(
              right: false,
              child: FocusTraversalGroup(
                // Téléphone couché : le menu défile (le bas était coupé, Réglages compris)
                child: LayoutBuilder(
                  builder: (_, box) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),
                    _row(
                      leading: const BrandLogo(size: 30, withText: false),
                      label: ShaderMask(
                        shaderCallback: (r) =>
                            LinearGradient(colors: [C.accent2, C.accent, C.pink]).createShader(r),
                        child: const Text('UTOPIA',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 2.5, color: Colors.white)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Profil : même surlignage que les onglets (sinon on ne voyait pas qu'on était dessus)
                    _NavButton(
                      key: const ValueKey('nav-profile'),
                      focusNode: _profileNode,
                      onTap: s.askProfile,
                      child: _row(
                        leading: ProfileAvatar(profile: s.profile, size: 30),
                        label: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.profile.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                            Text('Changer de profil', style: TextStyle(color: C.muted, fontSize: 11.5)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _items.length; i++)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: Look.cur.navGap),
                        child: _NavButton(
                          key: ValueKey('nav-$i'),
                          focusNode: _itemNodes[i],
                          onTap: () => _select(i),
                          child: _row(
                            selected: i == widget.selected,
                            leading: Icon(i == widget.selected ? _items[i].iconOn : _items[i].icon,
                                size: Look.cur.navIcon + 1, color: i == widget.selected ? Colors.white : C.muted),
                            label: Text(
                              _items[i].label,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: i == widget.selected ? FontWeight.w800 : FontWeight.w500,
                                color: i == widget.selected ? Colors.white : const Color(0xFFC9C9D6),
                              ),
                            ),
                          ),
                        ),
                      ),
                    // Apparence rapide (couleur, fond, taille) sans passer par les réglages
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: Look.cur.navGap),
                      child: _NavButton(
                        key: const ValueKey('nav-look'),
                        focusNode: _lookNode,
                        onTap: () => showLookPanel(context),
                        child: _row(
                          leading: Icon(Icons.palette_outlined, size: Look.cur.navIcon, color: C.muted),
                          label: const Text('Apparence',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Color(0xFFC9C9D6))),
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (s.refreshing)
                      _row(
                        leading: const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        label: Text('Mise à jour…', style: TextStyle(color: C.muted, fontSize: 12)),
                      ),
                    const SizedBox(height: 16),
                  ],
                ),
                ),
                ),
                  ),
                ),
              ),
          ),
        ),
      ),
    );
  }
}

/// Élément du menu : surlignage doux au focus (pas de zoom dans une liste verticale).
class _NavButton extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  final FocusNode? focusNode;
  const _NavButton({super.key, required this.child, required this.onTap, this.focusNode});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      focusNode: focusNode,
      onTap: onTap,
      builder: (focused) => AnimatedContainer(
          duration: Look.cur.dur(160),
          decoration: BoxDecoration(
            color: focused ? Colors.white.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.horizontal(right: Radius.circular(12 * Look.cur.radius)),
          ),
          child: child,
        ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandLogo(size: 56, withText: false),
          SizedBox(height: 22),
          SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3)),
          SizedBox(height: 18),
          Text('Chargement des chaînes, films et séries…', style: TextStyle(color: C.muted)),
          SizedBox(height: 4),
          Text('Seulement la première fois : ensuite, ouverture instantanée.',
              textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  final String error;
  const _LoadError({required this.error});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 52, color: C.muted),
            const SizedBox(height: 12),
            Text(error, textAlign: TextAlign.center, style: TextStyle(color: C.muted)),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                PillButton(label: 'Réessayer', primary: true, autofocus: true, onTap: () => AppState.I.loadCatalog()),
                PillButton(label: 'Changer de compte', onTap: AppState.I.logout),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
