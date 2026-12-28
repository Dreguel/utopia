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
class ChipRow extends StatelessWidget {
  final List<ChipItem> items;
  final String selected;
  final ValueChanged<String> onTap;
  final EdgeInsets? padding;

  /// La pastille choisie prend la sélection en arrivant sur la page (rien d'autre à sélectionner).
  final bool autofocus;
  const ChipRow({super.key, required this.items, required this.selected, required this.onTap, this.padding, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final side = pageSide(context);
    return SizedBox(
      height: 50,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: padding ?? EdgeInsets.fromLTRB(side, 6, side, 6),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => PillChip(
          key: ValueKey('pastille-${items[i].id}'),
          item: items[i],
          on: items[i].id == selected,
          autofocus: autofocus && items[i].id == selected,
          onTap: () => onTap(items[i].id),
        ),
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
