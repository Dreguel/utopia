import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:async';
import 'dart:math' as math;

import '../core/app_state.dart';
import '../core/tv_link.dart';
import '../core/look.dart';
import '../core/backup.dart';
import '../core/downloads.dart';
import '../core/airdates.dart';
import '../core/epg_cache.dart';
import '../core/errors.dart';
import '../core/launcher.dart';
import '../core/shelves.dart';
import '../core/native.dart';
import '../core/theme.dart';
import '../core/tmdb.dart';
import '../core/updater.dart';
import '../widgets/common.dart';
import '../widgets/sync_offer.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/volet.dart';
import 'catalog_screen.dart';
import 'downloads_screen.dart';
import 'home_screen.dart';
import 'live_screen.dart';
import 'profiles_screen.dart';
import 'remote_screen.dart';
import 'replay_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class _NavItem {
  final IconData icon;
  final IconData iconOn;
  final String label;
  const _NavItem(this.icon, this.iconOn, this.label);
}

// TV / tablette : menu à gauche avec tout. Téléphone : cinq onglets en bas.
const _items = [
  _NavItem(Icons.home_outlined, Icons.home_rounded, 'Accueil'),
  _NavItem(Icons.live_tv_outlined, Icons.live_tv_rounded, 'Direct'),
  _NavItem(Icons.history_rounded, Icons.history_rounded, 'Replay'),
  _NavItem(Icons.movie_outlined, Icons.movie_rounded, 'Films'),
  _NavItem(Icons.video_library_outlined, Icons.video_library_rounded, 'Séries'),
  _NavItem(Icons.search_rounded, Icons.search_rounded, 'Recherche'),
  _NavItem(Icons.settings_outlined, Icons.settings_rounded, 'Réglages'),
  _NavItem(Icons.download_outlined, Icons.download_rounded, 'Téléchargements'),
];

/// Onglets du téléphone, dans l'ordre : Accueil, Films, Séries, Direct, Recherche.
const _phoneTabs = [0, 3, 4, 1, 5];

class Shell extends StatefulWidget {
  const Shell({super.key});

  /// Un écran peut intercepter « Retour » (ex. : sortir d'un paquet de Sport) ; true = géré.
  static bool Function()? backHandler;

  /// Liste complète de la page affichée (rayons, groupes de chaînes…).
  static VoletSource? Function()? volet;

  /// Ouvre la liste complète de la page.
  static void openVolet() => _ShellState._open?.call();

  /// Marge en haut de l'accueil (TV, tablette).
  static const bar = 22.0;

  /// Largeur du menu de gauche replié.
  static const rail = 68.0;

  /// Le menu de gauche est ouvert.
  static bool get menuOpen => _SideNav.isOpen.value;

  /// ↑ tout en haut d'une page : on y reste (le menu est à gauche).
  static bool toMenu() => true;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  static VoidCallback? _open;
  bool _voletOn = false;

  Future<void> _volet() async {
    final src = Shell.volet?.call();
    if (_voletOn || src == null || !mounted || !isWide(context)) return;
    _voletOn = true;
    final id = await showVolet(context, src);
    _voletOn = false;
    if (mounted && id != null) src.onPick(id);
  }

  /// ← depuis le bord gauche d'une page : le menu.
  KeyEventResult _onLeft(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || e.logicalKey != LogicalKeyboardKey.arrowLeft || !isWide(context)) return KeyEventResult.ignored;
    if (!_atLeft()) return KeyEventResult.ignored;
    if (e is KeyDownEvent) _SideNav.focusMenu(); // touche maintenue : on s'arrête au bord
    return KeyEventResult.handled;
  }

  /// Rien à gauche de la sélection, sur sa ligne.
  bool _atLeft() {
    final pf = FocusManager.instance.primaryFocus;
    if (pf?.context == null) return false;
    final now = pf!.rect;
    return !_content.traversalDescendants.any((n) => n != pf && n.canRequestFocus && n.context != null && n.rect.center.dx < now.left + 2 && n.rect.bottom > now.top + 6 && n.rect.top < now.bottom - 6);
  }

  bool _fieldLeft() {
    if (!mounted || !isWide(context) || !_content.descendants.contains(FocusManager.instance.primaryFocus) || !_atLeft()) return false;
    _SideNav.focusMenu();
    return true;
  }

  Timer? _daily;
  bool _scrolled = false; // la barre du haut devient opaque quand on fait défiler l'accueil
  final _content = FocusNode(debugLabel: 'contenu', canRequestFocus: false, skipTraversal: true);
  DateTime? _exitArmed; // 1er appui sur Retour : « appuie encore pour quitter »

  Timer? _alerts, _offer, _net;

  @override
  void initState() {
    super.initState();
    _open = _volet;
    TvTextField.onLeftEdge = _fieldLeft;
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
    // Appareil pas encore relié : on propose tout de suite de reprendre ce qu'il y a sur les autres
    var asks = 0;
    _offer = Timer.periodic(const Duration(seconds: 2), (t) async {
      if (!AppState.I.hasCatalog || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
      t.cancel();
      while (mounted && asks++ < 3 && !await offerSync(context)) {
        await Future.delayed(const Duration(seconds: 20));
      }
    });
    _net = Timer.periodic(const Duration(seconds: 20), (_) => AppState.I.checkOnline());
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
    if (_open == _volet) _open = null;
    if (TvTextField.onLeftEdge == _fieldLeft) TvTextField.onLeftEdge = null;
    _alerts?.cancel();
    _offer?.cancel();
    _net?.cancel();
    _warm?.cancel();
    _daily?.cancel();
    if (AppState.I.rescheduleRefresh == _scheduleDaily) AppState.I.rescheduleRefresh = null;
    _content.dispose();
    super.dispose();
  }

  /// Retour sur l'écran principal.
  /// TV : 1er appui = le menu (+ message), 2e appui = on quitte.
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
      if (Downloads.supported && Downloads.I.busy) {
        Native.toBack().then((ok) => ok ? null : Native.exitApp());
        return;
      }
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
      case 7:
        return const DownloadsScreen();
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

  int _warmFor = -1;
  Timer? _warm;

  Widget _body(AppState s) {
    if (s.hasCatalog && _warmFor != s.catalogVersion) {
      _warmFor = s.catalogVersion;
      _warm?.cancel();
      _warm = Timer(const Duration(milliseconds: 1200), () => ShelfContent.warm().catchError((Object e, StackTrace st) => ErrorLog.add(e, st, where: 'rayons')));
    }
    if (s.loading && !s.hasCatalog) return const _Loading();
    if (!s.hasCatalog && s.loadError != null) return _LoadError(error: s.loadError!);
    return Appear(key: ValueKey(tab), dy: 12, durationMs: 220, child: _page());
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    // Téléphone : le Replay est dans le Direct, les réglages en haut
    if (!wide && (tab == 2 || tab > 5)) tab = tab == 2 ? 1 : 0;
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
            // TV, tablette, téléphone couché : le menu à gauche. L'image de l'accueil passe dessous, les pages commencent à côté.
            final mq = MediaQuery.of(context), home = tab == 0 && s.hasCatalog;
            return Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: MediaQuery(
                      data: mq.copyWith(padding: mq.padding.copyWith(left: mq.padding.left + Shell.rail, top: home ? null : 0)),
                      child: Focus(
                        focusNode: _content,
                        onKeyEvent: _onLeft,
                        child: home ? body : Padding(padding: EdgeInsets.only(top: mq.padding.top + 12), child: SafeArea(top: false, bottom: false, child: body)),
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
                      onList: _volet,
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
                if (Downloads.supported)
                  ListenableBuilder(
                    listenable: Downloads.I,
                    builder: (context, _) {
                      final d = Downloads.I, now = d.items.where((x) => x.state == DlState.run).firstOrNull;
                      if (d.items.isEmpty) return const SizedBox.shrink();
                      return IconButton(tooltip: 'Téléchargements', onPressed: () => openDownloads(context), icon: now == null ? const Icon(Icons.download_rounded) : DlMark(now, size: 26));
                    },
                  ),
                if (s.refreshing)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                if (isHome)
                  IconButton(
                    tooltip: 'Télécommande de la TV',
                    icon: const Icon(Icons.settings_remote_rounded),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RemoteScreen())),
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
            bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
              if (s.offline && Downloads.supported && Downloads.I.ready.isNotEmpty)
                Material(
                  color: C.sheet,
                  child: InkWell(
                    onTap: () => openDownloads(context),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(children: [
                        Icon(Icons.wifi_off_rounded, size: 20),
                        SizedBox(width: 12),
                        Expanded(child: Text('Pas de connexion. Regarde tes téléchargements.', style: TextStyle(fontWeight: FontWeight.w600))),
                        Icon(Icons.chevron_right_rounded),
                      ]),
                    ),
                  ),
                ),
              NavigationBar(
              backgroundColor: Look.cur.snow ? C.navBg : const Color(0xF20E0E16),
              indicatorColor: C.accent.withValues(alpha: 0.28),
              selectedIndex: _phoneTabs.indexOf(tab).clamp(0, 4),
              height: 64,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (i) => setState(() {
                tab = _phoneTabs[i];
                _scrolled = false;
              }),
              destinations: [
                for (final it in _phoneTabs.map((i) => _items[i]))
                  NavigationDestination(icon: Icon(it.icon), selectedIcon: Icon(it.iconOn), label: it.label),
              ],
              ),
            ]),
          );
        },
      ),
    );
  }
}

/// Menu de gauche (TV, tablette) : les icônes toujours là, les noms quand la sélection y entre.
class _SideNav extends StatefulWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  final FocusNode content;
  final VoidCallback onList;
  const _SideNav({required this.selected, required this.onSelect, required this.content, required this.onList});

  static VoidCallback? _focusMenu;

  /// Place le focus sur l'onglet actif du menu (touche Retour).
  static void focusMenu() {
    _allowEnter = DateTime.now();
    _focusMenu?.call();
  }

  static DateTime? _allowEnter;

  /// La sélection est dans le menu.
  static final isOpen = ValueNotifier<bool>(false);

  /// Ordre à l'écran : Recherche, Accueil, Films, Séries, Direct, Replay (et les téléchargements hors TV).
  static List<int> get tabs => [5, 0, 3, 4, 1, 2, if (Downloads.supported) 7];

  @override
  State<_SideNav> createState() => _SideNavState();
}

class _SideNavState extends State<_SideNav> {
  final _navNode = FocusNode(debugLabel: 'menu', canRequestFocus: false, skipTraversal: true);
  final _itemNodes = List.generate(_items.length, (i) => FocusNode(debugLabel: 'menu-$i', skipTraversal: true));
  FocusNode? _lastOutside; // dernier élément du contenu qui avait le focus
  final _profileNode = FocusNode(debugLabel: 'menu-profil', skipTraversal: true);
  final _listNode = FocusNode(debugLabel: 'menu-rayons', skipTraversal: true);
  VoletSource? _list; // la liste complète de la page affichée
  bool _in = false;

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

  // Dernière touche pressée : on n'entre dans le menu que si on y va exprès (← ou Retour)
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
    _listNode.dispose();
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
    if (f && !_in && !_wantedEntry) {
      // Le focus est tombé dans le menu tout seul (élément disparu…) : on le renvoie dans la page
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_navNode.hasFocus) return;
        _leave();
      });
      return;
    }
    if (f && !_in) {
      // On entre dans le menu : directement sur l'onglet actif
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _itemNodes[widget.selected.clamp(0, _itemNodes.length - 1)];
        if (mounted && _navNode.hasFocus && !target.hasFocus) {
          final pf = FocusManager.instance.primaryFocus;
          // Sauf si on vient de toucher exprès autre chose
          if (FocusManager.instance.highlightMode != FocusHighlightMode.touch || pf == null) target.requestFocus();
        }
      });
    }
    setState(() {
      _in = f;
      _list = f ? Shell.volet?.call() : null;
    });
    _SideNav.isOpen.value = f;
  }

  /// Flèches gérées à la main dans le menu : l'ordre de l'écran, et → revient là où on était.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowRight) {
      if (e is KeyDownEvent) _leave();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) return KeyEventResult.handled;
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      final order = [
        _profileNode,
        for (final i in _SideNav.tabs) ...[_itemNodes[i], if (_showList(i)) _listNode],
        _itemNodes[6],
      ];
      final cur = order.indexWhere((n) => n.hasPrimaryFocus);
      if (cur < 0) return KeyEventResult.ignored;
      final next = (cur + (k == LogicalKeyboardKey.arrowDown ? 1 : -1)).clamp(0, order.length - 1);
      order[next].requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _showList(int i) => _in && i == widget.selected && _list != null;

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

  /// Une ligne du menu : l'icône, et le nom quand le menu est ouvert.
  Widget _line({Key? key, required FocusNode node, required VoidCallback onTap, required String label, required Widget Function(Color) icon, required double h, bool on = false, bool sub = false}) => Pressable(
        key: key,
        focusNode: node,
        onTap: onTap,
        builder: (f) {
          final color = f ? C.buttonText : on ? Colors.white : const Color(0xFFB9C0CC);
          return Semantics(
            label: label,
            button: true,
            selected: on,
            excludeSemantics: true,
            // (hauteur fixée d'un coup : animée, elle débordait un instant en tournant le téléphone)
            child: SizedBox(height: h, child: AnimatedContainer(
              duration: Look.cur.dur(140),
              curve: Curves.easeOutCubic,
              width: _in ? _wide - 20 : 48,
              margin: const EdgeInsets.symmetric(vertical: 2),
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(color: f ? C.button : on && !_in ? Colors.white.withValues(alpha: .14) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                SizedBox(width: 48, child: Center(child: icon(color))),
                if (_in)
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: TextStyle(fontSize: sub ? 14 : 15.5, fontWeight: on || f ? FontWeight.w800 : FontWeight.w600, color: color, shadows: f ? const [] : null),
                    ),
                  ),
              ]),
            )),
          );
        },
      );

  static const _wide = 226.0;

  @override
  Widget build(BuildContext context) {
    final s = AppState.I, media = MediaQuery.of(context), left = media.padding.left;
    return Focus(
      focusNode: _navNode,
      onFocusChange: _onFocusChange,
      onKeyEvent: _onKey,
      child: Stack(children: [
        // Ouvert : la page s'efface derrière, on ne regarde que le menu
        IgnorePointer(
          child: AnimatedOpacity(
            opacity: _in ? 1 : 0,
            duration: Look.cur.dur(160),
            child: Container(
              width: math.min(left + _wide + 190, media.size.width),
              decoration: BoxDecoration(gradient: LinearGradient(colors: [C.bg.withAlpha(0xFC), C.bg.withAlpha(0xF2), C.bg.withAlpha(0)], stops: const [0, .56, 1])),
            ),
          ),
        ),
        SafeArea(
          right: false,
          child: LayoutBuilder(builder: (context, box) {
            // Téléphone couché : les lignes se resserrent pour que tout tienne
            final lines = _SideNav.tabs.length + 3, h = ((box.maxHeight - 20) / lines).clamp(24.0, 46.0);
            Widget item(int i) => _line(
                  key: ValueKey('nav-$i'),
                  node: _itemNodes[i],
                  onTap: () => _select(i),
                  label: _items[i].label,
                  on: i == widget.selected,
                  h: h,
                  icon: (c) => Icon(i == widget.selected ? _items[i].iconOn : _items[i].icon, size: h < 36 ? 20 : 24, color: c),
                );
            return SizedBox(
              width: _in ? _wide : Shell.rail,
              // (très petite fenêtre : le menu défile au lieu de déborder)
              child: SingleChildScrollView(child: Container(
                height: math.max(box.maxHeight, lines * h + 20),
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _line(
                    key: const ValueKey('nav-profile'),
                    node: _profileNode,
                    onTap: s.askProfile,
                    label: s.profile.name,
                    h: h,
                    icon: (_) => Stack(alignment: Alignment.center, children: [
                      ProfileAvatar(profile: s.profile, size: h < 36 ? 20 : 28),
                      if (s.refreshing) SizedBox(width: h < 36 ? 24 : 36, height: h < 36 ? 24 : 36, child: const CircularProgressIndicator(strokeWidth: 2)),
                    ]),
                  ),
                  const Spacer(),
                  for (final i in _SideNav.tabs) ...[
                    item(i),
                    if (_showList(i))
                      _line(
                        node: _listNode,
                        onTap: () {
                          _leave();
                          widget.onList();
                        },
                        label: i == 3 || i == 4 ? 'Tous les rayons' : _list!.title,
                        sub: true,
                        h: h,
                        icon: (c) => Icon(Icons.subdirectory_arrow_right_rounded, size: 18, color: c),
                      ),
                  ],
                  const Spacer(),
                  item(6),
                ]),
              )),
            );
          }),
        ),
      ]),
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
                if (Downloads.supported && Downloads.I.ready.isNotEmpty) PillButton(label: 'Mes téléchargements', onTap: () => openDownloads(context)),
                PillButton(label: 'Changer de compte', onTap: AppState.I.logout),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
