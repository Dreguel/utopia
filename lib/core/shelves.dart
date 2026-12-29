import 'package:flutter/foundation.dart';

import 'app_state.dart';
import 'genre_tags.dart';
import 'models.dart';
import 'platforms.dart';
import 'spare.dart';
import 'sports.dart';

/// Un rayon : une ou plusieurs catégories du serveur réunies sous un nom clair.
class Shelf {
  final String id, title;

  /// « decouvrir », « genres », « qualite », « plateformes », « pays », « autres »
  final String group;
  final Set<String> cats;
  const Shelf(this.id, this.title, this.group, this.cats);
}

/// Range les catégories du serveur (« FR | ACTION », « VF - Action (MULTI) », « 100% DOLBY VISION »…)
/// en rayons propres : une seule fois « Action », avec tout ce qui en est.
class Shelves {
  static const groups = {
    'decouvrir': 'Découvrir',
    'genres': 'Genres',
    'plateformes': 'Plateformes',
    'qualite': 'Qualité d’image',
    'pays': 'Langues et pays',
    'autres': 'Autres rayons',
  };

  static const _order = ['decouvrir', 'genres', 'plateformes', 'qualite', 'pays', 'autres'];

  static RegExp _r(String s) => RegExp(s, caseSensitive: false);
  static final _quality = [
    ('dolby', 'Dolby Vision', _r(r'dolby|\bdv\b')),
    ('imax', 'IMAX', _r(r'imax')),
    ('3d', '3D', _r(r'\b3d\b')),
    ('4k', '4K et HDR', _r(r'\b4k\b|uhd|hdr|2160')),
  ];
  static final _discover = [
    ('boxoffice', 'Box-office', _r(r'box.?office|blockbuster')),
    ('oscars', 'Films primés', _r(r'oscar|c[eé]sars?\b|palme|prim[eé]s\b|festival')),
    ('sagas', 'Sagas et collections', _r(r'saga|collection|trilogie')),
    ('noel', 'Noël', _r(r'no[eë]l|christmas')),
    ('nouveautes', 'Nouveautés du serveur', _r(r'r[eé]cent|nouveau|nouvelle|derniers? ajout|ajout[eé]|cin[eé]ma \d{4}|sorties?\b')),
  ];
  static final _anime = _r(r'(?<!dessins? )\banim[eé]s?\b|manga|crunchyroll|\badn\b');
  static final _plural = {
    'Comédie': 'Comédies', 'Policier': 'Policiers', 'Thriller': 'Thrillers', 'Drame': 'Drames', 'Documentaire': 'Documentaires', 'Western': 'Westerns',
  };

  // Étiquettes qui ne disent rien du contenu
  static final _noise = _r(r'\((multi|vf|vostfr|vost|fr|hd|fhd)\)|\b(multi|fhd|full ?hd|hevc|vod)\b|[|\[\]#*=★●•►◄▶✦_]+');
  static final _kind = _r(r'^(les\s+)?(films?|s[eé]ries?|movies?|tv ?shows?)\b[\s\-–:|]*(?=\S)');
  static final _lead = RegExp(r'^\W*(?:([A-Z]{2,3})\s*[|:\-–/\]]\s*)+');

  /// « FR | FILMS COMÉDIE (MULTI) » → « Comédie ».
  static String clean(String raw) {
    var s = raw.replaceFirst(_lead, '').replaceAll(_noise, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    s = s.replaceFirst(_kind, '').replaceAll(RegExp(r'^[\s\-–:/,.()]+|[\s\-–:/,()]+$'), '').trim();
    if (s.isEmpty) return raw.trim();
    if (s == s.toUpperCase() && s.length > 3) {
      s = s.toLowerCase().replaceAllMapped(_r(r'\b(tv|4k|3d|hd|uhd|hdr|imax|vost|vostfr|vf|bbc|hbo|usa|uk|tnt|mma|ufc|wwe|nba|nfl|rmc|bein)\b'), (m) => m[0]!.toUpperCase());
    }
    return s[0].toUpperCase() + s.substring(1);
  }

  // Le nom du pays, quand la catégorie est celle d'un autre pays (« PT | ACTION » → Portugal)
  static const _countries = {
    'pt': 'Portugal', 'por': 'Portugal', 'portugal': 'Portugal', 'portugais': 'Portugal', 'br': 'Brésil', 'brasil': 'Brésil', 'bresil': 'Brésil',
    'en': 'En anglais', 'uk': 'Royaume-Uni', 'us': 'États-Unis', 'usa': 'États-Unis', 'english': 'En anglais', 'anglais': 'En anglais',
    'es': 'Espagne', 'esp': 'Espagne', 'spain': 'Espagne', 'espagne': 'Espagne', 'espagnol': 'Espagne', 'it': 'Italie', 'ita': 'Italie', 'italia': 'Italie', 'italie': 'Italie', 'italy': 'Italie',
    'de': 'Allemagne', 'ger': 'Allemagne', 'germany': 'Allemagne', 'allemagne': 'Allemagne', 'nl': 'Pays-Bas', 'netherlands': 'Pays-Bas', 'be': 'Belgique', 'belgique': 'Belgique', 'belgium': 'Belgique',
    'ar': 'Arabe', 'arab': 'Arabe', 'arabic': 'Arabe', 'arabe': 'Arabe', 'maroc': 'Maroc', 'ma': 'Maroc', 'algerie': 'Algérie', 'dz': 'Algérie', 'tunisie': 'Tunisie', 'tn': 'Tunisie',
    'tr': 'Turquie', 'turk': 'Turquie', 'turkey': 'Turquie', 'turquie': 'Turquie', 'turc': 'Turquie', 'pl': 'Pologne', 'poland': 'Pologne', 'ro': 'Roumanie', 'romania': 'Roumanie', 'ru': 'Russie', 'russia': 'Russie',
    'in': 'Inde', 'india': 'Inde', 'bollywood': 'Inde', 'kr': 'Corée', 'korea': 'Corée', 'coreen': 'Corée', 'africa': 'Afrique', 'afrique': 'Afrique', 'af': 'Afrique', 'african': 'Afrique',
    'ca': 'Canada', 'canada': 'Canada', 'quebec': 'Canada', 'qc': 'Canada', 'ch': 'Suisse', 'swiss': 'Suisse', 'suisse': 'Suisse', 'al': 'Albanie', 'albania': 'Albanie', 'exyu': 'Ex-Yougoslavie', 'gr': 'Grèce', 'greece': 'Grèce',
    'latino': 'Amérique latine', 'latin': 'Amérique latine', 'latam': 'Amérique latine', 'se': 'Suède', 'sweden': 'Suède', 'dk': 'Danemark', 'no': 'Norvège', 'norway': 'Norvège', 'fi': 'Finlande', 'hu': 'Hongrie', 'cz': 'Tchéquie', 'bg': 'Bulgarie',
  };
  static const _french = {'fr', 'fra', 'france', 'french', 'francais', 'francaise', 'vf', 'vff', 'vfq', 'multi'};

  /// Pays du code écrit devant un nom (« PT | RTP 1 »).
  static String code(String raw) {
    final k = fold(_code.firstMatch(raw)?.group(1) ?? '');
    return k.isEmpty ? '' : _french.contains(k) ? 'France' : _countries[k] ?? '';
  }

  static final _code = RegExp(r'^\W*([A-Z]{2,3})\s*[|:\-–/\]]');

  /// Pays écrit dans un nom : « France », « Portugal »… vide si rien ne le dit.
  /// Les codes courts ne comptent qu'en majuscules et devant (« IT », pas « it »).
  static String country(String raw) {
    final words = raw.split(RegExp(r'[^A-Za-zÀ-ÿ]+')).where((w) => w.isNotEmpty).toList();
    for (final (i, w) in words.indexed) {
      if (w.length <= 3 && (w != w.toUpperCase() || i > 0)) continue;
      final k = fold(w);
      if (_french.contains(k)) return 'France';
      final c = _countries[k];
      if (c != null) return c;
    }
    return '';
  }

  static final Map<bool, (int, List<Shelf>)> _made = {};

  /// Les rayons des films ou des séries, dans l'ordre d'affichage.
  static List<Shelf> of(bool movies) {
    final s = AppState.I, m = _made[movies];
    if (m != null && m.$1 == s.catalogVersion) return m.$2;
    final used = movies ? {for (final x in s.movies) x.categoryId} : {for (final x in s.series) x.categoryId};
    final out = build([for (final c in movies ? s.vodCats : s.seriesCats) if (used.contains(c.id)) c]);
    _made[movies] = (s.catalogVersion, out);
    return out;
  }

  static List<Shelf> build(List<XCategory> cats) {
    final made = <String, Shelf>{};
    void put(String id, String title, String group, XCategory c) => made.putIfAbsent(id, () => Shelf(id, title, group, {})).cats.add(c.id);
    for (final c in cats) {
      final n = c.name, land = country(n), label = clean(n);
      final q = _quality.where((e) => e.$3.hasMatch(n)).firstOrNull;
      final d = _discover.where((e) => e.$3.hasMatch(n)).firstOrNull;
      final p = platforms.where((e) => e.cat.hasMatch(n)).toList();
      final g = GenreTags.of(label);
      if (land.isNotEmpty && land != 'France') {
        put('l:$land', land, 'pays', c);
      } else if (_anime.hasMatch(n)) {
        put('g:Animés', 'Animés japonais', 'genres', c);
      } else if (p.length == 1) {
        put('p:${p.first.id}', p.first.name, 'plateformes', c);
      } else if (q != null) {
        put('q:${q.$1}', q.$2, 'qualite', c);
      } else if (d != null) {
        put('d:${d.$1}', d.$2, 'decouvrir', c);
      } else if (g.isNotEmpty) {
        put('g:${g.first}', _plural[g.first] ?? g.first, 'genres', c);
      } else {
        put('a:${fold(label)}', label, 'autres', c);
      }
    }
    final rank = [for (final g in GenreTags.all) g.$1];
    int at(Shelf x) => x.group == 'genres' ? rank.indexOf(x.id.substring(2)) & 0xff : 0;
    final list = made.values.toList().indexed.toList()
      ..sort((a, b) {
        var r = _order.indexOf(a.$2.group).compareTo(_order.indexOf(b.$2.group));
        if (r == 0) r = at(a.$2).compareTo(at(b.$2));
        return r != 0 ? r : a.$1.compareTo(b.$1);
      });
    return [for (final e in list) e.$2];
  }
}

/// Une chaîne et toutes ses qualités (« TF1 SD », « TF1 HD », « TF1 FHD » n'en font qu'une).
class ChannelGroup {
  final String key, name;
  final List<LiveChannel> all; // la préférée d'abord
  const ChannelGroup(this.key, this.name, this.all);
  LiveChannel get main => all.first;
}

/// Un bouquet du Direct (Généralistes, Sport, Portugal…).
class LiveShelf {
  final String id, title;
  final List<ChannelGroup> channels;
  const LiveShelf(this.id, this.title, this.channels);
}

/// Les chaînes rangées par thème pour la France, par pays pour le reste.
class LiveShelves {
  static const _themes = {
    'general': 'Généralistes', 'cinema': 'Cinéma', 'sport': 'Sport', 'info': 'Info', 'enfants': 'Enfants', 'docs': 'Documentaires', 'musique': 'Musique', 'autres': 'Autres',
  };
  static final _byCat = {
    'sport': Shelves._r(r'sport|foot|bein|dazn'),
    'cinema': Shelves._r(r'cin[eé]|s[eé]rie|movie|film|ocs'),
    'info': Shelves._r(r'\binfos?\b|news|actu'),
    'enfants': Shelves._r(r'enfant|kids|jeunesse|dessin'),
    'docs': Shelves._r(r'docu|d[eé]couverte|culture'),
    'musique': Shelves._r(r'musi|radio|clips?\b'),
    'general': Shelves._r(r'g[eé]n[eé]ral|\btnt\b|nationa'),
  };
  static final _byName = {
    'info': RegExp(r'\b(bfm|lci|cnews|france ?info|france ?24|euronews|tv5 ?monde info|i24|franceinfo|bfmtv)\b'),
    'enfants': RegExp(r'\b(gulli|disney|nickelodeon|nick jr|cartoon|boomerang|tiji|piwi|canal j|teletoon|boing|mangas|tfou|okoo)\b'),
    'docs': RegExp(r'\b(national geographic|nat geo|discovery|planete|ushuaia|histoire|rmc decouverte|toute l histoire|animaux|science|voyage)\b'),
    'cinema': RegExp(r'\b(cine\+?|ocs|canal\+ (cinema|series|box office|grand ecran)|tcm|paramount channel|warner|syfy|13eme rue|serie club|polar\+|action|sundance)\b'),
    'musique': RegExp(r'\b(mtv|mcm|nrj hits|trace|mezzo|melody|cstar)\b'),
  };

  // Ordre de la télé française pour les généralistes
  static final _tnt = {
    for (final (i, n) in const ['tf1', 'france 2', 'france 3', 'canal+', 'france 5', 'm6', 'arte', 'lcp', 'w9', 'tmc', 'tfx', 'gulli', 'bfm tv', 'cnews', 'lci', 'france info', 'cstar', 'france 4', 'tf1 series films', 'l equipe', '6ter', 'rmc story', 'rmc decouverte', 'cherie 25', 'paris premiere', 'rtl9', 'teva', 'ab1', 'tv5 monde'].indexed) n: i
  };

  static final _separator = RegExp(r'([#=*~_\-─━▬★●•])\1{2,}');

  static String _key = '';
  static List<LiveShelf> _made = const [];
  static Map<int, ChannelGroup> _group = const {};

  /// Change quand les bouquets sont prêts.
  static int ready = 0;

  /// Le groupe (toutes les qualités) d'une chaîne.
  static ChannelGroup groupOf(LiveChannel c) {
    all();
    return _group[c.id] ?? ChannelGroup('', cleanName(c.name), [c]);
  }

  /// Une seule fois chaque chaîne, dans l'ordre donné, avec la qualité préférée.
  static List<ChannelGroup> groupsOf(Iterable<LiveChannel> l) {
    final seen = <Object>{};
    return [
      for (final c in l)
        if (seen.add(groupOf(c).key.isEmpty ? c.id : groupOf(c).key)) groupOf(c)
    ];
  }

  /// Nom propre : « FR | TF1 FHD » → « TF1 ».
  static String cleanName(String raw) {
    final s = raw
        .replaceFirst(RegExp(r'^\W*[A-Z]{2,3}\s*[|:\-–/\]]\s*'), '')
        .replaceAll(Spare.quality, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return s.length < 2 ? raw.trim() : s;
  }

  /// Vide pendant le tout premier calcul d'un gros catalogue (fait hors du fil d'affichage).
  static List<LiveShelf> all() {
    final s = AppState.I;
    final key = '${s.catalogVersion}';
    if (key == _key) return _made;
    _key = key;
    final names = {for (final c in s.liveCats) c.id: c.name}, a = (s.channels, names);
    void set(List<(String, String, List<(String, String, List<int>)>)> r) {
      final byId = <int, ChannelGroup>{};
      _made = [
        for (final (id, title, l) in r)
          LiveShelf(id, title, [
            for (final (k, n, ids) in l)
              if ([for (final i in ids) if (s.channelById[i] != null) s.channelById[i]!] case final all when all.isNotEmpty)
                () {
                  final g = ChannelGroup(k, n, all);
                  for (final c in all) {
                    byId[c.id] = g;
                  }
                  return g;
                }(),
          ]),
      ];
      _group = byId;
      ready++;
    }

    if (s.channels.length < 1500) {
      set(sort(a));
      return _made;
    }
    compute(sort, a).then((r) {
      if (key != _key) return;
      set(r);
      s.touch();
    }).catchError((Object _) {
      if (key == _key) set(sort(a));
      s.touch();
    });
    return _made;
  }

  /// (bouquet, nom, [(clé, nom de la chaîne, ses versions, la meilleure d'abord)])
  static List<(String, String, List<(String, String, List<int>)>)> sort((List<LiveChannel>, Map<String, String>) a) {
    final (channels, names) = a;
    final lands = {for (final e in names.entries) e.key: Shelves.country(e.value)};
    final themes = <String, String>{
      for (final e in names.entries) e.key: _byCat.entries.where((t) => t.value.hasMatch(e.value)).firstOrNull?.key ?? '',
    };
    final groups = <String, List<LiveChannel>>{};
    final landOf = <String, String>{};
    for (final c in channels) {
      if (_separator.hasMatch(c.name)) continue; // « ##### FRANCE ##### » : une ligne de séparation du serveur
      final b = Spare.base(cleanName(c.name));
      final own = Shelves.code(c.name), cat = lands[c.categoryId] ?? '';
      var land = own.isNotEmpty ? own : cat;
      if (land.isEmpty) land = 'France'; // rien d'écrit : ici
      final k = '$land|${b.length < 2 ? c.name : b}';
      groups.putIfAbsent(k, () => []).add(c);
      landOf[k] = land;
    }
    final byTheme = <String, List<(String, String, List<int>)>>{}, byLand = <String, List<(String, String, List<int>)>>{};
    for (final e in groups.entries) {
      final l = e.value;
      final order = l.indexed.toList()
        ..sort((a, b) {
          final r = rank(a.$2.name).compareTo(rank(b.$2.name));
          return r != 0 ? r : a.$1.compareTo(b.$1);
        });
      final g = (e.key, cleanName(l.first.name), [for (final x in order) x.$2.id]);
      final land = landOf[e.key]!;
      if (land != 'France') {
        byLand.putIfAbsent(land, () => []).add(g);
        continue;
      }
      final n = fold(g.$2);
      final cat = [for (final c in l) themes[c.categoryId] ?? ''].where((t) => t.isNotEmpty).firstOrNull ?? '';
      final tnt = _tnt.containsKey(n);
      final theme = sportPackOf(l.first.name) != null && !isCanalPlus(l.first.name)
          ? 'sport'
          : _byName.entries.where((t) => t.value.hasMatch(n)).firstOrNull?.key ?? (tnt ? 'general' : cat.isNotEmpty ? cat : 'autres');
      // Les chaînes de la TNT sont aussi dans les généralistes
      if (tnt && theme != 'general') byTheme.putIfAbsent('general', () => []).add(g);
      byTheme.putIfAbsent(theme, () => []).add(g);
    }
    final g = byTheme['general'];
    if (g != null) {
      int at(String n) => _tnt[fold(n)] ?? 99;
      final ordered = g.indexed.toList()
        ..sort((a, b) {
          final r = at(a.$2.$2).compareTo(at(b.$2.$2));
          return r != 0 ? r : a.$1.compareTo(b.$1);
        });
      byTheme['general'] = [for (final e in ordered) e.$2];
    }
    final lone = byTheme.length == 1 && byTheme.containsKey('autres');
    final landNames = byLand.keys.toList()
      ..sort((a, b) => (a == 'Portugal') != (b == 'Portugal') ? (a == 'Portugal' ? -1 : 1) : a.compareTo(b));
    return [
      for (final t in _themes.entries)
        if (byTheme[t.key] != null) ('t:${t.key}', lone ? 'Toutes les chaînes' : t.value, byTheme[t.key]!),
      for (final l in landNames) ('l:$l', l, byLand[l]!),
    ];
  }

  /// Full HD d'abord, la 4K après la HD (trop lourde pour beaucoup de TV), la basse qualité en dernier.
  static int rank(String name) {
    final f = fold(name);
    if (RegExp(r'\b(backup|secours|low|lq)\b').hasMatch(f)) return 5;
    if (RegExp(r'\b(uhd|4k|8k)\b').hasMatch(f)) return 3;
    if (RegExp(r'\b(fhd|1080p?)\b').hasMatch(f)) return 0;
    if (RegExp(r'\b(sd|480p?|576p?)\b').hasMatch(f)) return 4;
    return RegExp(r'\b(hd|720p?)\b').hasMatch(f) ? 1 : 2;
  }

  /// « FHD », « HD », « 4K »… : libellés courts et tous différents.
  static List<String> shortQualities(List<LiveChannel> l) {
    final out = <String>[];
    for (final c in l) {
      var n = switch (rank(c.name)) { 0 => 'FHD', 1 => 'HD', 3 => '4K', 4 => 'SD', 5 => 'Secours', _ => 'Auto' };
      if (out.contains(n) && RegExp(r'\b(hevc|h\.?265|x265)\b').hasMatch(fold(c.name))) n = '$n HEVC';
      for (var k = 2, base = n; out.contains(n); k++) {
        n = '$base $k';
      }
      out.add(n);
    }
    return out;
  }

  /// « Full HD », « 4K »… pour choisir entre les versions d'une chaîne.
  static String qualityOf(String name) {
    final f = fold(name);
    final base = switch (rank(name)) { 0 => 'Full HD', 1 => 'HD', 3 => '4K', 4 => 'SD', 5 => 'Secours', _ => 'Normale' };
    return [base, if (RegExp(r'\b(hevc|h\.?265|x265)\b').hasMatch(f)) 'HEVC', if (RegExp(r'60 ?fps|50 ?fps').hasMatch(f)) 'plus fluide'].join(' · ');
  }
}

/// Contenu des rayons, préparé une fois par catalogue : une seule lecture des dizaines de milliers de titres.
class ShelfContent {
  static final Map<bool, (int, Map<String, List<Object>>)> _made = {};
  static final Map<String, List<Object>> _tops = {};
  static int _topsFor = -1;

  static Map<String, List<Object>> _all(bool movies) {
    final s = AppState.I, m = _made[movies];
    if (m != null && m.$1 == s.catalogVersion) return m.$2;
    final shelves = Shelves.of(movies);
    final of = <String, List<Object>>{}, byCat = <String, List<Object>>{};
    for (final x in shelves) {
      final l = of[x.id] = <Object>[];
      for (final c in x.cats) {
        byCat[c] = l;
      }
    }
    if (movies) {
      for (final m in s.movies) {
        byCat[m.categoryId]?.add(m);
      }
    } else {
      for (final x in s.series) {
        byCat[x.categoryId]?.add(x);
      }
    }
    _made[movies] = (s.catalogVersion, of);
    return of;
  }

  /// Prépare les rayons pendant que l'accueil est affiché, par petits morceaux : la page s'ouvre ensuite d'un coup.
  static Future<void> warm() async {
    final s = AppState.I;
    for (final movies in [true, false]) {
      final v = s.catalogVersion;
      if (_made[movies]?.$1 == v) continue;
      Future<void> breathe() => Future<void>.delayed(const Duration(milliseconds: 2));
      final big = s.movies.length + s.series.length > 4000;
      final byCat = <String, List<Object>>{}, of = <String, List<Object>>{};
      final shelves = Shelves.of(movies);
      if (big) await breathe();
      for (final x in shelves) {
        final l = of[x.id] = <Object>[];
        for (final c in x.cats) {
          byCat[c] = l;
        }
      }
      final List<Object> all = movies ? s.movies : s.series;
      for (var i = 0; i < all.length; i++) {
        if (big && i % 3000 == 2999) await breathe();
        final o = all[i];
        byCat[o is Movie ? o.categoryId : (o as Series).categoryId]?.add(o);
      }
      if (v != s.catalogVersion) return; // catalogue changé entre-temps : ce sera refait
      _made[movies] = (v, of);
      // Les premières lignes, celles qu'on voit en ouvrant
      for (final x in shelves.take(4)) {
        if (big) await breathe();
        if (v == s.catalogVersion) top(movies, x.id);
      }
    }
    LiveShelves.all();
  }

  static List<Object> of(bool movies, String shelf) => _all(movies)[shelf] ?? const [];

  static int _added(Object o) => o is Movie ? o.added : (o as Series).lastModified;

  /// Les plus récents d'un rayon (calculés quand sa ligne arrive à l'écran).
  static List<Object> top(bool movies, String shelf, [int n = 18]) {
    final v = AppState.I.catalogVersion;
    if (_topsFor != v) {
      _topsFor = v;
      _tops.clear();
    }
    return _tops['$movies|$shelf|$n'] ??= topBy(of(movies, shelf), n, _added);
  }
}
