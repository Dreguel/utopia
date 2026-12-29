import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/launcher.dart' show showToast, withLoading;
import '../core/models.dart';
import '../core/room.dart';
import '../core/sync.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/list_menu.dart';
import '../widgets/panels.dart';

/// Relier le même profil sur plusieurs appareils avec un code.
class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});

  Future<void> _link(BuildContext context, String code, {required bool create}) async {
    final page = Navigator.of(context).context;
    final why = await withLoading(context, Sync.I.link(code, create: create).then((e) => e ?? ''));
    if (!page.mounted || why == null) return;
    // Les boutons ont pu changer pendant l'attente : la télécommande garde toujours une sélection
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pf = FocusManager.instance.primaryFocus;
      if (page.mounted && isWide(page) && pf is FocusScopeNode) pf.nextFocus();
    });
    showToast(page, why.isEmpty ? 'C’est relié' : why, icon: why.isEmpty ? Icons.check_circle_rounded : Icons.error_outline_rounded);
  }

  static String _ago(int at) {
    final m = (DateTime.now().millisecondsSinceEpoch - at) ~/ 60000;
    return m < 70 ? 'actif récemment' : m < 1440 ? 'il y a ${m ~/ 60} h' : 'il y a ${m ~/ 1440} jour${m >= 2880 ? 's' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), side = wide ? 56.0 : 18.0;
    return Scaffold(
      backgroundColor: C.scaffold,
      appBar: wide ? null : AppBar(backgroundColor: C.scaffold, title: const Text('Synchroniser')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListenableBuilder(
              listenable: Sync.I,
              builder: (context, _) {
                final s = Sync.I;
                final muted = TextStyle(color: C.muted, height: 1.45, fontSize: 15);
                return ListView(
                  shrinkWrap: wide,
                  padding: EdgeInsets.fromLTRB(side, 16, side, 32),
                  children: [
                    if (wide) const Text('Synchroniser mes appareils', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -.6)),
                    const SizedBox(height: 10),
                    if (!s.on) ...[
                      Text('Le profil « ${AppState.I.profile.name} » devient le même partout : là où tu t’es arrêté, Ma liste, tes listes et tes avis.', style: muted),
                      const SizedBox(height: 16),
                      const _Step(1, 'Sur un premier appareil, crée un code.'),
                      const _Step(2, 'Sur les autres, avec le même abonnement, UTOPIA te propose de reprendre dès l’ouverture. Sinon, entre ce code.'),
                      const _Step(3, 'Ce qui est déjà sur chaque appareil est réuni. Rien n’est effacé.'),
                      const SizedBox(height: 20),
                      Wrap(spacing: 12, runSpacing: 12, children: [
                        PillButton(label: 'Créer un code', icon: Icons.add_link_rounded, primary: true, autofocus: true, onTap: () => _link(context, Room.newCode(10), create: true)),
                        PillButton(
                          label: 'J’ai déjà un code',
                          icon: Icons.keyboard_rounded,
                          onTap: () async {
                            final t = await askText(context, title: 'Ton code', helper: '10 lettres et chiffres, le tiret ne compte pas', max: 14);
                            if (t != null && context.mounted) await _link(context, t, create: false);
                          },
                        ),
                      ]),
                      const SizedBox(height: 18),
                      Text('Ton compte IPTV et son mot de passe ne sont jamais envoyés. Si tu partages ton abonnement, les autres verront le nom de ton profil et pourront le relier. Le reste est chiffré avec ton code avant de partir.', style: muted.copyWith(fontSize: 13)),
                    ] else ...[
                      Text('Ton code, à entrer une fois sur chaque appareil :', style: muted),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(Room.pretty(s.code), style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900, letterSpacing: 4, fontFeatures: [FontFeature.tabularFigures()])),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('Sur l’autre appareil : Réglages > Mes appareils > Synchroniser mes appareils > J’ai déjà un code. Garde-le pour toi.', style: muted.copyWith(fontSize: 13)),
                      const SizedBox(height: 16),
                      for (final e in s.devices.values.whereType<Map>())
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(children: [
                            Icon(Icons.devices_rounded, size: 18, color: C.accent2),
                            const SizedBox(width: 10),
                            Expanded(child: Text('${asStr(e['n'])} · ${_ago(asInt(e['at']))}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                          ]),
                        ),
                      const SizedBox(height: 8),
                      Text(s.error.isNotEmpty ? s.error : s.busy ? 'Synchronisation…' : s.last == null ? '' : 'À jour à ${fmtHour(s.last!)}', style: TextStyle(color: s.error.isNotEmpty ? C.danger : C.muted)),
                      const SizedBox(height: 18),
                      Wrap(spacing: 12, runSpacing: 12, children: [
                        PillButton(label: 'Synchroniser maintenant', icon: Icons.sync_rounded, primary: true, autofocus: true, onTap: s.sync),
                        PillButton(
                          label: 'Arrêter',
                          icon: Icons.link_off_rounded,
                          onTap: () => showPanel(context, title: 'Arrêter la synchronisation ?', sections: [
                            PanelSection('', [
                              PanelOption(label: 'Non, continuer', icon: Icons.sync_rounded, onTap: () {}),
                              PanelOption(label: 'Arrêter sur cet appareil', sublabel: 'Ta progression reste ici. Les autres continuent entre eux.', icon: Icons.link_off_rounded, onTap: () => s.unlink()),
                              PanelOption(label: 'Tout arrêter et effacer en ligne', sublabel: 'Le code ne marchera plus nulle part', icon: Icons.delete_outline_rounded, danger: true, onTap: () => s.unlink(erase: true)),
                            ]),
                          ]),
                        ),
                      ]),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String text;
  const _Step(this.n, this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 26, child: Text('$n.', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: C.accent2))),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600))),
        ]),
      );
}
