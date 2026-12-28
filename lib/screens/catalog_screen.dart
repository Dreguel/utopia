import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/look.dart';
import '../core/shelf.dart';
import '../core/genre_tags.dart';
import '../core/badges.dart';
import '../core/errors.dart';
import '../core/models.dart';
import '../core/sagas.dart';
import '../core/theme.dart';
import '../core/tmdb.dart' show Tmdb;
import '../widgets/common.dart';
import '../core/launcher.dart';
import '../widgets/panels.dart';
import 'discover_screens.dart';
import 'surprise_screen.dart';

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

  String _catsKey = '';
  List<MapEntry<String, String>> _cats = [];

  /// Mémorisé : ne reparcourt pas tout le catalogue à chaque reconstruction.
  List<MapEntry<String, String>> _categories() {
    final s = AppState.I;
    final lists = s.lists.where((l) => l.keys.any((k) => k.startsWith(isMovies ? 'movie:' : 'series:'))).toList();
    final ck = '${s.catalogVersion}|${lists.map((l) => '${l.id}${l.name}').join()}';
    if (_catsKey == ck) return _cats;
    _catsKey = ck;
    final cats = isMovies ? s.vodCats : s.seriesCats;
    final items = isMovies ? s.movies.map((m) => m.categoryId) : s.series.map((x) => x.categoryId);
    final used = items.toSet();
    return _cats = [
      const MapEntry('__recent', 'Récents'),
      const MapEntry('__fav', 'Ma liste'),
      for (final l in lists) MapEntry('__${l.id}', l.name),
      if (isMovies && Tmdb.available && !s.profile.kids) const MapEntry('__sagas', 'Sagas'),
      for (final c in cats)
        if (used.contains(c.id)) MapEntry(c.id, c.name),
    ];
  }

  String _memoKey = '';
  List<_Entry> _memo = [];

  /// Mémorisé : on ne retrie pas des dizaines de milliers de titres à chaque image.
  List<_Entry> _items() {
    final s = AppState.I;
    if (_sift.active && selected != '__sagas') return _sifted();
    if (selected == '__sagas') return _sagaItems();
    final key = '$selected|${s.catalogVersion}|${s.favorites.length}|${_listOf(selected)?.keys.length}';
    if (key == _memoKey) return _memo;
    _memoKey = key;
    return _memo = _computeItems();
  }

  UserList? _listOf(String id) => id.startsWith('__l') ? AppState.I.lists.where((l) => '__${l.id}' == id).firstOrNull : null;

  /// Titres de la catégorie choisie, avant tri et filtres.
  bool _inPick(String key, String category) {
    if (selected == '__recent') return true;
    if (selected == '__fav') return AppState.I.isFav(key);
    final l = _listOf(selected);
    return l != null ? l.keys.contains(key) : category == selected;
  }

  // ---------- Sagas ----------
  List<Saga> _sagas = [];
  int _sagasFor = -1;

  List<_Entry> _sagaItems() {
    final v = AppState.I.catalogVersion;
    if (_sagasFor != v) {
      _sagasFor = v;
      _sorting = true;
      void show(List<Saga> l) {
        if (mounted && _sagasFor == v) setState(() => _sagas = l);
      }
      Sagas.all(onSome: show).then(show, onError: (Object e, StackTrace st) => ErrorLog.add(e, st, where: 'sagas')).whenComplete(() {
        if (mounted && _sagasFor == v) setState(() => _sorting = false);
      });
    }
    _memoKey = '';
    return [
      for (final g in _sagas)
        _Entry(g.name, g.poster.isNotEmpty ? g.poster : g.films.first.$2.poster, 0, () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SagaScreen(saga: g))), () {},
            badge: '${g.films.length} films'),
    ];
  }

  // ---------- Télécommande : catégories, boutons du haut et grille ----------
  final _gridArea = FocusNode(debugLabel: 'grille', canRequestFocus: false, skipTraversal: true);
  final _sortNode = FocusNode(debugLabel: 'trier');

  /// L'affiche la plus proche de la sélection, en partant du bord gauche ou du haut.
  bool _toGrid({required bool fromLeft}) {
    final now = FocusManager.instance.primaryFocus?.rect, seen = _gridArea.rect;
    if (now == null) return false;
    FocusNode? best;
    var least = double.infinity;
    for (final n in _gridArea.traversalDescendants) {
      final r = n.rect;
      if (r.bottom < seen.top + 4 || r.top > seen.bottom - 4) continue;
      final d = fromLeft ? (r.center.dy - now.center.dy).abs() + (r.left - seen.left) * 4 : (r.top - seen.top).abs() * 4 + (r.center.dx - now.center.dx).abs();
      if (d < least) (best, least) = (n, d);
    }
    best?.requestFocus();
    return best != null;
  }

  KeyEventResult _gridKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || e.logicalKey != LogicalKeyboardKey.arrowUp) return KeyEventResult.ignored;
    final now = FocusManager.instance.primaryFocus?.rect;
    if (now == null || _gridArea.traversalDescendants.any((n) => n.rect.top < now.top - 8)) return KeyEventResult.ignored;
    if (selected == '__sagas') return KeyEventResult.ignored;
    _sortNode.requestFocus(); // première rangée : les boutons, jamais une catégorie au hasard
    return KeyEventResult.handled;
  }

  Widget _keyTo(LogicalKeyboardKey key, bool Function() go, Widget child) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, e) => e is! KeyUpEvent && e.logicalKey == key && go() ? KeyEventResult.handled : KeyEventResult.ignored,
        child: child,
      );

  // ---------- Trier et filtrer ----------
  Sift _sift = const Sift();
  bool _sorting = false;
  int _sortRun = 0;

  /// Préparé en tâche de fond : l'ancienne grille reste affichée pendant ce temps.
  List<_Entry> _sifted() {
    final s = AppState.I;
    final key = '$selected|${s.catalogVersion}|${selected == '__fav' ? s.favorites.length : 0}|${_listOf(selected)?.keys.length}|${_sift.key}';
    if (key == _memoKey) return _memo;
    _memoKey = key;
    final run = ++_sortRun, sift = _sift;
    _sorting = true;
    () async {
      var out = <_Entry>[];
      try {
        if (isMovies) {
          final from = s.movies.where((m) => _inPick('movie:${m.id}', m.categoryId)).toList();
          out = [for (final m in await sift.movies(from)) _movieEntry(m)];
        } else {
          final from = s.series.where((x) => _inPick('series:${x.id}', x.categoryId)).toList();
          out = [for (final x in await sift.series(from)) _seriesEntry(x)];
        }
      } catch (e, st) {
        ErrorLog.add(e, st, where: 'tri');
      }
      if (!mounted || run != _sortRun) return;
      setState(() {
        _memo = out;
        _sorting = false;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }();
    return _memo;
  }

  void _setSift(Sift f) {
    if (!f.active) {
      _sortRun++;
      _sorting = false;
      _memoKey = '';
    }
    setState(() => _sift = f);
  }

  void _pickSort() => showPanel(context, title: 'Trier', sections: [
        PanelSection('', [
          for (final e in Sift.sorts.entries)
            PanelOption(label: e.key.isEmpty && selected == '__recent' ? 'Récents' : e.value, selected: _sift.sort == e.key, onTap: () => _setSift(_sift.copy(sort: e.key))),
        ]),
      ]);

  void _pick<T>(String title, Map<T, String> choices, T now, Sift Function(T) make) => showPanel(context, title: title, sections: [
        PanelSection('', [
          for (final e in choices.entries)
            PanelOption(label: e.value, selected: e.key == now, onTap: () {
              _setSift(make(e.key));
              _pickFilters(); // on peut enchaîner les filtres
            }),
        ]),
      ]);

  void _pickFilters() {
    final f = _sift;
    final genres = {
      '': 'Tous',
      for (final g in GenreTags.all)
        if (!AppState.I.profile.kids || const {'Animation', 'Famille', 'Aventure', 'Comédie', 'Fantastique'}.contains(g.$1)) g.$1: g.$1,
    };
    showPanel(context, title: 'Filtrer', subtitle: 'Les filtres se cumulent', sections: [
      PanelSection('', [
        PanelOption(label: 'Voir le résultat', icon: Icons.check_rounded, onTap: () {}),
        PanelOption(label: 'Genre', sublabel: genres[f.genre] ?? 'Tous', icon: Icons.theater_comedy_outlined, onTap: () => _pick('Genre', genres, f.genre, (v) => f.copy(genre: v))),
        PanelOption(label: 'Note', sublabel: Sift.notes[f.note]!, icon: Icons.star_outline_rounded, onTap: () => _pick('Note minimum', Sift.notes, f.note, (v) => f.copy(note: v))),
        PanelOption(label: 'Époque', sublabel: Sift.decades[f.decade]!, icon: Icons.event_outlined, onTap: () => _pick('Époque', Sift.decades, f.decade, (v) => f.copy(decade: v))),
        if (isMovies && Tmdb.available)
          PanelOption(label: 'Durée', sublabel: Sift.lengths[f.length]!, icon: Icons.schedule_rounded, onTap: () => _pick('Durée', Sift.lengths, f.length, (v) => f.copy(length: v))),
        PanelOption(
            label: isMovies ? 'Pas encore vus' : 'Pas encore commencées',
            sublabel: f.unseen ? 'Oui' : 'Non',
            icon: Icons.visibility_off_outlined,
            onTap: () {
              _setSift(f.copy(unseen: !f.unseen));
              _pickFilters();
            }),
        if (f.filters > 0) PanelOption(label: 'Tout effacer', icon: Icons.filter_alt_off_outlined, danger: true, onTap: () => _setSift(Sift(sort: f.sort))),
      ]),
    ]);
  }

  void _surprise() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SurpriseScreen(movies: isMovies)));

  Widget _tool(IconData icon, String label, VoidCallback onTap, {bool on = false, FocusNode? node}) => Focusable(
        focusNode: node,
        onTap: onTap,
        radius: 18,
        focusScale: 1.05,
        child: Container(
          padding: EdgeInsets.fromLTRB(label.isEmpty ? 10 : 12, 8, label.isEmpty ? 10 : 14, 8),
          color: on ? C.accent : C.surface2,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: on ? C.on(C.accent) : null),
            if (label.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(label, maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: on ? C.on(C.accent) : null, shadows: on ? const [] : null)),
            ],
          ]),
        ),
      );

  List<Widget> _tools() => [
        _tool(Icons.swap_vert_rounded, 'Trier', _pickSort, on: _sift.sort.isNotEmpty, node: _sortNode),
        const SizedBox(width: 8),
        _tool(Icons.filter_list_rounded, _sift.filters == 0 ? 'Filtrer' : 'Filtrer (${_sift.filters})', _pickFilters, on: _sift.filters > 0),
      ];

  _Entry _movieEntry(Movie m) => _Entry(m.name, m.poster, m.rating, () => Menus.openMovie(context, m), () => Menus.movie(context, m),
      watchedOf: () => AppState.I.isWatched('movie:${m.id}'), tagOf: () => movieTag(m));
  _Entry _seriesEntry(Series x) =>
      _Entry(x.name, x.poster, x.rating, () => Menus.openSeries(context, x), () => Menus.series(context, x), tagOf: () => seriesTag(x));

  List<_Entry> _computeItems() {
    final s = AppState.I;
    if (isMovies) {
      Iterable<Movie> list = s.movies;
      if (selected == '__fav') {
        list = list.where((m) => s.isFav('movie:${m.id}'));
      } else if (selected == '__recent') {
        list = topBy(s.movies, 300, (m) => m.added);
      } else {
        list = list.where((m) => _inPick('movie:${m.id}', m.categoryId));
      }
      return list.map(_movieEntry).toList();
    }
    Iterable<Series> list = s.series;
    if (selected == '__fav') {
      list = list.where((x) => s.isFav('series:${x.id}'));
    } else if (selected == '__recent') {
      list = topBy(s.series, 300, (x) => x.lastModified);
    } else {
      list = list.where((x) => _inPick('series:${x.id}', x.categoryId));
    }
    return list.map(_seriesEntry).toList();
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
    _gridArea.dispose();
    _sortNode.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final cats = _categories();
        // Catégorie masquée ou disparue du serveur : retour aux récents
        if (!cats.any((c) => c.key == selected)) selected = '__recent';
        final items = _items();
        final wide = isWide(context);
        final pw = posterWidth(context);

        final all = _sift.active && selected == '__recent' ? (isMovies ? 'Tous les films' : 'Toutes les séries') : null;
        final grid = _sorting && items.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : items.isEmpty
            ? EmptyState(
                isMovies ? Icons.movie_outlined : Icons.video_library_outlined,
                _sift.filters > 0 ? 'Rien avec ces filtres. Essaie d’en enlever un.' : selected == '__fav' ? 'Rien dans ta liste pour le moment.' : 'Aucun contenu dans cette catégorie.',
              )
            : Appear(
                key: ValueKey('grid-$selected-${_sift.key}'),
                dy: 10,
                durationMs: 260,
                child: GridView.builder(
                addAutomaticKeepAlives: false,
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
                  badge: items[i].badge.isNotEmpty ? items[i].badge : items[i].rating > 0 ? '★ ${items[i].rating.toStringAsFixed(1)}' : '',
                  watched: items[i].watchedOf?.call() ?? false,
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
                child: _keyTo(LogicalKeyboardKey.arrowRight, () => _toGrid(fromLeft: true), FocusTraversalGroup(
                  child: CategoryList(cats: cats, selected: selected, onSelect: _select),
                )),
              ),
              Expanded(
                child: SafeArea(
                  left: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(28, 24, 28, 4),
                        child: _keyTo(LogicalKeyboardKey.arrowDown, () => _toGrid(fromLeft: false), Row(children: [
                          Expanded(
                            child: Text(
                              all ?? cats.firstWhere((c) => c.key == selected, orElse: () => cats.first).value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (_sorting) const Padding(padding: EdgeInsets.only(right: 12), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
                          if (selected != '__sagas') ..._tools(),
                          const SizedBox(width: 8),
                          _tool(Icons.casino_outlined, 'Surprends-moi', _surprise),
                        ])),
                      ),
                      Expanded(child: Focus(focusNode: _gridArea, canRequestFocus: false, skipTraversal: true, onKeyEvent: _gridKey, child: FocusTraversalGroup(child: grid))),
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
                      label: all ?? current.value,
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
                  const SizedBox(width: 8),
                  _tool(Icons.casino_outlined, '', _surprise),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 16, 0),
              child: Row(children: [
                Expanded(
                  child: Text(_sorting ? 'Je trie…' : '${items.length} titre${items.length > 1 ? 's' : ''}',
                      maxLines: 1, style: TextStyle(color: C.muted, fontSize: 12)),
                ),
                if (selected != '__sagas') ..._tools(),
              ]),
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
  final bool Function()? watchedOf;
  final Tag? Function()? tagOf; // calculé seulement pour les affiches visibles
  final String badge;
  _Entry(this.title, this.image, this.rating, this.onTap, this.onMenu, {this.watchedOf, this.tagOf, this.badge = ''});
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
