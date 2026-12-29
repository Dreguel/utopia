import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/epg_cache.dart';
import '../core/launcher.dart';
import '../core/matches.dart';
import '../core/models.dart';
import '../core/shelves.dart';
import '../core/reminders.dart';
import '../core/sports.dart';
import '../core/team_watch.dart';
import '../core/teams.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/panels.dart';
import 'teams_screen.dart';

/// Les matchs du jour trouvés dans le guide des chaînes de sport.
class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  List<LiveChannel> _from = [];
  int _sports = -1;

  /// Les paquets de sport se préparent en fond sur un gros abonnement : relus quand ils sont là.
  void _channels() {
    _from = TeamWatch.channels(AppState.I);
    _sports = Sports.ready;
    for (final c in _from.reversed) {
      EpgCache.day.listen(c.id); // les premières de la liste passent en premier
    }
  }

  List<Fixture> list = [];
  Timer? _poll;
  int _quiet = 0;

  @override
  void initState() {
    super.initState();
    _channels();
    Reminders.I.load();
    _read();
    _poll = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (!mounted) return;
      if (Sports.ready != _sports) {
        _channels();
        _quiet = 0;
      }
      // Tout est lu : une mise à jour par minute suffit
      if (EpgCache.day.waiting == 0 && ++_quiet % 40 != 1) return;
      setState(_read);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _read() => list = TeamWatch.read(_from);

  void _open(Fixture f) => openFixture(context, f, _from);

  String _sport = ''; // un seul sport affiché, ou tous

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), now = DateTime.now(), side = wide ? 40.0 : 14.0;
    final busy = EpgCache.day.waiting > 0;
    Widget head(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 6), child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)));
    var first = true;
    Widget row(Fixture f) {
      final r = _MatchRow(f: f, live: f.isLive(now), autofocus: first && wide, onTap: () => _open(f));
      first = false;
      return r;
    }

    return Scaffold(
      backgroundColor: C.scaffold,
      appBar: wide ? null : AppBar(backgroundColor: C.scaffold, title: const Text('Matchs du jour')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([Reminders.I, AppState.I]),
          builder: (_, __) {
            first = true;
            final follow = Teams.followed, sports = [for (final x in Teams.all) if (list.any((f) => f.sport == x.id)) x];
            if (!sports.any((x) => x.id == _sport)) _sport = '';
            final shown = _sport.isEmpty ? list : [for (final f in list) if (f.sport == _sport) f];
            final mine = [for (final f in shown) if (Teams.wants(f, follow)) f], rest = [for (final f in shown) if (!mine.contains(f)) f];
            final live = rest.where((f) => f.isLive(now)).toList(), later = rest.where((f) => !f.isLive(now)).toList();
            return ListView(
              padding: EdgeInsets.fromLTRB(side, wide ? 26 : 0, side, 40),
              children: [
                if (wide) const Text('Matchs du jour', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -.6)),
                Row(children: [
                  Expanded(child: Text(busy ? 'Je lis le guide de ${_from.length} chaînes…' : 'D’après le guide de tes chaînes de sport', style: TextStyle(color: C.muted))),
                  if (busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  PillButton(
                    label: follow.isEmpty ? 'Choisir mes équipes' : 'Mes équipes (${follow.length})',
                    icon: Icons.star_rounded,
                    primary: follow.isEmpty,
                    autofocus: wide && list.isEmpty,
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TeamsScreen()));
                      if (mounted) setState(_read);
                    },
                  ),
                  if (sports.length > 1) ...[
                    ChoiceChip(label: const Text('Tous les sports'), selected: _sport.isEmpty, onSelected: (_) => setState(() => _sport = '')),
                    for (final x in sports) ChoiceChip(label: Text('${x.emoji} ${x.name}'), selected: _sport == x.id, onSelected: (_) => setState(() => _sport = x.id)),
                  ],
                ]),
                if (mine.isNotEmpty) head('Tes équipes'),
                for (final f in mine) row(f),
                if (follow.isNotEmpty && mine.isEmpty && !busy && list.isNotEmpty)
                  Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 0), child: Text('Tes équipes ne jouent pas aujourd’hui, d’après le guide.', style: TextStyle(color: C.muted))),
                if (live.isNotEmpty) head('En direct'),
                for (final f in live) row(f),
                if (later.isNotEmpty) head('Plus tard'),
                for (final f in later) row(f),
                if (list.isEmpty && !busy) ...[
                  const SizedBox(height: 30),
                  const EmptyState(Icons.sports_soccer_rounded, 'Aucun match trouvé dans le guide aujourd’hui.\nCertaines chaînes n’ont pas de programme.'),
                  if (wide) Center(child: PillButton(label: 'Retour', icon: Icons.arrow_back_rounded, onTap: () => Navigator.of(context).pop())),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Un match : on le regarde tout de suite s'il a commencé, sinon le rappel et ses chaînes.
void openFixture(BuildContext context, Fixture f, List<LiveChannel> from) {
  final live = f.isLive(DateTime.now()), s = AppState.I;
  final rank = {for (final (i, c) in from.indexed) c.id: i};
  final on = [...f.on]..sort((a, b) => (rank[a.$1.id] ?? 999).compareTo(rank[b.$1.id] ?? 999));
  void play(LiveChannel c) => Launcher.playChannels(context, [for (final x in on) x.$1], on.indexWhere((x) => x.$1.id == c.id));
  if (live && on.length == 1) return play(on.first.$1);
  showPanel(context, title: f.title, subtitle: live ? 'En direct' : Reminders.when(f.start), sections: [
    if (!live)
      PanelSection('Rappel', [
        for (final (c, e) in on.take(1))
          PanelOption(
            label: Reminders.I.has(c.id, e.start) ? 'Enlever le rappel' : 'Me le rappeler',
            icon: Reminders.I.has(c.id, e.start) ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
            onTap: () async {
              final set = await Reminders.I.toggle(c, e);
              if (context.mounted) showToast(context, set ? 'Rappel posé pour ${Reminders.when(e.start)}' : 'Rappel enlevé', icon: Icons.notifications_rounded);
            },
          ),
      ]),
    PanelSection(live ? 'Regarder sur' : 'Chaînes', [
      for (final (c, _) in on)
        PanelOption(label: '${LiveShelves.cleanName(c.name)} (${LiveShelves.qualityOf(c.name)})', sublabel: s.liveCats.where((x) => x.id == c.categoryId).firstOrNull?.name ?? '', icon: Icons.live_tv_rounded, onTap: () => play(c)),
    ]),
  ]);
}

class _MatchRow extends StatelessWidget {
  final Fixture f;
  final bool live, autofocus;
  final VoidCallback onTap;
  const _MatchRow({required this.f, required this.live, required this.autofocus, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final set = f.on.any((x) => Reminders.I.has(x.$1.id, x.$2.start));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Focusable(
        autofocus: autofocus,
        focusScale: 1.015,
        radius: 12,
        onTap: onTap,
        child: Container(
          color: C.surface,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(children: [
            SizedBox(
              width: 62,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(fmtHour(f.start), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                if (live) Text('EN DIRECT', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: C.danger)),
              ]),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.sport.isEmpty ? f.title : '${Teams.sport(f.sport).emoji}  ${f.title}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(
                  [if (f.competition.isNotEmpty) f.competition, f.on.length == 1 ? LiveShelves.cleanName(f.on.first.$1.name) : '${LiveShelves.cleanName(f.on.first.$1.name)} et ${f.on.length - 1} autre${f.on.length > 2 ? 's' : ''}'].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: C.muted, fontSize: 13),
                ),
              ]),
            ),
            if (set) Padding(padding: const EdgeInsets.only(left: 8), child: Icon(Icons.notifications_active_rounded, size: 18, color: C.accent2)),
          ]),
        ),
      ),
    );
  }
}
