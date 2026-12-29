import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/look.dart';
import '../core/theme.dart';
import 'common.dart';

/// Des lignes d'affiches l'une sous l'autre, à la télécommande : ↑/↓ passent d'une ligne à l'autre en revenant
/// sur la dernière vignette visitée, et la ligne atteinte se cale en haut avec son titre (jamais coupé).
class RailList extends StatefulWidget {
  final List<Rail> rails;

  /// ↑ depuis la première ligne ; vrai si quelque chose a pris la sélection.
  final bool Function()? onTop;
  final ScrollController? controller;
  const RailList({super.key, required this.rails, this.onTop, this.controller});

  @override
  State<RailList> createState() => RailListState();
}

class RailListState extends State<RailList> {
  final Map<String, FocusNode> _nodes = {};
  final Map<String, FocusNode> _last = {};
  List<Rail> _rails = const [];
  List<String> _ids = const [];

  @override
  void dispose() {
    _retry?.cancel();
    FocusManager.instance.removeListener(_watch);
    for (final n in _nodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  FocusNode _node(String id) => _nodes.putIfAbsent(id, () => FocusNode(debugLabel: 'ligne-$id', canRequestFocus: false, skipTraversal: true));

  /// Vignettes d'une ligne (sans son bouton), si elle est construite.
  List<FocusNode> _cardsOf(String id, FocusNode? action) => [
        for (final n in _node(id).traversalDescendants)
          if (n != action && n.canRequestFocus && n.context != null) n
      ];

  DateTime _lastShown = DateTime(2000);

  void _show(String id) {
    final ctx = _node(id).context;
    final ro = ctx?.findRenderObject();
    if (ctx == null || ro is! RenderBox || !ro.hasSize) return; // pas encore affichée
    final now = DateTime.now();
    final rapid = now.difference(_lastShown) < const Duration(milliseconds: 200);
    _lastShown = now;
    Scrollable.ensureVisible(ctx, alignment: 0, duration: rapid ? Duration.zero : Look.cur.dur(200), curve: Curves.easeOutCubic).then((_) {
      // Une ligne est apparue au-dessus pendant le défilement : on se recale sur la vignette choisie
      final pf = FocusManager.instance.primaryFocus;
      if (!mounted || pf?.context == null || !_node(id).hasFocus || pf!.rect.overlaps(Offset.zero & MediaQuery.sizeOf(context))) return;
      Scrollable.ensureVisible(pf.context!, alignment: .5);
    });
  }

  bool _moved = false; // la télécommande a déjà servi ici
  String? _top;
  Timer? _retry;

  /// À l'ouverture, les lignes arrivent au fur et à mesure (Top 10 après les récents) : tant qu'on
  /// n'a pas bougé, la sélection reste en haut de la page.
  void _stayOnTop() {
    _keepInView();
    if (_moved || _ids.isEmpty || _ids.first == _top) return;
    _top = _ids.first;
    WidgetsBinding.instance.addPostFrameCallback((_) => _first());
  }

  /// La première vignette, dès qu'elle existe (sur un appareil lent, elle peut arriver après son titre).
  void _first([int tries = 30]) {
    final pf = FocusManager.instance.primaryFocus;
    final free = pf is FocusScopeNode || _nodes.values.any((n) => n.hasFocus);
    if (!mounted || _moved || !free || !(ModalRoute.of(context)?.isCurrent ?? true) || go(0) || tries == 0) return;
    _retry?.cancel();
    _retry = Timer(const Duration(milliseconds: 100), () => _first(tries - 1));
  }

  /// Sans avoir touché à rien, la sélection ne reste jamais sur « Gérer » : c'est la première vignette.
  void _watch() {
    if (_moved || !mounted) return;
    final pf = FocusManager.instance.primaryFocus;
    if (pf != null && _rails.any((r) => !r.more && r.actionNode == pf)) WidgetsBinding.instance.addPostFrameCallback((_) => _first());
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_watch);
  }

  String _shape = '';

  /// Une ligne apparaît ou disparaît au-dessus (recommandations, listes…) : la vignette choisie reste à l'écran.
  void _keepInView() {
    final shape = _ids.join('|');
    if (shape == _shape) return;
    final first = _shape.isEmpty;
    _shape = shape;
    if (first) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final id = _ids.where((i) => _nodes[i]?.hasFocus ?? false).firstOrNull;
      if (id == null) return;
      _lastShown = DateTime.now(); // sans glisser : la page se remet en place d'un coup
      _show(id);
    });
  }

  /// Sélectionne la ligne [k]. Faux si elle n'est pas encore construite.
  bool go(int k) {
    if (k < 0) return widget.onTop?.call() ?? true;
    if (k >= _rails.length) return true; // plus de ligne : on reste où on est
    final cards = _cardsOf(_ids[k], _rails[k].actionNode);
    if (cards.isEmpty) return false; // pas encore construite : défilement normal
    final last = _last[_ids[k]];
    (last != null && cards.contains(last) ? last : cards.first).requestFocus();
    return true;
  }

  /// Revient dans les lignes : sur la dernière visitée.
  bool enter() {
    final k = _ids.indexOf(_lastRow);
    return (k > 0 && go(k)) || go(0);
  }

  /// Sélectionne la ligne d'un rayon (retour de « Tout voir ») ; faux si elle n'est pas à l'écran.
  bool goTo(String title) {
    final k = _rails.indexWhere((r) => r.title == title);
    if (k < 0) return false;
    _moved = true;
    return go(k);
  }

  final Map<String, GlobalKey<BumpState>> _bumps = {};

  String _lastRow = '';

  KeyEventResult _key(int i, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    _moved = true;
    final k = e.logicalKey;
    final pf = FocusManager.instance.primaryFocus;
    final action = _rails[i].actionNode;
    final onAction = action != null && action.hasPrimaryFocus, more = _rails[i].more;
    // Bout de la ligne : un petit rebond au lieu de rien du tout
    if (k == LogicalKeyboardKey.arrowRight && e is KeyDownEvent && pf != null && !onAction && !_cardsOf(_ids[i], action).any((n) => n.rect.left > pf.rect.right - 4)) {
      _bumps[_ids[i]]?.currentState?.bump();
      return KeyEventResult.handled;
    }
    if (k != LogicalKeyboardKey.arrowUp && k != LogicalKeyboardKey.arrowDown) return KeyEventResult.ignored;
    if (pf != null && !onAction) _last[_ids[i]] = pf;
    // ↑ depuis une vignette d'une ligne avec « Gérer » : d'abord le bouton
    if (k == LogicalKeyboardKey.arrowUp && !more && action != null && !onAction && action.context != null) {
      action.requestFocus();
      return KeyEventResult.handled;
    }
    final up = k == LogicalKeyboardKey.arrowUp;
    if (up && i == 0 && e is KeyRepeatEvent) return KeyEventResult.handled; // touche maintenue : on s'arrête en haut de la page
    // ↓ depuis « Gérer » : les vignettes de la même ligne
    return go(up ? i - 1 : (onAction && !more ? i : i + 1)) ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    _rails = [for (final r in widget.rails) if (r.count > 0) r];
    // Identifiants uniques : deux lignes peuvent avoir le même nom
    final seen = <String, int>{};
    _ids = [for (final r in _rails) '${r.title}#${seen[r.title] = (seen[r.title] ?? 0) + 1}'];
    _stayOnTop();
    return ListView(
      controller: widget.controller,
      padding: const EdgeInsets.only(bottom: 40),
      cacheExtent: AppState.I.fades ? 900 : 500,
      children: [
        for (var i = 0; i < _rails.length; i++)
          Focus(
            // Clé = titre : quand une ligne apparaît (Top 10…), les autres gardent leur position
            key: ValueKey(_ids[i]),
            focusNode: _node(_ids[i]),
            onKeyEvent: (_, e) => _key(i, e),
            onFocusChange: (f) {
              if (!f) return;
              _lastRow = _ids[i];
              _show(_ids[i]);
            },
            child: isWide(context) ? NearestScrollOnly(child: Bump(key: _bumps.putIfAbsent(_ids[i], GlobalKey.new), child: _rails[i])) : _rails[i],
          ),
      ],
    );
  }
}

/// Petit rebond quand on pousse au bout d'une ligne.
class Bump extends StatefulWidget {
  final Widget child;
  const Bump({super.key, required this.child});

  @override
  State<Bump> createState() => BumpState();
}

class BumpState extends State<Bump> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));

  void bump() {
    if (Look.cur.animations) _a.forward(from: 0);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        child: widget.child,
        builder: (_, child) => Transform.translate(offset: Offset(-14 * math.sin(math.pi * Curves.easeOut.transform(_a.value)), 0), child: child),
      );
}
