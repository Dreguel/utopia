import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/event_show.dart';
import '../core/look.dart';
import '../core/shelf.dart';
import '../core/shelves.dart';
import '../core/genre_tags.dart';
import '../core/badges.dart';
import '../core/errors.dart';
import '../core/models.dart';
import '../core/sagas.dart';
import '../core/theme.dart';
import '../core/tmdb.dart' show Tmdb;
import 'event_screen.dart';
import '../widgets/common.dart';
import '../core/launcher.dart';
import '../widgets/chips.dart';
import '../widgets/panels.dart';
import '../widgets/volet.dart';
import '../widgets/zones.dart';
import 'discover_screens.dart';
import 'shell.dart';
import 'surprise_screen.dart';

enum CatalogKind { movies, series }

class CatalogScreen extends StatefulWidget {
  final CatalogKind kind;
  const CatalogScreen({super.key, required this.kind});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  /// Rayon affiché : les nouveautés d'abord.
  String selected = '__recent';
  final _scroll = ScrollController();
  final _zones = GlobalKey<ZonesState>();

  bool get isMovies => widget.kind == CatalogKind.movies;

  @override
  void initState() {
    super.initState();
    Shell.backHandler = _onBack;
    Shell.volet = _volet;
  }

  /// Retour dans un rayon : on revient aux nouveautés.
  bool _onBack() {
    if (!mounted || selected == '__recent') return false;
    _open('__recent');
    return true;
  }

  /// Volet de gauche : tous les rayons, rangés par famille.
  VoletSource _volet() {
    final out = <VoletItem>[
      const VoletItem('__recent', 'Nouveautés', icon: Icons.fiber_new_rounded),
      const VoletItem('__fav', 'Ma liste', icon: Icons.favorite_rounded),
      for (final l in _lists) VoletItem('__${l.id}', l.name, icon: Icons.playlist_play_rounded),
      if (_hasSagas) const VoletItem('__sagas', 'Sagas', icon: Icons.auto_stories_rounded),
      const VoletItem('__surprise', 'Surprends-moi', icon: Icons.casino_outlined),
    ];
    var g = '';
    for (final x in Shelves.of(isMovies)) {
      if (x.group != g) out.add(VoletItem.title(Shelves.groups[g = x.group] ?? ''));
      out.add(VoletItem(x.id, x.title, count: ShelfContent.of(isMovies, x.id).length));
    }
    return VoletSource(title: isMovies ? 'Films' : 'Séries', selected: selected, items: out, onPick: (id) => id == '__surprise' ? _surprise() : _open(id));
  }

  /// Affiche un rayon.
  void _open(String id) {
    setState(() {
      selected = id;
      _sift = const Sift();
      _sortRun++;
      _sorting = false;
      _memoKey = '';
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _zones.currentState?.forget();
    // Une fois la page reconstruite, la télécommande arrive sur la première affiche
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !isWide(context)) return;
      if (!(_zones.currentState?.enterBody() ?? false)) _zones.currentState?.go(1);
    });
  }

  List<UserList> get _lists => AppState.I.lists.where((l) => l.keys.any((k) => k.startsWith(isMovies ? 'movie:' : 'series:'))).toList();

  Shelf? _shelf(String id) => Shelves.of(isMovies).where((x) => x.id == id).firstOrNull;

  String _titleOf(String id) => switch (id) {
        '__recent' => _sift.active ? (isMovies ? 'Tous les films' : 'Toutes les séries') : 'Nouveautés',
        '__fav' => 'Ma liste',
        '__sagas' => 'Sagas',
        _ => _listOf(id)?.name ?? _shelf(id)?.title ?? '',
      };

  /// Bulles : ce qu'on ouvre le plus, puis les genres ; le reste est dans « Tous les rayons ».
  List<ChipItem> _bubbles() {
    final all = Shelves.of(isMovies);
    final first = [for (final x in all) if (x.group == 'genres') x, for (final x in all) if (x.group != 'genres') x].take(16).toList();
    final now = _shelf(selected);
    return [
      const ChipItem('__recent', 'Nouveautés'),
      const ChipItem('__fav', 'Ma liste'),
      for (final l in _lists) ChipItem('__${l.id}', l.name),
      if (_hasSagas) const ChipItem('__sagas', 'Sagas'),
      if (now != null && !first.contains(now)) ChipItem(now.id, now.title),
      for (final x in first) ChipItem(x.id, x.title),
      if (!isWide(context) && (all.length > first.length || all.length > 6)) const ChipItem('__tous', 'Tous les rayons', Icons.expand_more_rounded),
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
    return l != null ? l.keys.contains(key) : _shelf(selected)?.cats.contains(category) ?? false;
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

  /// Boutons ronds à droite du titre : ils se déploient à la télécommande.
  List<Widget> _tools() => [
        // (à la télécommande, le bout de la rangée de bulles est loin)
        if (isWide(context)) FoldButton(icon: Icons.grid_view_rounded, label: 'Tous les rayons', onTap: Shell.openVolet),
        if (selected != '__sagas') ...[
          FoldButton(icon: Icons.swap_vert_rounded, label: 'Trier', onTap: _pickSort, on: isWide(context) && _sift.sort.isNotEmpty),
          FoldButton(icon: Icons.tune_rounded, label: _sift.filters == 0 ? 'Filtrer' : 'Filtrer (${_sift.filters})', onTap: _pickFilters, on: _sift.filters > 0),
        ],
        FoldButton(icon: Icons.casino_outlined, label: 'Surprends-moi', onTap: _surprise),
      ];

  /// Tous les rayons d'un coup, avec leur nombre de titres.
  Future<void> _pickShelf() async {
    final all = Shelves.of(isMovies);
    final pick = await pickFromList(context, title: 'Tous les rayons', selected: selected, items: [
      const MapEntry('__recent', 'Nouveautés'),
      const MapEntry('__fav', 'Ma liste'),
      for (final l in _lists) MapEntry('__${l.id}', l.name),
      if (_hasSagas) const MapEntry('__sagas', 'Sagas'),
      for (final x in all) MapEntry(x.id, x.title),
    ], counts: {
      for (final x in all) x.id: ShelfContent.of(isMovies, x.id).length,
    });
    if (pick != null && mounted) _open(pick);
  }

  bool get _hasSagas => isMovies && Tmdb.available && !AppState.I.profile.kids;

  _Entry _movieEntry(Movie m) => _Entry(m.name, m.poster, m.rating, () => Menus.openMovie(context, m), () => Menus.movie(context, m),
      watchedOf: () => AppState.I.isWatched('movie:${m.id}'), tagOf: () => movieTag(m), sub: m.year);
  _Entry _seriesEntry(Series x) =>
      _Entry(x.name, x.poster, x.rating, () => Menus.openSeries(context, x), () => Menus.series(context, x), tagOf: () => seriesTag(x), sub: yearOf(x.year));

  List<_Entry> _computeItems() {
    final s = AppState.I;
    _Entry entry(Object o) => o is Movie ? _movieEntry(o) : _seriesEntry(o as Series);
    if (selected == '__recent') {
      return isMovies ? topBy(s.movies, 300, (m) => m.added).map(_movieEntry).toList() : topBy(s.series, 300, (x) => x.lastModified).map(_seriesEntry).toList();
    }
    if (!selected.startsWith('__')) return ShelfContent.of(isMovies, selected).map(entry).toList();
    return isMovies
        ? s.movies.where((m) => _inPick('movie:${m.id}', m.categoryId)).map(_movieEntry).toList()
        : s.series.where((x) => _inPick('series:${x.id}', x.categoryId)).map(_seriesEntry).toList();
  }

  @override
  void dispose() {
    if (Shell.backHandler == _onBack) Shell.backHandler = null;
    if (Shell.volet == _volet) Shell.volet = null;
    _scroll.dispose();
    super.dispose();
  }

  Widget _card(_Entry e, double pw, {bool autofocus = false}) => PosterCard(
        width: pw,
        autofocus: autofocus,
        title: e.title,
        image: e.image,
        sub: posterNote(e.sub, e.rating),
        badge: e.badge,
        watched: e.watchedOf?.call() ?? false,
        // (les nouveautés le sont toutes)
        tag: selected == '__recent' ? null : e.tagOf?.call(),
        onTap: e.onTap,
        onLongPress: e.onMenu,
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.I, EventShow.I]),
      builder: (context, _) {
        // Rayon masqué ou disparu du serveur : retour aux nouveautés
        if (_titleOf(selected).isEmpty) selected = '__recent';
        final wide = isWide(context);
        final x = EventShow.I;
        final items = [
          // La série maison, en tête des nouveautés le temps de sa mise en avant
          if (x.featured && selected == '__recent' && !_sift.active) _Entry(x.title, x.poster, 0, () => EventScreen.open(context), () => playEvent(context), badge: 'À LA UNE', sub: '${x.episodes.length} épisodes'),
          ..._items(),
        ];
        final pw = posterWidth(context), side = pageSide(context);
        final grid = _sorting && items.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : items.isEmpty
            ? EmptyState(
                isMovies ? Icons.movie_outlined : Icons.video_library_outlined,
                _sift.filters > 0 ? 'Rien avec ces filtres. Essaie d’en enlever un.' : selected == '__fav' ? 'Rien dans ta liste pour le moment.' : 'Aucun titre dans ce rayon.',
              )
            : Appear(
                key: ValueKey('grid-$selected-${_sift.key}'),
                dy: 10,
                durationMs: 260,
                child: GridView.builder(
                  addAutomaticKeepAlives: false,
                  controller: _scroll,
                  clipBehavior: Clip.hardEdge,
                  // Une rangée d'avance prête (images comprises) quand on descend
                  cacheExtent: 520,
                  padding: EdgeInsets.fromLTRB(side, 12, side, 40),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: pw + 16,
                    mainAxisSpacing: Look.cur.cardGap,
                    crossAxisSpacing: Look.cur.cardGap,
                    childAspectRatio: pw / (pw * 1.5 + (Look.cur.showTitles ? 50 : 14)),
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _card(items[i], pw, autofocus: wide && i == 0),
                ),
              );
        final n = items.length;
        return Zones(
          key: _zones,
          onTop: wide ? Shell.toMenu : null,
          bars: [
            PageTitle(
              wide || _sift.active ? _titleOf(selected) : '',
              note: _sorting ? 'Je trie…' : '${_thousands(n)} ${selected == '__sagas' ? 'saga' : isMovies ? 'film' : 'série'}${n > 1 ? 's' : ''}',
              tools: _tools(),
            ),
            ChipRow(selected: selected, items: _bubbles(), onTap: (id) => id == '__tous' ? _pickShelf() : _open(id)),
          ],
          body: grid,
        );
      },
    );
  }
}

/// « 1 240 »
String _thousands(int n) => '$n'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}\u202f');

class _Entry {
  final String title;
  final String image;
  final double rating;
  final VoidCallback onTap;
  final VoidCallback onMenu;
  final bool Function()? watchedOf;
  final Tag? Function()? tagOf; // calculé seulement pour les affiches visibles
  final String badge, sub;
  _Entry(this.title, this.image, this.rating, this.onTap, this.onMenu, {this.watchedOf, this.tagOf, this.badge = '', this.sub = ''});
}
