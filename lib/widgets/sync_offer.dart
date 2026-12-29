import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_state.dart';
import '../core/launcher.dart' show showToast, withLoading;
import '../core/room.dart';
import '../core/sync.dart';
import '../screens/sync_screen.dart';
import 'panels.dart';

/// Dès l'ouverture sur un appareil pas encore relié : proposer de reprendre ce qu'il y a sur les autres.
/// Une seule fois par profil. Vrai si la question a été réglée (posée, ou inutile).
Future<bool> offerSync(BuildContext context) async {
  final s = AppState.I, sync = Sync.I;
  if (s.current == null || s.profile.kids || sync.on) return true;
  if (Platform.environment.containsKey('FLUTTER_TEST') && Room.debugCall == null) return true;
  final scope = s.scope, p = await SharedPreferences.getInstance(), key = 'sync.asked|$scope';
  if (p.getBool(key) ?? false) return true;
  final List<SyncFound> found;
  try {
    found = await sync.find();
  } catch (_) {
    return false; // pas de réseau : on redemandera
  }
  if (!context.mounted || s.scope != scope || sync.on) return true;
  // Rien ailleurs : on n'en parle qu'à la toute première connexion
  if (found.isEmpty && !s.justLoggedIn) return true;
  if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false; // une fiche ou un film est ouvert : plus tard
  await p.setBool(key, true);
  s.justLoggedIn = false;
  if (!context.mounted) return true;

  Future<void> link(String code) async {
    final why = await withLoading(context, sync.link(code).then((e) => e ?? ''));
    if (!context.mounted || why == null) return;
    showToast(context, why.isEmpty ? 'C’est relié : tu retrouves tout ici' : why, icon: why.isEmpty ? Icons.check_circle_rounded : Icons.error_outline_rounded);
  }

  await showPanel(
    context,
    title: found.isEmpty ? 'UTOPIA sur un autre appareil ?' : 'On reprend où tu en étais ?',
    subtitle: found.isEmpty ? 'Films commencés, Ma liste et avis, les mêmes partout' : 'Tes films commencés, Ma liste et tes avis arrivent ici, dans le profil « ${s.profile.name} »',
    sections: [
      PanelSection('', [
        for (final f in found)
          PanelOption(
            label: 'Reprendre « ${f.name} »',
            sublabel: f.devices.isEmpty ? 'Déjà synchronisé' : f.devices.take(3).join(', '),
            icon: Icons.sync_rounded,
            onTap: () => link(f.code),
          ),
        if (found.isEmpty)
          PanelOption(
            label: 'Relier mes appareils',
            sublabel: 'Créer un code, ou entrer celui que tu as',
            icon: Icons.sync_rounded,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SyncScreen())),
          ),
        PanelOption(label: 'Pas maintenant', sublabel: 'Toujours possible dans Réglages > Mes appareils', icon: Icons.close_rounded, onTap: () {}),
      ]),
    ],
  );
  return true;
}
