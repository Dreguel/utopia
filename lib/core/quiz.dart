import 'dart:math' as math;

import 'app_state.dart';
import 'models.dart';
import 'tmdb.dart';

enum AskKind { picture, plot, year, actor }

class QuizAsk {
  final AskKind kind;
  final String text, image; // l'énoncé, et l'image floue s'il y en a une
  final List<String> choices;
  final int right;
  const QuizAsk(this.kind, this.text, this.image, this.choices, this.right);
}

/// Ce qu'on sait d'un titre pour en faire des questions.
class QuizTitle {
  final int id;
  final String title, year, plot, image;
  final bool movie;
  const QuizTitle(this.id, this.title, this.year, this.plot, this.image, {this.movie = true});
}

class Quiz {
  /// Points : 100 pour une bonne réponse, jusqu'à 100 de plus si elle est rapide.
  static int points(bool good, double fraction) => good ? 100 + (100 * (1 - fraction.clamp(0, 1))).round() : 0;

  static final _word = RegExp(r"[a-zà-ÿ0-9]{4,}", caseSensitive: false);

  /// Le résumé sans les mots du titre : « Matrix est un… » donnerait la réponse.
  static String mask(String plot, String title) {
    var out = plot;
    for (final w in _word.allMatches(title).map((m) => m[0]!)) {
      out = out.replaceAll(RegExp(RegExp.escape(w), caseSensitive: false), '…');
    }
    return out.replaceAll(RegExp(r'…(\s*…)+'), '…');
  }

  static List<QuizAsk> build(List<QuizTitle> from, int n, math.Random r, {Map<int, String> actors = const {}, List<String> otherActors = const []}) {
    final pool = [...from]..shuffle(r), out = <QuizAsk>[];
    List<String>? titles(QuizTitle t) {
      final near = pool.where((x) => x.title != t.title && x.movie == t.movie).toList()
        ..sort((a, b) => ((int.tryParse(a.year) ?? 0) - (int.tryParse(t.year) ?? 0)).abs().compareTo(((int.tryParse(b.year) ?? 0) - (int.tryParse(t.year) ?? 0)).abs()));
      final names = <String>{for (final x in near.take(12).toList()..shuffle(r)) x.title}.take(3).toList();
      return names.length < 3 ? null : names;
    }

    QuizAsk? ask(AskKind k, QuizTitle t) {
      QuizAsk? mix(String text, String good, List<String>? bad, [String image = '']) {
        if (bad == null || bad.length < 3) return null;
        final c = [good, ...bad]..shuffle(r);
        return QuizAsk(k, text, image, c, c.indexOf(good));
      }

      switch (k) {
        case AskKind.picture:
          return t.image.isEmpty ? null : mix(t.movie ? 'Quel est ce film ?' : 'Quelle est cette série ?', t.title, titles(t), t.image);
        case AskKind.plot:
          final p = mask(t.plot, t.title);
          return t.plot.length < 70 ? null : mix(p.length > 260 ? '${p.substring(0, 257)}…' : p, t.title, titles(t));
        case AskKind.year:
          final y = int.tryParse(t.year) ?? 0;
          if (y < 1930) return null;
          final now = DateTime.now().year, bad = <int>{};
          for (var i = 0; bad.length < 3 && i < 60; i++) {
            final v = y + (r.nextInt(17) - 8);
            if (v != y && v <= now) bad.add(v);
          }
          return mix('En quelle année est sorti${t.movie ? '' : 'e'} « ${t.title} » ?', '$y', [for (final b in bad) '$b']);
        case AskKind.actor:
          final a = actors[t.id];
          if (a == null) return null;
          return mix('Qui joue dans « ${t.title} » ?', a, (otherActors.where((x) => x != a).toSet().toList()..shuffle(r)).take(3).toList());
      }
    }

    // Surtout des images : c'est le plus drôle à plusieurs
    const turn = [AskKind.picture, AskKind.year, AskKind.picture, AskKind.plot, AskKind.picture, AskKind.actor];
    for (final t in pool) {
      if (out.length >= n) break;
      final want = turn[out.length % turn.length];
      final q = ask(want, t) ?? ask(AskKind.picture, t) ?? ask(AskKind.plot, t) ?? ask(AskKind.year, t);
      if (q != null) out.add(q);
    }
    return out;
  }

  /// Des titres connus ; sans internet, ceux du serveur.
  static Future<List<QuizAsk>> load(int n, {math.Random? random}) async {
    final r = random ?? math.Random(), s = AppState.I;
    var titles = <QuizTitle>[];
    if (Tmdb.available) {
      titles = [...await Tmdb.famous('movie', 1 + r.nextInt(12), kids: s.profile.kids), ...await Tmdb.famous('movie', 1 + r.nextInt(12), kids: s.profile.kids), ...await Tmdb.famous('tv', 1 + r.nextInt(4), kids: s.profile.kids)];
    }
    if (titles.length < 12) {
      titles = [
        for (final x in ([...s.series.where((x) => x.backdrop.isNotEmpty)]..shuffle(r)).take(60)) QuizTitle(x.id, showTitle(x.name), yearOf(x.year), x.plot, x.backdrop, movie: false),
        for (final e in s.movieArt.entries)
          if (s.movieById[e.key] case final m?) QuizTitle(m.id, showTitle(m.name), yearOf(m.name), '', e.value),
      ];
    }
    titles = {for (final t in titles) t.title: t}.values.toList()..shuffle(r);
    final actors = <int, String>{}, all = <String>{};
    if (Tmdb.available) {
      for (final t in titles.where((t) => t.movie).take(6)) {
        final c = await Tmdb.cast('movie', t.id);
        if (c.isEmpty) continue;
        actors[t.id] = c.first.name;
        all.addAll(c.take(3).map((p) => p.name));
      }
    }
    // Les titres dont on connaît les acteurs doivent passer
    final out = build(titles, n, r, actors: actors, otherActors: all.toList());
    return out;
  }
}
