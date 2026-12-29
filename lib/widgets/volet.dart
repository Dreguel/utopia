import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/look.dart';
import '../core/theme.dart';
import 'common.dart';

/// Une entrée du volet ; sans [id], c'est un titre de partie.
class VoletItem {
  final String? id;
  final String label;
  final IconData? icon;
  final int count;
  const VoletItem(this.id, this.label, {this.icon, this.count = 0});
  const VoletItem.title(this.label)
      : id = null,
        icon = null,
        count = 0;
}

/// Ce que la page affichée met dans le volet (ses rayons, ses groupes de chaînes…).
class VoletSource {
  final String title, selected;
  final List<VoletItem> items;
  final ValueChanged<String> onPick;
  const VoletSource({required this.title, required this.selected, required this.items, required this.onPick});
}

/// Volet de gauche : ← depuis le bord de n'importe quelle page. À droite les rayons de la page,
/// à gauche les pages de l'appli. Le fond s'assombrit : un seul endroit à regarder.
/// Rend le numéro de la page choisie, ou l'entrée choisie.
Future<(int?, String?)> showVolet(BuildContext context, {required List<(int, IconData, String)> pages, required int page, VoletSource? source}) async {
  final r = await showGeneralDialog<(int?, String?)>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fermer',
    barrierColor: const Color(0xA6000000),
    transitionDuration: Look.cur.dur(150),
    transitionBuilder: (_, a, __, child) => SlideTransition(
      position: Tween(begin: const Offset(-.12, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: FadeTransition(opacity: a, child: child),
    ),
    pageBuilder: (_, __, ___) => Align(alignment: Alignment.centerLeft, child: _Volet(pages: pages, page: page, source: source)),
  );
  return r ?? (null, null);
}

class _Volet extends StatefulWidget {
  final List<(int, IconData, String)> pages;
  final int page;
  final VoletSource? source;
  const _Volet({required this.pages, required this.page, this.source});

  @override
  State<_Volet> createState() => _VoletState();
}

class _VoletState extends State<_Volet> {
  static const _row = 46.0;
  late final _pageNodes = [for (final p in widget.pages) FocusNode(debugLabel: 'volet-page-${p.$1}')];
  late final _items = widget.source?.items ?? const <VoletItem>[];
  late final _nodes = [for (final (i, _) in _items.indexed) FocusNode(debugLabel: 'volet-$i')];
  late final int _now = _items.indexWhere((e) => e.id != null && e.id == widget.source?.selected);
  late final ScrollController _scroll = ScrollController(initialScrollOffset: _now > 5 ? (_now - 4) * _row : 0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // La position de départ ne dépasse pas la fin de la liste
      if (_scroll.hasClients && _scroll.offset > _scroll.position.maxScrollExtent) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      _items.isEmpty ? _toPages() : _toItems();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final n in [..._pageNodes, ..._nodes]) {
      n.dispose();
    }
    super.dispose();
  }

  void _toPages() => _pageNodes[widget.pages.indexWhere((p) => p.$1 == widget.page).clamp(0, _pageNodes.length - 1)].requestFocus();

  int _lastItem = -1;
  void _toItems() => _pick(_lastItem >= 0 ? _lastItem : _now >= 0 ? _now : _items.indexWhere((e) => e.id != null));

  void _pick(int i) {
    if (i < 0 || i >= _items.length) return;
    _lastItem = i;
    _nodes[i].requestFocus();
    if (!_scroll.hasClients) return;
    // Toujours deux lignes visibles avant et après ; sans glisser, pour suivre une touche maintenue
    final top = i * _row, view = _scroll.position.viewportDimension, max = _scroll.position.maxScrollExtent;
    if (top - _row * 2 < _scroll.offset) {
      _scroll.jumpTo((top - _row * 2).clamp(0.0, max));
    } else if (top + _row * 3 > _scroll.offset + view) {
      _scroll.jumpTo((top + _row * 3 - view).clamp(0.0, max));
    }
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey, down = k == LogicalKeyboardKey.arrowDown;
    final p = _pageNodes.indexWhere((n) => n.hasPrimaryFocus), i = _nodes.indexWhere((n) => n.hasPrimaryFocus);
    if (down || k == LogicalKeyboardKey.arrowUp) {
      if (p >= 0) {
        _pageNodes[(p + (down ? 1 : -1)).clamp(0, _pageNodes.length - 1)].requestFocus();
      } else if (i >= 0) {
        var j = i + (down ? 1 : -1);
        while (j >= 0 && j < _items.length && _items[j].id == null) {
          j += down ? 1 : -1;
        }
        _pick(j);
      } else {
        _items.isEmpty ? _toPages() : _toItems();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      if (p < 0 && e is KeyDownEvent) _toPages();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      if (e is KeyDownEvent) {
        // → depuis les pages : les rayons ; → depuis les rayons : on referme
        p >= 0 && _items.isNotEmpty ? _toItems() : Navigator.of(context).pop();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _line({required bool f, required bool on, required String label, IconData? icon, int count = 0}) => Container(
        height: _row - 4,
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: f ? C.button : on ? Colors.white.withValues(alpha: .12) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, size: 19, color: f ? C.buttonText : on ? C.text : const Color(0xFFA7AEBB)), const SizedBox(width: 12)],
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: on || f ? FontWeight.w800 : FontWeight.w600, color: f ? C.buttonText : C.text, shadows: f ? const [] : null)),
          ),
          if (count > 0) Text('$count', style: TextStyle(fontSize: 12, color: f ? C.buttonText.withValues(alpha: .6) : const Color(0xFFA7AEBB), shadows: f ? const [] : null)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final src = widget.source, media = MediaQuery.of(context);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _key,
      child: Material(
        color: Color.lerp(C.bg, Colors.black, .25),
        child: SafeArea(
          right: false,
          child: SizedBox(
            width: (src == null ? 230.0 : 500.0).clamp(0, media.size.width * .9),
            height: double.infinity,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                width: src == null ? 230 : 190,
                child: Center(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                    children: [
                      for (final (k, (id, icon, label)) in widget.pages.indexed)
                        Pressable(
                          key: ValueKey('volet-page-$id'),
                          focusNode: _pageNodes[k],
                          onTap: () => Navigator.of(context).pop((id, null)),
                          builder: (f) => _line(f: f, on: id == widget.page, label: label, icon: icon),
                        ),
                    ],
                  ),
                ),
              ),
              if (src != null)
                Expanded(
                  child: Container(
                    color: Colors.white.withValues(alpha: .04),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(26, 20, 16, 8),
                        child: Text(src.title, maxLines: 1, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, letterSpacing: -.4)),
                      ),
                      Expanded(
                        child: ListView.builder(
                          controller: _scroll,
                          itemExtent: _row,
                          cacheExtent: 400,
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                          itemCount: _items.length,
                          itemBuilder: (_, i) {
                            final x = _items[i];
                            if (x.id == null) {
                              return Align(
                                alignment: Alignment.bottomLeft,
                                child: Padding(padding: const EdgeInsets.fromLTRB(14, 0, 0, 6), child: Text(x.label, maxLines: 1, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFA7AEBB)))),
                              );
                            }
                            return Pressable(
                              focusNode: _nodes[i],
                              onTap: () => Navigator.of(context).pop((null, x.id)),
                              builder: (f) => _line(f: f, on: i == _now, label: x.label, icon: x.icon, count: x.count),
                            );
                          },
                        ),
                      ),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
