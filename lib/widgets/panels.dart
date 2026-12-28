import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/look.dart';
import '../core/models.dart' show fold;
import '../core/native.dart';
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
  return _showSheet(context, side,
      _Panel(
        title: title,
        subtitle: subtitle,
        sections: sections,
        side: side,
        columns: columns && side && size.width >= 760,
      ));
}

/// Ouvre un panneau : il grandit depuis l'élément qui l'a ouvert (focus TV / dernier élément touché).
/// TV et appareil modeste : il glisse seulement (aucun calque transparent plein écran à recalculer).
Future<T?> _showSheet<T>(BuildContext context, bool side, Widget panel) {
  // Taille réelle de l'écran : sur TV, l'interface est agrandie et le focus se mesure à l'écran
  final size = View.of(context).physicalSize / View.of(context).devicePixelRatio;
  final r = FocusManager.instance.primaryFocus?.rect;
  final origin = r == null || r.width <= 0 || r.width >= size.width * 0.9
      ? null
      : Alignment((r.center.dx / size.width * 2 - 1).clamp(-1.0, 1.0), (r.center.dy / size.height * 2 - 1).clamp(-1.0, 1.0));
  final lite = !AppState.I.fades;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fermer',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: Look.cur.dur(lite ? 200 : 260),
    pageBuilder: (_, __, ___) => panel,
    transitionBuilder: (_, a, __, child) {
      final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      final d = lite ? 1.0 : (origin == null ? 0.25 : 0.08);
      final slide = SlideTransition(
        position: Tween(begin: side ? Offset(d, 0) : Offset(0, d), end: Offset.zero).animate(curved),
        child: lite ? RepaintBoundary(child: child) : FadeTransition(opacity: curved, child: child),
      );
      return lite || origin == null
          ? slide
          : ScaleTransition(alignment: origin, scale: Tween(begin: 0.82, end: 1.0).animate(curved), child: slide);
    },
  );
}

/// Cadre commun : panneau latéral (TV / paysage) ou feuille arrondie en bas (téléphone).
Widget _sheetFrame({required bool side, required double width, required double height, required List<Widget> children, bool fill = true}) {
  final panel = Material(
    color: C.sheet,
    // Pas l'ombre des textes posés sur la neige : ici le fond est uni
    textStyle: TextStyle(color: C.text, fontFamily: Look.cur.fontFamily, fontSize: 14, shadows: const []),
    child: SafeArea(
      left: !side,
      child: Column(
        mainAxisSize: side || fill ? MainAxisSize.max : MainAxisSize.min,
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
          ...children,
        ],
      ),
    ),
  );
  return Align(
    alignment: side ? Alignment.centerRight : Alignment.bottomCenter,
    child: side
        ? SizedBox(
            width: width,
            height: height,
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border(left: BorderSide(color: C.divider))),
              child: panel,
            ),
          )
        : ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height, maxWidth: width),
            child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(24)), child: panel),
          ),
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
        // (tout construit d'un coup : dans une liste paresseuse, un choix loin en bas n'existait pas encore
        //  et rien n'était sélectionné à la télécommande)
        : SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (var i = 0; i < sections.length; i++) _section(context, sections[i], i == 0)],
            ),
          );

    return _sheetFrame(
      side: side,
      fill: false,
      width: !side ? 640 : (columns ? (size.width * 0.62).clamp(560.0, 820.0) : (size.width * 0.42).clamp(340.0, 460.0)),
      height: side ? size.height : size.height * 0.82,
      children: [header, if (side) Expanded(child: body) else Flexible(child: body), const SizedBox(height: 14)],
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

  @override
  void initState() {
    super.initState();
    // Le choix actuel, même loin dans la liste, est à l'écran dès l'ouverture
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Scrollable.ensureVisible(context, alignment: 0.5);
      });
    }
  }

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
  return _showSheet<String>(context, side, _PickPanel(title: title, items: items, selected: selected, counts: counts, side: side));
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
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // Longue liste : on va directement au choix actuel (toutes les lignes ont la même hauteur)
    final at = widget.items.indexWhere((e) => e.key == widget.selected);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || at < 4 || !_scroll.hasClients) return;
      final p = _scroll.position;
      final row = (p.maxScrollExtent + p.viewportDimension - 16) / widget.items.length;
      if (p.maxScrollExtent > 0) _scroll.jumpTo((at * row - p.viewportDimension / 3).clamp(0.0, p.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final ql = fold(q);
    final list = q.isEmpty ? widget.items : widget.items.where((e) => fold(e.value).contains(ql)).toList();
    // Choix actuel absent de la liste : la première ligne prend la sélection
    final known = list.any((e) => e.key == widget.selected);
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard), // la liste reste au-dessus du clavier
      child: _sheetFrame(
      side: widget.side,
      width: widget.side ? (size.width * 0.42).clamp(340.0, 460.0) : 640,
      height: widget.side ? size.height : math.min(size.height * 0.75, size.height - keyboard - 60),
      children: [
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
            // (TV : pas de filtre, le clavier passerait par-dessus la liste)
            if (widget.items.length > 8 && !Native.isTv)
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
                controller: _scroll,
                prototypeItem: _OptionRow(option: PanelOption(label: 'A', sublabel: widget.counts.isEmpty ? '' : '1', onTap: () {})),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final e = list[i];
                  final n = widget.counts[e.key];
                  return _OptionRow(
                    autofocus: known ? e.key == widget.selected : i == 0 && q.isEmpty,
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
    ));
  }
}
