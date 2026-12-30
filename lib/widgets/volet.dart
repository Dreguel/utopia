import 'dart:math' as math;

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

/// La liste complète d'une page (tous ses rayons, toutes ses chaînes par thème), sur le côté.
/// Le fond s'assombrit : un seul endroit à regarder. Rend l'entrée choisie.
Future<String?> showVolet(BuildContext context, VoletSource source) => showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fermer',
      barrierColor: const Color(0xA6000000),
      transitionDuration: Look.cur.dur(150),
      transitionBuilder: (_, a, __, child) => SlideTransition(
        position: Tween(begin: const Offset(-.12, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: FadeTransition(opacity: a, child: child),
      ),
      pageBuilder: (_, __, ___) => Align(alignment: Alignment.centerLeft, child: _Volet(source: source)),
    );

class _Volet extends StatefulWidget {
  final VoletSource source;
  const _Volet({required this.source});

  @override
  State<_Volet> createState() => _VoletState();
}

class _VoletState extends State<_Volet> {
  static const _row = 46.0;
  late final _items = widget.source.items;
  late final _nodes = [for (final (i, _) in _items.indexed) FocusNode(debugLabel: 'volet-$i')];
  late final int _now = _items.indexWhere((e) => e.id != null && e.id == widget.source.selected);
  late final ScrollController _scroll = ScrollController(initialScrollOffset: _now > 5 ? (_now - 4) * _row : 0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // La position de départ ne dépasse pas la fin de la liste
      if (_scroll.hasClients && _scroll.offset > _scroll.position.maxScrollExtent) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      _toItems();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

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
    final i = _nodes.indexWhere((n) => n.hasPrimaryFocus);
    if (down || k == LogicalKeyboardKey.arrowUp) {
      if (i < 0) {
        _toItems();
        return KeyEventResult.handled;
      }
      var j = i + (down ? 1 : -1);
      while (j >= 0 && j < _items.length && _items[j].id == null) {
        j += down ? 1 : -1;
      }
      _pick(j);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      if (e is KeyDownEvent) Navigator.of(context).pop();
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
            width: math.min(340, media.size.width * .9),
            height: double.infinity,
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
                              onTap: () => Navigator.of(context).pop(x.id),
                              builder: (f) => _line(f: f, on: i == _now, label: x.label, icon: x.icon, count: x.count),
                            );
                          },
                        ),
                      ),
                    ]),
          ),
        ),
      ),
    );
  }
}
