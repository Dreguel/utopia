import 'package:flutter/material.dart';

import '../player/player_screen.dart';
import '../screens/details_screens.dart';
import '../screens/downloads_screen.dart';
import '../screens/my_videos_screen.dart';
import '../widgets/common.dart' show shortTitle;
import '../widgets/item_menu.dart';
import '../widgets/list_menu.dart';
import 'app_state.dart';
import 'downloads.dart';
import 'models.dart';
import 'shelves.dart';
import 'theme.dart';

/// Fabrique les éléments de lecture et ouvre le lecteur.
class Launcher {
  static AppState get _s => AppState.I;

  static PlayItem liveItem(LiveChannel c) => PlayItem(
        kind: MediaKind.live,
        key: 'live:${c.id}',
        title: LiveShelves.cleanName(c.name),
        image: c.logo,
        urls: _s.api!.liveUrls(c.id, preferHls: _s.preferHls),
        streamId: c.id,
      );

  static PlayItem movieItem(Movie m) => PlayItem(
        kind: MediaKind.movie,
        key: 'movie:${m.id}',
        title: m.name,
        image: m.poster,
        urls: _s.api!.movieUrls(m.id, m.extension),
        meta: {
          'type': 'movie',
          'id': m.id,
          'ext': m.extension,
          'title': m.name,
          'image': m.poster,
          if (_s.movieArt[m.id] != null) 'backdrop': _s.movieArt[m.id],
        },
      );

  static String episodeLabel(Episode e) {
    final t = e.title.isEmpty ? 'Épisode ${e.number}' : e.title;
    return 'S${e.season} · É${e.number}  ${t.replaceAll(RegExp(r'^.*?S\d+\s*E\d+\s*[-–:]?\s*', caseSensitive: false), '')}'.trim();
  }

  static PlayItem episodeItem(Series s, Episode e) => PlayItem(
        kind: MediaKind.episode,
        plot: e.plot,
        key: 'ep:${e.id}',
        title: s.name,
        subtitle: episodeLabel(e),
        image: e.image.isNotEmpty ? e.image : s.poster,
        urls: _s.api!.episodeUrls(e.id, e.extension),
        meta: {
          'type': 'episode',
          'seriesId': s.id,
          'title': s.name,
          'image': s.backdrop.isNotEmpty ? s.backdrop : s.poster,
          'poster': s.poster,
          'sub': episodeLabel(e),
          'epId': e.id,
          'season': e.season,
          'ep': e.number,
        },
      );

  static List<Episode> flatEpisodes(SeriesInfo info) {
    final seasons = info.seasons.keys.toList()..sort();
    return [for (final k in seasons) ...info.seasons[k]!];
  }

  static Future<void> playChannels(BuildContext context, List<LiveChannel> list, int i) {
    return PlayerScreen.open(context, list.map(liveItem).toList(), i);
  }

  static Future<void> playMovie(BuildContext context, Movie m, {bool fromStart = false}) async {
    if (fromStart) await _s.removeProgress('movie:${m.id}');
    if (!context.mounted) return;
    return PlayerScreen.open(context, [movieItem(m)], 0);
  }

  static Future<void> playEpisode(BuildContext context, Series s, SeriesInfo info, Episode e,
      {bool fromStart = false}) async {
    if (fromStart) await _s.removeProgress('ep:${e.id}');
    if (!context.mounted) return;
    final all = flatEpisodes(info);
    final i = all.indexWhere((x) => x.id == e.id);
    return PlayerScreen.open(context, all.map((x) => episodeItem(s, x)).toList(), i < 0 ? 0 : i);
  }

  static Movie? findMovie(int id) => _s.movieById[id];

  static Series? findSeries(int id) => _s.seriesById[id];

  /// Reprend une entrée de "Continuer à regarder".
  static Future<void> resume(BuildContext context, String key, Map<String, dynamic> meta) async {
    if (meta['type'] == 'drive') return resumeMyVideo(context, meta);
    if (meta['type'] == 'movie') {
      final m = findMovie(asInt(meta['id'])) ??
          Movie(
            id: asInt(meta['id']),
            name: asStr(meta['title']),
            poster: asStr(meta['image']),
            categoryId: '',
            rating: 0,
            extension: asStr(meta['ext']).isEmpty ? 'mp4' : asStr(meta['ext']),
            added: 0,
          );
      return playMovie(context, m);
    }
    if (meta['type'] == 'episode') {
      final s = findSeries(asInt(meta['seriesId']));
      if (s == null) return showToast(context, "Cette série n'est plus dans ton abonnement", icon: Icons.info_outline_rounded);
      final api = _s.api;
      if (api == null) return;
      // La ligne d'accueil peut se reconstruire pendant l'attente : on continue depuis la page, pas depuis l'affiche
      final page = Navigator.of(context).context;
      final info = await withLoading(context, api.seriesInfo(s.id));
      if (info == null || !page.mounted) return;
      final all = flatEpisodes(info);
      var ep = all.where((e) => e.id == asStr(meta['epId'])).firstOrNull;
      if (ep == null) {
        // Le serveur a renuméroté ses fichiers : même saison, même épisode, au même endroit
        ep = all.where((e) => e.season == asInt(meta['season']) && e.number == asInt(meta['ep'])).firstOrNull;
        if (ep == null) return Menus.openSeries(page, s);
        await _s.moveProgress(key, 'ep:${ep.id}', episodeItem(s, ep).meta);
        if (!page.mounted) return;
      }
      return playEpisode(page, s, info, ep);
    }
  }
}

/// Menus d'options (appui long / OK maintenu / touche ☰).
class Menus {
  static AppState get _s => AppState.I;

  static void openMovie(BuildContext context, Movie m) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => MovieDetailScreen(movie: m)));

  static void openSeries(BuildContext context, Series s) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => SeriesDetailScreen(series: s)));

  static List<MenuEntry> _dl(BuildContext context, PlayItem p, String ext) {
    if (!Downloads.supported) return const [];
    final x = Downloads.I.of(p.key);
    return [
      MenuEntry(dlIcon(x), x == null ? 'Télécharger' : 'Téléchargement : ${dlLabel(x).toLowerCase()}', () => x == null ? startDownload(context, [(p, ext)]) : downloadMenu(context, x)),
    ];
  }

  static List<MenuEntry> _more(BuildContext context, String key, String name) {
    final v = _s.taste(key);
    return [
      MenuEntry(Icons.playlist_add_rounded, 'Ajouter à une de mes listes…', () => pickLists(context, key, name)),
      MenuEntry(v > 0 ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined, v > 0 ? 'Ne plus aimer' : 'J’aime', () => _s.setTaste(key, v > 0 ? 0 : 1)),
      MenuEntry(v < 0 ? Icons.thumb_down_alt_rounded : Icons.thumb_down_alt_outlined, v < 0 ? 'Finalement si' : 'Pas pour moi', () => _s.setTaste(key, v < 0 ? 0 : -1)),
    ];
  }

  static Future<void> movie(BuildContext context, Movie m) {
    final key = 'movie:${m.id}';
    final fav = _s.isFav(key);
    final watched = _s.isWatched(key);
    final inProgress = !watched && _s.progressFor(key) != null;
    return showItemMenu(context, title: shortTitle(m.name), entries: [
      MenuEntry(Icons.play_arrow_rounded, inProgress ? 'Reprendre' : 'Lecture', () => Launcher.playMovie(context, m)),
      MenuEntry(Icons.info_outline_rounded, 'Infos', () => openMovie(context, m)),
      MenuEntry(fav ? Icons.check_rounded : Icons.add_rounded, fav ? 'Retirer de ma liste' : 'Ajouter à ma liste',
          () => _s.toggleFav(key)),
      ..._dl(context, Launcher.movieItem(m), m.extension),
      ..._more(context, key, m.name),
      MenuEntry(watched ? Icons.visibility_off_outlined : Icons.check_circle_outline_rounded,
          watched ? 'Marquer comme non vu' : 'Marquer comme vu',
          () => _s.markWatched(key, Launcher.movieItem(m).meta, !watched)),
      if (inProgress)
        MenuEntry(Icons.remove_circle_outline_rounded, 'Retirer de « Continuer à regarder »',
            () => _s.removeProgress(key), danger: true),
    ]);
  }

  static Future<void> series(BuildContext context, Series x) {
    final key = 'series:${x.id}';
    final fav = _s.isFav(key);
    final inProgress = _s.progress.values.any((v) => v['seriesId'] == x.id && v['done'] != true);
    return showItemMenu(context, title: shortTitle(x.name), entries: [
      MenuEntry(Icons.info_outline_rounded, 'Voir les épisodes', () => openSeries(context, x)),
      MenuEntry(fav ? Icons.check_rounded : Icons.add_rounded, fav ? 'Retirer de ma liste' : 'Ajouter à ma liste',
          () => _s.toggleFav(key)),
      ..._more(context, key, x.name),
      if (inProgress)
        MenuEntry(Icons.remove_circle_outline_rounded, 'Retirer de « Continuer à regarder »',
            () => _s.removeFromContinue('', {'seriesId': x.id}), danger: true),
    ]);
  }

  static Future<void> continueEntry(BuildContext context, String key, Map<String, dynamic> meta) {
    final isSeries = meta['seriesId'] != null;
    final favKey = isSeries ? 'series:${meta['seriesId']}' : key;
    final fav = _s.isFav(favKey);
    final mine = meta['type'] == 'drive'; // film perso : pas de fiche ni de liste
    return showItemMenu(context, title: shortTitle(asStr(meta['title'])), subtitle: asStr(meta['sub']), entries: [
      MenuEntry(Icons.play_arrow_rounded, 'Reprendre', () => Launcher.resume(context, key, meta)),
      if (!mine) MenuEntry(Icons.info_outline_rounded, isSeries ? 'Voir les épisodes' : 'Infos', () {
        if (isSeries) {
          final x = Launcher.findSeries(asInt(meta['seriesId']));
          x != null ? openSeries(context, x) : showToast(context, "Cette série n'est plus dans ton abonnement", icon: Icons.info_outline_rounded);
        } else {
          final m = Launcher.findMovie(asInt(meta['id']));
          m != null ? openMovie(context, m) : showToast(context, "Ce film n'est plus dans ton abonnement", icon: Icons.info_outline_rounded);
        }
      }),
      if (!mine) MenuEntry(fav ? Icons.check_rounded : Icons.add_rounded, fav ? 'Retirer de ma liste' : 'Ajouter à ma liste',
          () => _s.toggleFav(favKey)),
      MenuEntry(Icons.check_circle_outline_rounded, 'Marquer comme vu', () => _s.markWatched(key, meta, true)),
      MenuEntry(Icons.remove_circle_outline_rounded, 'Retirer de « Continuer à regarder »',
          () => _s.removeFromContinue(key, meta), danger: true),
    ]);
  }

  static Future<void> channel(BuildContext context, List<LiveChannel> list, int i) {
    final c = list[i], g = LiveShelves.groupOf(c);
    // Favorite dans une autre qualité : c'est la même chaîne
    final key = 'live:${g.all.where((x) => _s.isFav('live:${x.id}')).firstOrNull?.id ?? c.id}';
    final fav = _s.isFav(key);
    return showItemMenu(context, title: g.name, entries: [
      MenuEntry(Icons.play_arrow_rounded, 'Regarder', () => Launcher.playChannels(context, list, i)),
      MenuEntry(fav ? Icons.star_rounded : Icons.star_outline_rounded,
          fav ? 'Retirer des favoris' : 'Ajouter aux favoris', () => _s.toggleFav(key)),
      if (g.all.length > 1)
        for (final (k, n) in LiveShelves.shortQualities(g.all).indexed)
          if (g.all[k].id != c.id) MenuEntry(Icons.high_quality_outlined, 'Regarder en $n', () => Launcher.playChannels(context, [...list]..[i] = g.all[k], i)),
      if (_s.recentChannels.contains(c.id))
        MenuEntry(Icons.history_toggle_off_rounded, 'Retirer des chaînes récentes', () => _s.removeRecentChannel(c.id),
            danger: true),
    ]);
  }

  static Future<void> episode(BuildContext context, Series s, SeriesInfo info, Episode e) {
    final key = 'ep:${e.id}';
    final watched = _s.isWatched(key);
    final p = _s.progressFor(key);
    final started = !watched && p != null && asInt(p['pos']) > 0;
    return showItemMenu(context, title: Launcher.episodeLabel(e), subtitle: s.name, entries: [
      MenuEntry(Icons.play_arrow_rounded, started ? 'Reprendre' : 'Lecture',
          () => Launcher.playEpisode(context, s, info, e)),
      if (started)
        MenuEntry(Icons.replay_rounded, 'Lire depuis le début',
            () => Launcher.playEpisode(context, s, info, e, fromStart: true)),
      ..._dl(context, Launcher.episodeItem(s, e), e.extension),
      MenuEntry(watched ? Icons.visibility_off_outlined : Icons.check_circle_outline_rounded,
          watched ? 'Marquer comme non vu' : 'Marquer comme vu',
          () => _s.markWatched(key, Launcher.episodeItem(s, e).meta, !watched)),
    ]);
  }
}

/// Affiche un chargement pendant une requête ; renvoie null en cas d'erreur.
Future<T?> withLoading<T>(BuildContext context, Future<T> future) async {
  // Gardés d'avance : si l'élément touché disparaît pendant l'attente, il faut quand même fermer le chargement
  final nav = Navigator.of(context, rootNavigator: true), bar = ScaffoldMessenger.of(context);
  showDialog(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black54,
    builder: (_) => PopScope(
      canPop: false,
      child: Center(
        child: Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(color: const Color(0xF2181822), borderRadius: BorderRadius.circular(20)),
          alignment: Alignment.center,
          child: SizedBox(width: 30, height: 30, child: CircularProgressIndicator(strokeWidth: 3, color: C.accent2)),
        ),
      ),
    ),
  );
  try {
    final r = await future;
    if (nav.mounted) nav.pop();
    return r;
  } catch (e) {
    if (nav.mounted) nav.pop();
    if (bar.mounted) bar.showSnackBar(SnackBar(content: Text('Erreur : $e')));
    return null;
  }
}

void showToast(BuildContext context, String text, {IconData icon = Icons.check_circle_rounded}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(
        children: [
          Icon(icon, color: C.accent2, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
      duration: const Duration(milliseconds: 2200),
    ));
}
