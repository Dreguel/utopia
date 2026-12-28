import 'package:flutter/foundation.dart';

import 'app_state.dart';
import 'models.dart';

/// Un paquet de chaînes de sport (« Canal+ », « beIN Sports »…) avec toutes ses chaînes,
/// françaises d'abord, puis portugaises, anglaises, espagnoles et des autres pays.
class SportPack {
  final String title;
  final List<String> countries;
  final List<LiveChannel> channels;
  const SportPack(this.title, this.countries, this.channels);
}

/// Catégorie « Sport » du Direct : seulement les chaînes de sport reconnues par leur nom,
/// rangées par paquet, pays par pays : France → Portugal → Royaume-Uni → Espagne → autres.
class Sports {
  static int _version = -1;
  static List<SportPack> _packs = const [];
  static List<LiveChannel> _flat = const [];

  static void _ensure(AppState s) {
    if (_version == s.catalogVersion) return;
    final version = _version = s.catalogVersion;
    final names = {for (final c in s.liveCats) c.id: c.name};
    if (s.channels.length < 2500) return _set(sportPacks(s.channels, names));
    // Des milliers de chaînes à reconnaître par leur nom : hors du fil d'affichage (« Direct » mettait
    // jusqu'à une demi-seconde à s'ouvrir). La catégorie Sport arrive juste après.
    compute(_inBackground, (s.channels, names)).then((r) {
      if (version != s.catalogVersion) return;
      _set([
        for (final (title, countries, ids) in r)
          SportPack(title, countries, [for (final i in ids) if (s.channelById[i] != null) s.channelById[i]!]),
      ]);
      s.touch();
    }).catchError((Object _) {});
  }

  static List<(String, List<String>, List<int>)> _inBackground((List<LiveChannel>, Map<String, String>) a) =>
      [for (final p in sportPacks(a.$1, a.$2)) (p.title, p.countries, [for (final c in p.channels) c.id])];

  static void _set(List<SportPack> packs) {
    _packs = packs;
    _flat = [for (final p in packs) ...p.channels];
    ready++;
  }

  /// Change quand la liste est prête (les écrans qui gardent leurs catégories en mémoire la relisent).
  static int ready = 0;

  static List<SportPack> packs(AppState s) {
    _ensure(s);
    return _packs;
  }

  /// Toutes les chaînes, dans l'ordre d'affichage (pour le zapping).
  static List<LiveChannel> of(AppState s) {
    _ensure(s);
    return _flat;
  }
}

const countryNames = ['France', 'Portugal', 'Royaume-Uni', 'Espagne', 'Autres pays'];

final _sep = RegExp(r'[^a-z0-9]+');

// ---------------- Pays ----------------

// Codes de pays / langue écrits par les serveurs IPTV (« FR | », « |PT| », « UK: »…)
const _groups = <int, Set<String>>{
  0: {'fr', 'fra', 'france', 'french', 'francais', 'francaise', 'vf'},
  1: {'pt', 'por', 'prt', 'portugal', 'portuguese', 'portugues', 'portuguesa'},
  2: {'uk', 'gb', 'gbr', 'en', 'eng', 'england', 'english', 'us', 'usa', 'ie', 'irl', 'ireland', 'scotland'},
  3: {'es', 'esp', 'spain', 'espana', 'spanish', 'espanol', 'espanola'},
  4: {
    'ar', 'arab', 'arabic', 'de', 'ger', 'germany', 'deutsch', 'deutschland', 'it', 'ita', 'italy', 'italia',
    'nl', 'netherlands', 'pl', 'poland', 'polska', 'tr', 'turk', 'turkey', 'turkiye', 'br', 'brasil', 'brazil',
    'latino', 'latam', 'latin', 'mx', 'mexico', 'ru', 'russia', 'ro', 'romania', 'gr', 'greece', 'al', 'albania',
    'exyu', 'yu', 'se', 'sweden', 'dk', 'denmark', 'norway', 'fi', 'finland', 'belgium', 'belgique', 'ch',
    'swiss', 'ca', 'canada', 'afrique', 'africa', 'af', 'india', 'pk', 'hu', 'cz', 'sk', 'bg', 'hr',
    'rs', 'kurd', 'ir', 'persian', 'il', 'asia', 'cn', 'jp', 'kr', 'au', 'nz', 'mena',
  },
};

const _flags = <String, int>{
  '🇫🇷': 0, '🇵🇹': 1, '🇬🇧': 2, '🇺🇸': 2, '🇮🇪': 2, '🇪🇸': 3,
};

final _rawSep = RegExp(r'[^A-Za-z0-9À-ÿ]+');

int? _langFromText(String raw) {
  for (final t in raw.split(_rawSep)) {
    if (t.isEmpty) continue;
    // Codes courts (FR, PT, UK, IT…) : seulement écrits en majuscules, pour ne pas confondre
    // avec des mots ordinaires ; les noms de pays complets, eux, dans n'importe quelle casse.
    if (t.length <= 3 && t != t.toUpperCase()) continue;
    final key = fold(t);
    for (final g in _groups.entries) {
      if (g.value.contains(key)) return g.key;
    }
  }
  for (final f in _flags.entries) {
    if (raw.contains(f.key)) return f.value;
  }
  return null;
}

// ---------------- Paquets ----------------

class _Pack {
  final String title;
  final RegExp re;
  final int? home; // pays par défaut quand ni le nom ni la catégorie n'en indiquent
  const _Pack(this.title, this.re, this.home);
}

// L'ordre de cette liste = l'ordre d'affichage des paquets dans chaque pays
final _packs = <_Pack>[
  _Pack('Canal+', RegExp(r'canal ?(\+|plus)'), 0),
  _Pack('beIN Sports', RegExp(r'\bbein\b|\bbe in sport'), 0),
  _Pack('RMC Sport', RegExp(r'rmc sport'), 0),
  _Pack('Eurosport', RegExp(r'eurosport'), 0),
  _Pack('DAZN', RegExp(r'\bdazn\b'), null),
  _Pack('Ligue 1+', RegExp(r'ligue ?1 ?(\+|plus)|ligue1plus'), 0),
  _Pack("L'Équipe", RegExp(r"l ?' ?equipe|\blequipe\b"), 0),
  _Pack('Sport TV', RegExp(r'\bsport ?tv\b'), 1),
  _Pack('Chaînes des clubs', RegExp(r'benfica|\bbtv\b|sporting tv|porto canal|canal 11'), 1),
  _Pack('Sky Sports', RegExp(r'sky sports'), 2),
  _Pack('TNT Sports', RegExp(r'tnt sports|bt sport'), 2),
  _Pack('Premier Sports', RegExp(r'premier sports'), 2),
  _Pack('Chaînes des clubs', RegExp(r'\blfc tv\b|\bmutv\b|chelsea tv'), 2),
  _Pack('Movistar Plus+',
      RegExp(r'(movistar|\bm ?\+|\bm\.)[^a-z]*(deportes|laliga|la liga|liga de campeones|campeones|vamos|golf|f1|formula|motogp|futbol|tenis|ellas|copa)'),
      3),
  _Pack('LaLiga TV', RegExp(r'laliga|la liga'), 3),
  _Pack('GOL', RegExp(r'\bgol\b'), 3),
  _Pack('Teledeporte', RegExp(r'teledeporte'), 3),
  _Pack('Chaînes des clubs', RegExp(r'real madrid tv|barca tv'), 3),
  _Pack('Sky Sport', RegExp(r'sky sport\b'), 4),
  _Pack('ESPN', RegExp(r'\bespn\b'), null),
  _Pack('Fox Sports', RegExp(r'fox sports'), null),
  _Pack('Eleven Sports', RegExp(r'eleven sports'), null),
  // Le reste : seulement si le nom dit clairement « sport »
  _Pack('Autres chaînes de sport', RegExp(r'sport|deportes|desporto|foot ?\+|golf ?\+|automoto'), null),
];

final _canalPlain = RegExp(r'canal ?(\+|plus)');
// Canal+ : la chaîne principale et ses chaînes sport, pas Cinéma / Séries / Kids / Docs…
final _canalSport =
    RegExp(r'canal ?(\+|plus) ?(sport|foot|live|premier league|motogp|formula|f1|top ?14|ligue|champions|rugby|golf|moto)');
const _junk = {
  'hd', 'fhd', 'uhd', 'sd', 'hq', '4k', '8k', 'hevc', 'h265', 'h264', 'raw', 'backup', 'bk', 'vip', '1080p', '720p',
  '2160p', '1080', '720', '50fps', '60fps', 'fps', 'hdr', 'fr', 'fra', 'france', 'french', 'live', 'direct', 'tv',
};

bool _onlyJunk(String s) => s.split(_sep).where((t) => t.isNotEmpty).every(_junk.contains);

/// La chaîne Canal+ « normale » (pas Canal+ Cinéma, Séries, Kids, Afrique…), quelles que soient
/// les mentions de qualité ou de pays autour : « FR | CANAL+ FHD », « Canal Plus HD »…
bool isCanalPlus(String name) {
  final f = fold(name);
  final m = _canalPlain.firstMatch(f);
  if (m == null) return false;
  return _onlyJunk(f.substring(0, m.start)) && _onlyJunk(f.substring(m.end));
}

// Lignes de séparation des serveurs : « ##### FRANCE SPORTS ##### », « ===== BEIN ===== »
final _separator = RegExp(r'([#=*~_\-─━▬★●•])\1{2,}');

/// Index du paquet d'une chaîne, ou null si ce n'est pas une chaîne de sport.
int? sportPackOf(String name) {
  if (_separator.hasMatch(name)) return null;
  final f = fold(name);
  for (var i = 0; i < _packs.length; i++) {
    if (!_packs[i].re.hasMatch(f)) continue;
    if (i == 0 && !isCanalPlus(name) && !_canalSport.hasMatch(f)) return null; // Canal+ Cinéma, Séries…
    return i;
  }
  return null;
}

/// Pays d'une chaîne : d'abord son nom (« FR: … »), puis sa catégorie, puis le pays du paquet.
int sportLang(String name, String category, [int? packIndex]) {
  final byName = _langFromText(name);
  if (byName != null) return byName;
  final byCat = _langFromText(category);
  if (byCat != null) return byCat;
  final p = packIndex ?? sportPackOf(name);
  return (p == null ? null : _packs[p].home) ?? 4;
}

List<SportPack> sportPacks(List<LiveChannel> channels, Map<String, String> categoryNames) {
  // Paquets fusionnés par nom (les « Chaînes des clubs » PT, UK et ES n'en font qu'un)
  final order = <String, int>{};
  for (var i = 0; i < _packs.length; i++) {
    order.putIfAbsent(_packs[i].title, () => i);
  }
  // nom du paquet → (pays, paquet, ordre, chaîne)
  final buckets = <String, List<(int, int, int, LiveChannel)>>{};
  for (var i = 0; i < channels.length; i++) {
    final c = channels[i];
    final p = sportPackOf(c.name);
    if (p == null) continue;
    final lang = sportLang(c.name, categoryNames[c.categoryId] ?? '', p);
    if (p == 0 && lang != 0) continue; // Canal+ d'un autre pays (Pologne, Afrique…)
    // La Canal+ principale passe en tête, le reste garde l'ordre du serveur
    buckets.putIfAbsent(_packs[p].title, () => []).add((lang, p, isCanalPlus(c.name) ? i - (1 << 30) : i, c));
  }
  final titles = buckets.keys.toList()..sort((a, b) => order[a]!.compareTo(order[b]!));
  return [
    for (final t in titles)
      () {
        final list = buckets[t]!
          ..sort((a, b) {
            final l = a.$1.compareTo(b.$1);
            if (l != 0) return l;
            final k = a.$2.compareTo(b.$2);
            return k != 0 ? k : a.$3.compareTo(b.$3);
          });
        final countries = <String>[];
        for (final e in list) {
          final n = countryNames[e.$1];
          if (!countries.contains(n)) countries.add(n);
        }
        return SportPack(t, countries, [for (final e in list) e.$4]);
      }(),
  ];
}
