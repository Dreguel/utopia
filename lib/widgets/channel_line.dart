import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/epg_cache.dart';
import '../core/look.dart';
import '../core/models.dart';
import '../core/native.dart';
import '../core/shelves.dart';
import '../core/theme.dart';
import 'common.dart';

/// Hauteur d'une ligne (texte agrandi compris).
double channelLine(BuildContext context) => math.max(76, 34 + MediaQuery.textScalerOf(context).scale(37));

/// Une chaîne sur une ligne : logo, nom, programme en cours. Les autres qualités se déplient à droite
/// quand la télécommande est dessus (→ pour y aller), ou en touchant « FHD ▾ » au doigt.
class ChannelLine extends StatefulWidget {
  final LiveChannel channel;
  final String name;
  final bool fav, autofocus;
  final List<LiveChannel> variants;
  final ValueChanged<LiveChannel> onVariant;
  final VoidCallback onTap, onLongPress;
  final VoidCallback? onFocus;
  const ChannelLine({super.key, required this.channel, required this.name, required this.variants, required this.onVariant, required this.onTap, required this.onLongPress, this.onFocus, this.fav = false, this.autofocus = false});

  @override
  State<ChannelLine> createState() => _ChannelLineState();
}

class _ChannelLineState extends State<ChannelLine> {
  final _line = FocusNode(debugLabel: 'chaine');
  // (hors du parcours normal : ↑ et ↓ vont toujours de chaîne en chaîne)
  final _nodes = List.generate(6, (i) => FocusNode(debugLabel: 'qualite-$i', skipTraversal: true));
  bool _on = false, _open = false;

  @override
  void dispose() {
    _line.dispose();
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  bool get _many => widget.variants.length > 1;

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey, n = widget.variants.length.clamp(0, 6), i = _nodes.indexWhere((x) => x.hasPrimaryFocus);
    if (i < 0) {
      if (k == LogicalKeyboardKey.arrowRight && _many && e is KeyDownEvent && _nodes[1].context != null) {
        _nodes[1].requestFocus(); // la première est déjà celle que lance la chaîne
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      (i == 0 ? _line : _nodes[i - 1]).requestFocus();
    } else if (k == LogicalKeyboardKey.arrowRight) {
      if (i < n - 1) {
        _nodes[i + 1].requestFocus();
      } else if (e is KeyDownEvent) {
        _line.focusInDirection(TraversalDirection.right);
      }
    } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      if (!_line.focusInDirection(k == LogicalKeyboardKey.arrowUp ? TraversalDirection.up : TraversalDirection.down)) _line.requestFocus();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _pill(String t, bool strong, {FocusNode? node, required VoidCallback onTap, IconData? icon}) => Pressable(
        focusNode: node,
        onTap: onTap,
        builder: (f) => Container(
          height: 34,
          margin: const EdgeInsets.only(left: 7),
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(color: f ? C.button : Colors.white.withValues(alpha: strong ? .2 : .09), borderRadius: BorderRadius.circular(17)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(t, style: TextStyle(fontSize: 13.5, height: 1.1, fontWeight: FontWeight.w800, color: f ? C.buttonText : Colors.white, shadows: f ? const [] : null)),
            if (icon != null) Icon(icon, size: 18, color: f ? C.buttonText : Colors.white),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final w = widget, wide = isWide(context), remote = Native.isTv || wide && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final names = _many ? LiveShelves.shortQualities(w.variants.take(6).toList()) : const <String>[];
    final pills = [for (final (i, n) in names.indexed) _pill(n, i == 0, node: _nodes[i], onTap: () => w.onVariant(w.variants[i]))];
    final unfolded = remote ? _on : _open;
    final line = Focusable(
      focusNode: _line,
      focusScale: 1.015,
      radius: 16,
      autofocus: w.autofocus,
      onTap: w.onTap,
      onLongPress: w.onLongPress,
      child: Container(
        height: channelLine(context),
        decoration: BoxDecoration(gradient: LinearGradient(colors: [C.rowA, C.rowB])),
        padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
        child: Row(children: [
          Container(
            width: wide ? 104 : 84,
            decoration: BoxDecoration(gradient: LinearGradient(colors: [C.tileA, C.tileB], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(11)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: NetImage(w.channel.logo, fit: BoxFit.contain, label: w.name, cacheWidth: 200),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: ValueListenableBuilder<List<EpgEntry>?>(
              valueListenable: EpgCache.I.listen(w.channel.id),
              builder: (_, epg, __) {
                final now = epg?.where((e) => e.isNow).firstOrNull;
                return Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(child: Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, height: 1.2))),
                    if (w.fav) const Padding(padding: EdgeInsets.only(left: 7), child: Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 17)),
                  ]),
                  const SizedBox(height: 3),
                  Text(now?.title ?? (epg == null ? ' ' : 'En direct'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFA7AEBB), fontSize: 13, height: 1.25)),
                  if (now != null) ...[
                    const SizedBox(height: 6),
                    ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: now.progress, minHeight: 3, color: C.accent2, backgroundColor: Colors.white12)),
                  ],
                ]);
              },
            ),
          ),
        ]),
      ),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _key,
      onFocusChange: (f) {
        if (f) w.onFocus?.call();
        if (_many && f != _on) setState(() => _on = f);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: line),
            if (_many)
              if (wide)
                AnimatedSize(duration: Look.cur.dur(170), curve: Curves.easeOutCubic, alignment: Alignment.centerLeft, child: Row(mainAxisSize: MainAxisSize.min, children: unfolded || !remote ? pills : const []))
              else
                _pill(names.first, false, icon: _open ? Icons.expand_less_rounded : Icons.expand_more_rounded, onTap: () => setState(() => _open = !_open)),
          ]),
          if (_many && !wide)
            AnimatedSize(
              duration: Look.cur.dur(190),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topRight,
              child: _open ? Padding(padding: const EdgeInsets.only(top: 8), child: SingleChildScrollView(scrollDirection: Axis.horizontal, reverse: true, child: Row(children: pills))) : const SizedBox(width: double.infinity),
            ),
        ]),
      ),
    );
  }
}
