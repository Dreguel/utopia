import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/launcher.dart';
import '../core/models.dart';
import '../core/shelves.dart';
import '../core/sports.dart';
import '../core/theme.dart';
import '../widgets/chips.dart';
import '../widgets/common.dart';
import '../widgets/channel_line.dart';
import '../widgets/volet.dart';
import '../widgets/zones.dart';
import 'guide_screen.dart';
import 'matches_screen.dart';
import 'replay_screen.dart';
import 'shell.dart';

/// Direct : les chaînes en tuiles, avec ce qui passe maintenant. Une chaîne n'y est qu'une fois,
/// quelles que soient les qualités proposées par le serveur.
class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  String selected = ''; // vide = choisi à l'ouverture
  String pack = ''; // Sport : bouquet choisi (beIN Sports, Canal+…)
  final _scroll = ScrollController();
  final _zones = GlobalKey<ZonesState>();
  Timer? _minute;
  final _seen = ValueNotifier<LiveChannel?>(null); // chaîne sous la télécommande, détaillée à droite

  @override
  void initState() {
    super.initState();
    Shell.backHandler = _onBack;
    Shell.volet = _volet;
    // Programme en cours et barres d'avancement : à jour même si on reste sur la page
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) setState(() {});
    });
  }

  @override
  void dispose() {
    _minute?.cancel();
    if (Shell.backHandler == _onBack) Shell.backHandler = null;
    if (Shell.volet == _volet) Shell.volet = null;
    _scroll.dispose();
    _seen.dispose();
    super.dispose();
  }

  /// Retour dans un bouquet de Sport : on revient à tout le sport (au lieu du menu).
  bool _onBack() {
    if (!mounted || selected != 't:sport' || pack.isEmpty) return false;
    setState(() => pack = '');
    _top();
    return true;
  }

  /// Volet de gauche : tous les groupes de chaînes, et les bouquets de sport.
  VoletSource _volet() {
    final s = AppState.I, shelves = LiveShelves.all(), packs = Sports.packs(s);
    final sport = Sports.of(s).isNotEmpty, lands = [for (final x in shelves) if (x.id.startsWith('l:')) x];
    VoletItem of(LiveShelf x) => VoletItem(x.id, x.title, count: x.channels.length);
    return VoletSource(
      title: 'Chaînes',
      selected: pack.isEmpty ? selected : 'p:$pack',
      onPick: (id) {
        if (!id.startsWith('p:')) return unawaited(_select(id));
        setState(() {
          selected = 't:sport';
          pack = id.substring(2);
        });
        _top();
      },
      items: [
        if (_hasMine) const VoletItem('mine', 'Mes chaînes', icon: Icons.star_rounded),
        const VoletItem('guide', 'Guide TV', icon: Icons.calendar_view_day_rounded),
        if (sport) const VoletItem('matchs', 'Matchs', icon: Icons.sports_soccer_rounded),
        const VoletItem.title('Par thème'),
        for (final x in shelves)
          if (x.id.startsWith('t:')) of(x),
        if (sport && !shelves.any((x) => x.id == 't:sport')) const VoletItem('t:sport', 'Sport'),
        if (packs.length > 1) const VoletItem.title('Bouquets de sport'),
        if (packs.length > 1)
          for (final p in packs) VoletItem('p:${p.title}', p.title, count: LiveShelves.groupsOf(p.channels).length),
        if (lands.isNotEmpty) const VoletItem.title('Autres pays'),
        for (final x in lands) of(x),
      ],
    );
  }

  bool get _hasMine => AppState.I.recentChannels.isNotEmpty || AppState.I.favorites.any((f) => f.startsWith('live:'));

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _zones.currentState?.forget();
    // La télécommande arrive sur la première chaîne, pas sur une pastille disparue
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !isWide(context) || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (!(_zones.currentState?.enterBody() ?? false)) _zones.currentState?.go(1);
    });
  }

  /// Favorites d'abord, puis les dernières regardées.
  List<ChannelGroup> _mine() {
    final s = AppState.I;
    return LiveShelves.groupsOf([
      for (final c in s.channels)
        if (s.isFav('live:${c.id}')) c,
      ...s.recentChannels.map((id) => s.channelById[id]).whereType<LiveChannel>(),
    ]);
  }

  String _listKey = '';
  List<ChannelGroup> _list = const [];

  List<ChannelGroup> _channels(List<LiveShelf> shelves) {
    final s = AppState.I;
    final key = '$selected|$pack|${LiveShelves.ready}|${Sports.ready}|${selected == 'mine' ? '${s.favorites.length}${s.recentChannels}' : ''}';
    if (key == _listKey) return _list;
    _listKey = key;
    if (selected == 'mine') return _list = _mine();
    if (selected == 't:sport') {
      final p = pack.isEmpty ? Sports.of(s) : Sports.packs(s).where((p) => p.title == pack).firstOrNull?.channels ?? const <LiveChannel>[];
      return _list = LiveShelves.groupsOf([...p, if (pack.isEmpty) for (final g in shelves.where((x) => x.id == 't:sport').firstOrNull?.channels ?? const <ChannelGroup>[]) g.main]);
    }
    return _list = shelves.where((x) => x.id == selected).firstOrNull?.channels ?? const [];
  }

  Future<void> _select(String id) async {
    final Widget? page = switch (id) {
      'guide' => GuideScreen(category: selected),
      'matchs' => const MatchesScreen(),
      'replay' => Scaffold(appBar: AppBar(title: const Text('Replay'), backgroundColor: C.scaffold), body: const ReplayScreen()),
      _ => null,
    };
    if (page != null) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
      return;
    }
    if (id == 'pays') {
      final lands = [for (final x in LiveShelves.all()) if (x.id.startsWith('l:')) x];
      final pick = await pickFromList(context, title: 'Chaînes d’autres pays', selected: selected, items: [for (final x in lands) MapEntry(x.id, x.title)], counts: {for (final x in lands) x.id: x.channels.length});
      if (pick == null || !mounted) return;
      id = pick;
    }
    setState(() {
      selected = id;
      pack = '';
    });
    _top();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final s = AppState.I, shelves = LiveShelves.all(), wide = isWide(context);
          final sport = Sports.of(s).isNotEmpty;
          final mine = _hasMine;
          final ids = {for (final x in shelves) x.id, if (mine) 'mine', if (sport) 't:sport'};
          if (!ids.contains(selected) && (shelves.isNotEmpty || s.channels.isEmpty)) selected = mine ? 'mine' : shelves.firstOrNull?.id ?? '';
          if (shelves.isEmpty && s.channels.isNotEmpty) return const Center(child: CircularProgressIndicator());

          final list = _channels(shelves);
          final mains = [for (final g in list) g.main];
          final lands = [for (final x in shelves) if (x.id.startsWith('l:')) x];
          // Un ou deux pays : leur nom directement ; plus : le Portugal et une liste
          final shown = lands.length <= 2 ? lands : [for (final x in lands) if (x.title == 'Portugal' || x.id == selected) x];
          final packs = selected == 't:sport' ? Sports.packs(s) : const <SportPack>[];
          return Zones(
            key: _zones,
            onTop: wide ? Shell.toMenu : null,
            bars: [
              PageTitle(wide ? 'Direct' : '', note: '${list.length} chaîne${list.length > 1 ? 's' : ''}', tools: [
                FoldButton(icon: Icons.calendar_view_day_rounded, label: 'Guide TV', onTap: () => _select('guide')),
                if (sport) FoldButton(icon: Icons.sports_soccer_rounded, label: 'Matchs', onTap: () => _select('matchs')),
                if (!wide) FoldButton(icon: Icons.history_rounded, label: 'Replay', onTap: () => _select('replay')),
              ]),
              ChipRow(
                selected: selected,
                onTap: _select,
                autofocus: wide && list.isEmpty,
                items: [
                  if (mine) const ChipItem('mine', 'Mes chaînes') else if (shelves.isNotEmpty) ChipItem(shelves.first.id, shelves.first.title),
                  for (final x in shelves)
                    if ((mine || x != shelves.first) && !x.id.startsWith('l:') && !(x.id == 't:autres' && shelves.length > 1)) ChipItem(x.id, x.title),
                  if (sport && !shelves.any((x) => x.id == 't:sport')) const ChipItem('t:sport', 'Sport'),
                  for (final x in shown)
                    if (mine || x != shelves.first) ChipItem(x.id, x.title),
                  if (shown.length < lands.length) const ChipItem('pays', 'Autres pays', Icons.public_rounded),
                  for (final x in shelves)
                    if (x.id == 't:autres' && shelves.length > 1) ChipItem(x.id, x.title),
                ],
              ),
              if (packs.length > 1)
                ChipRow(
                  selected: pack,
                  onTap: (p) {
                    setState(() => pack = p);
                    _top();
                  },
                  items: [const ChipItem('', 'Tout le sport'), for (final p in packs) ChipItem(p.title, p.title)],
                ),
            ],
            body: list.isEmpty
                ? const EmptyState(Icons.live_tv_outlined, 'Aucune chaîne ici.')
                : LayoutBuilder(builder: (context, box) {
                    final side = pageSide(context), panel = wide && box.maxWidth >= 800;
                    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(
                        child: ListView.builder(
                          key: ValueKey('chaines-$selected-$pack'),
                          addAutomaticKeepAlives: false,
                          controller: _scroll,
                          itemExtent: wide ? channelLine(context) + 14 : null,
                          padding: EdgeInsets.fromLTRB(side, 6, panel ? 18 : side, 32),
                          itemCount: list.length,
                          itemBuilder: (_, i) => ChannelLine(
                            key: ValueKey('chaine-${list[i].main.id}'),
                            channel: list[i].main,
                            name: list[i].name,
                            variants: list[i].all,
                            // Une autre qualité, pour cette fois ; OK sur la chaîne lance toujours la Full HD
                            onVariant: (c) => Launcher.playChannels(context, [...mains]..[i] = c, i),
                            fav: list[i].all.any((c) => s.isFav('live:${c.id}')),
                            autofocus: wide && i == 0,
                            onFocus: () => _seen.value = list[i].main,
                            onTap: () => Launcher.playChannels(context, mains, i),
                            onLongPress: () => Menus.channel(context, mains, i),
                          ),
                        ),
                      ),
                      if (panel) SizedBox(width: 270, child: _InfoPanel(channel: _seen, first: list.first.main)),
                    ]);
                  }),
          );
        },
      );
}

/// Ce qui passe sur la chaîne choisie, et la suite.
class _InfoPanel extends StatefulWidget {
  final ValueListenable<LiveChannel?> channel;
  final LiveChannel first;
  const _InfoPanel({required this.channel, required this.first});

  @override
  State<_InfoPanel> createState() => _InfoPanelState();
}

class _InfoPanelState extends State<_InfoPanel> {
  List<EpgEntry> epg = [];
  bool loading = false;
  Timer? _debounce;
  LiveChannel get _c => widget.channel.value ?? widget.first;

  @override
  void initState() {
    super.initState();
    widget.channel.addListener(_changed);
    _load();
  }

  @override
  void didUpdateWidget(_InfoPanel old) {
    super.didUpdateWidget(old);
    if (widget.channel.value == null && old.first.id != widget.first.id) _load();
  }

  @override
  void dispose() {
    widget.channel.removeListener(_changed);
    _debounce?.cancel();
    super.dispose();
  }

  // (la sélection peut arriver pendant que la page se construit)
  void _changed() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(_load);
      });

  void _load() {
    epg = [];
    loading = true;
    final c = _c;
    _debounce?.cancel();
    // On attend que la télécommande s'arrête sur une chaîne avant de demander le programme
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      final list = await AppState.I.api?.shortEpg(c.id, limit: 6).catchError((_) => <EpgEntry>[]) ?? <EpgEntry>[];
      if (mounted && _c.id == c.id) {
        setState(() {
          epg = list;
          loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _c, now = epg.where((e) => e.isNow).firstOrNull, next = [for (final e in epg) if (e.start.isAfter(DateTime.now())) e].take(4);
    const note = Color(0xFFA7AEBB);
    return Container(
      margin: const EdgeInsets.fromLTRB(0, 11, 24, 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(18)),
      child: ListView(padding: EdgeInsets.zero, children: [
        Container(
          height: 92,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(gradient: LinearGradient(colors: [C.tileA, C.tileB], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(12)),
          child: NetImage(c.logo, fit: BoxFit.contain, label: LiveShelves.cleanName(c.name), cacheWidth: 300),
        ),
        const SizedBox(height: 14),
        Text(LiveShelves.cleanName(c.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: -.3)),
        const SizedBox(height: 8),
        if (loading) const LinearProgressIndicator(minHeight: 2) else if (now == null && next.isEmpty) const Text('Pas de programme pour cette chaîne.', style: TextStyle(color: note, fontSize: 13)),
        if (now != null) ...[
          Text(now.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.25)),
          const SizedBox(height: 6),
          Text('${fmtHour(now.start)} – ${fmtHour(now.end)}', style: const TextStyle(color: note, fontSize: 12.5)),
          const SizedBox(height: 7),
          ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: now.progress, minHeight: 3, color: C.accent2, backgroundColor: Colors.white12)),
          if (now.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 9), child: Text(now.description, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: note, fontSize: 13, height: 1.35))),
        ],
        if (next.isNotEmpty) ...[
          const SizedBox(height: 18),
          const Text('Ensuite', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          for (final e in next)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 48, child: Text(fmtHour(e.start), style: const TextStyle(color: note, fontSize: 12.5))),
                Expanded(child: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
              ]),
            ),
        ],
      ]),
    );
  }
}
