import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/genre_tags.dart';
import '../core/launcher.dart';
import '../core/models.dart';
import '../core/reco.dart';
import '../core/shelf.dart';
import '../core/theme.dart';
import '../core/tmdb.dart';
import '../widgets/common.dart';
import '../widgets/panels.dart';
import 'match_screen.dart';

/// « Surprends-moi » : UTOPIA choisit à ta place un titre bien noté que tu n'as pas vu.
class SurpriseScreen extends StatefulWidget {
  final bool movies;
  const SurpriseScreen({super.key, this.movies = true});

  @override
  State<SurpriseScreen> createState() => _SurpriseScreenState();
}

class _SurpriseScreenState extends State<SurpriseScreen> {
  late bool movies = widget.movies;
  String genre = '';
  int length = 0;

  List<Object> _pool = [];
  String _poolKey = '';
  final _out = <int>{};
  Object? pick;
  String _rolling = ''; // affiche qui défile pendant le tirage
  bool busy = false;
  String _plot = '', _meta = '';
  int _turn = 0;
  final _again = FocusNode(debugLabel: 'surprise-autre');
  final _play = FocusNode(debugLabel: 'surprise-regarder');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _draw());
  }

  @override
  void dispose() {
    _again.dispose();
    _play.dispose();
    super.dispose();
  }

  int _id(Object o) => o is Movie ? o.id : (o as Series).id;
  String _name(Object o) => o is Movie ? o.name : (o as Series).name;
  String _poster(Object o) => o is Movie ? o.poster : (o as Series).poster;
  double _rating(Object o) => o is Movie ? o.rating : (o as Series).rating;

  /// Des titres connus et bien notés d'abord ; sans TMDB, les mieux notés du serveur.
  Future<List<Object>> _load() async {
    final s = AppState.I;
    final sift = Sift(genre: genre, length: movies ? length : 0, unseen: true);
    final got = <Object>[], ids = <int>{};
    if (Tmdb.available) {
      await TitleIndex.ensure();
      final found = await Tmdb.discover(movies ? 'movie' : 'tv', {...sift.tmdb(movie: movies), 'vote_average.gte': '6.3', 'vote_count.gte': '200', if (genre != 'Animation') 'without_original_language': 'ja'}, pages: 5);
      for (final (i, it) in found.indexed) {
        await TitleIndex.breathe(i);
        final Object? o = movies ? TitleIndex.movie(it, strict: true) : TitleIndex.series(it, strict: true);
        if (o == null || !ids.add(_id(o)) || s.taste(Reco.keyOf(o)) < 0) continue;
        if (o is Movie && s.isWatched('movie:${o.id}')) continue;
        if (o is Series && s.progress.values.any((p) => asInt(p['seriesId']) == o.id && p['type'] == 'episode')) continue;
        got.add(o);
      }
    }
    if (got.length >= 5) return got;
    final List<Object> all = movies ? await sift.movies(s.movies) : await sift.series(s.series);
    all.removeWhere((o) => s.taste(Reco.keyOf(o)) < 0);
    final good = all.where((o) => _rating(o) >= 6 && _poster(o).isNotEmpty).toList();
    return [...got, ...(good.length >= 5 ? good : all).where((o) => ids.add(_id(o)))];
  }

  Future<void> _draw() async {
    final turn = ++_turn, key = '$movies|$genre|$length|${AppState.I.catalogVersion}';
    setState(() {
      busy = true;
      _plot = _meta = '';
    });
    if (key != _poolKey) {
      final p = await _load();
      if (!mounted || turn != _turn) return;
      _pool = p;
      _poolKey = key;
      _out.clear();
    }
    if (_pool.isEmpty) {
      setState(() => (busy = false, pick = null));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && isWide(context) && FocusManager.instance.primaryFocus is FocusScopeNode) _again.requestFocus();
      });
      return;
    }
    var left = _pool.where((o) => !_out.contains(_id(o))).toList();
    if (left.isEmpty) {
      _out.clear();
      left = _pool;
    }
    final rnd = math.Random();
    final got = left[rnd.nextInt(left.length)];
    _out.add(_id(got));
    // Les affiches défilent et ralentissent
    for (final ms in const [90, 90, 100, 120, 150, 200, 260]) {
      setState(() => _rolling = _poster(_pool[rnd.nextInt(_pool.length)]));
      await Future<void>.delayed(Duration(milliseconds: ms));
      if (!mounted || turn != _turn) return;
    }
    setState(() {
      pick = got;
      busy = false;
      _rolling = '';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && isWide(context)) _play.requestFocus();
    });
    if (got is Series) {
      setState(() {
        _plot = got.plot;
        _meta = _line([yearOf(got.year), _star(got.rating), got.genre]);
      });
    } else if (got is Movie) {
      _meta = _line([yearOf(got.name), _star(got.rating)]);
      final i = await AppState.I.movieInfoCached(got.id);
      if (!mounted || turn != _turn || i == null) return;
      setState(() {
        _plot = i.plot;
        _meta = _line([yearOf(i.releaseDate), _star(i.rating > 0 ? i.rating : got.rating), i.genre]);
      });
    }
  }

  static String _star(double r) => r > 0 ? '★ ${r.toStringAsFixed(1)}' : '';
  static String _line(List<String> l) => l.where((e) => e.isNotEmpty).join('  ·  ');

  void _open() {
    final p = pick;
    if (p is Movie) Menus.openMovie(context, p);
    if (p is Series) Menus.openSeries(context, p);
  }

  void _set(VoidCallback f) {
    setState(f);
    _draw();
  }

  Widget _choices() => Wrap(spacing: 10, runSpacing: 10, children: [
        _Choice(movies ? 'Film' : 'Série', Icons.swap_horiz_rounded, () => _set(() => movies = !movies)),
        _Choice(genre.isEmpty ? 'Tous les genres' : genre, Icons.theater_comedy_outlined, () {
          showPanel(context, title: 'Envie de quoi ?', sections: [
            PanelSection('', [
              for (final g in ['', for (final e in GenreTags.all) if (!AppState.I.profile.kids || const {'Animation', 'Famille', 'Aventure', 'Comédie'}.contains(e.$1)) e.$1])
                PanelOption(label: g.isEmpty ? 'Tous les genres' : g, selected: g == genre, onTap: () => _set(() => genre = g)),
            ]),
          ]);
        }),
        if (movies)
          _Choice(length == 0 ? 'Peu importe la durée' : Sift.lengths[length]!, Icons.schedule_rounded, () {
            showPanel(context, title: 'Combien de temps ?', sections: [
              PanelSection('', [
                for (final e in Sift.lengths.entries)
                  PanelOption(label: e.key == 0 ? 'Peu importe' : e.value, selected: e.key == length, onTap: () => _set(() => length = e.key)),
              ]),
            ]);
          }),
      ]);

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), size = MediaQuery.sizeOf(context);
    final p = pick;
    final image = busy ? _rolling : p == null ? '' : _poster(p);
    final pw = wide ? math.min(300.0, (size.height - 130) / 1.5) : math.min(210.0, size.width * .52);
    final poster = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: pw,
        height: pw * 1.5,
        child: image.isEmpty ? ColoredBox(color: C.surface2, child: const Icon(Icons.casino_rounded, size: 56, color: Colors.white24)) : NetImage(image, key: ValueKey(image), quiet: busy),
      ),
    );
    final infos = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _choices(),
        const SizedBox(height: 24),
        if (busy)
          Text('Je cherche…', style: TextStyle(fontSize: wide ? 34 : 26, fontWeight: FontWeight.w900, color: C.muted))
        else if (p == null)
          const Text('Rien trouvé avec ces choix. Essaie un autre genre ou une autre durée.', style: TextStyle(fontSize: 17))
        else ...[
          Text(showTitle(_name(p)), maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: wide ? 38 : 26, height: 1.1, fontWeight: FontWeight.w900)),
          if (_meta.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_meta, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted, fontWeight: FontWeight.w600))),
          if (_plot.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_plot, maxLines: wide ? 6 : 5, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.45))),
        ],
        const SizedBox(height: 22),
        Wrap(spacing: 12, runSpacing: 12, children: [
          if (p != null && !busy)
            PillButton(label: p is Movie ? 'Regarder' : 'Voir la série', icon: Icons.play_arrow_rounded, primary: true, focusNode: _play, onTap: () => p is Movie ? Launcher.playMovie(context, p) : _open()),
          PillButton(label: 'Un autre', icon: Icons.casino_rounded, focusNode: _again, onTap: _draw),
          PillButton(label: 'Choisir à deux', icon: Icons.group_rounded, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MatchScreen()))),
          if (p is Movie && !busy) PillButton(label: 'Infos', icon: Icons.info_outline_rounded, onTap: _open),
        ]),
      ],
    );
    return Scaffold(
      backgroundColor: C.scaffold,
      appBar: wide ? null : AppBar(title: const Text('Surprends-moi'), backgroundColor: C.scaffold),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(wide ? 56 : 20, 20, wide ? 56 : 20, 32),
            child: wide
                ? Row(children: [poster, const SizedBox(width: 48), Expanded(child: infos)])
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Center(child: poster), const SizedBox(height: 22), infos]),
          ),
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _Choice(this.label, this.icon, this.onTap);
  @override
  Widget build(BuildContext context) => Focusable(
        onTap: onTap,
        radius: 20,
        focusScale: 1.04,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 9, 16, 9),
          color: C.surface2,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: C.muted),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}
