import 'dart:async';

import 'package:flutter/material.dart';

import '../core/errors.dart';
import '../core/quiz.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

const _colors = [Color(0xFF8B5CF6), Color(0xFF2DD4BF), Color(0xFFFF6B4A), Color(0xFFFFC53D)];

/// Quiz ciné : chacun son tour, avec la même télécommande.
class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key});
  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> with SingleTickerProviderStateMixin {
  static const _rounds = 5, _time = Duration(seconds: 20);
  int players = 1, at = -1;
  bool loading = false;
  List<QuizAsk> asks = [];
  List<int> scores = [];
  int? chosen; // réponse donnée ; -1 : temps écoulé
  int _won = 0;
  late final _clock = AnimationController(vsync: this, duration: _time, animationBehavior: AnimationBehavior.preserve)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && chosen == null) _answer(-1);
    });
  final _next = FocusNode(debugLabel: 'quiz-suite'), _first = FocusNode(debugLabel: 'quiz-premier');

  @override
  void dispose() {
    _clock.dispose();
    _next.dispose();
    _first.dispose();
    super.dispose();
  }

  int get who => at < 0 ? 0 : at % players;
  bool get over => asks.isNotEmpty && at >= asks.length;

  Future<void> _start(int n) async {
    setState(() {
      players = n;
      loading = true;
    });
    try {
      final l = await Quiz.load(n == 1 ? 10 : n * _rounds);
      if (!mounted) return;
      if (l.length < n * 3) {
        setState(() => loading = false);
        await showDialog<void>(context: context, builder: (c) => AlertDialog(content: const Text('Pas assez de titres pour jouer. Vérifie ta connexion.'), actions: [TextButton(autofocus: true, onPressed: () => Navigator.pop(c), child: const Text('OK'))]));
        return;
      }
      setState(() {
        asks = l.sublist(0, l.length - l.length % n); // autant de questions pour chacun
        scores = List.filled(n, 0);
        loading = false;
        at = -1;
      });
      _go();
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'quiz');
      if (mounted) setState(() => loading = false);
    }
  }

  void _go() {
    setState(() {
      at++;
      chosen = null;
    });
    if (over) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _next.requestFocus() : null);
      return;
    }
    _clock.forward(from: 0);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _first.requestFocus() : null);
  }

  void _answer(int i) {
    if (chosen != null || over) return;
    final t = _clock.value;
    _clock.stop();
    setState(() {
      chosen = i;
      _won = Quiz.points(i == asks[at].right, t);
      scores[who] += _won;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _next.requestFocus() : null);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.scaffold,
        appBar: isWide(context) ? null : AppBar(backgroundColor: C.scaffold, title: const Text('Quiz ciné')),
        body: SafeArea(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : at < 0
                  ? _menu()
                  : over
                      ? _end()
                      : _question(),
        ),
      );

  Widget _menu() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Quiz ciné', style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900, letterSpacing: -1.2)),
            const SizedBox(height: 8),
            Text('Images floues, résumés, années, acteurs. Plus tu réponds vite, plus tu marques.', textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 16, height: 1.4)),
            const SizedBox(height: 30),
            const Text('Combien de joueurs ?', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            Wrap(spacing: 14, runSpacing: 14, alignment: WrapAlignment.center, children: [
              for (var n = 1; n <= 4; n++) PillButton(label: n == 1 ? 'Je joue seul' : '$n joueurs', icon: n == 1 ? Icons.person_rounded : Icons.group_rounded, primary: n == 1, autofocus: n == 1, onTap: () => _start(n)),
            ]),
          ]),
        ),
      );

  Widget _scoreboard() => Wrap(spacing: 10, runSpacing: 6, children: [
        for (var i = 0; i < players; i++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: i == who ? _colors[i] : C.surface2, borderRadius: BorderRadius.circular(20)),
            child: Text('${players == 1 ? 'Score' : 'Joueur ${i + 1}'}  ${scores[i]}', style: TextStyle(fontWeight: FontWeight.w800, color: i == who ? C.on(_colors[i]) : null, shadows: i == who ? const [] : null, fontFeatures: const [FontFeature.tabularFigures()])),
          ),
      ]);

  Widget _question() {
    final q = asks[at], wide = isWide(context) || MediaQuery.orientationOf(context) == Orientation.landscape, done = chosen != null;
    final picture = q.kind == AskKind.picture;
    final head = Row(children: [
      Expanded(child: _scoreboard()),
      Text('${at + 1} / ${asks.length}', style: TextStyle(color: C.muted, fontWeight: FontWeight.w700)),
    ]);
    final bar = AnimatedBuilder(
      animation: _clock,
      builder: (_, __) => ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: 1 - _clock.value, minHeight: 6, color: _clock.value > .75 ? C.danger : _colors[who], backgroundColor: Colors.white12)),
    );
    final ask = picture
        ? AspectRatio(aspectRatio: 16 / 9, child: ClipRRect(borderRadius: BorderRadius.circular(14), child: _Blur(key: ValueKey(at), image: q.image, clock: _clock, clear: done)))
        : Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(14)),
            child: Text(q.text, style: TextStyle(fontSize: q.kind == AskKind.plot ? 18 : 24, height: 1.4, fontWeight: q.kind == AskKind.plot ? FontWeight.w500 : FontWeight.w800)),
          );
    final answers = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (picture || q.kind == AskKind.plot)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(picture ? q.text : 'C’est quel titre ?', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
      for (var i = 0; i < 4; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: _Choice(
            key: ValueKey('$at-$i'),
            text: q.choices[i],
            node: i == 0 ? _first : null,
            state: !done ? 0 : i == q.right ? 1 : i == chosen ? 2 : 3,
            onTap: done ? null : () => _answer(i),
          ),
        ),
      const SizedBox(height: 8),
      SizedBox(
        height: 52,
        child: !done
            ? null
            : Row(children: [
                Expanded(
                  child: Text(chosen == q.right ? '+$_won' : chosen == -1 ? 'Trop tard !' : 'Raté', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: chosen == q.right ? const Color(0xFF22C55E) : C.danger)),
                ),
                PillButton(label: at + 1 == asks.length ? 'Résultat' : players > 1 ? 'Au joueur ${(at + 1) % players + 1}' : 'Suivant', icon: Icons.arrow_forward_rounded, primary: true, focusNode: _next, onTap: _go),
              ]),
      ),
    ]);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(wide ? 48 : 18, 12, wide ? 48 : 18, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          head,
          const SizedBox(height: 12),
          bar,
          const SizedBox(height: 16),
          if (wide)
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [Expanded(flex: 6, child: ask), const SizedBox(width: 28), Expanded(flex: 5, child: answers)])
          else ...[ask, const SizedBox(height: 16), answers],
        ]),
      ),
    );
  }

  Widget _end() {
    final rank = [for (var i = 0; i < players; i++) i]..sort((a, b) => scores[b].compareTo(scores[a]));
    final best = scores[rank.first], tie = players > 1 && scores.where((s) => s == best).length > 1;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(players == 1 ? '$best points' : tie ? 'Égalité !' : 'Joueur ${rank.first + 1} gagne', style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900, letterSpacing: -1)),
          const SizedBox(height: 8),
          if (players == 1)
            Text(best > asks.length * 150 ? 'Incollable.' : best > asks.length * 90 ? 'Belle culture ciné.' : best > asks.length * 45 ? 'Pas mal, il reste des films à rattraper.' : 'Il va falloir en regarder quelques-uns.', style: TextStyle(color: C.muted, fontSize: 17))
          else
            for (final (k, i) in rank.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: SizedBox(
                  width: 360,
                  child: Row(children: [
                    Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: _colors[i])),
                    const SizedBox(width: 12),
                    Expanded(child: Text('${k + 1}. Joueur ${i + 1}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                    Text('${scores[i]}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  ]),
                ),
              ),
          const SizedBox(height: 28),
          Wrap(spacing: 12, runSpacing: 12, children: [
            PillButton(label: 'Rejouer', icon: Icons.replay_rounded, primary: true, focusNode: _next, onTap: () => _start(players)),
            PillButton(label: 'Fermer', icon: Icons.close_rounded, onTap: () => Navigator.of(context).pop()),
          ]),
        ]),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  final String text;
  final int state; // 0 à choisir, 1 juste, 2 faux choisi, 3 les autres
  final FocusNode? node;
  final VoidCallback? onTap;
  const _Choice({super.key, required this.text, required this.state, this.node, this.onTap});

  @override
  Widget build(BuildContext context) => Focusable(
        focusNode: node,
        onTap: onTap,
        radius: 12,
        focusScale: 1.03,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          color: state == 1 ? const Color(0xFF16A34A) : state == 2 ? C.danger : C.surface2,
          child: Row(children: [
            Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: state == 3 ? C.muted : state > 0 ? Colors.white : null))),
            if (state == 1) const Icon(Icons.check_rounded, color: Colors.white, size: 20),
            if (state == 2) const Icon(Icons.close_rounded, color: Colors.white, size: 20),
          ]),
        ),
      );
}

/// L'image part de quelques points de couleur et devient nette. Aucun flou à calculer : elle est décodée toute petite.
class _Blur extends StatelessWidget {
  final String image;
  final Animation<double> clock;
  final bool clear;
  const _Blur({super.key, required this.image, required this.clock, required this.clear});

  static const _steps = [9, 13, 19, 28, 44, 70, 120];

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: clock,
        builder: (_, __) {
          final w = clear ? 900 : _steps[(clock.value * 1.15 * _steps.length).floor().clamp(0, _steps.length - 1)];
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 500),
            layoutBuilder: (now, before) => Stack(fit: StackFit.expand, children: [...before, if (now != null) now]),
            child: SizedBox.expand(key: ValueKey(w), child: NetImage(image, cacheWidth: w, quiet: true)),
          );
        },
      );
}
