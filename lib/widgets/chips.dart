import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/look.dart';
import '../core/native.dart';
import '../core/theme.dart';
import 'common.dart';

/// Un choix en haut d'une page.
class ChipItem {
  final String id, label;
  final IconData? icon;
  const ChipItem(this.id, this.label, [this.icon]);
}

/// Rangée de pastilles (rayons, groupes de chaînes, jours…) qui défile si elle est longue.
class ChipRow extends StatefulWidget {
  final List<ChipItem> items;
  final String selected;
  final ValueChanged<String> onTap;

  /// La pastille choisie prend la sélection en arrivant sur la page (rien d'autre à sélectionner).
  final bool autofocus;
  const ChipRow({super.key, required this.items, required this.selected, required this.onTap, this.autofocus = false});

  @override
  State<ChipRow> createState() => _ChipRowState();
}

class _ChipRowState extends State<ChipRow> {
  final Map<String, GlobalKey> _keys = {}; // une clé par pastille : la sélection de la télécommande reste dessus

  @override
  void initState() {
    super.initState();
    _reveal(Duration.zero);
  }

  @override
  void didUpdateWidget(ChipRow old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal(const Duration(milliseconds: 200));
  }

  /// La pastille choisie est toujours à l'écran.
  void _reveal(Duration d) => WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _keys[widget.selected]?.currentContext;
        if (mounted && c != null) Scrollable.ensureVisible(c, alignment: .5, duration: d, curve: Curves.easeOutCubic);
      });

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return SizedBox(
      height: 50,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: EdgeInsets.symmetric(horizontal: pageSide(context), vertical: 6),
        child: Row(children: [
          for (final (i, x) in w.items.indexed)
            Padding(
              key: ValueKey('pastille-${x.id}'),
              padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
              child: PillChip(key: _keys.putIfAbsent(x.id, GlobalKey.new), item: x, on: x.id == w.selected, autofocus: w.autofocus && x.id == w.selected, onTap: () => w.onTap(x.id)),
            ),
        ]),
      ),
    );
  }
}

class PillChip extends StatelessWidget {
  final ChipItem item;
  final bool on, autofocus;
  final VoidCallback onTap;
  final FocusNode? focusNode;
  const PillChip({super.key, required this.item, required this.onTap, this.on = false, this.autofocus = false, this.focusNode});

  @override
  Widget build(BuildContext context) {
    final fg = on ? C.buttonText : null;
    return Focusable(
      focusNode: focusNode,
      autofocus: autofocus,
      radius: 19,
      focusScale: 1.05,
      onTap: onTap,
      child: Container(
        height: 38,
        padding: EdgeInsets.symmetric(horizontal: item.label.isEmpty ? 11 : 16),
        color: on ? C.button : C.surface2,
        child: Center(
          widthFactor: 1,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (item.icon != null) Icon(item.icon, size: 17, color: fg),
            if (item.icon != null && item.label.isNotEmpty) const SizedBox(width: 7),
            if (item.label.isNotEmpty) Text(item.label, maxLines: 1, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: fg, shadows: on ? const [] : null)),
          ]),
        ),
      ),
    );
  }
}

/// Groupe de boutons ronds : ← et → vont toujours au bouton voisin, même pendant qu'ils se déploient.
class FoldRow extends StatelessWidget {
  final List<Widget> children;
  const FoldRow(this.children, {super.key});

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    final k = e.logicalKey, right = k == LogicalKeyboardKey.arrowRight;
    if (e is KeyUpEvent || !right && k != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
    final l = n.traversalDescendants.toList()..sort((a, b) => a.rect.left.compareTo(b.rect.left));
    final i = l.indexWhere((x) => x.hasPrimaryFocus), j = i + (right ? 1 : -1);
    if (i < 0 || j < 0) return KeyEventResult.ignored;
    if (j < l.length) l[j].requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _key,
        child: Row(mainAxisSize: MainAxisSize.min, children: [for (final c in children) Padding(padding: const EdgeInsets.only(left: 8), child: c)]),
      );
}

/// Bouton rond qui se déploie : l'icône seule, puis son nom quand la télécommande arrive dessus.
/// Actif (tri ou filtre en cours), son nom reste affiché.
class FoldButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool on;
  final double size;
  final FocusNode? focusNode;
  final ValueChanged<bool>? onFocus;
  final Widget? iconChild;

  /// Nom toujours visible (tablette au doigt : il n'y a pas de survol).
  final bool open;
  const FoldButton({super.key, required this.icon, required this.label, required this.onTap, this.on = false, this.size = 42, this.focusNode, this.onFocus, this.iconChild, this.open = false});

  @override
  State<FoldButton> createState() => _FoldButtonState();
}

class _FoldButtonState extends State<FoldButton> {
  bool _f = false;

  @override
  Widget build(BuildContext context) {
    final w = widget, lit = _f && (Native.isTv || FocusManager.instance.highlightMode == FocusHighlightMode.traditional), named = lit || w.on || w.open;
    final fg = lit || w.on ? C.buttonText : Colors.white;
    return Semantics(
      label: w.label,
      button: true,
      child: Tooltip(
        message: w.label, // (toujours le même : vide, tout le bouton serait recréé et perdrait la sélection)
        excludeFromSemantics: true,
        child: Focusable(
          focusNode: w.focusNode,
          radius: w.size / 2,
          focusScale: 1.04,
          onTap: w.onTap,
          onFocus: (f) {
            setState(() => _f = f);
            w.onFocus?.call(f);
          },
          child: AnimatedContainer(
            duration: Look.cur.dur(160),
            height: w.size,
            color: lit || w.on ? C.button : Colors.white.withValues(alpha: .13),
            child: AnimatedSize(
              duration: Look.cur.dur(180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.centerLeft,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: w.size, child: Center(child: IconTheme.merge(data: IconThemeData(color: fg, size: 20), child: w.iconChild ?? Icon(w.icon)))),
                if (named)
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Text(w.label, maxLines: 1, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: fg, shadows: lit || w.on ? const [] : null)),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
