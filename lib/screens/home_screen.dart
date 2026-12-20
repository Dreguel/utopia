import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/my_videos.dart';
import 'my_videos_screen.dart';
import '../core/app_state.dart';
import '../core/look.dart';
import '../core/badges.dart';
import '../core/errors.dart';
import '../core/tmdb.dart';
import '../core/launcher.dart';
import '../core/models.dart';
import '../core/platforms.dart';
import 'platform_screen.dart';
import 'mcu_screen.dart';
import '../core/mcu.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Movie> recentMovies = [];
  List<Series> recentSeries = [];
  List<MapEntry<XCategory, List<Movie>>> movieRows = [];
  List<MapEntry<XCategory, List<Series>>> seriesRows = [];
  List<Object> heroes = [];
  final _spot = ValueNotifier<_Spot?>(null);
  Timer? _spotTimer;
  int? _focusedMovie; // film sous le focus (fiche demandée en fond)
  int _spotSeq = 0;

  /// La grande image du haut n'est changée qu'une fois prête (téléchargée et décodée) :
  /// plus d'étape « lettres » avant la photo. Au-delà de 0,6 s, on affiche quand même.
  Future<void> _showSpot(_Spot sp) async {
    final seq = ++_spotSeq;
    if (!Look.cur.showBanner) return; // bannière masquée : rien à préparer
    if (sp.image.isNotEmpty && sp.kicker != 'EN DIRECT') {
      await NetImage.precache(context, sp.image, sp.landscape ? 1280 : 400)
          .timeout(const Duration(milliseconds: 600), onTimeout: () => false);
    }
    if (mounted && seq == _spotSeq) _spot.value = sp;
  }

  // TV : ↑/↓ passent d'une ligne à l'autre en revenant sur la dernière vignette visitée (comme Netflix)
  final Map<String, FocusNode> _railNodes = {};
  final Map<String, FocusNode> _railLast = {};
  final Map<String, FocusNode> _actionNodes = {};
  FocusNode _actionNode(String k) => _actionNodes.putIfAbsent(k, () => FocusNode(debugLabel: 'action-$k'));

  @override
  void dispose() {
    _spotTimer?.cancel();
    _spot.dispose();
    for (final n in [..._railNodes.values, ..._actionNodes.values]) {
      n.dispose();
    }
    super.dispose();
  }

  /// Identifiants uniques des lignes (deux catégories peuvent avoir le même nom).
  List<String> _railIds(List<Rail> rails) {
    final seen = <String, int>{};
    return [
      for (final r in rails) '${r.title}#${seen[r.title] = (seen[r.title] ?? 0) + 1}',
    ];
  }

  FocusNode _railNode(String title) =>
      _railNodes.putIfAbsent(title, () => FocusNode(debugLabel: 'ligne-$title', canRequestFocus: false, skipTraversal: true));

  /// Vignettes d'une ligne (sans le bouton « Gérer »), si elle est construite.
  List<FocusNode> _cardsOf(String title, FocusNode? action) => [
        for (final n in _railNode(title).traversalDescendants)
          if (n != action && n.canRequestFocus && n.context != null) n
      ];

  DateTime _lastRail = DateTime(2000);

  void _showRail(String id) {
    final ctx = _railNode(id).context;
    if (ctx == null) return;
    final now = DateTime.now();
    final rapid = now.difference(_lastRail) < const Duration(milliseconds: 200);
    _lastRail = now;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0,
      duration: rapid || AppState.I.lite ? Duration.zero : const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
  }

  bool _goRail(int k, int dir, List<Rail> rails, List<String> ids) {
    if (k < 0 || k >= rails.length) return true; // plus de ligne : on reste où on est (au lieu de partir dans le menu)
    final cards = _cardsOf(ids[k], rails[k].actionNode);
    if (cards.isEmpty) return false; // pas encore construite : défilement normal
    final last = _railLast[ids[k]];
    (last != null && cards.contains(last) ? last : cards.first).requestFocus();
    return true;
  }

  KeyEventResult _railKey(int i, KeyEvent e, List<Rail> rails, List<String> ids) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k != LogicalKeyboardKey.arrowUp && k != LogicalKeyboardKey.arrowDown) return KeyEventResult.ignored;
    final pf = FocusManager.instance.primaryFocus;
    final action = rails[i].actionNode;
    final onAction = action != null && action.hasPrimaryFocus;
    if (pf != null && !onAction) _railLast[ids[i]] = pf;
    // ↑ depuis une vignette d'une ligne avec « Gérer » : d'abord le bouton
    if (k == LogicalKeyboardKey.arrowUp && action != null && !onAction && action.context != null) {
      action.requestFocus();
      return KeyEventResult.handled;
    }
    final up = k == LogicalKeyboardKey.arrowUp;
    // ↓ depuis « Gérer » : les vignettes de la même ligne
    final ok = _goRail(up ? i - 1 : (onAction ? i : i + 1), up ? -1 : 1, rails, ids);
    return ok ? KeyEventResult.handled : KeyEventResult.ignored;
  }
  int _version = -1;
  Map<int, Series> _seriesById = {};
  Map<int, Movie> _movieById = {};

  // Top 10 de la semaine (TMDB), limité aux titres présents sur le serveur
  List<Movie> topMovies = [];
  List<Series> topSeries = [];
  int _topVersion = -1;

  Future<void> _loadTop() async {
    final s = AppState.I;
    if (!Tmdb.available || s.hiddenRails.contains('top10')) return;
    try {
      await TitleIndex.ensure();
      final tm = await Tmdb.trending('movie');
      final ts = await Tmdb.trending('tv');
      final movies = <Movie>[];
      for (final it in tm) {
        final m = TitleIndex.movie(it);
        if (m != null && !movies.contains(m)) movies.add(m);
        if (movies.length == 10) break;
      }
      final series = <Series>[];
      for (final it in ts) {
        final x = TitleIndex.series(it);
        if (x != null && !series.contains(x)) series.add(x);
        if (series.length == 10) break;
      }
      ErrorLog.add('Top 10 : ${tm.length} films / ${ts.length} séries chez TMDB, '
          '${movies.length} films / ${series.length} séries trouvés sur ton serveur', null, where: 'info');
      if (!mounted) return;
      setState(() {
        topMovies = movies;
        topSeries = series;
      });
    } catch (_) {}
  }

  void _compute() {
    final s = AppState.I;
    if (_version == s.catalogVersion) return;
    _version = s.catalogVersion;
    _seriesById = s.seriesById;
    _movieById = s.movieById;
    s.initSeenBaseline();
    recentMovies = ([...s.movies]..sort((a, b) => b.added.compareTo(a.added))).take(30).toList();
    recentSeries = ([...s.series]..sort((a, b) => b.lastModified.compareTo(a.lastModified))).take(30).toList();

    final byCat = <String, List<Movie>>{};
    for (final m in s.movies) {
      byCat.putIfAbsent(m.categoryId, () => []).add(m);
    }
    movieRows = [];
    for (final c in s.vodCats) {
      final list = byCat[c.id];
      if (list != null && list.length >= 4) movieRows.add(MapEntry(c, list.take(30).toList()));
      if (movieRows.length >= 6) break;
    }
    final byCatS = <String, List<Series>>{};
    for (final x in s.series) {
      byCatS.putIfAbsent(x.categoryId, () => []).add(x);
    }
    seriesRows = [];
    for (final c in s.seriesCats) {
      final list = byCatS[c.id];
      if (list != null && list.length >= 4) seriesRows.add(MapEntry(c, list.take(30).toList()));
      if (seriesRows.length >= 4) break;
    }

    final candidates = <Object>[
      ...recentSeries.where((x) => x.backdrop.isNotEmpty).take(8),
      ...recentMovies.where((x) => x.poster.isNotEmpty).take(8),
    ];
    if (candidates.isEmpty) candidates.addAll(recentSeries.where((x) => x.poster.isNotEmpty).take(8));
    candidates.shuffle(math.Random());
    heroes = candidates.take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final wide = isWide(context);
    final pw = wide ? 122.0 * Look.cur.posterScale : posterWidth(context);
    final posterH = pw * 1.5 + (Look.cur.showTitles ? 64 : 30);
    final wideW = wide ? 268.0 : 236.0;
    final wideH = wideW * 9 / 16 + 22;

    return ListenableBuilder(
      listenable: Listenable.merge([s, Platforms.I, MyVideos.I]),
      builder: (context, _) {
        _compute();
        Platforms.I.ensure();
        final plats = Platforms.I.available;
        final cont = s.continueWatching;
        // Ma liste / favoris : on part de la (petite) liste des favoris, pas de tout le catalogue
        final favMovies = <Movie>[], favSeries = <Series>[], favChannels = <LiveChannel>[];
        for (final f in s.favorites.toList().reversed) {
          final i = f.indexOf(':');
          final id = int.tryParse(f.substring(i + 1));
          if (id == null) continue;
          switch (f.substring(0, i)) {
            case 'movie':
              final m = _movieById[id];
              if (m != null) favMovies.add(m);
            case 'series':
              final x = _seriesById[id];
              if (x != null) favSeries.add(x);
            case 'live':
              final c = s.channelById[id];
              if (c != null) favChannels.add(c);
          }
        }
        final recentCh = s.recentChannels.map((id) => s.channelById[id]).whereType<LiveChannel>().toList();
        // Images paysage des films en cours (bannières nettes), chargées en fond
        final missingArt = [
          for (final e in cont)
            if (e.value['type'] == 'movie' && asStr(e.value['backdrop']).isEmpty) asInt(e.value['id'])
        ];
        if (missingArt.isNotEmpty) Future.microtask(() => s.prefetchArt(missingArt));
        if (_topVersion != s.catalogVersion) {
          _topVersion = s.catalogVersion;
          Future.microtask(_loadTop);
        }
        final hidden = s.hiddenRails;
        bool show(String id) => !hidden.contains(id);
        // Séries suivies (en cours ou dans Ma liste) avec de nouveaux épisodes
        final followed = <int>{
          for (final v in s.progress.values)
            if (v['seriesId'] != null) asInt(v['seriesId']),
          for (final f in s.favorites)
            if (f.startsWith('series:')) int.tryParse(f.substring(7)) ?? 0,
        };
        final newEps = [
          for (final id in followed)
            if (_seriesById[id] != null && s.hasNewEpisodes(_seriesById[id]!)) _seriesById[id]!
        ];
        // Première ligne affichée = celle qui reçoit le focus au lancement (TV)
        final order = <String, int>{
          'continue': show('continue') ? cont.length : 0,
          'top10m': show('top10') ? topMovies.length : 0,
          'top10s': show('top10') ? topSeries.length : 0,
          'newepisodes': show('newepisodes') ? newEps.length : 0,
          'mychannels': show('mychannels') ? favChannels.length : 0,
          'recents': show('recents') ? recentCh.length : 0,
          'mylist': show('mylist') ? favMovies.length + favSeries.length : 0,
          'platforms': show('platforms') ? plats.length : 0,
          'anime': show('anime') ? Platforms.I.anime.count : 0,
          'newmovies': show('newmovies') ? MyVideos.I.list.length + recentMovies.length : 0,
          'newseries': show('newseries') ? recentSeries.length : 0,
        };
        String groupOf(String id) => id.startsWith('top10') ? 'top10' : id;
        final orderedIds = order.keys.toList()
          ..sort((a, b) {
            final ra = Look.cur.railOrder.indexOf(groupOf(a)), rb = Look.cur.railOrder.indexOf(groupOf(b));
            return ra != rb ? ra.compareTo(rb) : order.keys.toList().indexOf(a).compareTo(order.keys.toList().indexOf(b));
          });
        final firstRail = orderedIds.firstWhere((id) => order[id]! > 0, orElse: () => '');
        bool first(String id, int i) => wide && i == 0 && firstRail == id;

        // La fiche du haut ne se met à jour que si on s'arrête ~0,2 s sur un titre (navigation rapide fluide)
        ValueChanged<bool>? spotOn(_Spot Function() make) => wide
            ? (f) {
                if (!f) return;
                _focusedMovie = null;
                _spotTimer?.cancel();
                _spotTimer = Timer(const Duration(milliseconds: 220), () {
                  if (mounted) _showSpot(make());
                });
              }
            : null;

        // Films : la liste du serveur n'a que l'affiche. Quand on s'arrête sur un film, on va
        // chercher sa fiche (une seule fois, gardée en mémoire) pour afficher son image paysage.
        ValueChanged<bool>? movieSpot(Movie m) => wide
            ? (f) {
                if (!f) return;
                _spotTimer?.cancel();
                _spotTimer = Timer(const Duration(milliseconds: 220), () async {
                  if (!mounted) return;
                  if (AppState.I.cachedMovieInfo(m.id) == null && !AppState.I.movieArt.containsKey(m.id)) {
                    // On attend un court instant la fiche, pour éviter l'affiche puis la bannière
                    final req = AppState.I.movieInfoCached(m.id);
                    await req.timeout(const Duration(milliseconds: 600), onTimeout: () => null);
                    if (!mounted || _focusedMovie != m.id) return;
                    await _showSpot(_Spot.movie(m));
                    await req;
                    if (mounted && _focusedMovie == m.id) await _showSpot(_Spot.movie(m));
                    return;
                  }
                  await _showSpot(_Spot.movie(m));
                });
                _focusedMovie = m.id;
              }
            : null;

        final align = wide ? 0.26 : 0.5;
        Widget moviePoster(Movie m, {bool autofocus = false}) => PosterCard(
              width: pw,
              autofocus: autofocus,
              scrollAlignment: align,
              title: m.name,
              image: m.poster,
              badge: m.rating > 0 ? '★ ${m.rating.toStringAsFixed(1)}' : '',
              watched: s.isWatched('movie:${m.id}'),
              tag: movieTag(m),
              onTap: () => Menus.openMovie(context, m),
              onLongPress: () => Menus.movie(context, m),
              onFocus: movieSpot(m),
            );
        Widget seriesPoster(Series x, {bool autofocus = false}) => PosterCard(
              width: pw,
              autofocus: autofocus,
              scrollAlignment: align,
              title: x.name,
              image: x.poster,
              tag: seriesTag(x),
              onTap: () => Menus.openSeries(context, x),
              onLongPress: () => Menus.series(context, x),
              onFocus: spotOn(() => _Spot.series(x)),
            );

        final rails = <Widget>[
            Rail(
              title: 'Continuer à regarder',
              group: 'continue',
              actionNode: wide ? _actionNode('continue') : null,
              actionLabel: 'Gérer',
              onAction: () => _manageContinue(context),
              count: show('continue') ? cont.length : 0,
              itemWidth: wideW,
              height: wideH,
              builder: (_, i) {
                final e = cont[i];
                final pos = asInt(e.value['pos']);
                final dur = math.max(1, asInt(e.value['dur']));
                final art = continueArt(e.value);
                return WideCard(
                  portrait: art.$2,
                  width: wideW,
                  scrollAlignment: align,
                  autofocus: first('continue', i),
                  onFocus: spotOn(() => _Spot.resume(e.value)),
                  title: asStr(e.value['title']),
                  subtitle: asStr(e.value['sub']).isNotEmpty
                      ? asStr(e.value['sub'])
                      : 'Reste ${fmtDuration(Duration(seconds: math.max(0, dur - pos)))}',
                  image: art.$1,
                  progress: pos / dur,
                  onTap: () => Launcher.resume(context, e.key, e.value),
                  onLongPress: () => Menus.continueEntry(context, e.key, e.value),
                );
              },
            ),
            Rail(
              title: 'Top 10 des films cette semaine',
              group: 'top10',
              count: show('top10') ? topMovies.length : 0,
              itemWidth: pw + 52,
              height: posterH,
              builder: (_, i) => _Top10(rank: i + 1, width: pw, child: moviePoster(topMovies[i], autofocus: first('top10m', i))),
            ),
            Rail(
              title: 'Top 10 des séries cette semaine',
              group: 'top10',
              count: show('top10') ? topSeries.length : 0,
              itemWidth: pw + 52,
              height: posterH,
              builder: (_, i) => _Top10(rank: i + 1, width: pw, child: seriesPoster(topSeries[i], autofocus: first('top10s', i))),
            ),
            Rail(
              title: 'Nouveaux épisodes',
              group: 'newepisodes',
              count: show('newepisodes') ? newEps.length : 0,
              itemWidth: pw,
              height: posterH,
              builder: (_, i) => seriesPoster(newEps[i], autofocus: first('newepisodes', i)),
            ),
            for (final (id, title, row) in [('mychannels', 'Mes chaînes', favChannels), ('recents', 'Chaînes récentes', recentCh)])
              if (row.isNotEmpty && show(id))
                Rail(
                  title: title,
                  group: id,
                  actionLabel: row == recentCh ? 'Gérer' : null,
                  actionNode: wide && row == recentCh ? _actionNode('recents') : null,
                  onAction: row == recentCh ? () => _manageRecents(context) : null,
                  count: row.length,
                  itemWidth: 160,
                  height: 160 * 9 / 16 + 22,
                  builder: (_, i) => WideCard(
                    width: 160,
                    autofocus: first(id, i),
                    scrollAlignment: align,
                    onFocus: spotOn(() => _Spot.channel(row[i])),
                    title: row[i].name,
                    image: row[i].logo,
                    fit: BoxFit.contain,
                    onTap: () => Launcher.playChannels(context, row, i),
                    onLongPress: () => Menus.channel(context, row, i),
                  ),
                ),
            Rail(
              title: 'Animés',
              group: 'anime',
              count: show('anime') ? Platforms.I.anime.count : 0,
              itemWidth: pw,
              height: posterH,
              builder: (_, k) {
                final an = Platforms.I.anime;
                if (k < an.series.length) {
                  final x = an.series[k];
                  return PosterCard(
                    width: pw,
                    scrollAlignment: align,
                    autofocus: first('anime', k),
                    title: x.name,
                    image: x.poster,
                    badge: x.rating > 0 ? '★ ${x.rating.toStringAsFixed(1)}' : '',
                    onFocus: spotOn(() => _Spot.series(x)),
                    onTap: () => Menus.openSeries(context, x),
                  );
                }
                final m = an.movies[k - an.series.length];
                return PosterCard(
                  width: pw,
                  scrollAlignment: align,
                  autofocus: first('anime', k),
                  title: m.name,
                  image: m.poster,
                  badge: m.rating > 0 ? '★ ${m.rating.toStringAsFixed(1)}' : '',
                  onFocus: movieSpot(m),
                  onTap: () => Menus.openMovie(context, m),
                  onLongPress: () => Menus.movie(context, m),
                );
              },
            ),
            Rail(
              title: 'Par plateforme',
              group: 'platforms',
              count: show('platforms') ? plats.length : 0,
              itemWidth: wideW,
              height: wideW * 9 / 16 + 26,
              builder: (_, i) => PlatformTile(
                platform: plats[i],
                width: wideW,
                autofocus: first('platforms', i),
                scrollAlignment: align,
                onFocus: spotOn(() {
                  if (plats[i].id == 'marvel') {
                    return _Spot(kicker: 'MARATHON', title: 'Marvel dans l\'ordre', image: '', meta: '${Mcu.foundCount} films et séries de ta liste sur ton serveur');
                  }
                  final c = Platforms.I.of(plats[i].id);
                  final bd = c.series.where((x) => x.backdrop.isNotEmpty).firstOrNull?.backdrop;
                  return _Spot(
                    kicker: 'PLATEFORME',
                    title: plats[i].name,
                    image: bd ?? (c.movies.firstOrNull?.poster ?? ''),
                    landscape: bd != null,
                    meta: '${c.movies.length} films · ${c.series.length} séries sur ton serveur',
                  );
                }),
                onTap: () => plats[i].id == 'marvel' ? McuScreen.open(context) : PlatformScreen.open(context, plats[i]),
              ),
            ),
            Rail(
              title: 'Ma liste',
              group: 'mylist',
              count: show('mylist') ? favMovies.length + favSeries.length : 0,
              itemWidth: pw,
              height: posterH,
              builder: (_, i) => i < favMovies.length
                  ? moviePoster(favMovies[i], autofocus: first('mylist', i))
                  : seriesPoster(favSeries[i - favMovies.length], autofocus: first('mylist', i)),
            ),
            Rail(
              title: 'Films ajoutés récemment',
              group: 'newmovies',
              count: show('newmovies') ? MyVideos.I.list.length + recentMovies.length : 0,
              itemWidth: pw,
              height: posterH,
              // Tes films à toi (Google Drive) d'abord, comme des films du serveur
              builder: (_, i) {
                final mine = MyVideos.I.list;
                if (i < mine.length) {
                  final v = mine[i];
                  return PosterCard(
                    width: pw,
                    scrollAlignment: align,
                    autofocus: first('newmovies', i),
                    title: v.shownTitle,
                    image: v.poster,
                    progress: myVideoProgress(v),
                    watched: s.isWatched(v.key),
                    onFocus: spotOn(() => _Spot(kicker: 'FILM', title: v.shownTitle, image: v.backdrop.isNotEmpty ? v.backdrop : v.poster, landscape: v.backdrop.isNotEmpty, meta: v.year, plot: v.plot)),
                    onTap: () => playMyVideo(context, v),
                    onLongPress: () => myVideoMenu(context, v),
                  );
                }
                return moviePoster(recentMovies[i - mine.length], autofocus: first('newmovies', i));
              },
            ),
            Rail(
              title: 'Séries mises à jour',
              group: 'newseries',
              count: show('newseries') ? recentSeries.length : 0,
              itemWidth: pw,
              height: posterH,
              builder: (_, i) => seriesPoster(recentSeries[i], autofocus: first('newseries', i)),
            ),
            if (show('categories'))
            for (final row in movieRows)
              Rail(
                title: row.key.name,
                group: 'categories',
                count: row.value.length,
                itemWidth: pw,
                height: posterH,
                builder: (_, i) => moviePoster(row.value[i]),
              ),
            if (show('categories'))
            for (final row in seriesRows)
              Rail(
                title: row.key.name,
                group: 'categories',
                count: row.value.length,
                itemWidth: pw,
                height: posterH,
                builder: (_, i) => seriesPoster(row.value[i]),
              ),
        ];

        // Ordre des rubriques choisi dans Personnalisation > Accueil (tri stable)
        final railOrder = Look.cur.railOrder;
        int rank(Widget w) {
          final r = railOrder.indexOf(w is Rail ? w.group : '');
          return r < 0 ? railOrder.length : r;
        }

        if (!listEquals(railOrder, Look.defaultRailOrder)) {
          final indexed = rails.indexed.toList()
            ..sort((a, b) {
              final c = rank(a.$2).compareTo(rank(b.$2));
              return c != 0 ? c : a.$1.compareTo(b.$1);
            });
          rails
            ..clear()
            ..addAll(indexed.map((e) => e.$2));
        }

        if (wide) {
          if (_spot.value == null && heroes.isNotEmpty) {
            final h = heroes.first;
            _spot.value = h is Movie ? _Spot.movie(h) : _Spot.series(h as Series);
          }
          // Bannière du haut masquable (Personnalisation > Accueil)
          final banner = Look.cur.showBanner;
          return Stack(
            children: [
              if (banner) Positioned.fill(child: RepaintBoundary(child: _SpotBackground(spot: _spot))),
              Column(
                children: [
                  if (banner)
                    SizedBox(
                      height: math.max(200, MediaQuery.sizeOf(context).height * 0.42),
                      child: RepaintBoundary(child: _SpotInfo(spot: _spot)),
                    )
                  else
                    SizedBox(height: MediaQuery.paddingOf(context).top + 12),
                  Expanded(
                    child: RepaintBoundary(
                      child: Builder(builder: (context) {
                        final tvRails = [for (final w in rails) if (w is Rail && w.count > 0) w];
                        final ids = _railIds(tvRails);
                        return ListView(
                          padding: const EdgeInsets.only(bottom: 40),
                          cacheExtent: s.lite ? 500 : 900,
                          children: [
                            for (var i = 0; i < tvRails.length; i++)
                              Focus(
                                // Clé = titre : quand une ligne apparaît (Top 10…), les autres gardent leur position
                                key: ValueKey(ids[i]),
                                focusNode: _railNode(ids[i]),
                                onKeyEvent: (_, e) => _railKey(i, e, tvRails, ids),
                                // Ligne atteinte : on la cale en haut, titre compris (jamais coupé)
                                onFocusChange: (f) {
                                  if (f) _showRail(ids[i]);
                                },
                                child: NearestScrollOnly(child: tvRails[i]),
                              ),
                          ],
                        );
                      }),
                    ),
                  ),
                ],
              ),
            ],
          );
        }

        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (heroes.isNotEmpty) _HeroCarousel(items: heroes),
            if (heroes.isEmpty) SizedBox(height: MediaQuery.paddingOf(context).top + 64),
            for (final (i, id) in _railIds(rails.cast<Rail>()).indexed) KeyedSubtree(key: ValueKey(id), child: rails[i]),
          ],
        );
      },
    );
  }
}

/// Ce qu'affiche la fiche du haut sur TV.
class _Spot {
  final String kicker;
  final String title;
  final String image;
  final bool landscape; // image paysage (fond) ou affiche (vignette)
  final String meta;
  final String plot;
  final double? progress;

  const _Spot({
    required this.kicker,
    required this.title,
    required this.image,
    this.landscape = false,
    this.meta = '',
    this.plot = '',
    this.progress,
  });

  factory _Spot.movie(Movie m) {
    // Image paysage du film (comme les séries) dès qu'on la connaît, sinon l'affiche
    final info = AppState.I.cachedMovieInfo(m.id);
    final art = (info?.backdrop.isNotEmpty ?? false) ? info!.backdrop : (AppState.I.movieArt[m.id] ?? '');
    final date = info?.releaseDate ?? '';
    final rating = (info?.rating ?? 0) > 0 ? info!.rating : m.rating;
    return _Spot(
      kicker: 'FILM',
      title: m.name,
      image: art.isNotEmpty ? art : m.poster,
      landscape: art.isNotEmpty,
      meta: [
        if (rating > 0) '★ ${rating.toStringAsFixed(1)}',
        if (date.length >= 4) date.substring(0, 4),
        if ((info?.genre ?? '').isNotEmpty) info!.genre,
        if (AppState.I.isWatched('movie:${m.id}')) '✓ Vu',
      ].join('   ·   '),
      plot: info?.plot ?? '',
    );
  }

  factory _Spot.series(Series x) => _Spot(
        kicker: 'SÉRIE',
        title: x.name,
        image: x.backdrop.isNotEmpty ? x.backdrop : x.poster,
        landscape: x.backdrop.isNotEmpty,
        meta: [if (x.rating > 0) '★ ${x.rating.toStringAsFixed(1)}', if (x.year.isNotEmpty) x.year, if (x.genre.isNotEmpty) x.genre]
            .join('   ·   '),
        plot: x.plot,
      );

  factory _Spot.resume(Map<String, dynamic> m) {
    final pos = asInt(m['pos']);
    final dur = math.max(1, asInt(m['dur']));
    final art = continueArt(m);
    return _Spot(
      kicker: 'REPRENDRE',
      title: asStr(m['title']),
      image: art.$1,
      landscape: !art.$2,
      meta: [if (asStr(m['sub']).isNotEmpty) asStr(m['sub']), 'Reste ${fmtDuration(Duration(seconds: math.max(0, dur - pos)))}']
          .join('   ·   '),
      progress: pos / dur,
    );
  }

  factory _Spot.channel(LiveChannel c) => _Spot(kicker: 'EN DIRECT', title: c.name, image: c.logo, meta: 'Chaîne ${c.num > 0 ? c.num : ''}');
}

/// Image d'un titre en cours : image paysage si on en a une, sinon l'affiche (portrait = vrai).
(String, bool) continueArt(Map<String, dynamic> m) {
  final img = asStr(m['image']);
  if (m['type'] == 'drive') {
    final bd = asStr(m['backdrop']);
    return bd.isNotEmpty ? (bd, false) : (img, true);
  }
  if (m['type'] == 'movie') {
    final bd = asStr(m['backdrop']).isNotEmpty ? asStr(m['backdrop']) : (AppState.I.movieArt[asInt(m['id'])] ?? '');
    return bd.isNotEmpty ? (bd, false) : (img, true);
  }
  final x = Launcher.findSeries(asInt(m['seriesId']));
  if (x != null) return x.backdrop.isNotEmpty ? (x.backdrop, false) : (x.poster.isNotEmpty ? x.poster : img, true);
  return (img, img.isNotEmpty && img == asStr(m['poster']));
}

class _SpotBackground extends StatelessWidget {
  final ValueNotifier<_Spot?> spot;
  const _SpotBackground({required this.spot});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_Spot?>(
      valueListenable: spot,
      builder: (context, sp, _) {
        final size = MediaQuery.sizeOf(context);
        return AnimatedSwitcher(
          // Mode léger : changement instantané (pas de fondu plein écran)
          duration: AppState.I.lite ? Duration.zero : Look.cur.dur(220),
          child: sp == null
              ? const SizedBox.expand()
              : Stack(
                  key: ValueKey(sp.title + sp.image),
                  fit: StackFit.expand,
                  children: [
                    // Ambiance colorée de l'image (floue, gratuite)
                    if (sp.kicker != 'EN DIRECT') AmbientBackground(image: sp.image, opacity: 0.38),
                    if (sp.landscape)
                      Positioned(
                        right: 0,
                        top: 0,
                        width: size.width * 0.66,
                        height: size.height * 0.62,
                        child: _KenBurns(
                          child: NetImage(sp.image, label: sp.title, cacheWidth: 1280, alignment: Alignment.topCenter, quiet: true),
                        ),
                      )
                    else if (sp.image.isNotEmpty && sp.kicker != 'EN DIRECT')
                      Positioned(
                        right: 48,
                        top: 26,
                        height: size.height * 0.42 - 40,
                        child: AspectRatio(
                          aspectRatio: 2 / 3,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: const [BoxShadow(color: Color(0xAA000000), blurRadius: 30, offset: Offset(0, 14))],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: NetImage(sp.image, label: sp.title, cacheWidth: 400, quiet: true),
                          ),
                        ),
                      )
                    else if (sp.image.isNotEmpty)
                      Positioned(
                        right: 60,
                        top: 40,
                        width: 260,
                        height: 146,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF26263A), Color(0xFF15151F)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Colors.white10),
                          ),
                          padding: const EdgeInsets.all(26),
                          child: NetImage(sp.image, label: sp.title, fit: BoxFit.contain, cacheWidth: 400),
                        ),
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [C.bg, C.bg.withAlpha(0xF2), C.bg.withAlpha(0x66), C.bg.withAlpha(0x00)],
                          stops: [0, 0.32, 0.6, 0.85],
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [C.bg.withAlpha(0x00), C.bg.withAlpha(0xE6), C.bg],
                          stops: [0.3, 0.6, 0.8],
                        ),
                      ),
                    ),
                    // Dégradé sombre en plus derrière les textes (réglable, absent d'origine)
                    if (Look.cur.bannerShade > 0)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.black.withValues(alpha: 0.55 * Look.cur.bannerShade),
                              Colors.black.withValues(alpha: 0),
                            ],
                            stops: const [0.2, 0.7],
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

class _SpotInfo extends StatelessWidget {
  final ValueNotifier<_Spot?> spot;
  const _SpotInfo({required this.spot});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_Spot?>(
      valueListenable: spot,
      builder: (context, sp, _) {
        if (sp == null) return const SizedBox.shrink();
        final w = MediaQuery.sizeOf(context).width;
        return LayoutBuilder(builder: (context, box) {
        // Petite hauteur (box 1080p, texte agrandi…) : moins de lignes, pour ne jamais
        // déborder sur le titre de la première ligne
        final h = box.maxHeight / MediaQuery.textScalerOf(context).scale(1);
        final titleLines = h >= 240 ? 2 : 1;
        final plotLines = h >= 300 ? 3 : h >= 260 ? 2 : h >= 220 ? 1 : 0;
        return ClipRect(child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(a),
              child: child,
            ),
          ),
          child: Align(
            key: ValueKey(sp.title + sp.kicker),
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(34, 20, 20, 10),
              child: SizedBox(
                width: math.min(560, w * 0.5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sp.kicker,
                        style: TextStyle(
                            color: C.accent2, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 2.2)),
                    const SizedBox(height: 6),
                    Text(
                      sp.title,
                      maxLines: titleLines,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, height: 1.05, letterSpacing: -0.8),
                    ),
                    if (sp.meta.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(sp.meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFFD5D5E0), fontWeight: FontWeight.w600, fontSize: 13.5)),
                    ],
                    if (sp.progress != null) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: 240,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: sp.progress, minHeight: 3, color: C.progress, backgroundColor: Colors.white24),
                        ),
                      ),
                    ],
                    if (sp.plot.isNotEmpty && plotLines > 0) ...[
                      const SizedBox(height: 10),
                      Text(sp.plot,
                          maxLines: plotLines,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFFA9A9B8), fontSize: 13.5, height: 1.4)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ));
        });
      },
    );
  }
}

/// Chaînes récentes : retirer une chaîne ou tout effacer.
Future<void> _manageRecents(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: C.surface,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.75,
      child: ListenableBuilder(
        listenable: AppState.I,
        builder: (ctx, _) {
          final s = AppState.I;
          final list = s.recentChannels.map((id) => s.channelById[id]).whereType<LiveChannel>().toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('Chaînes récentes', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    ),
                    if (list.isNotEmpty)
                      TextButton.icon(
                        onPressed: s.clearRecentChannels,
                        icon: const Icon(Icons.delete_sweep_outlined),
                        label: const Text('Tout effacer'),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Choisis une chaîne pour la retirer de la liste.',
                    style: TextStyle(color: C.muted, fontSize: 13)),
              ),
              Expanded(
                child: list.isEmpty
                    ? const EmptyState(Icons.history_rounded, 'Aucune chaîne récente.')
                    : ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final c = list[i];
                          return ListTile(
                            autofocus: i == 0,
                            leading: Container(
                              width: 72,
                              height: 42,
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: C.surface2,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: NetImage(c.logo, label: c.name, fit: BoxFit.contain, cacheWidth: 160),
                            ),
                            title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: Icon(Icons.close_rounded, color: C.muted),
                            onTap: () => s.removeRecentChannel(c.id),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// Liste « Continuer à regarder » avec retrait (accessible avec n'importe quelle télécommande).
Future<void> _manageContinue(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: C.surface,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.75,
      child: ListenableBuilder(
        listenable: AppState.I,
        builder: (ctx, _) {
          final list = AppState.I.continueWatching;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text('Continuer à regarder', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Choisis un titre pour le retirer ou le marquer comme vu.',
                    style: TextStyle(color: C.muted, fontSize: 13)),
              ),
              Expanded(
                child: list.isEmpty
                    ? const EmptyState(Icons.check_circle_outline_rounded, 'Plus rien en cours.')
                    : ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final e = list[i];
                          final pos = asInt(e.value['pos']);
                          final dur = math.max(1, asInt(e.value['dur']));
                          return ListTile(
                            autofocus: i == 0,
                            leading: SizedBox(
                              width: 72,
                              height: 42,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: NetImage(asStr(e.value['image']), label: asStr(e.value['title']), cacheWidth: 160),
                              ),
                            ),
                            title: Text(asStr(e.value['title']), maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              asStr(e.value['sub']).isNotEmpty ? asStr(e.value['sub']) : '${(pos * 100 / dur).round()} % vu',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: C.muted),
                            ),
                            trailing: const Icon(Icons.more_horiz_rounded),
                            onTap: () => Menus.continueEntry(ctx, e.key, e.value),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// Grande affiche qui change toute seule (pause dès qu'on navigue dessus).
class _HeroCarousel extends StatefulWidget {
  final List<Object> items;
  const _HeroCarousel({required this.items});

  @override
  State<_HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<_HeroCarousel> {
  int index = 0;
  bool paused = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted || paused || widget.items.length < 2) return;
      setState(() => index = (index + 1) % widget.items.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (index >= items.length) index = 0;
    final item = items[index];
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (f) => paused = f,
      child: Stack(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 700),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: _Hero(
              key: ValueKey(item),
              item: item,
              onOpen: () {
                if (item is Movie) Menus.openMovie(context, item);
                if (item is Series) Menus.openSeries(context, item);
              },
              onPlay: () {
                if (item is Movie) Launcher.playMovie(context, item);
                if (item is Series) Menus.openSeries(context, item);
              },
            ),
          ),
          if (items.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < items.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      margin: const EdgeInsets.only(left: 5),
                      width: i == index ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == index ? Colors.white : Colors.white38,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final Object item;
  final VoidCallback onOpen;
  final VoidCallback onPlay;
  const _Hero({super.key, required this.item, required this.onOpen, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final size = MediaQuery.sizeOf(context);
    String title = '', image = '', poster = '', meta = '';
    var isMovie = false;
    if (item is Movie) {
      final m = item as Movie;
      isMovie = true;
      title = m.name;
      poster = m.poster;
      image = m.poster;
      meta = ['Film', if (m.rating > 0) '★ ${m.rating.toStringAsFixed(1)}'].join('  ·  ');
    } else if (item is Series) {
      final s = item as Series;
      title = s.name;
      poster = s.poster;
      image = s.backdrop.isNotEmpty ? s.backdrop : s.poster;
      meta = ['Série', if (s.year.isNotEmpty) s.year, if (s.genre.isNotEmpty) s.genre].join('  ·  ');
    }

    final buttons = Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: wide ? WrapAlignment.start : WrapAlignment.center,
      children: [
        PillButton(
          label: isMovie ? 'Lecture' : 'Voir',
          icon: Icons.play_arrow_rounded,
          primary: true,
          onTap: onPlay,
        ),
        PillButton(label: 'Infos', icon: Icons.info_outline_rounded, onTap: onOpen),
      ],
    );

    if (!wide) {
      // Téléphone : grande carte-affiche arrondie sur fond d'ambiance (façon Netflix mobile)
      final top = MediaQuery.paddingOf(context).top + 64;
      // En paysage, la carte ne doit pas dépasser ~60 % de la hauteur
      final cardW = math.min(math.min(size.width * 0.8, 360.0), size.height * 0.6 / 1.32);
      final cardH = cardW * 1.32;
      return SizedBox(
        height: top + cardH + 40,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AmbientBackground(image: image, opacity: 0.55),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [C.bg.withAlpha(0x80), C.bg.withAlpha(0x00), C.bg],
                  stops: [0, 0.4, 1],
                ),
              ),
            ),
            Positioned(
              top: top,
              left: (size.width - cardW) / 2,
              width: cardW,
              height: cardH,
              child: GestureDetector(
                onTap: onOpen,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                    boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 24, spreadRadius: -4, offset: Offset(0, 10))],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      NetImage(image, label: title, cacheWidth: 800, alignment: Alignment.topCenter),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x00000000), Color(0x00000000), Color(0xF2000000)],
                            stops: [0, 0.5, 1],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 16,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.05, letterSpacing: -0.5),
                            ),
                            const SizedBox(height: 6),
                            Text(meta,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: PillButton(
                                    label: isMovie ? 'Lecture' : 'Voir',
                                    icon: Icons.play_arrow_rounded,
                                    primary: true,
                                    expand: true,
                                    onTap: onPlay,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                // Petit écran : bouton Infos réduit à l'icône
                                if (cardW < 300)
                                  Focusable(
                                    onTap: onOpen,
                                    radius: 10,
                                    child: Container(
                                      width: 48,
                                      height: 48,
                                      color: Colors.white.withValues(alpha: 0.14),
                                      child: const Icon(Icons.info_outline_rounded),
                                    ),
                                  )
                                else
                                  Expanded(
                                    child: PillButton(
                                      label: 'Infos',
                                      icon: Icons.info_outline_rounded,
                                      expand: true,
                                      onTap: onOpen,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final h = math.min(420.0, size.height * 0.7);
    return SizedBox(
      height: h,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.72,
              heightFactor: 1,
              child: NetImage(image, label: title, cacheWidth: 1280),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [C.bg, C.bg.withAlpha(0xE6), C.bg.withAlpha(0x00)],
                stops: [0.2, 0.42, 0.75],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [C.bg.withAlpha(0x00), C.bg],
                stops: [0.7, 1],
              ),
            ),
          ),
          Positioned(
            left: 36,
            bottom: 28,
            width: math.min(520, size.width * 0.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (poster.isNotEmpty && !isMovie)
                  const SizedBox.shrink(),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, height: 1.05),
                ),
                const SizedBox(height: 8),
                Text(meta, style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 16),
                buttons,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Zoom très lent sur l'image du haut (désactivé en mode léger ou dans les réglages).
class _KenBurns extends StatefulWidget {
  final Widget child;
  const _KenBurns({required this.child});

  @override
  State<_KenBurns> createState() => _KenBurnsState();
}

class _KenBurnsState extends State<_KenBurns> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 14));
  late final Animation<double> _scale = Tween(begin: 1.0, end: 1.07).animate(CurvedAnimation(parent: _c, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    // Petit délai : on ne lance pas d'animation pendant qu'on fait défiler les vignettes
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted && AppState.I.animations) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!AppState.I.animations) return widget.child;
    return ScaleTransition(
      scale: _scale,
      alignment: Alignment.centerRight,
      child: RepaintBoundary(child: widget.child),
    );
  }
}

/// Vignette du Top 10 : grand chiffre à gauche de l'affiche (comme Netflix).
class _Top10 extends StatelessWidget {
  final int rank;
  final double width;
  final Widget child;
  const _Top10({required this.rank, required this.width, required this.child});

  @override
  Widget build(BuildContext context) {
    final size = rank == 10 ? width * 0.62 : width * 0.82;
    return SizedBox(
      width: width + 52,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Le chiffre se colle à gauche de l'affiche (il passe un peu dessous)
          Positioned(
            right: width - 14,
            top: width * 1.5 - size * 0.86,
            child: Text(
              '$rank',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: size,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -size * 0.08,
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 3
                  ..color = Colors.white.withValues(alpha: 0.75),
              ),
            ),
          ),
          Positioned(right: 0, top: 0, bottom: 0, width: width, child: child),
        ],
      ),
    );
  }
}
