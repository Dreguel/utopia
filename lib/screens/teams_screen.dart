import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/team_watch.dart';
import '../core/teams.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/list_menu.dart';
import '../widgets/launcher.dart';

/// « Mes équipes » : le sport, puis clubs, sélections ou sportifs. On touche un nom pour le suivre.
class TeamsScreen extends StatefulWidget {
  const TeamsScreen({super.key});
  @override
  State<TeamsScreen> createState() => _TeamsScreenState();
}

class _TeamsScreenState extends State<TeamsScreen> {
  late Sport sport = Teams.sport(Teams.followed.firstOrNull?.sport ?? 'foot');
  late SportKind kind = sport.kinds.first;

  Future<void> _toggle(Team t) async {
    final s = AppState.I, on = s.isFav(t.key);
    await s.toggleFav(t.key);
    if (mounted && on && t.mine) showToast(context, '« ${t.name} » enlevé', icon: Icons.remove_circle_outline_rounded);
  }

  Future<void> _add() async {
    final n = await askText(context, title: 'Quel nom ?', helper: 'Écris-le comme dans le guide de tes chaînes. Tout programme de ${sport.name.toLowerCase()} avec ce nom sera suivi.', max: 40);
    if (n == null || !mounted) return;
    final name = n.replaceAll(RegExp(r'\s+'), ' ');
    if (Teams.norm(name).length < 2) return showToast(context, 'Ce nom est trop court', icon: Icons.info_outline_rounded);
    // Déjà dans la liste sous ce nom : c'est celle-là
    final known = [for (final (_, l) in kind.groups) ...l].where((t) => t.named(name)).firstOrNull;
    final t = known ?? Teams.own(sport.id, kind.id, name);
    if (!AppState.I.isFav(t.key)) await _toggle(t);
    if (mounted) showToast(context, '« ${t.name} » suivi', icon: Icons.check_circle_rounded);
  }

  Widget _chip(String label, bool on, VoidCallback tap, {bool autofocus = false, Key? key}) => Focusable(
        key: key,
        autofocus: autofocus,
        radius: 22,
        focusScale: 1.04,
        onTap: tap,
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          color: on ? C.accent : C.surface2,
          child: Center(
            widthFactor: 1,
            child: Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: on ? C.on(C.accent) : null, shadows: on ? const [] : null)),
          ),
        ),
      );

  Widget _team(Team t, {bool sportToo = false}) {
    final on = AppState.I.isFav(t.key);
    return Focusable(
      key: ValueKey('${sportToo ? 'suivi' : 'liste'} ${t.key}'),
      radius: 12,
      focusScale: 1.04,
      onTap: () => _toggle(t),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48, maxWidth: 300),
        padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
        color: on ? Color.alphaBlend(C.accent.withValues(alpha: .34), C.surface2) : C.surface,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (sportToo || t.flag.isNotEmpty) ...[
            Text(sportToo ? Teams.sport(t.sport).emoji : t.flag, style: const TextStyle(fontSize: 18, shadows: [])),
            const SizedBox(width: 9),
          ],
          Flexible(child: Text(t.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          const SizedBox(width: 9),
          Icon(sportToo ? Icons.close_rounded : on ? Icons.check_circle_rounded : Icons.add_rounded, size: 19, color: on && !sportToo ? C.accent2 : C.muted),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), side = wide ? 40.0 : 16.0;
    Widget head(String t) => Padding(padding: const EdgeInsets.fromLTRB(2, 22, 2, 10), child: Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)));
    return Scaffold(
      backgroundColor: C.scaffold,
      appBar: wide ? null : AppBar(backgroundColor: C.scaffold, title: const Text('Mes équipes')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: AppState.I,
          builder: (context, _) {
            final mine = Teams.followed, own = [for (final t in mine) if (t.mine && t.sport == sport.id && t.kind == kind.id) t];
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(side, wide ? 26 : 4, side, 48),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (wide) const Text('Mes équipes', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -.6)),
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 16),
                  child: Text('Leurs matchs passent en premier dans « Matchs du jour » et arrivent sur l’accueil.', style: TextStyle(color: C.muted, height: 1.35)),
                ),
                Wrap(spacing: 8, runSpacing: 10, children: [
                  for (final x in Teams.all)
                    _chip('${x.emoji}  ${x.name}', x == sport, () => setState(() {
                          sport = x;
                          kind = x.kinds.first;
                        }), autofocus: wide && x == sport, key: ValueKey('sport ${x.id}')),
                ]),
                if (sport.kinds.length > 1) ...[
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 10, children: [
                    for (final k in sport.kinds) _chip(k.title, k == kind, () => setState(() => kind = k), key: ValueKey('genre ${sport.id} ${k.id}')),
                  ]),
                ],
                if (mine.isNotEmpty) ...[
                  head('Tu suis'),
                  Wrap(spacing: 8, runSpacing: 10, children: [for (final t in mine) _team(t, sportToo: true)]),
                  const SizedBox(height: 14),
                  _RemindRow(on: TeamWatch.remind, onTap: () async {
                    await TeamWatch.setRemind(!TeamWatch.remind);
                    await TeamWatch.I.remindNow();
                  }),
                ],
                for (final (title, l) in kind.groups) ...[
                  head(title),
                  Wrap(spacing: 8, runSpacing: 10, children: [for (final t in l) _team(t)]),
                ],
                head('Pas dans la liste ?'),
                Wrap(spacing: 8, runSpacing: 10, children: [
                  for (final t in own) _team(t),
                  _chip('Ajouter un autre nom', false, _add, key: const ValueKey('autre')),
                ]),
              ]),
            );
          },
        ),
      ),
    );
  }
}

class _RemindRow extends StatelessWidget {
  final bool on;
  final VoidCallback onTap;
  const _RemindRow({required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) => Focusable(
        radius: 12,
        focusScale: 1.015,
        onTap: onTap,
        child: Container(
          color: C.surface,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(children: [
            Icon(on ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, color: on ? C.accent2 : C.muted),
            const SizedBox(width: 12),
            const Expanded(child: Text('Me prévenir avant leurs matchs', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
            Text(on ? 'Oui' : 'Non', style: TextStyle(fontWeight: FontWeight.w800, color: on ? C.accent2 : C.muted)),
          ]),
        ),
      );
}
