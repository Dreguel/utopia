import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../player/player_screen.dart';
import '../widgets/common.dart';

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
  LiveChannel? selected;

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final chans = s.channels.where((c) => c.hasArchive).toList();
    final wide = isWide(context);
    if (chans.isEmpty) {
      return const EmptyState(Icons.history_toggle_off_rounded,
          "Ton abonnement ne propose pas de replay (aucune chaîne n'a d'archive).");
    }
    if (!wide) {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        itemCount: chans.length + 1,
        itemBuilder: (_, i) {
          if (i == 0) {
            return Padding(
              padding: EdgeInsets.fromLTRB(8, 8, 8, 10),
              child: Text('Revois les programmes des derniers jours', style: TextStyle(color: C.muted)),
            );
          }
          final c = chans[i - 1];
          return _ChannelTile(
            channel: c,
            selected: false,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: Text(c.name), backgroundColor: C.scaffold),
                body: _Programs(key: ValueKey(c.id), channel: c),
              ),
            )),
          );
        },
      );
    }
    final cur = selected ?? chans.first;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 300,
          child: FocusTraversalGroup(
            child: Container(
              color: C.panel,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
                itemCount: chans.length,
                itemBuilder: (_, i) => _ChannelTile(
                  channel: chans[i],
                  selected: chans[i].id == cur.id,
                  autofocus: i == 0,
                  onTap: () => setState(() => selected = chans[i]),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: FocusTraversalGroup(child: _Programs(key: ValueKey(cur.id), channel: cur)),
        ),
      ],
    );
  }
}

class _ChannelTile extends StatelessWidget {
  final LiveChannel channel;
  final bool selected;
  final bool autofocus;
  final VoidCallback onTap;
  const _ChannelTile({required this.channel, required this.selected, required this.onTap, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final days = channel.archiveDays > 0 ? channel.archiveDays : 7;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Focusable(
        autofocus: autofocus,
        radius: 10,
        focusScale: 1.02,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          color: selected ? C.accent.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.03),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 38,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(6)),
                child: NetImage(channel.logo, label: channel.name, fit: BoxFit.contain, cacheWidth: 160),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(channel.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('$days jour${days > 1 ? 's' : ''} de replay', style: TextStyle(color: C.muted, fontSize: 12)),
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

/// Jours + programmes d'une chaîne.
class _Programs extends StatefulWidget {
  final LiveChannel channel;
  const _Programs({super.key, required this.channel});

  @override
  State<_Programs> createState() => _ProgramsState();
}

class _ProgramsState extends State<_Programs> {
  static final Map<String, (DateTime, List<EpgEntry>)> _cache = {};
  List<EpgEntry>? list;
  int day = 0; // 0 = aujourd'hui, 1 = hier…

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
        title: e.title.isEmpty ? c.name : e.title,
        subtitle: '${c.name} · ${_dayLabel(e.start)} ${fmtHour(e.start)}',
        image: c.logo,
        urls: api.replayUrls(c.id, e),
        meta: const {'type': 'replay'},
      ),
    ], 0);
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final maxDays = widget.channel.archiveDays > 0 ? widget.channel.archiveDays.clamp(1, 14) : 7;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime back(int n) => DateTime(today.year, today.month, today.day - n);
    final dayStart = back(day), dayEnd = back(day - 1);
    final items = (list ?? [])
        .where((e) => e.start.isBefore(now) && !e.start.isBefore(dayStart) && e.start.isBefore(dayEnd))
        .toList()
        .reversed
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 62,
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: EdgeInsets.fromLTRB(wide ? 28 : 12, 14, 12, 4),
            children: [
              for (var d = 0; d <= maxDays; d++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Focusable(
                    radius: 22,
                    focusScale: 1.05,
                    onTap: () => setState(() => day = d),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      color: d == day ? Colors.white : Colors.white.withValues(alpha: 0.08),
                      child: Text(_dayLabel(back(d)),
                          style: TextStyle(
                              color: d == day ? Colors.black : Colors.white70,
                              shadows: d == day ? const [] : null,
                              fontWeight: d == day ? FontWeight.w800 : FontWeight.w600)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: list == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? const EmptyState(Icons.event_busy_rounded, 'Aucun programme en replay pour ce jour.')
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(wide ? 28 : 12, 8, wide ? 28 : 12, 32),
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final e = items[i];
                        final live = e.isNow;
                        final ok = e.archive || live;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Focusable(
                            radius: 10,
                            focusScale: 1.01,
                            onTap: ok ? () => _play(e) : null,
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              color: Colors.white.withValues(alpha: 0.05),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 64,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(fmtHour(e.start),
                                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                        Text(fmtHour(e.end), style: TextStyle(color: C.muted, fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(e.title.isEmpty ? 'Programme' : e.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontWeight: FontWeight.w700, color: ok ? Colors.white : Colors.white38)),
                                        if (e.description.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(top: 3),
                                            child: Text(e.description,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(color: C.muted, fontSize: 12.5)),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (live)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration:
                                          BoxDecoration(color: C.danger, borderRadius: BorderRadius.circular(4)),
                                      child: const Text('EN COURS',
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                                    )
                                  else
                                    Icon(ok ? Icons.play_circle_rounded : Icons.block_rounded,
                                        color: ok ? C.accent : Colors.white24),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
