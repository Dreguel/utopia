import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/errors.dart';
import '../core/launcher.dart';
import '../core/look.dart';
import '../core/models.dart';
import '../core/sagas.dart';
import '../core/segments.dart';
import '../core/theme.dart';
import '../core/tmdb.dart';
import '../player/player_screen.dart';
import '../widgets/common.dart';

/// Acteurs d'un film ou d'une série ; un appui ouvre leurs autres titres dans l'abonnement.
class CastRail extends StatefulWidget {
  final Movie? movie;
  final Series? series;
  final int tmdb;
  const CastRail({super.key, this.movie, this.series, this.tmdb = 0});

  @override
  State<CastRail> createState() => _CastRailState();
}

class _CastRailState extends State<CastRail> {
  List<TmdbPerson> people = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!Tmdb.available) return;
    try {
      final m = widget.movie;
      final id = widget.tmdb > 0
          ? widget.tmdb
          : m != null
              ? await Tmdb.findMovie(m.name, yearOf(m.name)) ?? 0
              : await Segments.tmdbFor(widget.series!) ?? 0;
      if (id <= 0) return;
      final p = await Tmdb.cast(m != null ? 'movie' : 'tv', id);
      if (mounted) setState(() => people = p);
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'acteurs');
    }
  }

  @override
  Widget build(BuildContext context) => Rail(
        title: 'Acteurs',
        count: people.length,
        itemWidth: 104,
        height: 174,
        builder: (_, i) => _PersonCard(person: people[i]),
      );
}

class _PersonCard extends StatelessWidget {
  final TmdbPerson person;
  const _PersonCard({required this.person});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 104,
        child: Column(
          children: [
            Focusable(
              radius: 46,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonScreen(id: person.id, name: person.name, photo: person.photo))),
              child: SizedBox(width: 92, height: 92, child: ClipOval(child: _Face(person.photo, person.name))),
            ),
            const SizedBox(height: 8),
            Text(person.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w700)),
            Text(person.role, maxLines: 1, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: C.muted)),
          ],
        ),
      );
}

/// Photo, ou les initiales quand il n'y en a pas.
class _Face extends StatelessWidget {
  final String photo, name;
  const _Face(this.photo, this.name);
  @override
  Widget build(BuildContext context) => photo.isEmpty
      ? ColoredBox(
          color: C.surface2,
          child: Center(
            child: Text(name.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w.characters.first).join(), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: C.muted)),
          ))
      : NetImage(photo, label: name, cacheWidth: 260, alignment: Alignment.topCenter);
}

class PersonScreen extends StatefulWidget {
  final int id;
  final String name, photo;
  const PersonScreen({super.key, required this.id, required this.name, this.photo = ''});

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  TmdbActor? actor;
  bool loading = true;
  List<Object> titles = [];
  final _first = FocusNode(debugLabel: 'premier titre');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _first.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final a = await Tmdb.person(widget.id);
      await TitleIndex.ensure();
      final out = <Object>[], seen = <String>{};
      // Films et séries mélangés comme sur TMDB : un titre connu de chaque à tour de rôle ferait n'importe quoi,
      // on met les films puis les séries
      for (final (i, it) in (a?.movies ?? const <TmdbItem>[]).indexed) {
        await TitleIndex.breathe(i);
        final m = TitleIndex.movie(it, strict: true);
        if (m != null && seen.add('m${m.id}')) out.add(m);
      }
      for (final (i, it) in (a?.series ?? const <TmdbItem>[]).indexed) {
        await TitleIndex.breathe(i);
        final x = TitleIndex.series(it, strict: true);
        if (x != null && seen.add('s${x.id}')) out.add(x);
      }
      if (!mounted) return;
      setState(() {
        actor = a;
        titles = out;
        loading = false;
      });
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'acteur');
      if (mounted) setState(() => loading = false);
    }
  }

  static String _date(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    const m = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
    return '${d.day == 1 ? '1er' : d.day} ${m[d.month - 1]} ${d.year}';
  }

  String get _facts {
    final a = actor;
    if (a == null) return '';
    final b = DateTime.tryParse(a.born), d = DateTime.tryParse(a.died) ?? DateTime.now();
    final age = b == null ? 0 : d.year - b.year - (d.month < b.month || d.month == b.month && d.day < b.day ? 1 : 0);
    return [
      if (b != null) '${_date(a.born)}${a.died.isEmpty ? ' ($age ans)' : ' – ${_date(a.died)} ($age ans)'}',
      a.place,
    ].where((e) => e.isNotEmpty).join('  ·  ');
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), pw = posterWidth(context), a = actor;
    final side = wide ? 40.0 : 16.0, face = wide ? 130.0 : 108.0;
    return Scaffold(
      backgroundColor: C.scaffold,
      appBar: wide ? null : AppBar(backgroundColor: C.scaffold, title: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(side, wide ? 26 : 10, side, 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: face, height: face, child: ClipOval(child: _Face(a?.photo.isNotEmpty ?? false ? a!.photo : widget.photo, widget.name))),
                  SizedBox(width: wide ? 30 : 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (wide) Text(widget.name, style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, letterSpacing: -.6)),
                      if (_facts.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_facts, style: TextStyle(color: C.muted, fontWeight: FontWeight.w600))),
                      if ((a?.bio ?? '').isNotEmpty)
                        Padding(padding: const EdgeInsets.only(top: 10), child: Text(a!.bio, maxLines: wide ? 3 : 7, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.45))),
                    ]),
                  ),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(side, 14, side, 6),
                child: Text(
                  loading
                      ? 'Je cherche ses films…'
                      : titles.isEmpty
                          ? 'Aucun autre titre dans ton abonnement'
                          : '${titles.length} titre${titles.length > 1 ? 's' : ''} dans ton abonnement',
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            if (!loading && titles.isEmpty && wide)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: side, vertical: 8),
                  child: Align(alignment: Alignment.centerLeft, child: PillButton(label: 'Retour', icon: Icons.arrow_back_rounded, autofocus: true, onTap: () => Navigator.of(context).pop())),
                ),
              ),
            TitleGrid(titles: titles, side: side, width: pw),
          ],
        ),
      ),
    );
  }
}

/// Grille de films et séries mélangés.
class TitleGrid extends StatelessWidget {
  final List<Object> titles;
  final double side, width;
  final int focusAt;
  final String Function(int i)? badge;
  const TitleGrid({super.key, required this.titles, required this.side, required this.width, this.focusAt = 0, this.badge});

  @override
  Widget build(BuildContext context) => SliverPadding(
        padding: EdgeInsets.fromLTRB(side, 8, side, 40),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: width + 16,
            mainAxisSpacing: Look.cur.cardGap,
            crossAxisSpacing: Look.cur.cardGap,
            childAspectRatio: width / (width * 1.5 + (Look.cur.showTitles ? 50 : 14)),
          ),
          itemCount: titles.length,
          itemBuilder: (_, i) {
            final o = titles[i], m = o is Movie ? o : null, x = o is Series ? o : null;
            final r = m?.rating ?? x!.rating;
            return PosterCard(
              width: width,
              autofocus: i == focusAt && isWide(context),
              scrollAlignment: .92, // le haut de la page reste visible sur la première rangée
              title: m?.name ?? x!.name,
              image: m?.poster ?? x!.poster,
              badge: badge?.call(i) ?? '',
              sub: posterNote(m?.year ?? x!.year, r),
              watched: m != null && AppState.I.isWatched('movie:${m.id}'),
              onTap: () => m != null ? Menus.openMovie(context, m) : Menus.openSeries(context, x!),
              onLongPress: () => m != null ? Menus.movie(context, m) : Menus.series(context, x!),
            );
          },
        ),
      );
}

/// Sur la fiche d'un film : toute sa saga, dans l'ordre.
class SagaRail extends StatefulWidget {
  final Movie movie;
  final int tmdb;
  const SagaRail({super.key, required this.movie, this.tmdb = 0});

  @override
  State<SagaRail> createState() => _SagaRailState();
}

class _SagaRailState extends State<SagaRail> {
  Saga? saga;

  @override
  void initState() {
    super.initState();
    Sagas.ofMovie(widget.movie, widget.tmdb).then((s) {
      if (mounted && s != null) setState(() => saga = s);
    }, onError: (Object e, StackTrace st) => ErrorLog.add(e, st, where: 'saga'));
  }

  @override
  Widget build(BuildContext context) {
    final s = saga;
    final pw = posterWidth(context) * 0.9;
    return Rail(
      title: s == null ? '' : 'Saga ${s.name}, dans l’ordre',
      count: s?.films.length ?? 0,
      itemWidth: pw,
      height: pw * 1.5 + (Look.cur.showTitles ? 60 : 14),
      actionLabel: 'Tout voir',
      actionIcon: Icons.playlist_play_rounded,
      onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SagaScreen(saga: s!))),
      builder: (_, i) {
        final (n, m) = s!.films[i];
        return PosterCard(
          width: pw,
          title: m.name,
          image: m.poster,
          badge: m.id == widget.movie.id ? '$n · ici' : '$n',
          watched: AppState.I.isWatched('movie:${m.id}'),
          onTap: () => m.id == widget.movie.id ? null : Menus.openMovie(context, m),
          onLongPress: () => Menus.movie(context, m),
        );
      },
    );
  }
}

class SagaScreen extends StatelessWidget {
  final Saga saga;
  const SagaScreen({super.key, required this.saga});

  static Future<void> play(BuildContext context, Saga s, int i) => PlayerScreen.open(context, [for (final f in s.films) Launcher.movieItem(f.$2)], i);

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), side = wide ? 40.0 : 16.0, pw = posterWidth(context);
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final seen = saga.films.where((f) => AppState.I.isWatched('movie:${f.$2.id}')).length, n = saga.films.length, next = saga.next;
        return Scaffold(
          backgroundColor: C.scaffold,
          appBar: wide ? null : AppBar(backgroundColor: C.scaffold, title: Text(saga.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          body: SafeArea(
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(side, wide ? 34 : 6, side, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (wide) Text(saga.name, style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, letterSpacing: -.6)),
                    const SizedBox(height: 4),
                    Text('$n film${n > 1 ? 's' : ''} sur ${saga.total}  ·  $seen vu${seen > 1 ? 's' : ''}', style: TextStyle(color: C.muted, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 14),
                    PillButton(
                      label: seen == 0 ? 'Commencer la saga' : seen == n ? 'Revoir la saga' : 'Continuer : film ${saga.films[next].$1}',
                      icon: Icons.play_arrow_rounded,
                      primary: true,
                      autofocus: true,
                      onTap: () => play(context, saga, next),
                    ),
                  ]),
                ),
              ),
              TitleGrid(titles: [for (final f in saga.films) f.$2], side: side, width: pw, focusAt: -1, badge: (i) => '${saga.films[i].$1}'),
            ]),
          ),
        );
      },
    );
  }
}

/// « Où j'en étais ? » : le résumé de ce qui a été vu, jamais de la suite.
class RecapScreen extends StatefulWidget {
  final Series series;
  final SeriesInfo info;
  const RecapScreen({super.key, required this.series, required this.info});

  /// Épisodes déjà vus, jusqu'au dernier regardé.
  static List<Episode> seenOf(SeriesInfo info) {
    final all = Launcher.flatEpisodes(info).where((e) => e.season > 0).toList();
    final last = all.lastIndexWhere((e) => AppState.I.isWatched('ep:${e.id}') || AppState.I.progressFor('ep:${e.id}') != null);
    if (last < 0) return const [];
    // Le dernier commencé mais pas fini : on ne raconte pas sa fin
    final done = AppState.I.isWatched('ep:${all[last].id}');
    return all.sublist(0, done ? last + 1 : last);
  }

  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  static const _shown = 6;
  late final List<Episode> seen = RecapScreen.seenOf(widget.info);
  late final List<Episode> last = seen.reversed.take(_shown).toList().reversed.toList();
  final Map<String, (String, String)> texts = {};
  final Map<int, String> seasons = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final id = Tmdb.available ? await Segments.tmdbFor(widget.series, infoTmdb: widget.info.tmdb) ?? 0 : 0;
      if (id > 0 && last.isNotEmpty) {
        final now = last.last.season;
        for (final n in {for (final e in last) e.season, for (var i = 1; i < now; i++) i}) {
          final s = await Tmdb.season(id, n);
          if (s == null) continue;
          // Le résumé d'une saison en cours raconterait la suite : seulement les saisons finies
          if (n < now && s.$1.isNotEmpty) seasons[n] = s.$1;
          for (final e in last.where((e) => e.season == n)) {
            final t = s.$2[e.number];
            if (t != null) texts[e.id] = t;
          }
        }
      }
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'où j’en étais');
    }
    if (mounted) setState(() => loading = false);
  }

  Widget _block(String kicker, String title, String text) => Focusable(
        focusScale: 1.01,
        onTap: () {},
        child: Container(
          width: double.infinity,
          color: Colors.white.withValues(alpha: .05),
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(kicker, style: TextStyle(color: C.accent2, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .6)),
            if (title.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            const SizedBox(height: 6),
            Text(text.isEmpty ? 'Pas de résumé pour cet épisode.' : text, style: TextStyle(height: 1.5, color: text.isEmpty ? C.muted : null)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), side = wide ? 56.0 : 16.0;
    final end = seen.isEmpty ? null : seen.last;
    final past = seasons.keys.toList()..sort();
    final blocks = [
      for (final n in past) _block('SAISON $n', '', seasons[n]!),
      for (final e in last) _block('S${e.season} · É${e.number}', (texts[e.id]?.$1 ?? '').isNotEmpty ? texts[e.id]!.$1 : e.title, (texts[e.id]?.$2 ?? '').isNotEmpty ? texts[e.id]!.$2 : e.plot),
    ];
    return Scaffold(
      backgroundColor: C.scaffold,
      appBar: wide ? null : AppBar(backgroundColor: C.scaffold, title: const Text('Où j’en étais ?')),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(side, wide ? 32 : 4, side, 40),
          children: [
            if (wide) const Text('Où j’en étais ?', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -.6)),
            const SizedBox(height: 4),
            Text(
              end == null ? 'Tu n’as encore fini aucun épisode.' : '${showTitle(widget.series.name)} · tu as vu jusqu’à la saison ${end.season}, épisode ${end.number}. Rien n’est dit de la suite.',
              style: TextStyle(color: C.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: PillButton(label: 'C’est bon, je m’en souviens', icon: Icons.check_rounded, primary: true, autofocus: true, onTap: () => Navigator.of(context).pop()),
            ),
            const SizedBox(height: 10),
            if (loading) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
            if (!loading)
              for (final b in blocks)
                Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860), child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: b))),
          ],
        ),
      ),
    );
  }
}
