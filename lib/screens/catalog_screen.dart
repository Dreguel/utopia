import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/look.dart';
import '../core/shelf.dart';
import '../core/shelves.dart';
import '../core/genre_tags.dart';
import '../core/badges.dart';
import '../core/errors.dart';
import '../core/models.dart';
import '../core/native.dart';
import '../core/sagas.dart';
import '../core/theme.dart';
import '../core/tmdb.dart' show Tmdb;
import '../widgets/common.dart';
import '../core/launcher.dart';
import '../widgets/chips.dart';
import '../widgets/panels.dart';
import '../widgets/rail_list.dart';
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
  /// Rayon ouvert (grille) ; vide = les lignes.
  String selected = '';

  /// Lignes affichées : toutes, ou une famille de rayons (genres, plateformes…).
  String group = '';
  String _from = ''; // rayon d'où l'on revient
  final _scroll = ScrollController();
  final _zones = GlobalKey<ZonesState>();
  final _rows = GlobalKey<RailListState>();

  bool get isMovies => widget.kind == CatalogKind.movies;

  @override
  void initState() {
    super.initState();
    Shell.backHandler = _onBack;
    Shell.volet = _volet;
  }

  /// Retour dans un rayon : on revient aux lignes.
  bool _onBack() {
    if (!mounted || selected.isEmpty && group.isEmpty) return false;
    if (selected.isNotEmpty) {
      _open('');
    } else {
      _family('');
    }
    return true;
  }

  /// Volet de gauche : tous les rayons, rangés par famille.
  VoletSource _volet() {
    final out = <VoletItem>[
      const VoletItem('', 'Tout en lignes', icon: Icons.view_stream_rounded),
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
    return VoletSource(title: isMovies ? 'Films' : 'Séries', selected: selected, items: out, onPick: (id) => id == '__surprise' ? _surprise() : id.isEmpty ? _family('') : _open(id));
  }

  // Place dans les lignes, retrouvée en revenant d'un rayon
  ScrollController _lines_ = ScrollController();

  /// Ouvre un rayon en grille (vide = retour aux lignes).
  void _open(String id) {
    if (selected.isEmpty && id.isNotEmpty && _lines_.hasClients) {
      final old = _lines_;
      _lines_ = ScrollController(initialScrollOffset: old.offset);
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    setState(() {
      _from = selected;
      selected = id;
      _sift = const Sift();
      _sortRun++;
      _sorting = false;
      _memoKey = '';
    });
    _settle();
  }

  void _family(String g) {
    final old = _lines_;
    _lines_ = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    setState(() {
      group = g;
      selected = '';
      _from = '';
    });
    _settle();
  }

  /// Une fois la page reconstruite, la télécommande arrive dedans.
  void _settle() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _zones.currentState?.forget();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !isWide(context)) return;
      if (selected.isEmpty) {
        final x = _shown.where((x) => x.id == _from).firstOrNull;
        if (x != null && (_rows.currentState?.goTo(x.title) ?? false)) return;
      }
      if (!(_zones.currentState?.go(1) ?? false)) _zones.currentState?.go(0);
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

  /// Rayons des lignes affichées.
  List<Shelf> get _shown => [
        if (group.isEmpty) const Shelf('__recent', 'Nouveautés', '', {}),
        for (final x in Shelves.of(isMovies))
          if (group.isEmpty || x.group == group) x,
      ];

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

  Widget _tool(IconData icon, String label, VoidCallback onTap, {bool on = false}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: PillChip(item: ChipItem(label, label, icon), on: on, onTap: onTap),
      );

  List<Widget> _tools() => [
        if (isWide(context)) _tool(Icons.menu_rounded, 'Rayons', Shell.openVolet),
        if (selected != '__sagas') ...[
          _tool(Icons.swap_vert_rounded, 'Trier', _pickSort, on: _sift.sort.isNotEmpty),
          _tool(Icons.filter_list_rounded, _sift.filters == 0 ? 'Filtrer' : 'Filtrer (${_sift.filters})', _pickFilters, on: _sift.filters > 0),
        ],
        if (!isWide(context)) _tool(Icons.menu_rounded, 'Rayons', _pickShelf),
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
    _lines_.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Widget _card(_Entry e, double pw, {bool autofocus = false, bool bare = false}) => PosterCard(
        width: pw,
        autofocus: autofocus,
        title: e.title,
        image: e.image,
        sub: posterNote(e.sub, e.rating),
        bare: bare,
        badge: e.badge,
        watched: e.watchedOf?.call() ?? false,
        // Les nouveautés le sont toutes, et les lignes restent sobres
        tag: bare || selected == '__recent' ? null : e.tagOf?.call(),
        onTap: e.onTap,
        onLongPress: e.onMenu,
      );

  /// Les rayons, une ligne chacun.
  Widget _lines() {
    final wide = isWide(context), pw = posterWidth(context) * (wide ? .8 : 1);
    final shown = _shown;
    return RailList(
      key: _rows,
      controller: _lines_,
      onTop: () => _zones.currentState?.go(0) ?? false,
      rails: [
        for (final (k, x) in shown.indexed)
          Rail(
            title: x.title,
            more: true,
            group: 'rayon',
            // À la télécommande : le volet (←) ou la dernière vignette ; le bouton est pour le doigt
            actionLabel: Native.isTv ? null : 'Tout voir',
            onAction: () => _open(x.id),
            // Une ligne vide n'est pas affichée : le vrai contenu n'est trié que quand elle arrive à l'écran
            count: _countOf(x) == 0 ? 0 : (_countOf(x) > 18 ? 19 : _countOf(x)),
            itemWidth: pw,
            height: pw * 1.5 + 18,
            builder: (_, i) {
              final l = x.id == '__recent' ? _recent() : ShelfContent.top(isMovies, x.id);
              if (i >= l.length) return _AllCard(width: pw, count: _countOf(x), onTap: () => _open(x.id));
              final o = l[i];
              return _card(o is Movie ? _movieEntry(o) : _seriesEntry(o as Series), pw, bare: true, autofocus: wide && k == 0 && i == 0);
            },
          ),
      ],
    );
  }

  int _countOf(Shelf x) => x.id == '__recent' ? (isMovies ? AppState.I.movies.length : AppState.I.series.length) : ShelfContent.of(isMovies, x.id).length;

  int _recentFor = -1;
  List<Object> _recentTop = const [];
  List<Object> _recent() {
    final s = AppState.I;
    if (_recentFor == s.catalogVersion) return _recentTop;
    _recentFor = s.catalogVersion;
    return _recentTop = isMovies ? topBy<Movie>(s.movies, 18, (m) => m.added) : topBy<Series>(s.series, 18, (x) => x.lastModified);
  }

  void _chip(String id) {
    if (id == '__volet') {
      Shell.openVolet();
    } else if (id == '__surprise') {
      _surprise();
    } else if (id == '__tous') {
      _pickShelf();
    } else if (id.startsWith('__')) {
      _open(id);
    } else {
      final only = [for (final x in Shelves.of(isMovies)) if (x.group == id) x];
      // Une famille d'un seul rayon : directement ses titres
      id.isNotEmpty && only.length == 1 ? _open(only.first.id) : _family(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        // Rayon masqué ou disparu du serveur : retour aux lignes
        if (selected.isNotEmpty && _titleOf(selected).isEmpty) selected = '';
        final shelves = Shelves.of(isMovies), have = {for (final x in shelves) x.group};
        if (group.isNotEmpty && !have.contains(group)) group = '';
        final wide = isWide(context);
        if (selected.isEmpty) {
          return Zones(
            key: _zones,
            onTop: wide ? Shell.toMenu : null,
            enter: () => _rows.currentState?.enter() ?? false,
            bars: [
              ChipRow(
                selected: group,
                onTap: _chip,
                items: wide ? [
                  const ChipItem('__volet', 'Rayons', Icons.menu_rounded),
                  const ChipItem('', 'Tout'),
                  const ChipItem('__fav', 'Ma liste'),
                  if (_hasSagas) const ChipItem('__sagas', 'Sagas'),
                  const ChipItem('__surprise', 'Surprends-moi', Icons.casino_outlined),
                ] : [
                  const ChipItem('', 'Tout'),
                  if (have.contains('genres')) const ChipItem('genres', 'Genres'),
                  if (_hasSagas) const ChipItem('__sagas', 'Sagas'),
                  if (have.contains('plateformes')) const ChipItem('plateformes', 'Plateformes'),
                  if (have.contains('qualite')) const ChipItem('qualite', '4K et HDR'),
                  if (have.contains('pays')) const ChipItem('pays', 'Langues'),
                  const ChipItem('__fav', 'Ma liste'),
                  for (final l in _lists) ChipItem('__${l.id}', l.name),
                  const ChipItem('__surprise', 'Surprends-moi', Icons.casino_outlined),
                  const ChipItem('__tous', 'Tous les rayons', Icons.menu_rounded),
                ],
              ),
            ],
            body: KeyedSubtree(key: ValueKey('lignes-$group'), child: _lines()),
          );
        }

        final items = _items(), pw = posterWidth(context) * (wide ? .83 : 1), side = pageSide(context);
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
        final title = PageTitle(
          _titleOf(selected),
          note: _sorting ? 'Je trie…' : '${_thousands(n)} ${selected == '__sagas' ? 'saga' : isMovies ? 'film' : 'série'}${n > 1 ? 's' : ''}',
          tools: _tools(),
        );
        return Zones(
          key: _zones,
          onTop: wide ? Shell.toMenu : null,
          bars: [
            wide
                ? title
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    IconButton(tooltip: 'Retour aux rayons', onPressed: _onBack, icon: const Icon(Icons.arrow_back_rounded)),
                    Expanded(child: title),
                  ]),
          ],
          body: grid,
        );
      },
    );
  }
}

/// « 1 240 »
String _thousands(int n) => '$n'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}\u202f');

/// Dernière vignette d'une ligne : ouvre le rayon entier.
class _AllCard extends StatelessWidget {
  final double width;
  final int count;
  final VoidCallback onTap;
  const _AllCard({required this.width, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: Column(children: [
          Focusable(
            card: true,
            radius: 12,
            onTap: onTap,
            child: AspectRatio(
              aspectRatio: 2 / 3,
              child: ColoredBox(
                color: C.surface2,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.arrow_forward_rounded, size: 26),
                  const SizedBox(height: 10),
                  const Text('Tout voir', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text('${_thousands(count)} titres', style: const TextStyle(fontSize: 12, color: Color(0xFFA7AEBB))),
                ]),
              ),
            ),
          ),
        ]),
      );
}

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
