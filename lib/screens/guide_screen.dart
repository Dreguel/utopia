import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/epg_cache.dart';
import '../core/launcher.dart';
import '../core/models.dart';
import '../core/reminders.dart';
import '../core/sports.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/panels.dart';

/// Guide TV : les chaînes en lignes, les heures en colonnes.
class GuideScreen extends StatefulWidget {
  /// Catégorie ouverte au départ (identifiants de la page Direct).
  final String category;
  const GuideScreen({super.key, this.category = '__all'});

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> with SingleTickerProviderStateMixin {
  static const _span = Duration(hours: 24), _rowH = 62.0, _headH = 30.0;

  late String category = widget.category;
  late List<LiveChannel> channels;
  late DateTime from = _floor(DateTime.now());

  // Décalage horizontal commun à toutes les lignes (en pixels depuis [from])
  late final AnimationController _x = AnimationController.unbounded(vsync: this);
  final _y = ScrollController();
  final _keys = FocusNode(debugLabel: 'guide');
  Timer? _minute;

  // Sélection : une ligne, et le moment regardé (on garde l'heure en changeant de chaîne)
  int row = 0;
  late DateTime at = DateTime.now();
  double _width = 600; // largeur visible de la grille
  bool _tv = true;

  double get _perMin => _tv ? 5.0 : 4.0;
  double get _nameW => _tv ? 190.0 : 96.0;
  double get _max => math.max(0, _span.inMinutes * _perMin - _width);

  static DateTime _floor(DateTime d) => DateTime(d.year, d.month, d.day, d.hour, d.minute < 30 ? 0 : 30);

  @override
  void initState() {
    super.initState();
    channels = _channels();
    Reminders.I.load();
    _minute = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      final f = _floor(DateTime.now());
      setState(() {
        // Une demi-heure passe : la grille glisse avec elle
        if (f != from) {
          _x.value = math.max(0, _x.value - f.difference(from).inMinutes * _perMin);
          from = f;
        }
        if (at.isBefore(DateTime.now())) at = DateTime.now();
      });
    });
  }

  @override
  void dispose() {
    _minute?.cancel();
    _x.dispose();
    _y.dispose();
    _keys.dispose();
    super.dispose();
  }

  List<LiveChannel> _channels() {
    final s = AppState.I;
    final l = switch (category) {
      '__all' => s.channels,
      '__fav' => s.channels.where((c) => s.isFav('live:${c.id}')).toList(),
      '__recent' => s.recentChannels.map((id) => s.channelById[id]).whereType<LiveChannel>().toList(),
      '__sport' => Sports.of(s),
      _ => s.channels.where((c) => c.categoryId == category).toList(),
    };
    return l.isEmpty && category != '__all' ? s.channels : l;
  }

  String get _title => switch (category) {
        '__all' => 'Toutes les chaînes',
        '__fav' => 'Favoris',
        '__recent' => 'Récentes',
        '__sport' => 'Sport',
        _ => AppState.I.liveCats.where((c) => c.id == category).firstOrNull?.name ?? 'Toutes les chaînes',
      };

  /// Programmes d'une chaîne, sans trou ni chevauchement.
  static List<EpgEntry> tidy(List<EpgEntry>? raw, DateTime from, DateTime to) {
    if (raw == null) return const [];
    final l = raw.where((e) => e.end.isAfter(from) && e.start.isBefore(to) && e.end.isAfter(e.start)).toList()..sort((a, b) => a.start.compareTo(b.start));
    final out = <EpgEntry>[];
    for (final e in l) {
      if (out.isNotEmpty && e.start.isBefore(out.last.end)) {
        if (!e.end.isAfter(out.last.end)) continue;
        out.add(EpgEntry(e.title, e.description, out.last.end, e.end));
      } else {
        out.add(e);
      }
    }
    return out;
  }

  List<EpgEntry> _of(int i) => tidy(EpgCache.day.peek(channels[i].id), from, from.add(_span));

  EpgEntry? get _current => channels.isEmpty ? null : _of(row).where((e) => !at.isBefore(e.start) && at.isBefore(e.end)).firstOrNull;

  void _show() {
    // Horizontal : le programme choisi entre dans l'écran, l'heure actuelle reste collée à gauche
    final e = _current;
    final s = (e == null || e.start.isBefore(from) ? at : e.start).difference(from).inMinutes * _perMin;
    var x = _x.value;
    if (s < x + 8) x = s - 8;
    if (s > x + _width - 160) x = s - _width + math.max(160, math.min(_width * .7, (e?.end.difference(e.start).inMinutes ?? 30) * _perMin));
    x = x.clamp(0, _max);
    if ((x - _x.value).abs() > 1) _x.animateTo(x, duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
    if (_y.hasClients) {
      final top = row * _rowH, v = _y.position;
      if (top < v.pixels) _y.jumpTo(top);
      if (top + _rowH > v.pixels + v.viewportDimension) _y.jumpTo(math.min(top + _rowH - v.viewportDimension, v.maxScrollExtent));
    }
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || channels.isEmpty) return KeyEventResult.ignored;
    final now = DateTime.now(), cur = _current;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        if (row < channels.length - 1) row++;
      case LogicalKeyboardKey.arrowUp:
        if (row == 0) return KeyEventResult.ignored; // le bouton de catégorie, au-dessus
        row--;
      case LogicalKeyboardKey.pageDown || LogicalKeyboardKey.channelDown:
        row = math.min(channels.length - 1, row + 6);
      case LogicalKeyboardKey.pageUp || LogicalKeyboardKey.channelUp:
        row = math.max(0, row - 6);
      case LogicalKeyboardKey.arrowRight:
        final next = cur?.end ?? at.add(const Duration(minutes: 30));
        if (next.isBefore(from.add(_span - const Duration(minutes: 10)))) at = next;
      case LogicalKeyboardKey.arrowLeft:
        final before = cur == null ? at.subtract(const Duration(minutes: 30)) : cur.start.subtract(const Duration(minutes: 1));
        at = before.isBefore(now) ? now : before;
      case LogicalKeyboardKey.select || LogicalKeyboardKey.enter || LogicalKeyboardKey.gameButtonA:
        if (e is KeyRepeatEvent) return KeyEventResult.handled;
        _open(row, cur);
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
    // Un programme déjà commencé se lit à l'heure actuelle
    if (at.isBefore(now)) at = now;
    setState(() {});
    _show();
    return KeyEventResult.handled;
  }

  void _open(int i, EpgEntry? e) {
    final c = channels[i], now = DateTime.now();
    if (e == null || !e.start.isAfter(now)) {
      Launcher.playChannels(context, channels, i);
      return;
    }
    final set = Reminders.I.has(c.id, e.start);
    showPanel(context, title: e.title, subtitle: '${c.name} · ${Reminders.when(e.start)}', sections: [
      PanelSection('', [
        PanelOption(
          label: set ? 'Enlever le rappel' : 'Me le rappeler',
          sublabel: set ? '' : 'Un bandeau apparaît une minute avant',
          icon: set ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
          onTap: () async {
            final on = await Reminders.I.toggle(c, e);
            if (mounted) showToast(context, on ? 'Rappel posé pour ${Reminders.when(e.start)}' : 'Rappel enlevé', icon: Icons.notifications_rounded);
          },
        ),
        PanelOption(label: 'Regarder la chaîne maintenant', icon: Icons.play_arrow_rounded, onTap: () => Launcher.playChannels(context, channels, i)),
      ]),
    ]);
  }

  Future<void> _pickCategory() async {
    final s = AppState.I, used = s.channels.map((c) => c.categoryId).toSet();
    final pick = await pickFromList(context, title: 'Guide TV', selected: category, items: [
      const MapEntry('__all', 'Toutes les chaînes'),
      if (s.favorites.any((f) => f.startsWith('live:'))) const MapEntry('__fav', 'Favoris'),
      if (s.recentChannels.isNotEmpty) const MapEntry('__recent', 'Récentes'),
      if (Sports.of(s).isNotEmpty) const MapEntry('__sport', 'Sport'),
      for (final c in s.liveCats)
        if (used.contains(c.id)) MapEntry(c.id, c.name),
    ], counts: const {});
    if (pick == null || !mounted) return;
    setState(() {
      category = pick;
      channels = _channels();
      row = 0;
      at = DateTime.now();
    });
    _x.value = 0;
    if (_y.hasClients) _y.jumpTo(0);
    _keys.requestFocus();
  }

  void _fling(DragEndDetails d) {
    final v = -(d.primaryVelocity ?? 0);
    if (v.abs() < 60) return;
    _x.animateWith(ClampingScrollSimulation(position: _x.value, velocity: v)).whenComplete(() {
      if (mounted) _x.value = _x.value.clamp(0, _max);
    });
  }

  @override
  Widget build(BuildContext context) {
    _tv = isWide(context);
    final cur = _current, now = DateTime.now(), side = _tv ? 28.0 : 12.0;
    return Scaffold(
      backgroundColor: C.scaffold,
      appBar: _tv ? null : AppBar(backgroundColor: C.scaffold, title: const Text('Guide TV')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(side, _tv ? 20 : 2, side, 8),
              child: Row(children: [
                if (_tv) const Text('Guide TV', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.4)),
                if (_tv) const SizedBox(width: 18),
                Flexible(child: CategoryButton(label: _title, onTap: _pickCategory)),
              ]),
            ),
            // Le programme choisi, en grand
            SizedBox(
              height: _tv ? 92 : 78,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: side),
                child: channels.isEmpty
                    ? null
                    : ListenableBuilder(
                        listenable: EpgCache.day.listen(channels[row].id),
                        builder: (_, __) {
                          final e = _current;
                          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e?.title ?? channels[row].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: _tv ? 21 : 17, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text(e == null ? 'Pas de programme connu' : '${fmtHour(e.start)} – ${fmtHour(e.end)}  ·  ${channels[row].name}',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.accent2, fontSize: 13, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 3),
                            if ((e?.description ?? '').isNotEmpty)
                              Expanded(child: Text(e!.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted, fontSize: 13, height: 1.3))),
                          ]);
                        },
                      ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                _width = box.maxWidth - _nameW;
                return Focus(
                  focusNode: _keys,
                  autofocus: true,
                  onKeyEvent: _onKey,
                  onFocusChange: (_) => setState(() {}),
                  child: GestureDetector(
                    onHorizontalDragDown: (_) => _x.stop(),
                    onHorizontalDragUpdate: (d) => _x.value = (_x.value - d.delta.dx).clamp(0, _max),
                    onHorizontalDragEnd: _fling,
                    child: ListenableBuilder(
                      listenable: Reminders.I,
                      builder: (_, __) => Column(children: [
                        SizedBox(height: _headH, child: Row(children: [SizedBox(width: _nameW), Expanded(child: ClipRect(child: AnimatedBuilder(animation: _x, builder: (_, __) => _Hours(from: from, x: _x.value, perMin: _perMin, span: _span))))])),
                        Expanded(
                          child: ListView.builder(
                            controller: _y,
                            itemExtent: _rowH,
                            itemCount: channels.length,
                            itemBuilder: (_, i) => _GuideRow(
                              key: ValueKey(channels[i].id),
                              channel: channels[i],
                              nameWidth: _nameW,
                              from: from,
                              to: from.add(_span),
                              now: now,
                              perMin: _perMin,
                              x: _x,
                              // (au doigt, rien n'est « choisi » d'avance)
                              selected: i == row && _keys.hasFocus && _tv ? cur : null,
                              active: i == row && _keys.hasFocus && _tv,
                              onName: () => Launcher.playChannels(context, channels, i),
                              onTap: (e) {
                                setState(() {
                                  row = i;
                                  at = e.start.isBefore(DateTime.now()) ? DateTime.now() : e.start;
                                });
                                _open(i, e);
                              },
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hours extends StatelessWidget {
  final DateTime from;
  final double x, perMin;
  final Duration span;
  const _Hours({required this.from, required this.x, required this.perMin, required this.span});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        final step = 30 * perMin, first = (x / step).floor(), last = math.min(span.inMinutes ~/ 30, ((x + box.maxWidth) / step).ceil());
        return Stack(clipBehavior: Clip.hardEdge, children: [
          for (var i = first; i < last; i++)
            Positioned(
              left: i * step - x + 6,
              top: 4,
              child: Text(fmtHour(from.add(Duration(minutes: 30 * i))), style: TextStyle(color: C.muted, fontSize: 13, fontWeight: FontWeight.w700)),
            ),
        ]);
      });
}

class _GuideRow extends StatelessWidget {
  final LiveChannel channel;
  final double nameWidth, perMin;
  final DateTime from, to, now;
  final AnimationController x;
  final EpgEntry? selected;
  final bool active;
  final VoidCallback onName;
  final ValueChanged<EpgEntry> onTap;

  const _GuideRow({
    super.key,
    required this.channel,
    required this.nameWidth,
    required this.from,
    required this.to,
    required this.now,
    required this.perMin,
    required this.x,
    required this.selected,
    required this.active,
    required this.onName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      GestureDetector(
        onTap: onName,
        child: Container(
          width: nameWidth,
          padding: const EdgeInsets.fromLTRB(10, 3, 8, 3),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: active ? C.surface2 : C.surface, borderRadius: BorderRadius.circular(8)),
            child: nameWidth < 120
                ? Center(child: NetImage(channel.logo, fit: BoxFit.contain, label: channel.name, cacheWidth: 160))
                : Row(children: [
                    SizedBox(width: 46, child: NetImage(channel.logo, fit: BoxFit.contain, label: channel.name, cacheWidth: 120)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(channel.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.15, fontWeight: FontWeight.w700))),
                  ]),
          ),
        ),
      ),
      Expanded(
        child: ClipRect(
          child: ValueListenableBuilder<List<EpgEntry>?>(
            valueListenable: EpgCache.day.listen(channel.id),
            builder: (context, raw, _) {
              final l = _GuideScreenState.tidy(raw, from, to);
              return LayoutBuilder(
                builder: (_, box) => AnimatedBuilder(
                  animation: x,
                  builder: (_, __) {
                    final off = x.value;
                    if (l.isEmpty) {
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(2, 3, 2, 3),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(color: active ? C.surface2 : C.surface.withValues(alpha: .5), borderRadius: BorderRadius.circular(8), border: active ? Border.all(color: Colors.white, width: 2) : null),
                          child: Text(raw == null ? '' : 'Pas de programme pour cette chaîne', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted, fontSize: 12.5)),
                        ),
                      );
                    }
                    return Stack(clipBehavior: Clip.hardEdge, children: [
                      for (final e in l)
                        if (_left(e) - off < box.maxWidth && _right(e) - off > 0)
                          Positioned(
                            left: math.max(0, _left(e) - off),
                            width: math.max(6, _right(e) - off - math.max(0, _left(e) - off)),
                            top: 0,
                            bottom: 0,
                            child: _cell(e, identical(e, selected) || selected != null && selected!.start == e.start && active),
                          ),
                      // L'heure qu'il est
                      if (now.difference(from).inSeconds / 60 * perMin >= off)
                        Positioned(left: now.difference(from).inSeconds / 60 * perMin - off, top: 0, bottom: 0, child: IgnorePointer(child: Container(width: 2, color: C.danger))),
                    ]);
                  },
                ),
              );
            },
          ),
        ),
      ),
    ]);
  }

  double _left(EpgEntry e) => e.start.isBefore(from) ? 0 : e.start.difference(from).inSeconds / 60 * perMin;
  double _right(EpgEntry e) => (e.end.isAfter(to) ? to : e.end).difference(from).inSeconds / 60 * perMin;

  Widget _cell(EpgEntry e, bool on) {
    final live = !now.isBefore(e.start) && now.isBefore(e.end);
    return GestureDetector(
      onTap: () => onTap(e),
      child: Container(
        margin: const EdgeInsets.fromLTRB(2, 3, 2, 3),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: on ? Colors.white : live ? C.accent.withValues(alpha: .28) : C.surface2,
          borderRadius: BorderRadius.circular(8),
        ),
        child: LayoutBuilder(
          builder: (_, b) => b.maxWidth < 26
              ? const SizedBox()
              : Row(children: [
                  if (Reminders.I.has(channel.id, e.start) && b.maxWidth > 60)
                    Padding(padding: const EdgeInsets.only(right: 6), child: Icon(Icons.notifications_active_rounded, size: 15, color: on ? Colors.black : C.accent2)),
                  Expanded(
                    child: Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.15, fontWeight: FontWeight.w700, color: on ? Colors.black : null)),
                  ),
                ]),
        ),
      ),
    );
  }
}
