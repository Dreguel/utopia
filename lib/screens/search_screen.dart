import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/my_videos.dart';
import 'my_videos_screen.dart';
import '../core/app_state.dart';
import '../core/event_show.dart';
import '../core/look.dart';
import '../core/badges.dart';
import '../core/launcher.dart';
import '../core/models.dart';
import '../core/shelves.dart';
import '../core/native.dart';
import '../core/theme.dart';
import 'event_screen.dart';
import '../widgets/common.dart';
import '../widgets/tv_tile.dart';
import '../widgets/tv_text_field.dart';

List<List<String>> _normAll(List<List<String>> lists) => [for (final l in lists) [for (final n in l) fold(n)]];

/// Noms « normalisés » (sans accents, minuscules) calculés une fois par catalogue, en arrière-plan.
class _SearchIndex {
  static int version = -1;
  static List<String> ch = [], mv = [], sr = [];
  static Future<void>? _building;

  static Future<void> ensure() {
    final s = AppState.I;
    if (version == s.catalogVersion) return Future.value();
    final pending = _building;
    if (pending != null) return pending;
    final f = () async {
      final v = s.catalogVersion;
      final lists = [
        [for (final c in s.channels) c.name],
        [for (final m in s.movies) m.name],
        [for (final x in s.series) x.name],
      ];
      final total = lists[0].length + lists[1].length + lists[2].length;
      final out = total < 3000 ? _normAll(lists) : await compute(_normAll, lists);
      ch = out[0];
      mv = out[1];
      sr = out[2];
      version = v;
    }();
    _building = f;
    f.whenComplete(() {
      if (identical(_building, f)) _building = null;
    });
    return f;
  }
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static final _tag = RegExp(r'^\s*(\|[^|]{1,8}\||\[[^\]]{1,10}\]|[a-z0-9]{2,5}\s*[-:|])\s*');
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<LiveChannel> ch = [];
  List<Movie> mv = [];
  List<Series> sr = [];
  List<MyVideo> mine = [];
  String query = '';
  bool _mic = false; // le micro arrive après le champ : en ouvrant la recherche, la sélection va sur le champ

  @override
  void initState() {
    super.initState();
    if (Native.canListen && Native.isTv) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _mic = true) : null);
    }
    _SearchIndex.ensure(); // prépare l'index pendant que tu tapes
    MyVideos.I.init();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  bool _event = false; // la série maison correspond

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _run(v));
    setState(() {}); // bouton effacer
  }

  void _submit(String v) {
    _run(v);
    AppState.I.addSearch(v);
  }

  Future<void> _speak() async {
    final t = await Native.listen();
    if (!mounted || t.isEmpty) return;
    _useHistory(t);
    AppState.I.addSearch(t);
  }

  void _useHistory(String q) {
    _ctrl.text = q;
    _ctrl.selection = TextSelection.collapsed(offset: q.length);
    _run(q);
    // Téléphone : ferme le clavier. TV : la sélection passera au premier résultat
    if (!isWide(context)) FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> _run(String v) async {
    final q = fold(v.trim());
    final s = AppState.I;
    if (q.length < 2) {
      setState(() {
        query = '';
        ch = [];
        mv = [];
        sr = [];
        mine = [];
      });
      return;
    }
    await _SearchIndex.ensure();
    if (!mounted || fold(_ctrl.text.trim()) != q && _ctrl.text.isNotEmpty) return; // une frappe plus récente arrive
    final words = q.split(RegExp(r'\s+'));
    List<T> find<T>(List<T> items, List<String> names, int max) {
      final out = <T>[];
      final n = names.length == items.length ? names : [for (final _ in items) ''];
      final score = <T, int>{};
      for (var i = 0; i < items.length && out.length < 600; i++) {
        final name = n[i];
        if (!words.every(name.contains)) continue;
        out.add(items[i]);
        // Le titre cherché d'abord (« Avatar »), puis ceux qui commencent par lui, puis les autres
        final t = name.replaceFirst(_tag, '');
        score[items[i]] = t == q || t.startsWith('$q (') || t.startsWith('$q [') ? 3 : t.startsWith(q) ? 2 : name.contains(' $q') ? 1 : 0;
      }
      return topBy(out, max, (x) => score[x]!);
    }

    setState(() {
      query = q;
      // Une seule fois chaque chaîne, quelles que soient ses qualités
      ch = [for (final g in LiveShelves.groupsOf(find(s.channels, _SearchIndex.ch, 40))) g.main];
      mv = find(s.movies, _SearchIndex.mv, 60);
      sr = find(s.series, _SearchIndex.sr, 60);
      _event = EventShow.I.out && words.isNotEmpty && words.every('${fold(EventShow.I.title)} utopia'.contains);
      // Tes films à toi (Google Drive) : titre trouvé et nom du fichier
      mine = [
        for (final v in MyVideos.I.list)
          if (words.every('${fold(v.shownTitle)} ${fold(v.fileName)}'.contains)) v,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final pw = posterWidth(context);
    final posterH = pw * 1.5 + (Look.cur.showTitles ? 64 : 30);
    final wide = isWide(context);
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(pageSide(context), wide ? 10 : 12, pageSide(context), 8),
            // Recherche qui s'ouvre : la barre part d'une pastille loupe et s'étire à l'ouverture.
            child: Row(children: [
              Expanded(child: LayoutBuilder(
              builder: (context, box) => TweenAnimationBuilder<double>(
                tween: Tween(begin: Look.cur.animations ? 0 : 1, end: 1),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutBack,
                builder: (context, t, child) => Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: (56 + (box.maxWidth - 56) * t).clamp(56.0, box.maxWidth),
                    child: child,
                  ),
                ),
                child: TvTextField(
              child: TextField(
              keyboardType: tvKeyboardType(),
              controller: _ctrl,
              autofocus: !wide,
              onChanged: _onChanged,
              onSubmitted: _submit,
              textInputAction: TextInputAction.search,
              onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
              style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(
                hintText: 'Chaîne, film, série…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _ctrl.text.isEmpty
                    ? (Native.canListen && !Native.isTv ? IconButton(tooltip: 'Parler', icon: const Icon(Icons.mic_rounded), onPressed: _speak) : null)
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _ctrl.clear();
                          _run('');
                        },
                      ),
              )),
            ),
              ),
            )),
              if (_mic)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Focusable(
                    onTap: _speak,
                    radius: 28,
                    child: Container(width: 56, height: 56, color: C.surface2, child: const Icon(Icons.mic_rounded, semanticLabel: 'Parler')),
                  ),
                ),
            ]),
          ),
          Expanded(
            child: query.isEmpty
                ? _History(onPick: _useHistory)
                : (ch.isEmpty && mv.isEmpty && sr.isEmpty && mine.isEmpty && !_event)
                    ? const EmptyState(Icons.search_off_rounded, 'Aucun résultat.')
                    : ListView(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        children: [
                          Rail(
                            title: 'Chaînes (${ch.length})',
                            count: ch.length,
                            itemWidth: 190,
                            height: tileHeight(context, 190) + 16,
                            builder: (_, i) => SizedBox(
                              width: 190,
                              child: ChannelTile(
                                autofocus: wide && i == 0,
                                channel: ch[i],
                                name: LiveShelves.cleanName(ch[i].name),
                                variants: LiveShelves.groupOf(ch[i]).all,
                                onVariant: (c) => Launcher.playChannels(context, [...ch]..[i] = c, i),
                                fav: LiveShelves.groupOf(ch[i]).all.any((c) => AppState.I.isFav('live:${c.id}')),
                                onTap: () {
                                  AppState.I.addSearch(_ctrl.text);
                                  Launcher.playChannels(context, ch, i);
                                },
                                onLongPress: () => Menus.channel(context, ch, i),
                              ),
                            ),
                          ),
                          Rail(
                            title: 'Films (${mine.length + mv.length})',
                            count: mine.length + mv.length,
                            itemWidth: pw,
                            height: posterH,
                            builder: (_, k) {
                              if (k < mine.length) {
                                final v = mine[k];
                                return PosterCard(
                                  width: pw,
                                  autofocus: wide && k == 0 && ch.isEmpty,
                                  title: v.shownTitle,
                                  image: v.poster,
                                  progress: myVideoProgress(v),
                                  onTap: () {
                                    AppState.I.addSearch(_ctrl.text);
                                    playMyVideo(context, v);
                                  },
                                  onLongPress: () => myVideoMenu(context, v),
                                );
                              }
                              final i = k - mine.length;
                              return PosterCard(
                              width: pw,
                              autofocus: wide && k == 0 && ch.isEmpty,
                              title: mv[i].name,
                              image: mv[i].poster,
                              sub: posterNote(mv[i].year, mv[i].rating),
                              tag: movieTag(mv[i]),
                              onTap: () {
                                AppState.I.addSearch(_ctrl.text);
                                Menus.openMovie(context, mv[i]);
                              },
                              onLongPress: () => Menus.movie(context, mv[i]),
                            );
                            },
                          ),
                          Rail(
                            title: 'Séries (${sr.length + (_event ? 1 : 0)})',
                            count: sr.length + (_event ? 1 : 0),
                            itemWidth: pw,
                            height: posterH,
                            builder: (_, k) {
                              if (_event && k == 0) {
                                final x = EventShow.I;
                                return PosterCard(width: pw, autofocus: wide && ch.isEmpty && mv.isEmpty && mine.isEmpty, title: x.title, image: x.poster, sub: '${x.episodes.length} épisodes', onTap: () => EventScreen.open(context));
                              }
                              final i = _event ? k - 1 : k;
                              return PosterCard(
                              width: pw,
                              autofocus: wide && k == 0 && ch.isEmpty && mv.isEmpty && mine.isEmpty,
                              title: sr[i].name,
                              image: sr[i].poster,
                              sub: posterNote(sr[i].year, sr[i].rating),
                              tag: seriesTag(sr[i]),
                              onTap: () {
                                AppState.I.addSearch(_ctrl.text);
                                Menus.openSeries(context, sr[i]);
                              },
                              onLongPress: () => Menus.series(context, sr[i]),
                            );
                            },
                          ),
                          const SizedBox(height: 40),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}

class _History extends StatelessWidget {
  final ValueChanged<String> onPick;
  const _History({required this.onPick});

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: AppState.I, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final h = AppState.I.searchHistory;
    if (h.isEmpty) return const EmptyState(Icons.search_rounded, 'Cherche une chaîne, un film ou une série.');
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Recherches récentes', style: TextStyle(fontWeight: FontWeight.w700, color: C.muted)),
            ),
            TextButton(onPressed: AppState.I.clearSearchHistory, child: const Text('Effacer')),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final q in h)
              Focusable(
                radius: 18,
                focusScale: 1.04,
                onTap: () => onPick(q),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  color: C.surface2,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.history_rounded, size: 16, color: C.muted),
                      const SizedBox(width: 6),
                      Flexible(child: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
