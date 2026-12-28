import 'package:flutter/material.dart';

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
