import 'package:flutter/material.dart';

import '../core/my_videos.dart';
import 'my_videos_screen.dart';
import '../core/app_state.dart';
import '../core/look.dart';
import '../core/badges.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../core/launcher.dart';

enum CatalogKind { movies, series }

class CatalogScreen extends StatefulWidget {
  final CatalogKind kind;
  const CatalogScreen({super.key, required this.kind});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  String selected = '__recent';
  final _scroll = ScrollController();

  bool get isMovies => widget.kind == CatalogKind.movies;

  int _catsVersion = -1;
  int _mineN = -1;
  List<MapEntry<String, String>> _cats = [];

  /// Mémorisé : ne reparcourt pas tout le catalogue à chaque reconstruction.
  List<MapEntry<String, String>> _categories() {
    final s = AppState.I;
    final mineN = isMovies ? MyVideos.I.list.length : 0;
    if (_catsVersion == s.catalogVersion && _mineN == mineN) return _cats;
    _catsVersion = s.catalogVersion;
    _mineN = mineN;
    final cats = isMovies ? s.vodCats : s.seriesCats;
    final items = isMovies ? s.movies.map((m) => m.categoryId) : s.series.map((x) => x.categoryId);
    final used = items.toSet();
    return _cats = [
      const MapEntry('__recent', 'Récents'),
      const MapEntry('__fav', 'Ma liste'),
      for (final c in cats)
        if (used.contains(c.id)) MapEntry(c.id, c.name),
    ];
  }

  String _memoKey = '';
  List<_Entry> _memo = [];

  /// Mémorisé : on ne retrie pas des dizaines de milliers de titres à chaque image.
  List<_Entry> _items() {
    final s = AppState.I;
    final key = '$selected|${s.catalogVersion}|${s.favorites.length}|${s.progress.length}|${MyVideos.I.list.length}|${MyVideos.I.list.where((v) => v.poster.isNotEmpty).length}';
    if (key == _memoKey) return _memo;
    _memoKey = key;
    return _memo = _computeItems();
  }

  List<_Entry> _computeItems() {
    final s = AppState.I;
    // Tes films à toi (Google Drive) sont des films comme les autres : en tête des récents
    final mine = isMovies && selected == '__recent'
        ? [
            for (final v in MyVideos.I.list)
              _Entry(v.shownTitle, v.poster, 0, () => playMyVideo(context, v), () => myVideoMenu(context, v),
                  watched: s.isWatched(v.key)),
          ]
        : <_Entry>[];
    if (isMovies) {
      Iterable<Movie> list = s.movies;
      if (selected == '__fav') {
        list = list.where((m) => s.isFav('movie:${m.id}'));
      } else if (selected == '__recent') {
        list = ([...s.movies]..sort((a, b) => b.added.compareTo(a.added))).take(300);
      } else {
        list = list.where((m) => m.categoryId == selected);
      }
      return [
        ...mine,
        ...list.map((m) => _Entry(m.name, m.poster, m.rating, () => Menus.openMovie(context, m),
            () => Menus.movie(context, m),
            watched: s.isWatched('movie:${m.id}'), tagOf: () => movieTag(m))),
      ];
    }
    Iterable<Series> list = s.series;
    if (selected == '__fav') {
      list = list.where((x) => s.isFav('series:${x.id}'));
    } else if (selected == '__recent') {
      list = ([...s.series]..sort((a, b) => b.lastModified.compareTo(a.lastModified))).take(300);
    } else {
      list = list.where((x) => x.categoryId == selected);
    }
    return list
        .map((x) => _Entry(x.name, x.poster, x.rating, () => Menus.openSeries(context, x),
            () => Menus.series(context, x), tagOf: () => seriesTag(x)))
        .toList();
  }

  Map<String, int> _counts() {
    final out = <String, int>{};
    final ids = isMovies ? AppState.I.movies.map((m) => m.categoryId) : AppState.I.series.map((x) => x.categoryId);
    for (final id in ids) {
      out[id] = (out[id] ?? 0) + 1;
    }
    return out;
  }

  void _select(String id) {
    setState(() => selected = id);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.I, MyVideos.I]),
      builder: (context, _) {
        final cats = _categories();
        final items = _items();
        final wide = isWide(context);
        final pw = posterWidth(context);

        final grid = items.isEmpty
            ? EmptyState(
                isMovies ? Icons.movie_outlined : Icons.video_library_outlined,
                selected == '__fav' ? 'Rien dans ta liste pour le moment.' : 'Aucun contenu dans cette catégorie.',
              )
            : Appear(
                key: ValueKey('grid-$selected'),
                dy: 10,
                durationMs: 260,
                child: GridView.builder(
                controller: _scroll,
                clipBehavior: Clip.none,
                // Une rangée d'avance prête (images comprises) quand on descend
                cacheExtent: 520,
                padding: EdgeInsets.fromLTRB(wide ? 28 : 16, 12, wide ? 28 : 16, 40),
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: pw + 16,
                  mainAxisSpacing: Look.cur.cardGap,
                  crossAxisSpacing: Look.cur.cardGap,
                  childAspectRatio: pw / (pw * 1.5 + (Look.cur.showTitles ? 50 : 14)),
                ),
                itemCount: items.length,
                itemBuilder: (_, i) => PosterCard(
                  width: pw,
                  autofocus: wide && i == 0,
                  title: items[i].title,
                  image: items[i].image,
                  badge: items[i].rating > 0 ? '★ ${items[i].rating.toStringAsFixed(1)}' : '',
                  watched: items[i].watched,
                  tag: items[i].tagOf?.call(),
                  onTap: items[i].onTap,
                  onLongPress: items[i].onMenu,
                ),
              ),
              );

        if (wide) {
          return Row(
            children: [
              SizedBox(
                width: 200,
                child: FocusTraversalGroup(
                  child: _CategoryList(cats: cats, selected: selected, onSelect: _select),
                ),
              ),
              Expanded(
                child: SafeArea(
                  left: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(28, 24, 28, 4),
                        child: Text(
                          cats.firstWhere((c) => c.key == selected, orElse: () => cats.first).value,
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                        ),
                      ),
                      Expanded(child: FocusTraversalGroup(child: grid)),
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        // Téléphone : un bouton « Catégorie ▾ » + raccourcis Récents / Ma liste
        final current = cats.firstWhere((c) => c.key == selected, orElse: () => cats.first);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(
                children: [
                  Flexible(
                    child: CategoryButton(
                      label: current.value,
                      onTap: () async {
                        final counts = _counts();
                        final pick = await pickFromList(
                          context,
                          title: isMovies ? 'Catégories de films' : 'Catégories de séries',
                          items: cats,
                          selected: selected,
                          counts: counts,
                        );
                        if (pick != null) _select(pick);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (selected != '__fav')
                    _MiniChip(label: 'Ma liste', onTap: () => _select('__fav'))
                  else
                    _MiniChip(label: 'Récents', onTap: () => _select('__recent')),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
              child: Text('${items.length} titre${items.length > 1 ? 's' : ''}',
                  style: TextStyle(color: C.muted, fontSize: 12)),
            ),
            Expanded(child: grid),
          ],
        );
      },
    );
  }
}

class _Entry {
  final String title;
  final String image;
  final double rating;
  final VoidCallback onTap;
  final VoidCallback onMenu;
  final bool watched;
  final Tag? Function()? tagOf; // calculé seulement pour les affiches visibles
  _Entry(this.title, this.image, this.rating, this.onTap, this.onMenu, {this.watched = false, this.tagOf});
}

class _CategoryList extends StatelessWidget {
  final List<MapEntry<String, String>> cats;
  final String selected;
  final ValueChanged<String> onSelect;

  const _CategoryList({required this.cats, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: C.panel,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
        itemCount: cats.length,
        itemBuilder: (_, i) {
          final c = cats[i];
          final sel = c.key == selected;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Focusable(
              radius: 8,
              focusScale: 1.02,
              autofocus: sel,
              onTap: () => onSelect(c.key),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                color: sel ? C.accent.withValues(alpha: 0.22) : Colors.transparent,
                child: Text(
                  c.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: sel ? Colors.white : C.muted, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _MiniChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Focusable(
        onTap: onTap,
        radius: 20,
        focusScale: 1.03,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          color: C.surface2,
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      );
}
