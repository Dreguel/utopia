import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/look.dart';
import '../core/theme.dart';
import 'common.dart';

/// Une page en étages (pastilles, jours, grille…) à la télécommande : ↑/↓ passent d'un étage à l'autre
/// en revenant là où on était, sans jamais tomber sur un élément au hasard.
class Zones extends StatefulWidget {
  final List<Widget> bars; // étages du haut
  final Widget body; // le reste de la page

  /// ↑ depuis le premier étage ; vrai si quelque chose a pris la sélection (le menu).
  final bool Function()? onTop;

  /// Arrivée dans le corps de la page quand il gère lui-même sa sélection (lignes d'affiches).
  final bool Function()? enter;
  const Zones({super.key, required this.bars, required this.body, this.onTop, this.enter});

  @override
  State<Zones> createState() => ZonesState();
}

class ZonesState extends State<Zones> {
  final List<FocusNode> _areas = [];
  final Map<int, FocusNode> _last = {};

  FocusNode _area(int i) {
    while (_areas.length <= i) {
      _areas.add(FocusNode(debugLabel: 'etage-${_areas.length}', canRequestFocus: false, skipTraversal: true));
    }
    return _areas[i];
  }

  @override
  void dispose() {
    for (final n in _areas) {
      n.dispose();
    }
    super.dispose();
  }

  bool _seen(FocusNode n, Rect r) => n.context != null && n.canRequestFocus && n.rect.bottom > r.top + 4 && n.rect.top < r.bottom - 4;

  /// Sélectionne l'étage [i]. Faux s'il n'a rien à sélectionner.
  bool go(int i) {
    if (i < 0) return widget.onTop?.call() ?? false;
    if (i > widget.bars.length) return false;
    if (i == widget.bars.length && widget.enter != null) return widget.enter!();
    final a = _area(i);
    if (a.context == null) return false;
    final all = a.traversalDescendants.toList(), seen = [for (final n in all) if (_seen(n, a.rect)) n];
    final last = _last[i];
    if (last != null && all.contains(last) && last.canRequestFocus && last.context != null && (i < widget.bars.length || _seen(last, a.rect))) {
      last.requestFocus();
      return true;
    }
    if (seen.isEmpty) return false;
    // Le plus haut, puis le plus à gauche
    seen.sort((x, y) => (x.rect.top - y.rect.top).abs() > 8 ? x.rect.top.compareTo(y.rect.top) : x.rect.left.compareTo(y.rect.left));
    seen.first.requestFocus();
    return true;
  }

  /// La page change de contenu : on repart du début de la grille.
  void forget() => _last.remove(widget.bars.length);

  KeyEventResult _key(int i, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey, up = k == LogicalKeyboardKey.arrowUp;
    if (!up && k != LogicalKeyboardKey.arrowDown) return KeyEventResult.ignored;
    final pf = FocusManager.instance.primaryFocus;
    if (pf == null) return KeyEventResult.ignored;
    final now = pf.rect;
    // Encore une rangée dans ce sens : déplacement normal
    if (_area(i).traversalDescendants.any((n) => up ? n.rect.center.dy < now.top - 4 : n.rect.center.dy > now.bottom + 4)) return KeyEventResult.ignored;
    _last[i] = pf;
    if (up) {
      if (e is KeyRepeatEvent && i == 0) return KeyEventResult.handled; // touche maintenue : on s'arrête en haut
      for (var j = i - 1; j >= -1; j--) {
        if (go(j)) return KeyEventResult.handled;
      }
      return KeyEventResult.handled;
    }
    for (var j = i + 1; j <= widget.bars.length; j++) {
      if (go(j)) return KeyEventResult.handled;
    }
    return KeyEventResult.handled;
  }

  Widget _wrap(int i, Widget child) => Focus(focusNode: _area(i), onKeyEvent: (_, e) => _key(i, e), child: FocusTraversalGroup(child: child));

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, b) in widget.bars.indexed) _wrap(i, b),
        Expanded(child: _wrap(widget.bars.length, widget.body)),
      ]);
}

/// Grand titre d'une page, avec un détail discret à côté (« Thrillers  1 240 films »).
class PageTitle extends StatelessWidget {
  final String title, note;
  final List<Widget> tools;
  const PageTitle(this.title, {super.key, this.note = '', this.tools = const []});

  @override
  Widget build(BuildContext context) {
    final side = pageSide(context), wide = isWide(context);
    final head = Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
      Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: wide ? 28 : 24, fontWeight: FontWeight.w900, letterSpacing: -.6))),
      if (note.isNotEmpty) ...[const SizedBox(width: 12), Text(note, maxLines: 1, style: const TextStyle(fontSize: 13.5, color: Color(0xFFA7AEBB), fontWeight: FontWeight.w500))],
    ]);
    return Padding(
      padding: EdgeInsets.fromLTRB(side, wide ? 10 : 4, side, 4 * Look.cur.density),
      child: wide
          ? Row(children: [Expanded(child: head), ...tools])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              head,
              if (tools.isNotEmpty) SizedBox(height: 48, child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, padding: const EdgeInsets.symmetric(vertical: 5), children: tools)),
            ]),
    );
  }
}
