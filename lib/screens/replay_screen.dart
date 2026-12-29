import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/models.dart';
import '../core/shelves.dart';
import '../core/theme.dart';
import '../player/player_screen.dart';
import '../widgets/chips.dart';
import '../widgets/common.dart';
import '../widgets/tv_tile.dart';
import '../widgets/volet.dart';
import '../widgets/zones.dart';
import 'shell.dart';

const _days = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const _months = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

String _dayLabel(DateTime d) {
  final today = DateTime.now();
  final t = DateTime(today.year, today.month, today.day);
  // (en UTC : un jour de changement d'heure dure 23 h, « Hier » devenait « Aujourd'hui »)
  final diff = DateTime.utc(t.year, t.month, t.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  if (diff == 0) return "Aujourd'hui";
  if (diff == 1) return 'Hier';
  final name = _days[d.weekday - 1];
  return '${name[0].toUpperCase()}${name.substring(1)} ${d.day} ${_months[d.month - 1]}';
}

/// Replay : les programmes déjà diffusés des chaînes qui le proposent.
class ReplayScreen extends StatefulWidget {
  const ReplayScreen({super.key});

  @override
  State<ReplayScreen> createState() => _ReplayScreenState();
}

class _ReplayScreenState extends State<ReplayScreen> {
  int? selected;
  int day = 0; // 0 = aujourd'hui, 1 = hier…
  final _zones = GlobalKey<ZonesState>();

  @override
  void initState() {
    super.initState();
    Shell.volet = _volet;
  }

  @override
  void dispose() {
    if (Shell.volet == _volet) Shell.volet = null;
    super.dispose();
  }

  VoletSource _volet() {
    final l = _channels();
    return VoletSource(
      title: 'Chaînes en replay',
      selected: '${selected ?? l.firstOrNull?.$2.id}',
      items: [for (final (n, c) in l) VoletItem('${c.id}', n)],
      onPick: (id) => _open(int.parse(id)),
    );
  }

  String _key = '';
  List<(String, LiveChannel)> _chans = const [];

  /// Chaînes avec replay, une fois chacune : les tiennes, puis les généralistes, puis les autres.
  List<(String, LiveChannel)> _channels() {
    final s = AppState.I, shelves = LiveShelves.all(), key = '${s.catalogVersion}|${LiveShelves.ready}|${s.favorites.length}|${s.recentChannels}';
    if (key == _key) return _chans;
    _key = key;
    final seen = <int>{}, out = <(String, LiveChannel)>[];
    void add(ChannelGroup g) {
      final c = g.all.where((c) => c.hasArchive).firstOrNull;
      if (c != null && seen.add(c.id)) out.add((g.name, c));
    }

    [for (final c in s.channels) if (s.isFav('live:${c.id}')) LiveShelves.groupOf(c)].forEach(add);
    for (final id in s.recentChannels) {
      final c = s.channelById[id];
      if (c != null) add(LiveShelves.groupOf(c));
    }
    for (final x in shelves) {
      x.channels.forEach(add);
    }
    return _chans = out;
  }

  Future<void> _all(List<(String, LiveChannel)> l, int now) async {
    final pick = await pickFromList(context, title: 'Toutes les chaînes', selected: '$now', items: [for (final (n, c) in l) MapEntry('${c.id}', n)]);
    if (pick != null && mounted) _open(int.parse(pick));
  }

  void _open(int id) {
    setState(() {
      selected = id;
      day = 0;
    });
    _zones.currentState?.forget();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: AppState.I, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final l = _channels(), wide = isWide(context);
    if (l.isEmpty) {
      return LiveShelves.all().isEmpty && AppState.I.channels.isNotEmpty
          ? const Center(child: CircularProgressIndicator())
          : const EmptyState(Icons.history_toggle_off_rounded, "Ton abonnement ne propose pas de replay (aucune chaîne n'a d'archive).");
    }
    final cur = l.where((e) => e.$2.id == selected).firstOrNull ?? l.first;
    final near = l.take(wide ? 5 : 14).toList();
    if (!near.contains(cur)) near.insert(0, cur);
    final maxDays = cur.$2.archiveDays > 0 ? cur.$2.archiveDays.clamp(1, 14) : 7, now = DateTime.now();
    return Zones(
      key: _zones,
      onTop: wide ? Shell.toMenu : null,
      bars: [
        ChipRow(
          selected: '${cur.$2.id}',
          autofocus: wide,
          onTap: (id) => id.isNotEmpty ? _open(int.parse(id)) : wide ? Shell.openVolet() : _all(l, cur.$2.id),
          items: [
            if (wide) const ChipItem('', 'Chaînes', Icons.menu_rounded),
            for (final (n, c) in near) ChipItem('${c.id}', n),
            if (!wide && l.length > near.length) const ChipItem('', 'Toutes les chaînes', Icons.menu_rounded),
          ],
        ),
        ChipRow(
          selected: '$day',
          onTap: (d) {
            setState(() => day = int.parse(d));
            _zones.currentState?.forget();
          },
          items: [for (var d = 0; d <= maxDays; d++) ChipItem('$d', _dayLabel(DateTime(now.year, now.month, now.day - d)))],
        ),
      ],
      body: _Programs(key: ValueKey(cur.$2.id), channel: cur.$2, name: cur.$1, day: day),
    );
  }
}

/// Programmes d'une chaîne pour un jour.
class _Programs extends StatefulWidget {
  final LiveChannel channel;
  final String name;
  final int day;
  const _Programs({super.key, required this.channel, required this.name, required this.day});

  @override
  State<_Programs> createState() => _ProgramsState();
}

class _ProgramsState extends State<_Programs> {
  static final Map<String, (DateTime, List<EpgEntry>)> _cache = {};
  List<EpgEntry>? list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.channel.id, key = '${AppState.I.current?.id}|$id';
    final c = _cache[key];
    // Gardé 15 minutes (les programmes du jour s'ajoutent au fil de la journée)
    if (c != null && DateTime.now().difference(c.$1) < const Duration(minutes: 15)) {
      list = c.$2;
      return;
    }
    final api = AppState.I.api;
    final l = api == null ? <EpgEntry>[] : await api.archiveEpg(id);
    if (l.isNotEmpty) _cache[key] = (DateTime.now(), l); // vide = souvent le réseau : on redemandera
    if (mounted) setState(() => list = l);
  }

  void _play(EpgEntry e) {
    final api = AppState.I.api;
    if (api == null) return;
    final c = widget.channel;
    PlayerScreen.open(context, [
      PlayItem(
        kind: MediaKind.movie,
        key: 'replay:${c.id}:${e.start.millisecondsSinceEpoch}',
        title: e.title.isEmpty ? widget.name : e.title,
        subtitle: '${widget.name} · ${_dayLabel(e.start)} ${fmtHour(e.start)}',
        image: c.logo,
        urls: api.replayUrls(c.id, e),
        meta: const {'type': 'replay'},
      ),
    ], 0);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now(), day = widget.day;
    final dayStart = DateTime(now.year, now.month, now.day - day), dayEnd = DateTime(now.year, now.month, now.day - day + 1);
    final items = (list ?? [])
        .where((e) => e.start.isBefore(now) && !e.start.isBefore(dayStart) && e.start.isBefore(dayEnd))
        .toList()
        .reversed
        .toList();
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) return const EmptyState(Icons.event_busy_rounded, 'Aucun programme en replay pour ce jour.');
    return LayoutBuilder(
      builder: (context, box) => GridView.builder(
        key: ValueKey('programmes-$day'),
        addAutomaticKeepAlives: false,
        cacheExtent: 260,
        padding: EdgeInsets.fromLTRB(pageSide(context), 10, pageSide(context), 32),
        gridDelegate: tileGrid(context, box),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final e = items[i], live = e.isNow, ok = e.archive || live;
          return TvTile(
            entry: e,
            logo: widget.channel.logo,
            name: widget.name,
            title: e.title.isEmpty ? 'Programme' : e.title,
            text: ok ? '${fmtHour(e.start)} · ${shortSpan(e.end.difference(e.start))}' : '${fmtHour(e.start)} · pas en replay',
            live: live,
            off: !ok,
            onTap: ok ? () => _play(e) : null,
          );
        },
      ),
    );
  }
}
