import 'dart:io';

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/downloads.dart';
import '../core/launcher.dart';
import '../core/models.dart';
import '../core/native.dart';
import '../core/tmdb.dart';
import '../core/theme.dart';
import '../player/player_screen.dart';
import '../widgets/common.dart';
import '../widgets/item_menu.dart';
import 'home_screen.dart' show continueArt;

/// Lit un téléchargement. Pour une série, les épisodes gardés s'enchaînent.
Future<void> playDownload(BuildContext context, DlItem x) {
  final list = x.isEpisode ? ([for (final e in Downloads.I.ready) if (e.isEpisode && e.meta['seriesId'] == x.meta['seriesId']) e]..sort(_order)) : [x];
  PlayItem item(DlItem e) => PlayItem(
        kind: e.isEpisode ? MediaKind.episode : MediaKind.movie,
        key: e.key,
        title: e.title,
        subtitle: e.sub,
        image: e.image,
        urls: e.isEpisode ? AppState.I.api!.episodeUrls(asStr(e.meta['epId']), e.ext) : AppState.I.api!.movieUrls(asInt(e.meta['id']), e.ext),
        meta: e.meta,
      );
  return PlayerScreen.open(context, [for (final e in list) item(e)], list.indexOf(x).clamp(0, list.length));
}

int _order(DlItem a, DlItem b) => a.season != b.season ? a.season - b.season : a.number - b.number;

/// « 42 % », « En attente »… : la même chose partout.
String dlLabel(DlItem? x, {String none = 'Télécharger'}) => switch (x?.state) {
      null => none,
      DlState.done => 'Téléchargé',
      DlState.run => x!.total > 0 ? '${(x.progress * 100).floor()} %' : 'En cours',
      DlState.pause => 'En pause',
      DlState.error => 'Échec',
      DlState.wait => Downloads.I.waitingWifi ? 'Attend le Wi-Fi' : 'En attente',
    };

IconData dlIcon(DlItem? x) => switch (x?.state) {
      null => Icons.download_rounded,
      DlState.done => Icons.download_done_rounded,
      DlState.pause => Icons.play_arrow_rounded,
      DlState.error => Icons.refresh_rounded,
      _ => Icons.downloading_rounded,
    };

void openDownloads(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Téléchargements'), backgroundColor: C.scaffold),
        body: const DownloadsScreen(showHeader: false),
      ),
    ));

/// Lance un téléchargement, en disant ce qui va se passer.
void startDownload(BuildContext context, List<(PlayItem, String)> list) {
  final n = Downloads.I.add(list);
  if (n == 0) return showToast(context, 'Déjà dans tes téléchargements', icon: Icons.download_done_rounded);
  Native.askNotify();
  showToast(context, n == 1 ? 'Téléchargement ajouté' : '$n épisodes ajoutés', icon: Icons.download_rounded);
}

/// Menu d'un téléchargement (appui sur son bouton, ou appui long sur sa ligne).
Future<void> downloadMenu(BuildContext context, DlItem x) {
  final d = Downloads.I;
  return showItemMenu(context, title: shortTitle(x.title), subtitle: [x.sub, dlLabel(x)].where((e) => e.isNotEmpty).join(' · '), entries: [
    if (x.done) MenuEntry(Icons.play_arrow_rounded, 'Regarder', () => playDownload(context, x)),
    if (x.state == DlState.run || x.state == DlState.wait) MenuEntry(Icons.pause_rounded, 'Mettre en pause', () => d.pause(x)),
    if (x.state == DlState.pause) MenuEntry(Icons.play_arrow_rounded, 'Reprendre', () => d.resume(x)),
    if (x.state == DlState.error) MenuEntry(Icons.refresh_rounded, 'Réessayer', () => d.resume(x)),
    MenuEntry(Icons.delete_outline_rounded, x.done ? 'Supprimer du téléphone' : 'Annuler', () => d.remove(x), danger: true),
  ]);
}

/// Petit rond de progression autour de l'icône.
class DlMark extends StatelessWidget {
  final DlItem? item;
  final double size;
  const DlMark(this.item, {super.key, this.size = 34});

  @override
  Widget build(BuildContext context) {
    final x = item, on = x != null && !x.done && x.state != DlState.error;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        if (on)
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: CircularProgressIndicator(value: x.progress, strokeWidth: 2.5, color: C.progress, backgroundColor: Colors.white24),
            ),
          ),
        Icon(
          x == null || x.done ? dlIcon(x) : x.state == DlState.pause ? Icons.play_arrow_rounded : x.state == DlState.error ? Icons.refresh_rounded : Icons.pause_rounded,
          size: on ? size * .5 : size * .66,
          color: x?.done ?? false ? C.accent2 : x?.state == DlState.error ? const Color(0xFFFF7B7B) : Colors.white,
        ),
      ]),
    );
  }
}

class DownloadsScreen extends StatelessWidget {
  final bool showHeader;
  const DownloadsScreen({super.key, this.showHeader = true});

  String _detail(DlItem x) {
    final d = Downloads.I;
    final size = x.total > 0 && !x.done ? '${fmtSize(x.got)} sur ${fmtSize(x.total)}' : x.got > 0 ? fmtSize(x.got) : '';
    final state = switch (x.state) {
      DlState.done => '',
      DlState.error => x.error,
      DlState.pause => 'En pause',
      DlState.wait => d.held ? 'Reprendra après ta vidéo' : d.waitingWifi ? 'Attend le Wi-Fi' : 'En attente',
      DlState.run => _left(x.left),
    };
    return [size, state].where((e) => e.isNotEmpty).join(' · ');
  }

  static String _left(Duration? d) => d == null
      ? 'En cours'
      : d.inMinutes < 1
          ? 'moins d’une minute'
          : d.inHours > 0
              ? 'encore ${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')}'
              : 'encore ${d.inMinutes} min';

  Widget _row(BuildContext context, DlItem x, {bool episode = false}) {
    final d = Downloads.I;
    final p = AppState.I.progressFor(x.key), pos = asInt(p?['pos']), dur = asInt(p?['dur']);
    final (art, portrait) = episode ? (x.image, false) : continueArt({...x.meta, 'image': x.image});
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Focusable(
        radius: 12,
        focusScale: 1.01,
        onTap: () => x.done ? playDownload(context, x) : downloadMenu(context, x),
        onLongPress: () => downloadMenu(context, x),
        child: Container(
          color: Colors.white.withValues(alpha: .05),
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            SizedBox(
              width: 116,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(fit: StackFit.expand, children: [
                    NetImage(art, label: x.title, cacheWidth: 360, alignment: portrait ? const Alignment(0, -.5) : Alignment.center),
                    if (x.done) const Center(child: Icon(Icons.play_circle_outline_rounded, size: 32, color: Colors.white)),
                    if (x.done && pos > 0 && dur > 0)
                      Align(alignment: Alignment.bottomCenter, child: LinearProgressIndicator(value: (pos / dur).clamp(0.0, 1.0), minHeight: 3.5, color: C.progress, backgroundColor: Colors.black54)),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(episode ? x.sub : showTitle(x.title), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, height: 1.2)),
                const SizedBox(height: 4),
                Text(_detail(x), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: x.state == DlState.error ? const Color(0xFFFF9B9B) : C.muted)),
                if (!x.done) ...[
                  const SizedBox(height: 7),
                  ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: x.progress, minHeight: 4, color: C.progress, backgroundColor: Colors.white12)),
                ],
              ]),
            ),
            IconButton(
              tooltip: switch (x.state) { DlState.done => 'Options', DlState.pause => 'Reprendre', DlState.error => 'Réessayer', _ => 'Mettre en pause' },
              onPressed: () => switch (x.state) {
                DlState.done => downloadMenu(context, x),
                DlState.pause || DlState.error => d.resume(x),
                _ => d.pause(x),
              },
              icon: x.done ? const Icon(Icons.more_vert_rounded) : DlMark(x),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Downloads.I, AppState.I]),
        builder: (context, _) {
          final d = Downloads.I, items = d.items, side = pageSide(context);
          final films = [for (final x in items) if (!x.isEpisode) x]..sort((a, b) => b.addedAt - a.addedAt);
          final shows = <String, List<DlItem>>{};
          for (final x in items.where((x) => x.isEpisode)) {
            shows.putIfAbsent('${x.meta['seriesId']}', () => []).add(x);
          }
          for (final l in shows.values) {
            l.sort(_order);
          }
          Widget head(String t, {String sub = ''}) => Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 4),
                child: Row(children: [
                  Flexible(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -.3))),
                  if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 10), child: Text(sub, style: TextStyle(color: C.muted, fontSize: 13))),
                ]),
              );
          return ListView(
            padding: EdgeInsets.fromLTRB(side, 8, side, 32),
            children: [
              if (showHeader) const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('Téléchargements', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900))),
              Container(
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .05), borderRadius: BorderRadius.circular(14)),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    value: d.wifiOnly,
                    onChanged: d.setWifiOnly,
                    title: const Text('Seulement en Wi-Fi', style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(items.isEmpty ? 'Un film pèse souvent plusieurs gigas' : '${fmtSize(d.used)} utilisés sur ce téléphone', style: TextStyle(color: C.muted, fontSize: 13)),
                  ),
                ),
              ),
              if (d.waitingWifi || d.held && d.busy)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(children: [
                    Icon(d.held ? Icons.pause_circle_outline_rounded : Icons.wifi_off_rounded, size: 18, color: C.accent2),
                    const SizedBox(width: 8),
                    Expanded(child: Text(d.held ? 'En pause tant que tu regardes une vidéo en ligne.' : 'En attente du Wi-Fi.', style: const TextStyle(fontSize: 13.5))),
                  ]),
                ),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: EmptyState(Icons.download_rounded, 'Rien pour l’instant.\nOuvre un film ou une série, puis touche « Télécharger ».'),
                ),
              if (films.isNotEmpty) ...[head('Films'), for (final x in films) KeyedSubtree(key: ValueKey(x.key), child: _row(context, x))],
              for (final l in shows.values) ...[
                head(showTitle(l.first.title), sub: '${l.length} épisode${l.length > 1 ? 's' : ''}'),
                for (final x in l) KeyedSubtree(key: ValueKey(x.key), child: _row(context, x, episode: true)),
              ],
              if (items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text(Platform.isIOS
                      ? 'Ça continue quand tu verrouilles ton iPhone ou que tu ouvres une autre appli. Ne balaie pas UTOPIA vers le haut : le téléchargement attendrait que tu la rouvres.'
                      : 'Ça continue même si tu fermes UTOPIA.', style: TextStyle(color: C.muted, fontSize: 12.5, height: 1.4)),
                ),
            ],
          );
        },
      );
}
