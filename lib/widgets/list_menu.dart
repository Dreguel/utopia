import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/models.dart';
import '../core/theme.dart';
import 'panels.dart';
import 'tv_text_field.dart';

/// Demande un petit texte (clavier UTOPIA à la télécommande).
Future<String?> askText(BuildContext context, {required String title, String initial = '', String helper = '', int max = 40}) async {
  final c = TextEditingController(text: initial);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.sheet,
      title: Text(title),
      content: TvTextField(
        child: TextField(
          keyboardType: tvKeyboardType(),
          controller: c,
          autofocus: true,
          maxLength: max,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => Navigator.pop(ctx, true),
          decoration: InputDecoration(helperText: helper.isEmpty ? null : helper, helperMaxLines: 3),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
      ],
    ),
  );
  final t = c.text.trim();
  return ok == true && t.isNotEmpty ? t : null;
}

/// « Dans quelles listes ? » pour un film ou une série.
void pickLists(BuildContext context, String key, String title) {
  final s = AppState.I;
  // Le contexte de la page : celui de l'affiche peut disparaître pendant qu'on tape le nom
  final page = Navigator.of(context).context;
  showPanel(context, title: 'Mes listes', subtitle: title, sections: [
    PanelSection('', [
      PanelOption(label: 'Ma liste', icon: s.isFav(key) ? Icons.check_circle_rounded : Icons.circle_outlined, onTap: () => s.toggleFav(key)),
      for (final l in s.lists)
        PanelOption(
          label: l.name,
          sublabel: '${l.keys.length} titre${l.keys.length > 1 ? 's' : ''}',
          icon: l.keys.contains(key) ? Icons.check_circle_rounded : Icons.circle_outlined,
          onTap: () => s.toggleInList(l, key),
        ),
      PanelOption(label: 'Nouvelle liste…', icon: Icons.playlist_add_rounded, onTap: () async {
        final n = await askText(page, title: 'Nom de la liste', helper: 'Par exemple : Avec maman, Horreur, Pour dimanche');
        if (n != null) await s.toggleInList(await s.addList(n), key);
      }),
    ]),
  ]);
}

/// Renommer ou supprimer une liste.
void manageList(BuildContext context, UserList l) {
  final s = AppState.I, page = Navigator.of(context).context;
  showPanel(context, title: l.name, subtitle: '${l.keys.length} titre${l.keys.length > 1 ? 's' : ''}', sections: [
    PanelSection('', [
      PanelOption(label: 'Renommer', icon: Icons.edit_rounded, onTap: () async {
        final n = await askText(page, title: 'Nom de la liste', initial: l.name);
        if (n != null) await s.renameList(l, n);
      }),
      PanelOption(label: 'Supprimer la liste', sublabel: 'Les films restent dans le catalogue', icon: Icons.delete_outline_rounded, danger: true, onTap: () {
        showPanel(page, title: 'Supprimer « ${l.name} » ?', sections: [
          PanelSection('', [
            PanelOption(label: 'Non, garder', icon: Icons.close_rounded, onTap: () {}),
            PanelOption(label: 'Oui, supprimer', icon: Icons.delete_outline_rounded, danger: true, onTap: () => s.removeList(l)),
          ]),
        ]);
      }),
    ]),
  ]);
}

/// J'aime / pas pour moi.
void pickTaste(BuildContext context, String key, String title) {
  final s = AppState.I, v = s.taste(key);
  showPanel(context, title: 'Ton avis', subtitle: title, sections: [
    PanelSection('', [
      PanelOption(label: 'J’aime', sublabel: 'On t’en proposera d’autres comme ça', icon: Icons.thumb_up_alt_rounded, selected: v > 0, onTap: () => s.setTaste(key, v > 0 ? 0 : 1)),
      PanelOption(label: 'Pas pour moi', sublabel: 'On ne te le proposera plus', icon: Icons.thumb_down_alt_rounded, selected: v < 0, onTap: () => s.setTaste(key, v < 0 ? 0 : -1)),
      if (v != 0) PanelOption(label: 'Effacer mon avis', icon: Icons.close_rounded, onTap: () => s.setTaste(key, 0)),
    ]),
  ]);
}
