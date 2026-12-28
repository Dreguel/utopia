import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/epg_cache.dart';
import '../core/launcher.dart';
import '../core/models.dart';
import '../core/sports.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'guide_screen.dart';
import 'matches_screen.dart';
import 'shell.dart';

class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  String selected = '__all';
  // Chaîne survolée : seul le panneau de droite se met à jour (pas toute la liste)
  final _focused = ValueNotifier<LiveChannel?>(null);
  final _scroll = ScrollController();

  // Listes mémorisées : recalculées seulement si la catégorie, le filtre ou le catalogue changent
  String _catsKey = '', _listKey = '';
  List<MapEntry<String, String>> _cats = [];
  List<LiveChannel> _list = [];

  // Sport : paquet ouvert (beIN Sports, Canal+…) ; null = liste des paquets
  String? _pack, _lastPack;

  @override
  void initState() {
    super.initState();
    final s = AppState.I;
    if (s.favorites.any((f) => f.startsWith('live:'))) {
      selected = '__fav';
    }
    Shell.backHandler = _onBack;
    // Programme en cours et barres d'avancement : à jour même si on reste sur la page
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) setState(() {});
    });
  }

  Timer? _minute;

  /// Retour dans un paquet de Sport : on revient à la liste des paquets (au lieu du menu).
  bool _onBack() {
    if (!mounted || selected != '__sport' || _pack == null) return false;
    _openPack(null);
    return true;
  }

  void _openPack(String? pack) {
    setState(() {
      if (pack != null) _lastPack = pack;
      _pack = pack;
      _listKey = '';
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    // Le focus va sur la 1re chaîne du paquet, ou revient sur le paquet qu'on vient de quitter
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && isWide(context)) Focusable.preferred?.requestFocus();
    });
  }

  @override
  void dispose() {
    _minute?.cancel();
    if (Shell.backHandler == _onBack) Shell.backHandler = null;
    _focused.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<MapEntry<String, String>> _categories() {
    final s = AppState.I;
    final sport = Sports.of(s).isNotEmpty;
    final key = '${s.catalogVersion}|${Sports.ready}';
    if (key == _catsKey) return _cats;
    _catsKey = key;
    final used = s.channels.map((c) => c.categoryId).toSet();
    return _cats = [
      const MapEntry('__guide', 'Guide TV'),
      if (sport) const MapEntry('__matchs', 'Matchs du jour'),
      const MapEntry('__all', 'Toutes les chaînes'),
      const MapEntry('__fav', 'Favoris'),
      const MapEntry('__recent', 'Récentes'),
      if (sport) const MapEntry('__sport', 'Sport'),
      for (final c in s.liveCats)
        if (used.contains(c.id)) MapEntry(c.id, c.name),
    ];
  }

  String filter = '';

  List<LiveChannel> _channels() {
    final s = AppState.I;
    final key = '$selected|$_pack|$filter|${s.catalogVersion}|${s.favorites.length}|${Sports.ready}|${selected == '__recent' ? s.recentChannels.join(',') : ''}';
    if (key == _listKey) return _list;
    _listKey = key;
    final all = _channelsFor();
    if (filter.isEmpty) return _list = all;
    final f = fold(filter);
    return _list = all.where((c) => fold(c.name).contains(f)).toList();
  }

  List<LiveChannel> _channelsFor() {
    final s = AppState.I;
    switch (selected) {
      case '__all':
        return s.channels;
      case '__fav':
        return s.channels.where((c) => s.isFav('live:${c.id}')).toList();
      case '__recent':
        return s.recentChannels.map((id) => s.channelById[id]).whereType<LiveChannel>().toList();
      case '__sport':
        if (_pack != null) {
          return Sports.packs(s).where((p) => p.title == _pack).firstOrNull?.channels ?? const [];
        }
        return Sports.of(s);
      default:
        return s.channels.where((c) => c.categoryId == selected).toList();
    }
  }

  void _onFocusChannel(LiveChannel c) {
    if (_focused.value?.id != c.id) _focused.value = c;
  }

  void _select(String id) {
    if (id == '__guide') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => GuideScreen(category: selected)));
      return;
    }
    if (id == '__matchs') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MatchesScreen()));
      return;
    }
    setState(() {
      selected = id;
      _pack = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final cats = _categories();
        if (!cats.any((c) => c.key == selected)) selected = '__all'; // masquée ou disparue
        final list = _channels();
        final wide = isWide(context);

        Widget row(int i) {
          final c = list[i];
          return _ChannelRow(
            channel: c,
            fav: AppState.I.isFav('live:${c.id}'),
            autofocus: wide && i == 0 && selected != '__all',
            onFocus: (f) {
              if (f) _onFocusChannel(c);
            },
            onTap: () => Launcher.playChannels(context, list, i),
            onLongPress: () => Menus.channel(context, list, i),
          );
        }

        final padding = EdgeInsets.fromLTRB(wide ? 16 : 12, 8, wide ? 16 : 12, 40);
        // Sport : d'abord la liste des paquets (beIN Sports, Canal+…), un clic ouvre le paquet
        final packs = selected == '__sport' && filter.isEmpty && _pack == null ? Sports.packs(AppState.I) : null;
        final Widget channelList;
        if (packs != null && packs.isNotEmpty) {
          channelList = ListView.builder(
            addAutomaticKeepAlives: false,
            controller: _scroll,
            padding: padding,
            itemExtent: 86,
            itemCount: packs.length,
            itemBuilder: (_, i) {
              final p = packs[i];
              return _PackRow(
                pack: p,
                autofocus: wide && (_lastPack == null ? i == 0 : p.title == _lastPack),
                onTap: () => _openPack(p.title),
              );
            },
          );
        } else if (list.isEmpty) {
          channelList = EmptyState(
            Icons.live_tv_outlined,
            selected == '__fav'
                ? "Pas encore de favoris.\nPendant une chaîne, appuie sur « Favori » pour l'ajouter ici."
                : 'Aucune chaîne ici.',
          );
        } else {
          channelList = ListView.builder(
            addAutomaticKeepAlives: false,
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: padding,
            itemExtent: 86,
            itemCount: list.length,
            itemBuilder: (_, i) => row(i),
          );
        }

        // Dans un paquet : rappel du paquet ouvert et de la touche Retour
        final shown = _pack == null || selected != '__sport'
            ? channelList
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(wide ? 22 : 18, wide ? 14 : 2, 18, 0),
                    child: Row(
                      children: [
                        if (!wide)
                          IconButton(
                            onPressed: () => _openPack(null),
                            icon: const Icon(Icons.arrow_back_rounded, size: 20),
                            visualDensity: VisualDensity.compact,
                          ),
                        Flexible(
                          child: Text(_pack!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        ),
                        if (wide) ...[
                          const SizedBox(width: 12),
                          Text('Retour : tous les paquets', style: TextStyle(color: C.muted, fontSize: 12)),
                        ],
                      ],
                    ),
                  ),
                  Expanded(child: channelList),
                ],
              );

        if (wide) {
          return Row(
            children: [
              SizedBox(
                width: 200,
                child: FocusTraversalGroup(child: CategoryList(cats: cats, selected: selected, onSelect: _select)),
              ),
              Expanded(child: SafeArea(left: false, right: false, child: FocusTraversalGroup(child: shown))),
              if (MediaQuery.sizeOf(context).width >= 940)
                SizedBox(width: 260, child: _InfoPanel(channel: _focused)),
            ],
          );
        }

        final current = cats.firstWhere((c) => c.key == selected, orElse: () => cats.first);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Row(
                children: [
                  Flexible(
                    flex: 3,
                    child: CategoryButton(
                      label: selected == '__sport' && _pack != null ? 'Sport · $_pack' : current.value,
                      onTap: () async {
                        final counts = <String, int>{};
                        for (final c in AppState.I.channels) {
                          counts[c.categoryId] = (counts[c.categoryId] ?? 0) + 1;
                        }
                        counts['__sport'] = Sports.of(AppState.I).length;
                        final pick = await pickFromList(
                          context,
                          title: 'Catégories de chaînes',
                          items: cats,
                          selected: selected,
                          counts: counts,
                        );
                        if (pick != null) _select(pick);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 42,
                      child: TextField(
                        onChanged: (v) => setState(() => filter = v.trim()),
                        textInputAction: TextInputAction.search,
                        decoration: const InputDecoration(
                          hintText: 'Filtrer',
                          prefixIcon: Icon(Icons.search_rounded, size: 20),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 2),
              child: Row(children: [Expanded(child: Text(
                  packs != null && packs.isNotEmpty
                      ? '${packs.length} paquet${packs.length > 1 ? 's' : ''} de chaînes'
                      : '${list.length} chaîne${list.length > 1 ? 's' : ''}  ·  appui long = favori',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: C.muted, fontSize: 12))),
                for (final (id, label, icon) in [('__guide', 'Guide', Icons.calendar_view_day_rounded), if (Sports.of(AppState.I).isNotEmpty) ('__matchs', 'Matchs', Icons.sports_soccer_rounded)])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Focusable(
                      onTap: () => _select(id),
                      radius: 16,
                      child: Container(
                        color: C.surface2,
                        padding: const EdgeInsets.fromLTRB(10, 7, 13, 7),
                        child: Row(children: [Icon(icon, size: 16), const SizedBox(width: 6), Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))]),
                      ),
                    ),
                  ),
              ]),
            ),
            Expanded(child: shown),
          ],
        );
      },
    );
  }
}

class _InfoPanel extends StatefulWidget {
  final ValueListenable<LiveChannel?> channel;
  const _InfoPanel({required this.channel});

  @override
  State<_InfoPanel> createState() => _InfoPanelState();
}

class _InfoPanelState extends State<_InfoPanel> {
  List<EpgEntry> epg = [];
  bool loading = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    widget.channel.addListener(_changed);
  }

  @override
  void dispose() {
    widget.channel.removeListener(_changed);
    _debounce?.cancel();
    super.dispose();
  }

  void _changed() {
    final c = widget.channel.value;
    setState(() {
      epg = [];
      loading = c != null;
    });
    _debounce?.cancel();
    if (c == null) return;
    // On attend que la télécommande s'arrête sur une chaîne avant de demander le programme
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      final list = await AppState.I.api?.shortEpg(c.id, limit: 6) ?? <EpgEntry>[];
      if (mounted && widget.channel.value?.id == c.id) {
        setState(() {
          epg = list;
          loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.channel.value;
    return Container(
      color: C.panel,
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: c == null
          ? const EmptyState(Icons.tv_rounded, 'Sélectionne une chaîne pour voir le programme.')
          : ListenableBuilder(
              listenable: AppState.I,
              builder: (context, _) {
                final fav = AppState.I.isFav('live:${c.id}');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 80,
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(10)),
                      child: NetImage(c.logo, fit: BoxFit.contain, label: c.name, cacheWidth: 300),
                    ),
                    const SizedBox(height: 14),
                    Text(c.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    PillButton(
                      label: fav ? 'Retirer des favoris' : 'Ajouter aux favoris',
                      icon: fav ? Icons.star_rounded : Icons.star_outline_rounded,
                      onTap: () => AppState.I.toggleFav('live:${c.id}'),
                    ),
                    const SizedBox(height: 18),
                    Text('Programme', style: TextStyle(color: C.muted, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    if (loading) const LinearProgressIndicator(minHeight: 2),
                    if (!loading && epg.isEmpty)
                      Text('Pas de guide des programmes pour cette chaîne.', style: TextStyle(color: C.muted)),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final e in epg)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${fmtHour(e.start)} – ${fmtHour(e.end)}${e.isNow ? '  ·  EN COURS' : ''}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: e.isNow ? C.accent2 : C.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(e.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  if (e.isNow) ...[
                                    const SizedBox(height: 6),
                                    LinearProgressIndicator(
                                      value: e.progress,
                                      minHeight: 3,
                                      color: C.accent2,
                                      backgroundColor: Colors.white12,
                                    ),
                                    if (e.description.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(e.description,
                                          maxLines: 4,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: C.muted, fontSize: 13)),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

/// Ligne de chaîne : logo sur tuile, nom, programme en cours + avancement.
class _PackRow extends StatelessWidget {
  final SportPack pack;
  final bool autofocus;
  final VoidCallback onTap;
  const _PackRow({required this.pack, required this.autofocus, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final n = pack.channels.length;
    final logo = pack.channels.firstWhere((c) => c.logo.isNotEmpty, orElse: () => pack.channels.first);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Focusable(
        focusScale: 1.02,
        radius: 14,
        autofocus: autofocus,
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [C.rowA, C.rowB]),
          ),
          padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
          child: Row(
            children: [
              _RowLogo(logo.logo, pack.title),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(pack.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 5),
                    Text('$n chaîne${n > 1 ? 's' : ''}  ·  ${pack.countries.join(', ')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: C.muted, fontSize: 13)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: C.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Logo à gauche d'une ligne (chaîne ou bouquet).
class _RowLogo extends StatelessWidget {
  final String logo, label;
  const _RowLogo(this.logo, this.label);

  @override
  Widget build(BuildContext context) => Container(
        width: 96,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [C.tileA, C.tileB],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: NetImage(logo, fit: BoxFit.contain, label: label, cacheWidth: 200),
      );
}

class _ChannelRow extends StatelessWidget {
  final LiveChannel channel;
  final bool fav;
  final bool autofocus;
  final ValueChanged<bool> onFocus;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _ChannelRow({
    required this.channel,
    required this.fav,
    required this.autofocus,
    required this.onFocus,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final c = channel;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Focusable(
        focusScale: 1.02,
        radius: 14,
        autofocus: autofocus,
        onFocus: onFocus,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [C.rowA, C.rowB]),
          ),
          padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
          child: Row(
            children: [
              _RowLogo(c.logo, c.name),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (c.num > 0)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Text('${c.num}',
                                style: TextStyle(color: C.muted, fontWeight: FontWeight.w700, fontSize: 13)),
                          ),
                        Expanded(
                          child: Text(c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        ),
                        if (fav) const Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 18),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ValueListenableBuilder<List<EpgEntry>?>(
                      valueListenable: EpgCache.I.listen(c.id),
                      builder: (_, epg, __) {
                        final now = epg?.where((e) => e.isNow).firstOrNull;
                        if (now == null) {
                          return Text(epg == null ? ' ' : 'Pas de programme',
                              style: const TextStyle(color: Color(0xFF6E6E80), fontSize: 12.5));
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(now.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Color(0xFFB4B4C4), fontSize: 12.5)),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: now.progress,
                                minHeight: 2.5,
                                color: C.accent2,
                                backgroundColor: Colors.white12,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
