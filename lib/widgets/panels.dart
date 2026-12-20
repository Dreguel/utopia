import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/look.dart';
import '../core/theme.dart';

/// Une option dans un panneau.
class PanelOption {
  final String label;
  final String sublabel;
  final IconData? icon;
  final bool selected;
  final bool danger;
  final VoidCallback onTap;

  const PanelOption({
    required this.label,
    required this.onTap,
    this.sublabel = '',
    this.icon,
    this.selected = false,
    this.danger = false,
  });
}

class PanelSection {
  final String title;
  final List<PanelOption> options;
  const PanelSection(this.title, this.options);
}

/// Panneau d'options façon Netflix :
/// - TV / paysage : panneau latéral à droite (sections côte à côte si la place le permet)
/// - téléphone tenu droit : feuille arrondie en bas
Future<void> showPanel(
  BuildContext context, {
  required String title,
  String subtitle = '',
  required List<PanelSection> sections,
  bool columns = false,
}) {
  final size = MediaQuery.sizeOf(context);
  final side = size.width > size.height || size.width >= 900;
  // Menu qui sait d'où il vient : il grandit depuis l'élément qui l'a ouvert (focus TV / dernier élément touché).
  Alignment? origin;
  final r = FocusManager.instance.primaryFocus?.rect;
  if (r != null && r.width > 0 && size.width > 0 && size.height > 0 && r.width < size.width * 0.9) {
    origin = Alignment(
      (r.center.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
      (r.center.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
    );
  }
  final anim = Look.cur.animations && !AppState.I.lite;
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fermer',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, _, __) => _Panel(
      title: title,
      subtitle: subtitle,
      sections: sections,
      side: side,
      columns: columns && side && size.width >= 760,
    ),
    transitionBuilder: (ctx, a, _, child) {
      final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      if (anim && origin != null) {
        return ScaleTransition(
          alignment: origin,
          scale: Tween(begin: 0.82, end: 1.0).animate(curved),
          child: SlideTransition(
            position: Tween(begin: side ? const Offset(0.08, 0) : const Offset(0, 0.08), end: Offset.zero).animate(curved),
            child: FadeTransition(opacity: curved, child: child),
          ),
        );
      }
      return SlideTransition(
        position: Tween(begin: side ? const Offset(0.25, 0) : const Offset(0, 0.25), end: Offset.zero).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}

class _Panel extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<PanelSection> sections;
  final bool side;
  final bool columns;

  const _Panel({
    required this.title,
    required this.subtitle,
    required this.sections,
    required this.side,
    required this.columns,
  });

  Widget _section(BuildContext context, PanelSection s, bool firstSection) {
    final firstSelected = s.options.indexWhere((o) => o.selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (s.title.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
            child: Text(s.title.toUpperCase(),
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.6, color: Color(0xFF8D8DA0))),
          ),
        for (var i = 0; i < s.options.length; i++)
          _OptionRow(
            option: s.options[i],
            autofocus: firstSection && (firstSelected >= 0 ? i == firstSelected : i == 0),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                if (subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted, fontSize: 13)),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Fermer',
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.close_rounded, color: C.muted),
          ),
        ],
      ),
    );

    final Widget body = columns
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < sections.length; i++)
                Expanded(
                  child: FocusTraversalGroup(
                    child: SingleChildScrollView(child: _section(context, sections[i], i == 0)),
                  ),
                ),
            ],
          )
        : ListView(
            shrinkWrap: !side,
            padding: EdgeInsets.zero,
            children: [for (var i = 0; i < sections.length; i++) _section(context, sections[i], i == 0)],
          );

    final panel = Material(
      color: C.sheet,
      child: SafeArea(
        left: !side,
        child: Column(
          mainAxisSize: side ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!side)
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                ),
              ),
            header,
            if (side) Expanded(child: body) else Flexible(child: body),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );

    if (side) {
      final w = columns ? (size.width * 0.62).clamp(560.0, 820.0) : (size.width * 0.42).clamp(340.0, 460.0);
      return Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: w,
          height: size.height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: C.divider)),
            ),
            child: panel,
          ),
        ),
      );
    }
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: size.height * 0.82, maxWidth: 640),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: panel,
        ),
      ),
    );
  }
}

/// Ligne d'option : au focus (télécommande), fond blanc et texte noir, comme sur Netflix TV.
class _OptionRow extends StatefulWidget {
  final PanelOption option;
  final bool autofocus;
  /// Action personnalisée (sinon : fermer le panneau puis lancer l'option)
  final VoidCallback? onActivate;
  const _OptionRow({required this.option, this.autofocus = false, this.onActivate});

  @override
  State<_OptionRow> createState() => _OptionRowState();
}

class _OptionRowState extends State<_OptionRow> {
  bool focused = false;
  bool pressed = false;

  void _activate() {
    if (widget.onActivate != null) {
      widget.onActivate!();
      return;
    }
    Navigator.of(context).pop();
    widget.option.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.option;
    final remote = focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final fg = remote ? Colors.black : (o.danger ? C.danger : (o.selected ? Colors.white : const Color(0xFFD0D0DC)));
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onFocusChange: (f) => setState(() => focused = f),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          _activate();
          return null;
        }),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => pressed = true),
        onTapCancel: () => setState(() => pressed = false),
        onTap: () {
          setState(() => pressed = false);
          _activate();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: remote
                ? Colors.white
                : (pressed
                    ? Colors.white.withValues(alpha: 0.12)
                    : (o.selected ? Colors.white.withValues(alpha: 0.06) : Colors.transparent)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              if (o.icon != null) ...[
                Icon(o.icon, size: 22, color: fg),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(o.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg,
                          fontSize: 16,
                          fontWeight: o.selected || remote ? FontWeight.w700 : FontWeight.w500,
                        )),
                    if (o.sublabel.isNotEmpty)
                      Text(o.sublabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: remote ? Colors.black54 : const Color(0xFF8D8DA0))),
                  ],
                ),
              ),
              if (o.selected)
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Icon(Icons.check_rounded, size: 22, color: remote ? Colors.black : C.accent2),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Liste à choix unique (catégories, saisons) avec filtre, même style que les panneaux.
Future<String?> showPickPanel(
  BuildContext context, {
  required String title,
  required List<MapEntry<String, String>> items,
  required String selected,
  Map<String, int> counts = const {},
}) {
  final size = MediaQuery.sizeOf(context);
  final side = size.width > size.height || size.width >= 900;
  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fermer',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, _, __) =>
        _PickPanel(title: title, items: items, selected: selected, counts: counts, side: side),
    transitionBuilder: (ctx, a, _, child) {
      final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return SlideTransition(
        position: Tween(begin: side ? const Offset(0.25, 0) : const Offset(0, 0.25), end: Offset.zero).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}

class _PickPanel extends StatefulWidget {
  final String title;
  final List<MapEntry<String, String>> items;
  final String selected;
  final Map<String, int> counts;
  final bool side;
  const _PickPanel({required this.title, required this.items, required this.selected, required this.counts, required this.side});

  @override
  State<_PickPanel> createState() => _PickPanelState();
}

class _PickPanelState extends State<_PickPanel> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final ql = q.toLowerCase();
    final list = q.isEmpty ? widget.items : widget.items.where((e) => e.value.toLowerCase().contains(ql)).toList();
    final content = Material(
      color: C.sheet,
      child: SafeArea(
        left: !widget.side,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.side)
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(widget.title,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                  ),
                  IconButton(
                    tooltip: 'Fermer',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: C.muted),
                  ),
                ],
              ),
            ),
            if (widget.items.length > 8)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: TextField(
                  onChanged: (v) => setState(() => q = v),
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(hintText: 'Filtrer…', prefixIcon: Icon(Icons.search_rounded), isDense: true),
                ),
              ),
            Expanded(
              child: ListView.builder(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final e = list[i];
                  final n = widget.counts[e.key];
                  return _OptionRow(
                    autofocus: e.key == widget.selected,
                    option: PanelOption(
                      label: e.value,
                      sublabel: n == null ? '' : '$n',
                      selected: e.key == widget.selected,
                      onTap: () {},
                    ),
                    onActivate: () => Navigator.of(context).pop(e.key),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (widget.side) {
      return Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: (size.width * 0.42).clamp(340.0, 460.0),
          height: size.height,
          child: DecoratedBox(
            decoration: BoxDecoration(border: Border(left: BorderSide(color: C.divider))),
            child: content,
          ),
        ),
      );
    }
    return Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        height: size.height * 0.75,
        width: size.width > 640 ? 640 : size.width,
        child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(24)), child: content),
      ),
    );
  }
}
