import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_state.dart';
import '../core/errors.dart';
import '../core/genre_tags.dart';
import '../core/launcher.dart';
import '../core/models.dart';
import '../core/reco.dart';
import '../core/room.dart';
import '../core/shelf.dart';
import '../core/theme.dart';
import '../core/tmdb.dart';
import '../widgets/common.dart';
import '../widgets/list_menu.dart';

/// Une carte de la partie : le titre, et de quoi le retrouver sur l'abonnement de l'autre.
class MatchCard {
  final String key, title, year, image;
  final double rating;
  const MatchCard(this.key, this.title, this.year, this.image, this.rating);
  Map<String, dynamic> toJson() => {'k': key, 't': title, 'y': year, 'i': image, 'r': rating};
  factory MatchCard.fromJson(Map j) => MatchCard(asStr(j['k']), asStr(j['t']), asStr(j['y']), asStr(j['i']), (j['r'] as num?)?.toDouble() ?? 0);

  Object? get local {
    final s = AppState.I, id = int.tryParse(key.substring(key.indexOf(':') + 1)) ?? 0;
    final o = key.startsWith('movie:') ? s.movieById[id] : s.seriesById[id];
    // Autre abonnement : le même numéro peut désigner autre chose, seul le nom compte
    if (o != null && showTitle(o is Movie ? o.name : (o as Series).name) == title) return o;
    final it = TmdbItem(0, title, '', year);
    return key.startsWith('movie:') ? TitleIndex.movie(it) : TitleIndex.series(it);
  }
}

/// Les règles, sans écran : chacun vote, un titre aimé par tous est un match.
class MatchGame {
  final List<MatchCard> deck;
  final Map<String, Map<String, bool>> votes; // appareil -> carte -> aimé
  const MatchGame(this.deck, this.votes);

  factory MatchGame.fromJson(Map j) => MatchGame(
        [for (final c in j['deck'] is List ? j['deck'] as List : const []) MatchCard.fromJson(c as Map)],
        {
          for (final e in (j['votes'] is Map ? j['votes'] as Map : const {}).entries)
            '${e.key}': {for (final v in (e.value as Map).entries) '${v.key}': v.value == true}
        },
      );
  Map<String, dynamic> toJson() => {'deck': [for (final c in deck) c.toJson()], 'votes': votes};

  int get players => votes.length;

  List<MatchCard> get matches => players < 2 ? const [] : [for (final c in deck) if (votes.values.every((v) => v[c.key] == true)) c];

  /// Réunit deux versions : personne ne vote à la place d'un autre.
  MatchGame merge(MatchGame o) => MatchGame(deck, {
        for (final d in {...votes.keys, ...o.votes.keys}) d: {...?o.votes[d], ...?votes[d]}
      });
}

/// « On regarde quoi ? » : deux téléphones (ou plus), les mêmes affiches, et on trouve ce qui plaît à tous.
class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key});
  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> with SingleTickerProviderStateMixin {
  bool movies = true;
  String genre = '', code = '', wait = '', me = '';
  Room? _room;
  int _rev = 0, at = 0;
  MatchGame game = const MatchGame([], {});
  final _shown = <String>{};
  MatchCard? hit;
  Timer? _poll;
  bool _sending = false, _dirty = false;
  final _keys = FocusNode(debugLabel: 'cartes', skipTraversal: true), _launch = FocusNode(debugLabel: 'lancer');

  Offset _drag = Offset.zero;
  late final _fly = AnimationController(vsync: this, duration: const Duration(milliseconds: 230));
  Offset _from = Offset.zero, _to = Offset.zero;

  @override
  void dispose() {
    _poll?.cancel();
    _fly.dispose();
    _keys.dispose();
    _launch.dispose();
    super.dispose();
  }

  Future<void> _id() async {
    final p = await SharedPreferences.getInstance();
    me = p.getString('sync.device') ?? '';
    if (me.isEmpty) await p.setString('sync.device', me = Room.newCode(8));
  }

  Future<List<MatchCard>> _deal() async {
    final s = AppState.I, out = <MatchCard>[], seen = <String>{}, rnd = math.Random();
    void add(Object o) {
      final k = Reco.keyOf(o), t = showTitle(o is Movie ? o.name : (o as Series).name);
      if (!seen.add(t) || s.taste(k) < 0 || s.isWatched(k)) return;
      final img = o is Movie ? o.poster : (o as Series).poster;
      out.add(MatchCard(k, t, o is Movie ? yearOf(o.name) : yearOf((o as Series).year), img, o is Movie ? o.rating : (o as Series).rating));
    }

    final sift = Sift(genre: genre);
    if (Tmdb.available) {
      await TitleIndex.ensure();
      final l = [...await Tmdb.discover(movies ? 'movie' : 'tv', {...sift.tmdb(movie: movies), 'vote_average.gte': '6.2', 'vote_count.gte': '300'}, pages: 10)]..shuffle(rnd);
      for (final (i, it) in l.indexed) {
        await TitleIndex.breathe(i);
        final Object? o = movies ? TitleIndex.movie(it, strict: true) : TitleIndex.series(it, strict: true);
        if (o != null) add(o);
        if (out.length >= 40) break;
      }
    }
    if (out.length < 15) {
      final List<Object> all = movies ? await sift.movies(s.movies) : await sift.series(s.series);
      final good = all.where((o) => (o is Movie ? o.rating : (o as Series).rating) >= 6).toList()..shuffle(rnd);
      for (final o in good.take(60)) {
        add(o);
        if (out.length >= 40) break;
      }
    }
    return out;
  }

  Future<void> _create() async {
    setState(() => wait = 'Je prépare les cartes…');
    try {
      await _id();
      final deck = await _deal();
      if (deck.length < 5) throw const FormatException('peu de titres');
      final c = Room.newCode(5), room = await Room.open(c, 'partie', short: true);
      final (ok, rev, _) = await room.write(0, MatchGame(deck, {me: {}}).toJson());
      if (!ok) throw StateError('code déjà pris');
      _begin(c, room, rev, MatchGame(deck, {me: {}}));
    } on FormatException {
      if (mounted) _say('Pas assez de titres dans ce genre');
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'on regarde quoi');
      if (mounted) _say('Pas de réponse, réessaie');
    }
  }

  Future<void> _join() async {
    final t = await askText(context, title: 'Le code de la partie', helper: '5 lettres et chiffres, affichés sur l’autre appareil', max: 8);
    if (t == null || !mounted) return;
    setState(() => wait = 'J’arrive…');
    try {
      await _id();
      final c = Room.clean(t), room = await Room.open(c, 'partie', short: true);
      final (rev, data) = await room.read();
      if (data is! Map) return _say('Aucune partie avec ce code');
      await TitleIndex.ensure();
      final g = MatchGame.fromJson(data);
      _begin(c, room, rev, MatchGame(g.deck, {...g.votes, me: g.votes[me] ?? {}}));
      _dirty = true;
      _send();
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'on regarde quoi');
      if (mounted) _say('Pas de réponse, réessaie');
    }
  }

  void _say(String t) {
    setState(() => wait = '');
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted && isWide(context) ? _launch.requestFocus() : null);
    showToast(context, t, icon: Icons.info_outline_rounded);
  }

  void _begin(String c, Room room, int rev, MatchGame g) {
    if (!mounted) return;
    setState(() {
      code = c;
      _room = room;
      _rev = rev;
      game = g;
      wait = '';
      at = g.deck.indexWhere((x) => !(g.votes[me]?.containsKey(x.key) ?? false));
      if (at < 0) at = g.deck.length;
    });
    _poll = Timer.periodic(const Duration(milliseconds: 2200), (_) => _dirty ? _send() : _look());
    _keys.requestFocus();
  }

  Future<void> _look() async {
    if (_sending) return;
    _sending = true;
    try {
      final (rev, data) = await _room!.read(_rev);
      if (!mounted || data is! Map) return;
      _rev = rev;
      _take(MatchGame.fromJson(data));
    } catch (_) {
      // la prochaine fois
    } finally {
      _sending = false;
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    try {
      for (var i = 0; i < 5; i++) {
        _dirty = false;
        final (ok, rev, theirs) = await _room!.write(_rev, game.toJson());
        if (!mounted) return;
        _rev = rev;
        if (ok) break;
        _dirty = true;
        if (theirs is Map) _take(MatchGame.fromJson(theirs));
      }
    } catch (_) {
      _dirty = true;
    } finally {
      _sending = false;
    }
  }

  void _take(MatchGame theirs) {
    setState(() => game = game.merge(theirs));
    _check();
  }

  void _check() {
    final m = game.matches.where((c) => !_shown.contains(c.key)).firstOrNull;
    if (m == null || hit != null) return;
    _shown.add(m.key);
    HapticFeedback.heavyImpact();
    setState(() => hit = m);
  }

  void _vote(bool like) {
    if (at >= game.deck.length || _fly.isAnimating || hit != null) return;
    final w = MediaQuery.sizeOf(context).width, c = game.deck[at];
    _from = _drag;
    _to = Offset(like ? w * 1.1 : -w * 1.1, _drag.dy * 1.4);
    HapticFeedback.selectionClick();
    _fly.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() {
        (game.votes[me] ??= {})[c.key] = like;
        _drag = _from = _to = Offset.zero;
        _fly.value = 0;
        at++;
      });
      _dirty = true;
      _send();
      _check();
    });
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent || code.isEmpty || hit != null || at >= game.deck.length) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.arrowRight) _vote(true);
    if (e.logicalKey == LogicalKeyboardKey.arrowLeft) _vote(false);
    return e.logicalKey == LogicalKeyboardKey.arrowRight || e.logicalKey == LogicalKeyboardKey.arrowLeft ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  void _open(MatchCard c) {
    final o = c.local;
    if (o is Movie) Menus.openMovie(context, o);
    if (o is Series) Menus.openSeries(context, o);
    if (o == null) showToast(context, 'Ce titre n’est pas dans ton abonnement', icon: Icons.info_outline_rounded);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.scaffold,
        appBar: AppBar(backgroundColor: C.scaffold, title: const Text('On regarde quoi ?')),
        body: SafeArea(
          child: Focus(
            focusNode: _keys,
            onKeyEvent: _onKey,
            child: wait.isNotEmpty
                ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const CircularProgressIndicator(), const SizedBox(height: 18), Text(wait), const SizedBox(height: 22), PillButton(label: 'Annuler', autofocus: true, onTap: () => Navigator.of(context).maybePop())]))
                : code.isEmpty
                    ? _start()
                    : hit != null
                        ? _hit(hit!)
                        : at >= game.deck.length
                            ? _end()
                            : _play(),
          ),
        ),
      );

  Widget _start() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Chacun sur son téléphone, vous glissez les mêmes affiches. Dès que vous aimez le même titre, c’est un match.', style: TextStyle(fontSize: 18, height: 1.4, fontWeight: FontWeight.w600)),
              const SizedBox(height: 22),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final (l, v) in const [('Films', true), ('Séries', false)]) ChoiceChip(label: Text(l), selected: movies == v, onSelected: (_) => setState(() => movies = v)),
              ]),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final g in ['', 'Comédie', 'Action', 'Thriller', 'Science-fiction', 'Horreur', 'Romance', 'Animation', 'Documentaire'].where((g) => g.isEmpty || GenreTags.all.any((e) => e.$1 == g)))
                  if (!AppState.I.profile.kids || const {'', 'Comédie', 'Animation'}.contains(g))
                    ChoiceChip(label: Text(g.isEmpty ? 'Tous les genres' : g), selected: genre == g, onSelected: (_) => setState(() => genre = g)),
              ]),
              const SizedBox(height: 24),
              Wrap(spacing: 12, runSpacing: 12, children: [
                PillButton(label: 'Lancer une partie', focusNode: _launch, icon: Icons.style_rounded, primary: true, autofocus: true, onTap: _create),
                PillButton(label: 'Rejoindre avec un code', icon: Icons.group_add_rounded, onTap: _join),
              ]),
            ]),
          ),
        ),
      );

  Widget _play() {
    final deck = game.deck, alone = game.players < 2;
    return LayoutBuilder(builder: (context, box) {
      final h = math.min(box.maxHeight - 190, 560.0), w = math.min(box.maxWidth - 56, h / 1.5);
      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Row(children: [
            Expanded(
              child: Text(alone ? 'Donne ce code à l’autre :' : '${game.players} joueurs · ${game.matches.length} match${game.matches.length > 1 ? 's' : ''}', style: TextStyle(color: C.muted, fontWeight: FontWeight.w600)),
            ),
            Text(code, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 3)),
          ]),
        ),
        Expanded(
          child: Stack(alignment: Alignment.center, children: [
            for (var i = math.min(at + 2, deck.length - 1); i > at; i--)
              Transform.translate(offset: Offset(0, (i - at) * 10), child: Transform.scale(scale: 1 - (i - at) * .04, child: _card(deck[i], w, h, 0))),
            GestureDetector(
              onPanUpdate: (d) => setState(() => _drag += d.delta),
              onPanEnd: (d) {
                final v = d.velocity.pixelsPerSecond.dx;
                if (_drag.dx.abs() > w * .32 || v.abs() > 900) return _vote(_drag.dx.abs() > w * .32 ? _drag.dx > 0 : v > 0);
                setState(() => _drag = Offset.zero);
              },
              child: AnimatedBuilder(
                animation: _fly,
                builder: (_, __) {
                  final o = _fly.isAnimating ? Offset.lerp(_from, _to, Curves.easeIn.transform(_fly.value))! : _drag;
                  return Transform.translate(offset: o, child: Transform.rotate(angle: o.dx / box.maxWidth * .35, child: _card(deck[at], w, h, (o.dx / (w * .35)).clamp(-1, 1))));
                },
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 18),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Big(Icons.close_rounded, C.danger, 'Non', () => _vote(false)),
            SizedBox(width: 84, child: Text('${at + 1} / ${deck.length}', textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontWeight: FontWeight.w700))),
            _Big(Icons.favorite_rounded, const Color(0xFF22C55E), 'Oui', () => _vote(true)),
          ]),
        ),
      ]);
    });
  }

  Widget _card(MatchCard c, double w, double h, double lean) => Container(
        width: w,
        height: h,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), color: C.surface2, boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8))]),
        child: Stack(fit: StackFit.expand, children: [
          NetImage(c.image, label: c.title, cacheWidth: 700),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x00000000), Color(0xE6000000)], stops: [0, .6, 1]))),
          Positioned(
            left: 18,
            right: 18,
            bottom: 16,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 23, height: 1.1, fontWeight: FontWeight.w900, color: Colors.white)),
              const SizedBox(height: 4),
              Text([c.year, if (c.rating > 0) '★ ${c.rating.toStringAsFixed(1)}'].where((e) => e.isNotEmpty).join('  ·  '), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
            ]),
          ),
          if (lean.abs() > .15)
            Align(
              alignment: Alignment(lean > 0 ? -.8 : .8, -.86),
              child: Opacity(
                opacity: lean.abs(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(color: lean > 0 ? const Color(0xFF22C55E) : C.danger, borderRadius: BorderRadius.circular(8)),
                  child: Text(lean > 0 ? 'OUI' : 'NON', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: Colors.white)),
                ),
              ),
            ),
        ]),
      );

  Widget _hit(MatchCard c) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('C’est un match !', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -.8)),
            const SizedBox(height: 18),
            Appear(key: ValueKey(c.key), child: _card(c, 220, 330, 0)),
            const SizedBox(height: 24),
            PillButton(label: 'On regarde ça', icon: Icons.play_arrow_rounded, primary: true, autofocus: true, onTap: () => _open(c)),
            const SizedBox(height: 12),
            PillButton(
              label: 'Continuer à chercher',
              icon: Icons.style_rounded,
              onTap: () {
                setState(() => hit = null);
                _keys.requestFocus();
                WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _check() : null);
              },
            ),
          ]),
        ),
      );

  Widget _end() {
    final m = game.matches, waiting = game.votes.values.any((v) => v.length < game.deck.length) || game.players < 2;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(m.isEmpty ? (waiting ? 'Tu as tout vu. On attend l’autre…' : 'Aucun titre en commun cette fois') : 'Vos matchs', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
      if (game.players < 2) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Personne n’a encore rejoint avec le code $code.', style: TextStyle(color: C.muted))),
      const SizedBox(height: 14),
      for (final c in m)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Focusable(
            onTap: () => _open(c),
            focusScale: 1.02,
            child: Container(
              color: C.surface,
              child: Row(children: [
                SizedBox(width: 62, height: 93, child: NetImage(c.image, label: c.title)),
                const SizedBox(width: 14),
                Expanded(child: Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800))),
                const Icon(Icons.chevron_right_rounded),
                const SizedBox(width: 10),
              ]),
            ),
          ),
        ),
      const SizedBox(height: 16),
      Align(alignment: Alignment.centerLeft, child: PillButton(label: 'Terminer', icon: Icons.check_rounded, primary: m.isEmpty, onTap: () => Navigator.of(context).pop())),
    ]);
  }
}

class _Big extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  const _Big(this.icon, this.color, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        button: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(width: 68, height: 68, decoration: BoxDecoration(shape: BoxShape.circle, color: C.surface2, border: Border.all(color: color, width: 2)), child: Icon(icon, color: color, size: 34)),
        ),
      );
}
