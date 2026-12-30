import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/secrets.dart';
import '../core/app_state.dart';
import '../core/downloads.dart';
import '../core/launcher.dart';
import '../core/look.dart';
import '../core/native.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../core/segments.dart';
import '../core/tmdb.dart';
import '../widgets/chips.dart';
import '../widgets/common.dart';
import '../widgets/list_menu.dart';
import '../widgets/trailer.dart';
import 'discover_screens.dart';
import 'downloads_screen.dart';

/// En-tête commun. TV/tablette : image à droite, texte à gauche.
/// Téléphone : grande image 16:9 en haut, contenu en dessous.
class _Header extends StatelessWidget {
  final String image;
  final String poster;
  final String title;
  final List<Widget> children;
  final Widget? trailer; // bande-annonce posée par-dessus l'image

  const _Header({required this.image, required this.poster, required this.title, required this.children, this.trailer});

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final size = MediaQuery.sizeOf(context);
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
            ShaderMask(
              // L'image se fond dans le fond d'ambiance
              shaderCallback: (r) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
                stops: [0, 0.55, 1],
              ).createShader(r),
              blendMode: BlendMode.dstIn,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (image.isNotEmpty)
                    NetImage(image, label: title, cacheWidth: 900, quiet: true)
                  else
                    // Pas d'image paysage : l'affiche, nette, au centre (plutôt qu'une affiche agrandie et floue)
                    Padding(
                      padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 12, 0, 18),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 2 / 3,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 24, offset: Offset(0, 10))],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: NetImage(poster, label: title, cacheWidth: 500),
                          ),
                        ),
                      ),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x99000000), Color(0x00000000)],
                        stops: [0, 0.35],
                      ),
                    ),
                  ),
                ],
              ),
            ),
                if (trailer != null) ...[
                  trailer!,
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0x00000000), C.bg],
                          stops: [0, 0.6, 1],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
          ),
        ],
      );
    }
    return Stack(
      children: [
        // Pas d'image paysage : on n'agrandit pas l'affiche (floue) — elle est déjà affichée à gauche
        if (image.isNotEmpty)
        Positioned(
          right: 0,
          top: 0,
          width: size.width * 0.8,
          height: math.min(620, size.height * 0.95),
          // L'image se fond à gauche et en bas dans le fond d'ambiance (pas de bord visible).
          // Mode léger : simples dégradés par-dessus (pas de calque hors écran à chaque image).
          child: !AppState.I.fades
              ? BlendedImage(image: image, title: title)
              : RepaintBoundary(child: ShaderMask(
            shaderCallback: (r) => const LinearGradient(
              colors: [Color(0x00FFFFFF), Colors.white],
              stops: [0.0, 0.5],
            ).createShader(r),
            blendMode: BlendMode.dstIn,
            child: ShaderMask(
              shaderCallback: (r) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
                stops: [0, 0.5, 1],
              ).createShader(r),
              blendMode: BlendMode.dstIn,
              child: NetImage(image, label: title, cacheWidth: 1280, quiet: true),
            ),
          )),
        ),
        if (trailer != null)
          Positioned(
            right: 0,
            top: 0,
            width: size.width * 0.7,
            height: math.min(480, size.height * 0.85),
            child: Stack(
              fit: StackFit.expand,
              children: [
                trailer!,
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [C.bg, C.bg.withAlpha(0x00)], stops: [0, 0.45]),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [C.bg.withAlpha(0x00), C.bg.withAlpha(0x00), C.bg],
                        stops: [0, 0.55, 1],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(pageSide(context), 74, pageSide(context), 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // L'affiche seulement quand il n'y a pas de grande image
                if (poster.isNotEmpty && image.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 28),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(width: 170, height: 255, child: NetImage(poster, label: title, cacheWidth: 400)),
                    ),
                  ),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Fond aux couleurs de l'affiche (image minuscule étirée = flou sans coût).
class _Ambient extends StatelessWidget {
  final String image;
  const _Ambient({required this.image});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            AmbientBackground(image: image, opacity: 0.42),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [C.bg.withAlpha(0x66), C.bg.withAlpha(0xD9), C.bg],
                  stops: [0, 0.45, 0.85],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: IconButton(
            style: IconButton.styleFrom(backgroundColor: Colors.black45),
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      );
}

Widget _metaLine(List<String> parts) => Wrap(
      spacing: 14,
      runSpacing: 4,
      children: [
        for (final p in parts.where((e) => e.trim().isNotEmpty))
          Text(p, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
      ],
    );

/// Bouton principal : pleine largeur sur téléphone.
Widget _mainButton(BuildContext context, String label, VoidCallback onTap, {FocusNode? node}) {
  final wide = isWide(context);
  final b = PillButton(
    focusNode: node,
    label: label,
    icon: Icons.play_arrow_rounded,
    primary: true,
    autofocus: true,
    expand: !wide,
    round: wide,
    onTap: onTap,
  );
  return wide ? b : SizedBox(width: double.infinity, child: b);
}

/// Rangée de petits boutons : alignés à gauche sur TV, répartis sur toute la largeur au téléphone.
class _Actions extends StatefulWidget {
  final Widget? main; // « Lecture », sur la même ligne si l'écran est large
  final List<Widget> children;
  const _Actions({required this.children, this.main});

  @override
  State<_Actions> createState() => _ActionsState();
}

class _ActionsState extends State<_Actions> {
  bool _more = false;

  Widget _row(List<Widget> l) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var k = 0; k < 4; k++) Expanded(child: k < l.length ? Center(child: l[k]) : const SizedBox()),
      ]);

  @override
  Widget build(BuildContext context) {
    final l = widget.children;
    if (isWide(context)) return Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [if (widget.main != null) widget.main!, ...l]);
    if (l.length <= 4) return _row(l);
    // Les trois plus utiles, et « Plus » qui déplie les autres
    final rest = l.sublist(3);
    return Column(children: [
      _row([...l.take(3), _ActionIcon(icon: _more ? Icons.expand_less_rounded : Icons.more_horiz_rounded, label: _more ? 'Moins' : 'Plus', onTap: () => setState(() => _more = !_more))]),
      AnimatedSize(
        duration: Look.cur.dur(220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: _more ? Column(children: [for (var i = 0; i < rest.length; i += 4) _row(rest.sublist(i, math.min(i + 4, rest.length)))]) : const SizedBox(width: double.infinity),
      ),
    ]);
  }
}

/// Petits boutons icône + texte (Ma liste, etc.), façon appli de streaming.
class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final FocusNode? focusNode;
  final VoidCallback? onFocus;
  /// Bouton d'état (Ma liste) : un rond se remplit par le bas quand il devient actif, l'icône rebondit.
  final bool? active;
  const _ActionIcon({required this.icon, required this.label, required this.onTap, this.focusNode, this.onFocus, this.active});

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    if (wide) {
      return FoldButton(
        icon: icon,
        label: label,
        size: 46,
        focusNode: focusNode,
        open: !Native.isTv,
        onTap: onTap,
        onFocus: onFocus == null
            ? null
            : (f) {
                if (f) onFocus!();
              },
        iconChild: AnimatedSwitcher(
          duration: Duration(milliseconds: Look.cur.animations ? 320 : 0),
          switchInCurve: Curves.easeOutBack,
          transitionBuilder: iconMorph,
          child: Icon(icon, key: ValueKey(icon), color: active == true ? C.accent2 : null),
        ),
      );
    }
    return Focusable(
      focusNode: focusNode,
      onTap: onTap,
      onFocus: onFocus == null
          ? null
          : (f) {
              if (f) onFocus!();
            },
      radius: 10,
      focusScale: 1.05,
      child: SizedBox(
        width: 96,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 38,
                height: 38,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (active != null)
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: active! ? 1 : 0),
                        duration: Duration(milliseconds: Look.cur.animations ? 380 : 0),
                        curve: Curves.easeOutCubic,
                        builder: (_, t, __) => Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle, border: Border.all(color: Colors.white24, width: 1.5)),
                          child: ClipOval(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              heightFactor: 1,
                              child: FractionallySizedBox(
                                heightFactor: t,
                                widthFactor: 1,
                                child: Container(color: C.accent),
                              ),
                            ),
                          ),
                        ),
                      ),
                    AnimatedSwitcher(
                      duration: Duration(milliseconds: Look.cur.animations ? 320 : 0),
                      switchInCurve: Curves.easeOutBack,
                      transitionBuilder: iconMorph,
                      child: Icon(icon, key: ValueKey(icon), size: active == null ? 26 : 22),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _tasteButton(BuildContext context, String key, String title) {
  final v = AppState.I.taste(key);
  return _ActionIcon(
    icon: v > 0 ? Icons.thumb_up_alt_rounded : v < 0 ? Icons.thumb_down_alt_rounded : Icons.thumbs_up_down_outlined,
    active: v != 0,
    label: v > 0 ? 'J’aime' : v < 0 ? 'Pas pour moi' : 'Ton avis',
    onTap: () => pickTaste(context, key, title),
  );
}

/// « Télécharger » (téléphones, tablettes) : lance, puis montre où ça en est.
Widget _dlButton(BuildContext context, PlayItem item, String ext) => ListenableBuilder(
      listenable: Downloads.I,
      builder: (context, _) {
        final x = Downloads.I.of(item.key);
        return _ActionIcon(
          icon: dlIcon(x?.state == DlState.pause ? null : x),
          active: x?.done ?? false,
          label: dlLabel(x),
          onTap: () => x == null ? startDownload(context, [(item, ext)]) : downloadMenu(context, x),
        );
      },
    );

Widget _listsButton(BuildContext context, String key, String title) {
  final n = AppState.I.lists.where((l) => l.keys.contains(key)).length;
  return _ActionIcon(
    icon: Icons.playlist_add_rounded,
    label: n == 0 ? 'Mes listes' : 'Dans $n liste${n > 1 ? 's' : ''}',
    onTap: () => pickLists(context, key, title),
  );
}

// ====================== FILM ======================

class MovieDetailScreen extends StatefulWidget {
  final Movie movie;
  const MovieDetailScreen({super.key, required this.movie});

  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  MovieInfo? info;
  bool loading = true;
  String? trailer;
  bool sound = AppState.I.trailerSound;
  Timer? _trailerTimer;

  @override
  void initState() {
    super.initState();
    // Fiche déjà chargée (on s'est arrêté sur le film à l'accueil) : affichage immédiat
    info = AppState.I.cachedMovieInfo(widget.movie.id);
    if (info != null) loading = false;
    _load();
  }

  @override
  void dispose() {
    _trailerTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (info == null) {
      final i = await AppState.I.movieInfoCached(widget.movie.id);
      if (mounted && i != null) setState(() => info = i);
      if (mounted) setState(() => loading = false);
    }
    _startTrailer();
  }

  /// Bande-annonce après 3 s sur la fiche (si activée dans les réglages).
  Future<void> _startTrailer() async {
    if (!trailersWanted) return;
    final started = DateTime.now();
    final id = await movieTrailer(widget.movie, info);
    if (id == null || !mounted) return;
    final wait = const Duration(seconds: 3) - DateTime.now().difference(started);
    _trailerTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) setState(() => trailer = id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.movie;
    final i = info;
    final key = 'movie:${m.id}';
    return Scaffold(
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final s = AppState.I;
          final p = s.progressFor(key);
          final watched = s.isWatched(key);
          final pos = p == null || watched ? 0 : asInt(p['pos']);
          final dur = p == null ? 0 : asInt(p['dur']);
          final fav = s.isFav(key);
          final rating = (i?.rating ?? 0) > 0 ? i!.rating : m.rating;
          final wide = isWide(context), title = shortTitle(m.name);
          final main = _mainButton(context, pos > 0 ? 'Reprendre' : 'Lecture', () => Launcher.playMovie(context, m));
          final about = [
            if (wide) const SizedBox(height: 12),
                    if ((i?.plot ?? '').isNotEmpty) Text(i!.plot, maxLines: wide ? 4 : null, overflow: wide ? TextOverflow.ellipsis : null, style: const TextStyle(fontSize: 15, height: 1.45)),
                    if ((i?.cast ?? '').isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Avec : ${i!.cast}',
                          maxLines: wide ? 1 : 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted)),
                    ],
                    if ((i?.director ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Réalisation : ${i!.director}', style: TextStyle(color: C.muted)),
                    ],
          ];
          return Stack(
            children: [
              _Ambient(image: (i?.poster.isNotEmpty ?? false) ? i!.poster : m.poster),
              SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _Header(
                  trailer: trailer == null ? null : TrailerBackdrop(videoId: trailer!, sound: sound),
                  image: (i?.backdrop.isNotEmpty ?? false) ? i!.backdrop : (AppState.I.movieArt[m.id] ?? ''),
                  poster: (i?.poster.isNotEmpty ?? false) ? i!.poster : m.poster,
                  title: m.name,
                  children: [
                    Text(title,
                        maxLines: wide ? 2 : 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: wide ? (title.length > 40 ? 34 : 46) : (title.length > 40 ? 21 : 26),
                            fontWeight: FontWeight.w900,
                            height: 1.1,
                            letterSpacing: -0.5)),
                    const SizedBox(height: 8),
                    _metaLine([
                      yearOf(i?.releaseDate ?? ''),
                      i?.duration ?? '',
                      if (wide) i?.genre ?? '',
                      if (rating > 0) '★ ${rating.toStringAsFixed(1)}',
                      if (watched) '✓ Vu',
                    ]),
                    if (!wide && (i?.genre ?? '').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(i!.genre, style: TextStyle(color: C.muted, fontSize: 13)),
                    ],
                    if (wide) ...about,
                    const SizedBox(height: 16),
                    if (!wide) main,
                    if (pos > 0 && dur > 0) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: pos / dur,
                                minHeight: 4,
                                color: C.progress,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('Reste ${fmtDuration(Duration(seconds: math.max(0, dur - pos)))}',
                              style: TextStyle(color: C.muted, fontSize: 12)),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    _Actions(
                      main: main,
                      children: [
                        _ActionIcon(
                          icon: fav ? Icons.check_rounded : Icons.add_rounded,
                          active: fav,
                          label: 'Ma liste',
                          onTap: () => s.toggleFav(key),
                        ),
                        if (Downloads.supported) _dlButton(context, Launcher.movieItem(m), m.extension),
                        _tasteButton(context, key, m.name),
                        _listsButton(context, key, m.name),
                        if (trailersSupported && ((i?.trailer ?? '').isNotEmpty || Tmdb.available))
                          _ActionIcon(
                            icon: Icons.smart_display_rounded,
                            label: 'Bande-annonce',
                            onFocus: () => prefetchTrailer('movie:${m.id}', () => movieTrailer(m, info)),
                            onTap: () => openTrailer(
                              context,
                              'movie:${m.id}',
                              m.name,
                              () => trailer != null ? Future.value(trailer) : movieTrailer(m, info),
                              (t) => showToast(context, t, icon: Icons.smart_display_rounded),
                            ),
                          ),
                        if (trailer != null)
                          _ActionIcon(
                            icon: sound ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                            label: sound ? 'Couper le son' : 'Son',
                            onTap: () => setState(() => sound = !sound),
                          ),
                        if (pos > 0)
                          _ActionIcon(
                            icon: Icons.replay_rounded,
                            label: 'Depuis le début',
                            onTap: () => Launcher.playMovie(context, m, fromStart: true),
                          ),
                        _ActionIcon(
                          icon: watched ? Icons.visibility_off_outlined : Icons.check_circle_outline_rounded,
                          label: watched ? 'Non vu' : 'Marquer vu',
                          onTap: () => s.markWatched(key, Launcher.movieItem(m).meta, !watched),
                        ),
                        if (pos > 0)
                          _ActionIcon(
                            icon: Icons.remove_circle_outline_rounded,
                            label: 'Retirer de Continuer',
                            onTap: () => s.removeProgress(key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (loading) const LinearProgressIndicator(minHeight: 2),
                    if (!wide) ...about,
                    const SizedBox(height: 30),
                  ],
                ),
                if (!loading) ...[
                  SagaRail(key: ValueKey('saga-${m.id}'), movie: m, tmdb: i?.tmdb ?? 0),
                  CastRail(key: ValueKey('cast-${m.id}'), movie: m, tmdb: i?.tmdb ?? 0),
                ],
                SimilarRail(key: ValueKey('sim-m${m.id}-${i?.tmdb ?? 0}'), movie: m, tmdb: i?.tmdb ?? 0),
                const SizedBox(height: 30),
                ]),
              ),
              const _BackButton(),
            ],
          );
        },
      ),
    );
  }
}

// ====================== SÉRIE ======================

class SeriesDetailScreen extends StatefulWidget {
  final Series series;
  const SeriesDetailScreen({super.key, required this.series});

  @override
  State<SeriesDetailScreen> createState() => _SeriesDetailScreenState();
}

class _SeriesDetailScreenState extends State<SeriesDetailScreen> {
  SeriesInfo? info;
  String? error;
  int? season;
  String? trailer;
  bool sound = AppState.I.trailerSound;
  Timer? _trailerTimer;

  Future<void> _startTrailer(SeriesInfo i) async {
    if (!trailersWanted) return;
    final started = DateTime.now();
    final tmdb = Tmdb.available ? await Segments.tmdbFor(widget.series, infoTmdb: i.tmdb) : null;
    final id = await seriesTrailer(tmdb ?? 0, i.trailer);
    if (id == null || !mounted) return;
    final wait = const Duration(seconds: 3) - DateTime.now().difference(started);
    _trailerTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) setState(() => trailer = id);
    });
  }

  // Navigation télécommande : ↓ depuis les boutons = saison en cours, ↑ depuis les saisons = « Ma liste »
  final _favNode = FocusNode(debugLabel: 'ma-liste');
  final _playNode = FocusNode(debugLabel: 'lecture');
  final Map<int, FocusNode> _seasonNodes = {};
  FocusNode _seasonNode(int n) => _seasonNodes.putIfAbsent(n, () => FocusNode(debugLabel: 'saison-$n'));

  @override
  void initState() {
    super.initState();
    // Les épisodes actuels sont « vus » : le badge « Nouvel épisode » disparaît
    AppState.I.markSeriesSeen(widget.series);
    _load();
  }

  Future<void> _downloadSeason(Series s, List<Episode> l) async {
    final todo = [for (final e in l) if (Downloads.I.of('ep:${e.id}') == null) e];
    if (todo.length > 1) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: C.sheet,
          title: Text('Télécharger ${todo.length} épisodes ?'),
          content: const Text('Ils se téléchargent un par un. Compte souvent plusieurs centaines de Mo par épisode.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Télécharger')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    startDownload(context, [for (final e in todo) (Launcher.episodeItem(s, e), e.extension)]);
  }

  @override
  void dispose() {
    _trailerTimer?.cancel();
    _favNode.dispose();
    _playNode.dispose();
    for (final n in _seasonNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  bool _isDown(KeyEvent e) => e is KeyDownEvent || e is KeyRepeatEvent;

  KeyEventResult _onActionsKey(FocusNode n, KeyEvent e, List<int> seasons) {
    // Deux rangées de boutons : ↓ passe d'abord à la deuxième
    final now = FocusManager.instance.primaryFocus?.rect;
    if (now != null && n.traversalDescendants.any((x) => x.rect.center.dy > now.bottom)) return KeyEventResult.ignored;
    if (!_isDown(e) || e.logicalKey != LogicalKeyboardKey.arrowDown || seasons.length < 2) return KeyEventResult.ignored;
    _seasonNode(seasons.length > _maxTabs ? -1 : (season ?? seasons.first)).requestFocus();
    return KeyEventResult.handled;
  }

  /// Au-delà, un seul bouton « Saison X ▾ » qui ouvre la liste (20 onglets, c'est illisible).
  static const _maxTabs = 6;

  Future<void> _pickSeason(List<int> seasons) async {
    final i = info;
    if (i == null) return;
    final pick = await pickFromList(
      context,
      title: 'Saisons',
      items: [for (final n in seasons) MapEntry('$n', n == 0 ? 'Bonus' : 'Saison $n')],
      selected: '$season',
      counts: {for (final n in seasons) '$n': i.seasons[n]?.length ?? 0},
    );
    if (pick != null && mounted) {
      setState(() => season = int.tryParse(pick));
      _seasonNode(-1).requestFocus();
    }
  }

  KeyEventResult _onUpToTop(FocusNode _, KeyEvent e, List<int> seasons) {
    if (!_isDown(e) || e.logicalKey != LogicalKeyboardKey.arrowUp) return KeyEventResult.ignored;
    if (seasons.length > 1 && !_seasonNodes.values.any((n) => n.hasFocus)) {
      _seasonNode(seasons.length > _maxTabs ? -1 : (season ?? seasons.first)).requestFocus();
    } else {
      (_playNode.context == null ? _favNode : _playNode).requestFocus();
    }
    return KeyEventResult.handled;
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final i = await AppState.I.api!.seriesInfo(widget.series.id);
      if (!mounted) return;
      setState(() {
        info = i;
        final next = _nextToWatch(i);
        season = next?.season ?? (i.seasons.keys.isEmpty ? null : (i.seasons.keys.toList()..sort()).first);
        // Série sans épisode : pas de bouton « Lecture », la sélection va sur « Ma liste »
        if (Launcher.flatEpisodes(i).isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _favNode.requestFocus() : null);
      });
      _startTrailer(i);
    } catch (e) {
      if (mounted) setState(() => error = sansSecrets(e.toString()));
    }
  }

  /// Épisode à reprendre (ou le suivant si le dernier vu est terminé).
  Episode? _nextToWatch(SeriesInfo i) {
    final all = Launcher.flatEpisodes(i);
    Episode? best;
    int bestAt = 0;
    for (final e in all) {
      final p = AppState.I.progressFor('ep:${e.id}');
      if (p == null) continue;
      final at = asInt(p['at']);
      if (at > bestAt) {
        bestAt = at;
        best = e;
      }
    }
    if (best == null) return null;
    if (AppState.I.isWatched('ep:${best.id}')) {
      final idx = all.indexWhere((e) => e.id == best!.id);
      if (idx >= 0 && idx < all.length - 1) return all[idx + 1];
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.series;
    final i = info;
    final key = 'series:${s.id}';
    final wide = isWide(context);

    return Scaffold(
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final st = AppState.I;
          final fav = st.isFav(key);
          final next = i == null ? null : _nextToWatch(i);
          final firstEp = i == null ? null : Launcher.flatEpisodes(i).firstOrNull;
          final target = next ?? firstEp;
          final started = next != null && !st.isWatched('ep:${next.id}');
          final seasons = i == null ? <int>[] : (i.seasons.keys.toList()..sort());
          final episodes = (i != null && season != null) ? (i.seasons[season] ?? <Episode>[]) : <Episode>[];
          final inProgress = st.progress.values.any((v) => v['seriesId'] == s.id && v['done'] != true);

          final title = shortTitle(s.name);
          final main = i == null || target == null
              ? null
              : _mainButton(
                  context,
                  '${started ? 'Reprendre' : 'Lecture'}  S${target.season} É${target.number}',
                  () => Launcher.playEpisode(context, s, i, target),
                  node: _playNode,
                );
          final about = [
                        if ((i?.plot.isNotEmpty ?? false) || s.plot.isNotEmpty)
                          Text(
                            (i?.plot.isNotEmpty ?? false) ? i!.plot : s.plot,
                            maxLines: wide ? 3 : 6,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, height: 1.45),
                          ),
                        if ((i?.cast ?? '').isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text('Avec : ${i!.cast}',
                              maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted)),
                        ],
          ];
          return Stack(
            children: [
              _Ambient(image: (i?.backdrop.isNotEmpty ?? false) ? i!.backdrop : (s.backdrop.isNotEmpty ? s.backdrop : s.poster)),
              CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: _Header(
                      trailer: trailer == null ? null : TrailerBackdrop(videoId: trailer!, sound: sound),
                      image: (i?.backdrop.isNotEmpty ?? false) ? i!.backdrop : s.backdrop,
                      poster: s.poster,
                      title: s.name,
                      children: [
                        Text(title,
                            maxLines: wide ? 2 : 4,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: wide ? (title.length > 40 ? 34 : 46) : (title.length > 40 ? 21 : 26),
                                fontWeight: FontWeight.w900,
                                height: 1.1,
                                letterSpacing: -0.5)),
                        const SizedBox(height: 8),
                        _metaLine([
                          yearOf(s.year.isNotEmpty ? s.year : (i?.releaseDate ?? '')),
                          if (seasons.isNotEmpty) '${seasons.length} saison${seasons.length > 1 ? 's' : ''}',
                          if (wide) (i?.genre.isNotEmpty ?? false) ? i!.genre : s.genre,
                          if (s.rating > 0) '★ ${s.rating.toStringAsFixed(1)}',
                        ]),
                        if (!wide && ((i?.genre.isNotEmpty ?? false) ? i!.genre : s.genre).isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text((i?.genre.isNotEmpty ?? false) ? i!.genre : s.genre,
                              style: TextStyle(color: C.muted, fontSize: 13)),
                        ],
                        if (wide) ...[const SizedBox(height: 12), ...about],
                        const SizedBox(height: 16),
                        if (!wide && main != null) main,
                        const SizedBox(height: 10),
                        Focus(
                          canRequestFocus: false,
                          skipTraversal: true,
                          onKeyEvent: (n, e) => _onActionsKey(n, e, seasons),
                          child: _Actions(
                            main: main,
                            children: [
                              _ActionIcon(
                                focusNode: _favNode,
                                icon: fav ? Icons.check_rounded : Icons.add_rounded,
                                active: fav,
                                label: 'Ma liste',
                                onTap: () => st.toggleFav(key),
                              ),
                              if (i != null && RecapScreen.seenOf(i).isNotEmpty)
                                _ActionIcon(
                                  icon: Icons.history_edu_rounded,
                                  label: 'Où j’en étais ?',
                                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecapScreen(series: s, info: i))),
                                ),
                              if (Downloads.supported && episodes.isNotEmpty)
                                _ActionIcon(icon: Icons.download_rounded, label: 'Télécharger la saison', onTap: () => _downloadSeason(s, episodes)),
                              _tasteButton(context, key, s.name),
                              _listsButton(context, key, s.name),
                              if (trailersSupported && ((i?.trailer ?? '').isNotEmpty || Tmdb.available))
                                _ActionIcon(
                                  icon: Icons.smart_display_rounded,
                                  label: 'Bande-annonce',
                                  onFocus: () => prefetchTrailer('series:${s.id}', () async {
                                    final tmdb = Tmdb.available ? await Segments.tmdbFor(s, infoTmdb: i?.tmdb ?? 0) : null;
                                    return seriesTrailer(tmdb ?? 0, i?.trailer ?? '');
                                  }),
                                  onTap: () => openTrailer(context, 'series:${s.id}', s.name, () async {
                                    if (trailer != null) return trailer;
                                    final tmdb = Tmdb.available ? await Segments.tmdbFor(s, infoTmdb: i?.tmdb ?? 0) : null;
                                    return seriesTrailer(tmdb ?? 0, i?.trailer ?? '');
                                  }, (t) => showToast(context, t, icon: Icons.smart_display_rounded)),
                                ),
                              if (trailer != null)
                                _ActionIcon(
                                  icon: sound ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                                  label: sound ? 'Couper le son' : 'Son',
                                  onTap: () => setState(() => sound = !sound),
                                ),
                              if (inProgress)
                                _ActionIcon(
                                  icon: Icons.remove_circle_outline_rounded,
                                  label: 'Retirer de Continuer',
                                  onTap: () => st.removeFromContinue('', {'seriesId': s.id}),
                                ),
                            ],
                          ),
                        ),
                        if (!wide) ...[const SizedBox(height: 12), ...about],
                      ],
                    ),
                  ),
                  if (i == null && error == null)
                    const SliverToBoxAdapter(
                      child: Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
                    ),
                  if (error != null)
                    SliverToBoxAdapter(
                      child: Column(
                        children: [
                          EmptyState(Icons.error_outline, error!),
                          PillButton(label: 'Réessayer', autofocus: true, onTap: _load),
                        ],
                      ),
                    ),
                  // Épisodes + onglets de saisons, alignés sur la liste (comme Netflix / Apple TV)
                  if (seasons.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(wide ? 40 : 16, wide ? 26 : 16, wide ? 40 : 16, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text('Épisodes',
                                    style: TextStyle(
                                        fontSize: wide ? 22 : 19, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                                const SizedBox(width: 10),
                                Text(
                                    seasons.length > 1
                                        ? '${episodes.length} épisode${episodes.length > 1 ? 's' : ''}'
                                        : '${season == 0 ? 'Bonus' : 'Saison $season'} · ${episodes.length} épisode${episodes.length > 1 ? 's' : ''}',
                                    style: TextStyle(color: C.muted, fontSize: 13)),
                              ],
                            ),
                            if (seasons.length > _maxTabs) ...[
                              const SizedBox(height: 12),
                              Focus(
                                canRequestFocus: false,
                                skipTraversal: true,
                                onKeyEvent: (n, e) => _onUpToTop(n, e, seasons),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Focusable(
                                    focusNode: _seasonNode(-1),
                                    radius: 22,
                                    focusScale: 1.05,
                                    onTap: () => _pickSeason(seasons),
                                    child: Container(
                                      height: 44,
                                      padding: const EdgeInsets.fromLTRB(18, 0, 12, 0),
                                      color: Colors.white,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(season == 0 ? 'Bonus' : 'Saison $season',
                                              style: const TextStyle(
                                                  color: Colors.black, shadows: [], fontWeight: FontWeight.w800, fontSize: 14.5)),
                                          const SizedBox(width: 4),
                                          const Icon(Icons.expand_more_rounded, color: Colors.black, size: 22),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ] else if (seasons.length > 1) ...[
                              const SizedBox(height: 12),
                              SizedBox(
                                height: 44,
                                child: Focus(
                                  canRequestFocus: false,
                                  skipTraversal: true,
                                  onKeyEvent: (n, e) => _onUpToTop(n, e, seasons),
                                  child: ListView(
                                    scrollDirection: Axis.horizontal,
                                    clipBehavior: Clip.none,
                                    children: [
                                      for (final n in seasons)
                                        Padding(
                                          padding: const EdgeInsets.only(right: 8),
                                          child: _SeasonTab(
                                            label: n == 0 ? 'Bonus' : 'Saison $n',
                                            selected: n == season,
                                            focusNode: _seasonNode(n),
                                            onSelect: () {
                                              if (season != n) setState(() => season = n);
                                            },
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(wide ? 40 : 12, 6, wide ? 40 : 12, 40),
                    sliver: SliverList.builder(
                      itemCount: episodes.length,
                      itemBuilder: (_, k) {
                        final row = _EpisodeRow(
                          episode: episodes[k],
                          fallbackImage: s.backdrop.isNotEmpty ? s.backdrop : s.poster,
                          download: Downloads.supported ? Launcher.episodeItem(s, episodes[k]) : null,
                          onTap: () => Launcher.playEpisode(context, s, i!, episodes[k]),
                          onMenu: () => Menus.episode(context, s, i!, episodes[k]),
                        );
                        if (k > 0) return row;
                        // ↑ depuis le premier épisode : retour direct sur la saison choisie
                        return Focus(
                          canRequestFocus: false,
                          skipTraversal: true,
                          onKeyEvent: (n, e) => _onUpToTop(n, e, seasons),
                          child: row,
                        );
                      },
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 30),
                      child: Column(children: [
                        if (i != null) CastRail(key: ValueKey('cast-s${s.id}'), series: s, tmdb: s.tmdb > 0 ? s.tmdb : i.tmdb),
                        SimilarRail(key: ValueKey('sim-s${s.id}-${i?.tmdb ?? 0}'), series: s, tmdb: s.tmdb > 0 ? s.tmdb : (i?.tmdb ?? 0)),
                      ]),
                    ),
                  ),
                ],
              ),
              const _BackButton(),
            ],
          );
        },
      ),
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  final Episode episode;
  final String fallbackImage;
  final VoidCallback onTap;
  final VoidCallback onMenu;
  final PlayItem? download;

  const _EpisodeRow({this.download, required this.episode, required this.fallbackImage, required this.onTap, required this.onMenu});

  @override
  Widget build(BuildContext context) {
    final e = episode;
    final p = AppState.I.progressFor('ep:${e.id}');
    final done = p != null && p['done'] == true;
    final pos = p == null ? 0 : asInt(p['pos']);
    final dur = p == null ? 0 : asInt(p['dur']);
    final wide = isWide(context);
    final raw = e.title.isEmpty ? 'Épisode ${e.number}' : e.title;
    final title = raw.replaceAll(RegExp(r'^.*?S\d+\s*E\d+\s*[-–:]?\s*', caseSensitive: false), '').trim();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Focusable(
        onTap: onTap,
        onLongPress: onMenu,
        focusScale: 1.02,
        child: Container(
          color: Colors.white.withValues(alpha: 0.05),
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: wide ? 210 : 128,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        NetImage(e.image.isNotEmpty ? e.image : fallbackImage, label: title, cacheWidth: 440),
                        const Center(child: Icon(Icons.play_circle_outline_rounded, size: 32, color: Colors.white70)),
                        if (!done && pos > 0 && dur > 0)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: LinearProgressIndicator(
                              value: pos / dur,
                              minHeight: 4,
                              color: C.progress,
                              backgroundColor: Colors.black54,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('${e.number}. ${title.isEmpty ? 'Épisode ${e.number}' : title}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        if (done) Icon(Icons.check_circle_rounded, color: C.accent2, size: 18),
                        if (download != null)
                          ListenableBuilder(
                            listenable: Downloads.I,
                            builder: (context, _) {
                              final x = Downloads.I.of(download!.key);
                              return Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: IconButton(
                                  tooltip: dlLabel(x, none: 'Télécharger l’épisode'),
                                  constraints: const BoxConstraints.tightFor(width: 44, height: 36),
                                  padding: EdgeInsets.zero,
                                  onPressed: () => x == null ? startDownload(context, [(download!, e.extension)]) : downloadMenu(context, x),
                                  icon: DlMark(x),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                    if (e.durationSecs > 0)
                      Text('${(e.durationSecs / 60).round()} min', style: TextStyle(color: C.muted, fontSize: 12)),
                    if (e.plot.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(e.plot,
                          maxLines: wide ? 3 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: C.muted, fontSize: 13)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Onglet de saison : blanc quand c'est la saison affichée ; à la télécommande, la saison change dès qu'on passe dessus.
class _SeasonTab extends StatelessWidget {
  final String label;
  final bool selected;
  final FocusNode focusNode;
  final VoidCallback onSelect;
  const _SeasonTab({required this.label, required this.selected, required this.focusNode, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Focusable(
      focusNode: focusNode,
      radius: 22,
      focusScale: 1.06,
      scrollAlignment: 0.3,
      onTap: onSelect,
      onFocus: (f) {
        if (f && FocusManager.instance.highlightMode == FocusHighlightMode.traditional) onSelect();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        color: selected ? Colors.white : Colors.white.withValues(alpha: 0.08),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : Colors.white70,
            shadows: selected ? const [] : null,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            fontSize: 14.5,
          ),
        ),
      ),
    );
  }
}

/// Grande image fondue à gauche et en bas dans le fond : simples dégradés posés dessus, limités à l'image.
class BlendedImage extends StatelessWidget {
  final String image, title;

  /// Où le dégradé de gauche finit.
  final double side;
  const BlendedImage({super.key, required this.image, required this.title, this.side = 0.5});

  static const _ease = [(0.0, 1.0), (0.1, 0.97), (0.25, 0.86), (0.5, 0.5), (0.75, 0.15), (1.0, 0.0)];

  @override
  Widget build(BuildContext context) {
    final clear = C.bg.withAlpha(0);
    return Stack(
      fit: StackFit.expand,
      children: [
        NetImage(image, label: title, cacheWidth: 1280, alignment: Alignment.topCenter, quiet: true),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              // Départ tout en douceur : un dégradé droit laissait une ligne verticale au bord des images claires
              colors: [for (final a in _ease) C.bg.withValues(alpha: a.$2)],
              stops: [for (final a in _ease) a.$1 * side],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [clear, clear, C.bg],
              stops: const [0, 0.48, 1],
            ),
          ),
        ),
      ],
    );
  }
}

/// « Dans le même genre » : titres proches (recommandations TMDB retrouvées sur ton serveur),
/// complétés par les mieux notés de la même catégorie.
class SimilarRail extends StatefulWidget {
  final Movie? movie;
  final Series? series;
  final int tmdb;
  const SimilarRail({super.key, this.movie, this.series, this.tmdb = 0});

  @override
  State<SimilarRail> createState() => _SimilarRailState();
}

class _SimilarRailState extends State<SimilarRail> {
  List<Movie> movies = [];
  List<Series> series = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = AppState.I;
    final m = widget.movie, x = widget.series;
    if (Tmdb.available && widget.tmdb > 0) {
      await TitleIndex.ensure();
      final rel = await Tmdb.related(m != null ? 'movie' : 'tv', widget.tmdb);
      for (final it in rel) {
        if (m != null) {
          final f = TitleIndex.movie(it);
          if (f != null && f.id != m.id && !movies.any((e) => e.id == f.id)) movies.add(f);
        } else {
          final f = TitleIndex.series(it);
          if (f != null && f.id != x!.id && !series.any((e) => e.id == f.id)) series.add(f);
        }
      }
    }
    // Complément : la même catégorie, les mieux notés d'abord
    if (m != null && movies.length < 12) {
      movies.addAll(topBy(s.movies.where((e) => e.categoryId == m.categoryId && e.id != m.id && !movies.contains(e)).toList(), 20 - movies.length, (e) => e.rating));
    }
    if (x != null && series.length < 12) {
      series.addAll(topBy(s.series.where((e) => e.categoryId == x.categoryId && e.id != x.id && !series.contains(e)).toList(), 20 - series.length, (e) => e.rating));
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pw = posterWidth(context) * 0.9;
    final h = pw * 1.5 + (Look.cur.showTitles ? 60 : 14);
    final isMovie = widget.movie != null;
    final n = isMovie ? movies.length : series.length;
    return Rail(
      title: 'Dans le même genre',
      count: n,
      itemWidth: pw,
      height: h,
      builder: (_, k) {
        if (isMovie) {
          final f = movies[k];
          return PosterCard(
            width: pw,
            title: f.name,
            image: f.poster,
            sub: posterNote(f.year, f.rating),
            onTap: () => Menus.openMovie(context, f),
            onLongPress: () => Menus.movie(context, f),
          );
        }
        final f = series[k];
        return PosterCard(
          width: pw,
          title: f.name,
          image: f.poster,
          sub: posterNote(f.year, f.rating),
          onTap: () => Menus.openSeries(context, f),
          onLongPress: () => Menus.series(context, f),
        );
      },
    );
  }
}
