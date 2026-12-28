import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/epg_cache.dart';
import '../core/launcher.dart';
import '../core/matches.dart';
import '../core/models.dart';
import '../core/reminders.dart';
import '../core/sports.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/panels.dart';

/// Les matchs du jour trouvés dans le guide des chaînes de sport.
class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  /// Chaînes lues : les paquets de sport, français et portugais d'abord, puis les généralistes.
  static List<LiveChannel> channels(AppState s) {
    final out = <int, LiveChannel>{};
    final general = RegExp(r'\b(tf1|france ?[2345]|m6|w9|tmc|c8|canal ?\+|6ter|rtp ?1|rtp ?2|sic|tvi)\b', caseSensitive: false);
    for (final p in Sports.packs(s)) {
      for (final c in p.channels) {
        out[c.id] = c;
      }
      if (out.length > 110) break;
    }
    for (final c in s.channels.where((c) => general.hasMatch(c.name)).take(30)) {
      out[c.id] = c;
    }
    return out.values.take(140).toList();
  }

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  List<LiveChannel> _from = [];
  int _sports = -1;

  /// Les paquets de sport se préparent en fond sur un gros abonnement : relus quand ils sont là.
  void _channels() {
    _from = MatchesScreen.channels(AppState.I);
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

  void _read() {
    final now = DateTime.now();
    // La journée va jusqu'à 4 h du matin : les matchs d'Amérique du soir
    final end = DateTime(now.year, now.month, now.day + (now.hour < 4 ? 0 : 1), 4);
    list = Matches.group([
      for (final c in _from)
        for (final e in EpgCache.day.peek(c.id) ?? const <EpgEntry>[]) (c, e)
    ], from: now, to: end);
  }

  void _open(Fixture f) {
    final live = f.isLive(DateTime.now()), s = AppState.I;
    final rank = {for (final (i, c) in _from.indexed) c.id: i};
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
                if (mounted) showToast(context, set ? 'Rappel posé pour ${Reminders.when(e.start)}' : 'Rappel enlevé', icon: Icons.notifications_rounded);
              },
            ),
        ]),
      PanelSection(live ? 'Regarder sur' : 'Chaînes', [
        for (final (c, _) in on)
          PanelOption(label: c.name, sublabel: s.liveCats.where((x) => x.id == c.categoryId).firstOrNull?.name ?? '', icon: Icons.live_tv_rounded, onTap: () => play(c)),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), now = DateTime.now(), side = wide ? 40.0 : 14.0;
    final live = list.where((f) => f.isLive(now)).toList(), later = list.where((f) => !f.isLive(now)).toList();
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
          listenable: Reminders.I,
          builder: (_, __) {
            first = true;
            return ListView(
              padding: EdgeInsets.fromLTRB(side, wide ? 26 : 0, side, 40),
              children: [
                if (wide) const Text('Matchs du jour', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -.6)),
                Row(children: [
                  Expanded(child: Text(busy ? 'Je lis le guide de ${_from.length} chaînes…' : 'D’après le guide de tes chaînes de sport', style: TextStyle(color: C.muted))),
                  if (busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                ]),
                if (live.isNotEmpty) head('En direct'),
                for (final f in live) row(f),
                if (later.isNotEmpty) head('Plus tard'),
                for (final f in later) row(f),
                if (list.isEmpty && !busy) ...[
                  const SizedBox(height: 30),
                  const EmptyState(Icons.sports_soccer_rounded, 'Aucun match trouvé dans le guide aujourd’hui.\nCertaines chaînes n’ont pas de programme.'),
                  if (wide) Center(child: PillButton(label: 'Retour', icon: Icons.arrow_back_rounded, autofocus: true, onTap: () => Navigator.of(context).pop())),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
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
                Text(f.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(
                  [if (f.competition.isNotEmpty) f.competition, f.on.length == 1 ? f.on.first.$1.name : '${f.on.first.$1.name} et ${f.on.length - 1} autre${f.on.length > 2 ? 's' : ''}'].join('  ·  '),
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
