import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/epg_art.dart';
import '../core/epg_cache.dart';
import '../core/models.dart';
import '../core/native.dart';
import '../core/shelves.dart';
import '../core/theme.dart';
import 'common.dart';

/// « 38 min », « 1 h 05 »
String shortSpan(Duration d) {
  final m = d.inMinutes < 1 ? 1 : d.inMinutes;
  return m < 60 ? '$m min' : '${m ~/ 60} h${m % 60 == 0 ? '' : ' ${(m % 60).toString().padLeft(2, '0')}'}';
}

const _note = Color(0xFFA7AEBB);

/// Hauteur d'une tuile : image 16:9 et deux lignes de texte (texte agrandi compris).
double tileHeight(BuildContext context, double width) => width * 9 / 16 + 8 + MediaQuery.textScalerOf(context).scale(isWide(context) ? 56 : 48);

SliverGridDelegate tileGrid(BuildContext context, BoxConstraints box) {
  final side = pageSide(context), wide = isWide(context), gap = wide ? 18.0 : 12.0;
  final room = box.maxWidth - side * 2;
  final n = wide ? (room / 250).ceil().clamp(3, 6) : (room / 260).ceil().clamp(2, 4);
  final w = (room - gap * (n - 1)) / n;
  return SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: n, crossAxisSpacing: gap, mainAxisSpacing: wide ? 14 : 10, mainAxisExtent: tileHeight(context, w));
}

/// Une chaîne : ce qui passe maintenant, en image quand on la connaît, sinon son logo en grand.
/// Plusieurs qualités : des boutons apparaissent dessous (↓ à la télécommande ; toujours là au doigt).
class ChannelTile extends StatefulWidget {
  final LiveChannel channel;
  final String name;
  final bool fav, autofocus;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final List<LiveChannel> variants;
  final ValueChanged<LiveChannel>? onVariant;
  const ChannelTile(
      {super.key, required this.channel, required this.name, required this.onTap, this.onLongPress, this.variants = const [], this.onVariant, this.fav = false, this.autofocus = false});

  @override
  State<ChannelTile> createState() => _ChannelTileState();
}

class _ChannelTileState extends State<ChannelTile> {
  final _nodes = List.generate(6, (i) => FocusNode(debugLabel: 'qualite-$i'));
  final _tile = FocusNode(debugLabel: 'chaine');
  bool _on = false; // la télécommande est sur la tuile ou sur ses boutons

  @override
  void dispose() {
    _tile.dispose();
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  bool get _many => widget.variants.length > 1 && widget.onVariant != null;

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || !_many) return KeyEventResult.ignored;
    final k = e.logicalKey, n = widget.variants.length.clamp(0, 6), i = _nodes.indexWhere((x) => x.hasPrimaryFocus);
    if (k == LogicalKeyboardKey.arrowDown && i < 0 && e is KeyDownEvent && _nodes[1].context != null) {
      _nodes[1].requestFocus(); // la première est déjà celle que lance la chaîne
      return KeyEventResult.handled; // (touche maintenue : on file droit aux rangées suivantes)
    }
    if (i < 0) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.arrowUp) {
      _tile.requestFocus();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      _nodes[(i + (k == LogicalKeyboardKey.arrowRight ? 1 : -1)).clamp(0, n - 1)].requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _pills(bool wide) {
    final names = LiveShelves.shortQualities(widget.variants.take(6).toList());
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(children: [
        for (final (i, n) in names.indexed)
          Pressable(
            key: ValueKey('qualite-$n'),
            focusNode: _nodes[i],
            onTap: () => widget.onVariant!(widget.variants[i]),
            builder: (f) => Container(
              height: wide ? 31 : 26,
              margin: const EdgeInsets.only(right: 6),
              padding: EdgeInsets.symmetric(horizontal: wide ? 12 : 10),
              decoration: BoxDecoration(color: f ? C.button : Colors.white.withValues(alpha: i == 0 ? .2 : .09), borderRadius: BorderRadius.circular(16)),
              child: Center(child: Text(n, style: TextStyle(fontSize: wide ? 14.5 : 12, height: 1.1, fontWeight: FontWeight.w800, color: f ? C.buttonText : Colors.white, shadows: f ? const [] : null))),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), touch = !Native.isTv && FocusManager.instance.highlightMode == FocusHighlightMode.touch;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _key,
      onFocusChange: (f) => _many ? setState(() => _on = f) : null,
      child: ValueListenableBuilder<List<EpgEntry>?>(
        valueListenable: EpgCache.I.listen(widget.channel.id),
        builder: (context, epg, _) {
          final now = epg?.where((e) => e.isNow).firstOrNull;
          return TvTile(
            entry: now,
            node: _tile,
            logo: widget.channel.logo,
            name: widget.name,
            badge: widget.name,
            star: widget.fav,
            progress: now?.progress,
            title: now == null || now.title.isEmpty ? widget.name : now.title,
            text: now == null ? (epg == null ? '' : 'En direct') : 'Reste ${shortSpan(now.end.difference(DateTime.now()))}',
            below: _many && (_on || !wide || touch) ? _pills(wide) : null,
            autofocus: widget.autofocus,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
          );
        },
      ),
    );
  }
}

/// Tuile du Direct et du Replay.
class TvTile extends StatefulWidget {
  final EpgEntry? entry; // le programme, pour son image
  final String logo, name, title, text, badge;
  final bool star, live, off, autofocus;
  final double? progress;
  final VoidCallback? onTap, onLongPress;
  final FocusNode? node;
  final Widget? below; // à la place de la deuxième ligne
  const TvTile({
    super.key,
    required this.entry,
    required this.logo,
    required this.name,
    required this.title,
    required this.text,
    required this.onTap,
    this.badge = '',
    this.star = false,
    this.live = false,
    this.off = false,
    this.autofocus = false,
    this.progress,
    this.onLongPress,
    this.node,
    this.below,
  });

  @override
  State<TvTile> createState() => _TvTileState();
}

class _TvTileState extends State<TvTile> {
  (String, bool)? _art;
  Object? _for;

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void didUpdateWidget(TvTile old) {
    super.didUpdateWidget(old);
    _find();
  }

  void _find() {
    final e = widget.entry, k = e == null ? null : '${e.title}|${e.start}';
    if (k == _for) return;
    _for = k;
    _art = null;
    if (e == null) return;
    EpgArt.of(e).then((a) {
      if (mounted && _for == k && a != _art) setState(() => _art = a);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, art = _art;
    return Opacity(
      opacity: w.off ? .45 : 1,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Focusable(
          card: true,
          radius: 14,
          autofocus: w.autofocus,
          onTap: w.onTap,
          onLongPress: w.onLongPress,
          focusNode: w.node,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(fit: StackFit.expand, children: [
              if (art == null)
                Container(
                  decoration: BoxDecoration(gradient: LinearGradient(colors: [C.tileA, C.tileB], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                  padding: const EdgeInsets.fromLTRB(44, 26, 44, 24),
                  child: NetImage(w.logo, label: w.name, fit: BoxFit.contain, cacheWidth: 300),
                )
              else if (art.$2) ...[
                NetImage(art.$1, cacheWidth: 48, opacity: .55),
                Positioned(top: 0, bottom: 0, right: 0, child: AspectRatio(aspectRatio: 2 / 3, child: NetImage(art.$1, label: w.title, cacheWidth: 300))),
              ] else
                NetImage(art.$1, label: w.title, cacheWidth: 520),
              if (w.progress != null)
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x00000000), Color(0x99000000)], stops: [0, .6, 1]))),
              if (w.badge.isNotEmpty)
                Positioned(
                  left: 9,
                  top: 9,
                  right: w.star ? 40 : 9,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xD9080B12), borderRadius: BorderRadius.circular(12)),
                      child: Text(w.badge, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                    ),
                  ),
                ),
              if (w.live)
                Positioned(
                  right: 9,
                  top: 9,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: C.danger, borderRadius: BorderRadius.circular(12)),
                    child: const Text('En cours', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              if (w.star) const Positioned(right: 10, top: 10, child: Icon(Icons.star_rounded, size: 19, color: Color(0xFFFBBF24))),
              if (w.progress != null)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 10,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(value: w.progress, minHeight: 3.5, color: Colors.white, backgroundColor: Colors.white30),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Flexible(child: Text(w.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w700))),
        if (w.below != null)
          Expanded(child: Padding(padding: const EdgeInsets.only(top: 3), child: Align(alignment: Alignment.topLeft, child: w.below)))
        else
          Flexible(child: Text(w.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.3, color: _note))),
      ]),
    );
  }
}
