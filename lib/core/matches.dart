import 'models.dart';
import 'teams.dart';

/// Un match trouvé dans le guide des programmes, et les chaînes qui le diffusent.
class Fixture {
  final String home, away, competition;
  final DateTime start, end;
  final List<(LiveChannel, EpgEntry)> on;

  /// « foot », « rugby »… ou vide si le guide ne le dit pas.
  final String sport;
  final bool women;
  const Fixture(this.home, this.away, this.competition, this.start, this.end, this.on, {this.sport = '', this.women = false});

  /// Une course, une étape, une soirée : pas deux adversaires.
  bool get solo => away.isEmpty;
  String get title => solo ? home : '$home – $away';
  /// Certaines chaînes annoncent un match qui dure toute la journée : au-delà de 4 h, il est fini.
  bool isLive(DateTime now) => !now.isBefore(start) && now.isBefore(end) && now.difference(start) < const Duration(hours: 4);
}

class Matches {
  // « PSG - OM », « Porto x Benfica », « Real vs Barça », « France / Espagne »
  static final _versus = RegExp(r'\s+(?:-|–|—|/|x|X|vs\.?|VS\.?|v\.?|contre)\s+');
  static final _sport = RegExp(
      r'foot|ligue|liga|league|champions|europa|conf[eé]rence|coupe|\bcup\b|copa|ta[cç]a|serie a|bundesliga|premier|mondial|\beuro\b|rugby|top 14|pro d2|basket|nba|euroleague|\bbetclic|hand|starligue|volley|hockey|nhl|nfl|tennis|\batp\b|\bwta\b|roland|futebol|f[uú]tbol|futsal|match|jogo|amical|nations',
      caseSensitive: false);
  /// Un nom de compétition n'est pas une équipe.
  static final _league = RegExp(r'foot|futebol|f[uú]tbol|\bligue\b|\bleague\b|\bliga\b|\bcup\b|\bcoupe\b|\bcopa\b|champions|rugby|tennis|basket|top 14|serie a|bundesliga|journ[eé]e|match', caseSensitive: false);
  static final _not = RegExp(
      r'magazine|r[eé]sum[eé]|highlights|rediff|\breplay\b|best of|meilleur|d[eé]brief|after|avant-match|pr[eé]sentation|conf[eé]rence de presse|documentaire|classique|legend|hist[oó]ri|resumo|repeti|zapping|multiplex',
      caseSensitive: false);
  static final _live = RegExp(r'\b(en direct|direct|live|direto|directo|\(d\)|ao vivo)\b', caseSensitive: false);
  static final _tail = RegExp(r'\s*(?:[,.(|·:].*|\s[-–]\s.*|\b\d+(?:e|è|ère|ème|a|ª)\s.*)$', caseSensitive: false);

  static String _team(String s) => s.replaceAll(_live, '').replaceAll(RegExp(r'^[\s:,.|·()\-–]+|[\s:,.|·()\-–]+$'), '').trim();

  /// (domicile, extérieur, compétition), ou rien si ce n'est pas un match.
  static (String, String, String)? parse(String title, String description) {
    if (_not.hasMatch(title)) return null;
    (String, String, String)? split(String text, Match m, String context) {
      // À gauche : « Football : Ligue 1. PSG » → la compétition puis l'équipe
      var left = text.substring(0, m.start), comp = '';
      final cut = left.lastIndexOf(RegExp(r'[:.,|·]\s|\s-\s'));
      if (cut > 0) {
        comp = left.substring(0, cut);
        left = left.substring(cut + 1);
      }
      var right = text.substring(m.end);
      final tail = _tail.firstMatch(right);
      if (tail != null) {
        if (comp.isEmpty) comp = right.substring(tail.start);
        right = right.substring(0, tail.start);
      }
      final a = _team(left), b = _team(right);
      if (a.length < 2 || b.length < 2 || a.length > 32 || b.length > 32 || a.split(' ').length > 5 || b.split(' ').length > 5) return null;
      if (_league.hasMatch(a) || _league.hasMatch(b)) return null;
      if (RegExp(r'\b20\d\d\b').hasMatch('$a $b')) return null; // « T100 World Tour 2026 - Spain »
      if (RegExp(r'^\d').hasMatch(a) && RegExp(r'^\d').hasMatch(b)) return null;
      if (!_sport.hasMatch('$context $comp')) return null;
      return (a, b, _team(comp));
    }

    (String, String, String)? read(String text, String context) {
      // « vs », « x » et « contre » ne trompent pas ; un simple tiret peut séparer autre chose
      final all = _versus.allMatches(text).toList();
      bool sure(Match m) => RegExp('[a-z]', caseSensitive: false).hasMatch(m[0]!);
      for (final m in [...all.where(sure), ...all.where((m) => !sure(m))]) {
        final r = split(text, m, context);
        if (r != null) return r;
      }
      return null;
    }

    final own = read(title, '$title $description');
    if (own != null) return own;
    // « Football : Ligue 1 » avec les équipes au début du résumé
    if (!_sport.hasMatch(title)) return null;
    final first = description.split(RegExp(r'[\n.!?]')).first;
    final r = first.length > 90 ? null : read(first, title);
    return r == null ? null : (r.$1, r.$2, _team(title));
  }

  /// « Formule 1 : Grand Prix de Monaco », « Cyclisme : Tour de France, 12e étape » : seulement si on le suit.
  static (String, String, String)? _event(EpgEntry e, List<Team> follow) {
    if (follow.isEmpty || _not.hasMatch(e.title)) return null;
    final sport = Teams.sportOf('${e.title} ${e.description}');
    if (sport.isEmpty || !follow.any((t) => Teams.about(t, sport, e.title, e.description))) return null;
    final first = e.description.split('\n').first;
    return (e.title.replaceAll(_live, '').trim(), '', first.length > 600 ? first.substring(0, 600) : first);
  }

  static final _women = RegExp(r'\((f|w)\)|f[eé]minin|femenin|\bwomen|\bdames\b|\bfemmes\b', caseSensitive: false);
  static final _noise = RegExp(r'\b(fc|cf|sc|ac|as|ol|us|rc|sl|cd|club|de|the)\b|[^a-z0-9]');
  static String _key(String t) => fold(t).replaceAll(_noise, '');

  /// Réunit les chaînes qui montrent le même match au même moment (à 40 minutes près : avant-match).
  /// [follow] : pour elles, les courses et les soirées sans adversaire comptent aussi.
  static List<Fixture> group(Iterable<(LiveChannel, EpgEntry)> all, {required DateTime from, required DateTime to, List<Team> follow = const []}) {
    final out = <Fixture>[], keys = <Set<String>>[];
    for (final (c, e) in all) {
      if (!e.end.isAfter(from) || !e.start.isBefore(to) || from.difference(e.start) >= const Duration(hours: 4)) continue;
      final m = parse(e.title, e.description) ?? _event(e, follow);
      if (m == null || e.end.difference(e.start) < const Duration(minutes: 45)) continue;
      final k = {_key(m.$1), _key(m.$2)};
      final i = out.indexed.where((f) => keys[f.$1].containsAll(k) && f.$2.start.difference(e.start).abs() <= const Duration(minutes: 40)).firstOrNull?.$1;
      if (i == null) {
        out.add(Fixture(m.$1, m.$2, m.$3, e.start, e.end, [(c, e)], sport: Teams.sportOf('${e.title} ${m.$3} ${e.description}'), women: _women.hasMatch(e.title)));
        keys.add(k);
      } else {
        final f = out[i];
        if (f.on.any((x) => x.$1.id == c.id)) continue;
        out[i] = Fixture(f.home, f.away, f.competition.length >= m.$3.length ? f.competition : m.$3, f.start.isBefore(e.start) ? f.start : e.start, f.end.isAfter(e.end) ? f.end : e.end, [...f.on, (c, e)], sport: f.sport.isNotEmpty ? f.sport : Teams.sportOf('${e.title} ${m.$3} ${e.description}'), women: f.women || _women.hasMatch(e.title));
      }
    }
    out.sort((a, b) {
      final d = a.start.compareTo(b.start);
      return d != 0 ? d : a.home.compareTo(b.home);
    });
    return out;
  }
}
