import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/event_show.dart';
import '../core/launcher.dart';
import '../core/models.dart';
import '../core/my_videos.dart';
import '../core/theme.dart';
import '../player/player_screen.dart';
import '../widgets/common.dart';
import '../widgets/item_menu.dart';
import '../widgets/tv_text_field.dart';
import 'event_screen.dart';

/// Lance une vidéo perso (reprise automatique comme pour les films du serveur).
Future<void> playMyVideo(BuildContext context, MyVideo v, {bool fromStart = false}) async {
  if (fromStart) await AppState.I.removeProgress(v.key);
  if (!context.mounted) return;
  return PlayerScreen.open(context, [v.toPlayItem()], 0);
}

Future<void> myVideoMenu(BuildContext context, MyVideo v) {
  final p = AppState.I.progressFor(v.key);
  return showItemMenu(
    context,
    title: v.shownTitle,
    subtitle: v.fileName,
    entries: [
      MenuEntry(Icons.play_arrow_rounded, p != null ? 'Reprendre' : 'Lecture', () => playMyVideo(context, v)),
      if (p != null) MenuEntry(Icons.replay_rounded, 'Lire depuis le début', () => playMyVideo(context, v, fromStart: true)),
      MenuEntry(Icons.edit_rounded, 'Corriger le titre (et l\'affiche)', () => _rename(context, v)),
    ],
  );
}

Future<String?> _ask(BuildContext context, {required String title, String initial = '', String helper = ''}) async {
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
  return ok == true ? c.text : null;
}

Future<void> _rename(BuildContext context, MyVideo v) async {
  final t = await _ask(context, title: 'Titre du film', initial: v.shownTitle, helper: 'On cherche l\'affiche et le résumé avec ce titre');
  if (t != null) await MyVideos.I.rename(v, t);
}

Future<void> askMyVideosFolder(BuildContext context) async {
  final t = await _ask(
    context,
    title: 'Lien du dossier Google Drive',
    initial: MyVideos.I.folderId,
    helper: 'Dans Drive : dossier › Partager › « Tous les utilisateurs disposant du lien » › Copier le lien, puis colle-le ici.',
  );
  if (t == null || !context.mounted) return;
  final id = MyVideos.parseFolder(t);
  if (id.isEmpty && t.trim().isNotEmpty) {
    showToast(context, 'Ce lien ne ressemble pas à un dossier Drive', icon: Icons.error_outline_rounded);
    return;
  }
  await MyVideos.I.setFolder(id);
}

class MyVideosScreen extends StatefulWidget {
  const MyVideosScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyVideosScreen()));

  @override
  State<MyVideosScreen> createState() => _MyVideosScreenState();
}

class _MyVideosScreenState extends State<MyVideosScreen> {
  @override
  void initState() {
    super.initState();
    MyVideos.I.init().then((_) => MyVideos.I.load()); // nouveaux fichiers ajoutés dans Drive
  }

  @override
  Widget build(BuildContext context) {
    final pw = posterWidth(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes vidéos'),
        actions: [
          IconButton(tooltip: 'Actualiser', icon: const Icon(Icons.refresh_rounded), onPressed: MyVideos.I.load),
          IconButton(tooltip: 'Dossier Google Drive', icon: const Icon(Icons.link_rounded), onPressed: () => askMyVideosFolder(context)),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([MyVideos.I, AppState.I, EventShow.I]),
        builder: (context, _) {
          final mv = MyVideos.I;
          final list = mv.list;
          Widget message(IconData icon, String title, String text, {Widget? action}) => Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 56, color: C.muted),
                        const SizedBox(height: 14),
                        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Text(text, textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 14, height: 1.4)),
                        if (action != null) ...[const SizedBox(height: 20), action],
                      ],
                    ),
                  ),
                ),
              );
          if (!mv.configured) {
            return message(
              Icons.add_to_drive_rounded,
              'Tes films sur tous tes appareils',
              '1. Dans Google Drive, crée un dossier et mets-y tes films (MKV, MP4…).\n'
                  '2. Partage le dossier : « Tous les utilisateurs disposant du lien ».\n'
                  '3. Colle le lien ici, sur chaque appareil.',
              action: PillButton(
                label: 'Ajouter le lien du dossier',
                icon: Icons.link_rounded,
                primary: true,
                autofocus: true,
                onTap: () => askMyVideosFolder(context),
              ),
            );
          }
          if (list.isEmpty) {
            if (mv.loading) return const Center(child: CircularProgressIndicator());
            return message(
              Icons.video_library_rounded,
              mv.error.isNotEmpty ? 'Dossier inaccessible' : 'Aucune vidéo dans le dossier',
              mv.error.isNotEmpty ? mv.error : 'Ajoute des films dans ton dossier Google Drive, puis actualise.',
              action: PillButton(label: 'Actualiser', icon: Icons.refresh_rounded, autofocus: true, onTap: mv.load),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (mv.error.isNotEmpty)
                Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(mv.error, style: TextStyle(color: C.danger))),
              Wrap(
                spacing: 14,
                runSpacing: 18,
                children: [
                  if (EventShow.I.out) PosterCard(width: pw, title: EventShow.I.title, image: EventShow.I.poster, onTap: () => EventScreen.open(context)),
                  for (final (i, v) in list.indexed)
                    PosterCard(
                      width: pw,
                      autofocus: i == 0,
                      title: v.shownTitle,
                      image: v.poster,
                      progress: myVideoProgress(v),
                      watched: AppState.I.isWatched(v.key),
                      onTap: () => playMyVideo(context, v),
                      onLongPress: () => myVideoMenu(context, v),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

double? myVideoProgress(MyVideo v) {
  final p = AppState.I.progressFor(v.key);
  if (p == null || p['done'] == true) return null;
  final d = asInt(p['dur']);
  return d > 0 ? asInt(p['pos']) / d : null;
}

/// Pour « Continuer à regarder » : relance une vidéo perso.
Future<void> resumeMyVideo(BuildContext context, Map<String, dynamic> meta) async {
  if (asStr(meta['special']).isNotEmpty) return playEvent(context, asInt(meta['ep']) - 1);
  await MyVideos.I.init();
  final id = asStr(meta['fileId']);
  final v = MyVideos.I.byId(id) ?? MyVideo(id, asStr(meta['title']), title: asStr(meta['title']), poster: asStr(meta['poster']));
  if (!context.mounted) return;
  return playMyVideo(context, v);
}
