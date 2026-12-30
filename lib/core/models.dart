// Modèles de données Xtream Codes + helpers de parsing tolérants
// (les serveurs Xtream renvoient souvent des nombres en texte, des null, etc.)

const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'å': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'î': 'i', 'ï': 'i', 'í': 'i', 'ì': 'i', 'ô': 'o', 'ö': 'o', 'ó': 'o', 'ò': 'o', 'õ': 'o', 'ø': 'o',
  'û': 'u', 'ü': 'u', 'ú': 'u', 'ù': 'u', 'ÿ': 'y', 'ý': 'y', 'ñ': 'n', 'š': 's', 'ş': 's', 'ž': 'z', 'č': 'c', 'ć': 'c', 'ı': 'i', 'ğ': 'g', 'œ': 'oe', 'æ': 'ae', '’': "'",
};
final _notAscii = RegExp(r'[^\x00-\x7F]');

/// Minuscules sans accents, pour comparer et chercher.
String fold(String s) {
  final l = s.toLowerCase();
  return l.contains(_notAscii) ? l.replaceAllMapped(_notAscii, (m) => _accents[m[0]] ?? m[0]!) : l;
}

/// Les [n] plus grands d'une liste, sans trier les dizaines de milliers d'autres.
List<T> topBy<T>(Iterable<T> items, int n, num Function(T) key) {
  // On garde une petite réserve, triée et raccourcie quand elle déborde : rapide même si la liste
  // arrive dans le pire ordre (du plus ancien au plus récent)
  final keep = <(num, int, T)>[], most = n * 3 + 64;
  num least = double.negativeInfinity;
  var i = 0;
  void trim() {
    keep.sort((a, b) => a.$1 == b.$1 ? a.$2 - b.$2 : b.$1.compareTo(a.$1));
    if (keep.length <= n) return;
    keep.length = n;
    if (n > 0) least = keep.last.$1;
  }

  for (final x in items) {
    final k = key(x);
    if (k <= least) continue;
    keep.add((k, i++, x));
    if (keep.length >= most) trim();
  }
  trim();
  return [for (final e in keep) e.$3];
}

String asStr(dynamic v) {
  if (v == null) return '';
  return texteSain(v.toString());
}

final _yearRe = RegExp(r'(19|20)\d{2}');

/// Année d'une date du serveur, quelle que soit son écriture (« 2020-02-01 », « 12/03/2020 »…).
String yearOf(String date) => _yearRe.firstMatch(date)?.group(0) ?? '';

/// Retire les moitiés d'emoji (noms coupés par le serveur) : elles empêchent d'afficher le texte.
String texteSain(String s) {
  var seul = false;
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    if (c & 0xF800 != 0xD800) continue;
    if (c < 0xDC00 && i + 1 < s.length && s.codeUnitAt(i + 1) & 0xFC00 == 0xDC00) {
      i++;
    } else {
      seul = true;
      break;
    }
  }
  return seul ? String.fromCharCodes(s.runes.where((r) => r & 0xFFFFF800 != 0xD800)) : s;
}

int asInt(dynamic v) {
  if (v == null) return 0;
  if (v is int) return v;
  if (v is double) return v.isFinite ? v.round() : 0;
  final d = double.tryParse(v.toString().trim());
  return int.tryParse(v.toString().trim()) ?? (d != null && d.isFinite ? d.round() : 0); // « NaN », « Infinity »…
}

double asDouble(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final d = double.tryParse(v.toString().trim().replaceAll(',', '.'));
  return d != null && d.isFinite ? d : 0;
}

String firstNonEmpty(List<dynamic> values) {
  for (final v in values) {
    final s = asStr(v).trim();
    if (s.isNotEmpty && s != 'null') return s;
  }
  return '';
}

String imageFrom(dynamic v) {
  if (v is List) {
    for (final e in v) {
      final s = asStr(e).trim();
      if (s.startsWith('http')) return s;
    }
    return '';
  }
  final s = asStr(v).trim();
  return s.startsWith('http') ? s : '';
}

class Account {
  final String name;
  final String server; // ex: http://exemple.com:8080 (sans slash final)
  final String username;
  final String password;

  Account({required this.name, required this.server, required this.username, required this.password});

  String get id => '$server|$username';

  Map<String, dynamic> toJson() => {'name': name, 'server': server, 'username': username, 'password': password};

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        name: asStr(j['name']),
        server: asStr(j['server']),
        username: asStr(j['username']),
        password: asStr(j['password']),
      );

  static String normalizeServer(String input) {
    var s = input.trim();
    if (s.isEmpty) return s;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    // On retire un éventuel chemin (player_api.php, get.php...) collé par l'utilisateur
    final uri = Uri.tryParse(s);
    if (uri != null && uri.host.isNotEmpty) {
      s = '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }
}

class XCategory {
  final String id;
  final String name;
  XCategory(this.id, this.name);

  factory XCategory.fromJson(Map<String, dynamic> j) => XCategory(asStr(j['category_id']), asStr(j['category_name']).trim());
}

class LiveChannel {
  final int id;
  final String name;
  final String logo;
  final String categoryId;
  final String epgId;
  final int num;
  final bool hasArchive;
  final int archiveDays; // nombre de jours de replay

  LiveChannel({
    required this.id,
    required this.name,
    required this.logo,
    required this.categoryId,
    required this.epgId,
    required this.num,
    required this.hasArchive,
    this.archiveDays = 0,
  });

  factory LiveChannel.fromJson(Map<String, dynamic> j) => LiveChannel(
        id: asInt(j['stream_id']),
        name: asStr(j['name']).trim(),
        logo: imageFrom(j['stream_icon']),
        categoryId: asStr(j['category_id']),
        epgId: asStr(j['epg_channel_id']),
        num: asInt(j['num']),
        hasArchive: asInt(j['tv_archive']) == 1,
        archiveDays: asInt(j['tv_archive_duration']),
      );
}

class Movie {
  /// Année écrite dans le nom (« Titre (2024) »), vide sinon.
  String get year => _inName.firstMatch(name)?.group(1) ?? '';
  static final _inName = RegExp(r'\(((?:19|20)\d{2})\)');

  final int id;
  final String name;
  final String poster;
  final String categoryId;
  final double rating;
  final String extension;
  final int added;

  Movie({
    required this.id,
    required this.name,
    required this.poster,
    required this.categoryId,
    required this.rating,
    required this.extension,
    required this.added,
  });

  factory Movie.fromJson(Map<String, dynamic> j) => Movie(
        id: asInt(j['stream_id']),
        name: asStr(j['name']).trim(),
        poster: imageFrom(j['stream_icon']),
        categoryId: asStr(j['category_id']),
        rating: asDouble(j['rating']),
        extension: firstNonEmpty([j['container_extension'], 'mp4']),
        added: asInt(j['added']),
      );
}

class Series {
  final int id;
  final String name;
  final String poster;
  final String categoryId;
  final double rating;
  final String plot;
  final String genre;
  final String year;
  final String backdrop;
  final int lastModified;
  final int tmdb; // identifiant TMDB si le serveur le donne (0 sinon)

  Series({
    required this.id,
    required this.name,
    required this.poster,
    required this.categoryId,
    required this.rating,
    required this.plot,
    required this.genre,
    required this.year,
    required this.backdrop,
    required this.lastModified,
    this.tmdb = 0,
  });

  factory Series.fromJson(Map<String, dynamic> j) => Series(
        id: asInt(j['series_id']),
        name: asStr(j['name']).trim(),
        poster: imageFrom(j['cover']),
        categoryId: asStr(j['category_id']),
        rating: asDouble(j['rating']),
        plot: asStr(j['plot']).trim(),
        genre: asStr(j['genre']).trim(),
        year: firstNonEmpty([j['year'], j['releaseDate'], j['release_date']]),
        backdrop: imageFrom(j['backdrop_path']),
        lastModified: asInt(j['last_modified']),
        tmdb: asInt(j['tmdb'] ?? j['tmdb_id']),
      );
}

class MovieInfo {
  final String plot;
  final String genre;
  final String cast;
  final String director;
  final String releaseDate;
  final String duration;
  final String backdrop;
  final String poster;
  final double rating;
  final String trailer;
  final int tmdb;

  MovieInfo({
    required this.plot,
    required this.genre,
    required this.cast,
    required this.director,
    required this.releaseDate,
    required this.duration,
    required this.backdrop,
    required this.poster,
    required this.rating,
    required this.trailer,
    this.tmdb = 0,
  });

  factory MovieInfo.fromJson(dynamic raw) {
    final j = (raw is Map && raw['info'] is Map) ? Map<String, dynamic>.from(raw['info']) : <String, dynamic>{};
    return MovieInfo(
      plot: firstNonEmpty([j['plot'], j['description']]),
      genre: asStr(j['genre']),
      cast: firstNonEmpty([j['cast'], j['actors']]),
      director: asStr(j['director']),
      releaseDate: firstNonEmpty([j['releasedate'], j['release_date'], j['year']]),
      duration: asStr(j['duration']),
      backdrop: imageFrom(j['backdrop_path']),
      poster: firstNonEmpty([imageFrom(j['movie_image']), imageFrom(j['cover_big'])]),
      rating: asDouble(j['rating']),
      trailer: asStr(j['youtube_trailer']),
      tmdb: asInt(j['tmdb_id'] ?? j['tmdb']),
    );
  }
}

class Episode {
  final String id;
  final int season;
  final int number;
  final String title;
  final String extension;
  final String plot;
  final String image;
  final int durationSecs;

  Episode({
    required this.id,
    required this.season,
    required this.number,
    required this.title,
    required this.extension,
    required this.plot,
    required this.image,
    required this.durationSecs,
  });

  factory Episode.fromJson(Map<String, dynamic> j, int seasonFallback) {
    final info = j['info'] is Map ? Map<String, dynamic>.from(j['info']) : <String, dynamic>{};
    final s = asInt(j['season']);
    return Episode(
      id: asStr(j['id']),
      season: s == 0 ? seasonFallback : s,
      number: asInt(j['episode_num']),
      title: asStr(j['title']).trim(),
      extension: firstNonEmpty([j['container_extension'], 'mp4']),
      plot: asStr(info['plot']).trim(),
      image: imageFrom(info['movie_image']),
      durationSecs: asInt(info['duration_secs']),
    );
  }
}

class SeriesInfo {
  final String plot;
  final String cast;
  final String genre;
  final String backdrop;
  final String releaseDate;
  final Map<int, List<Episode>> seasons;
  final int tmdb;
  final String trailer;

  SeriesInfo({
    required this.plot,
    required this.cast,
    required this.genre,
    required this.backdrop,
    required this.releaseDate,
    required this.seasons,
    this.tmdb = 0,
    this.trailer = '',
  });

  factory SeriesInfo.fromJson(dynamic raw) {
    final root = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final info = root['info'] is Map ? Map<String, dynamic>.from(root['info']) : <String, dynamic>{};
    final seasons = <int, List<Episode>>{};
    final eps = root['episodes'];
    void addList(dynamic list, int seasonNum) {
      if (list is! List) return;
      for (final e in list) {
        if (e is Map) {
          final ep = Episode.fromJson(Map<String, dynamic>.from(e), seasonNum);
          seasons.putIfAbsent(ep.season, () => []).add(ep);
        }
      }
    }

    if (eps is Map) {
      eps.forEach((k, v) => addList(v, asInt(k)));
    } else if (eps is List) {
      // Certains serveurs renvoient une liste de listes
      for (var i = 0; i < eps.length; i++) {
        addList(eps[i], i + 1);
      }
    }
    for (final list in seasons.values) {
      list.sort((a, b) => a.number.compareTo(b.number));
    }
    return SeriesInfo(
      plot: asStr(info['plot']).trim(),
      cast: asStr(info['cast']).trim(),
      genre: asStr(info['genre']).trim(),
      backdrop: imageFrom(info['backdrop_path']),
      releaseDate: firstNonEmpty([info['releaseDate'], info['release_date']]),
      seasons: seasons,
      tmdb: asInt(info['tmdb'] ?? info['tmdb_id']),
      trailer: asStr(info['youtube_trailer']),
    );
  }
}

class EpgEntry {
  final String title;
  final String description;
  final DateTime start;
  final DateTime end;
  final String rawStart; // heure de début telle que donnée par le serveur (pour le replay)
  final bool archive; // disponible en replay

  EpgEntry(this.title, this.description, this.start, this.end, {this.rawStart = '', this.archive = false});

  bool get isNow {
    final n = DateTime.now();
    return n.isAfter(start) && n.isBefore(end);
  }

  double get progress {
    final total = end.difference(start).inSeconds;
    if (total <= 0) return 0;
    return (DateTime.now().difference(start).inSeconds / total).clamp(0.0, 1.0);
  }
}

class AccountStatus {
  final String status;
  final DateTime? expires;
  final int activeConnections;
  final int maxConnections;

  AccountStatus(this.status, this.expires, this.activeConnections, this.maxConnections);
}

/// Ce qu'on donne au lecteur.
enum MediaKind { live, movie, episode }

class PlayItem {
  final MediaKind kind;
  final String key; // identifiant unique pour la reprise / favoris
  final String title;
  final String subtitle;
  final String image;
  final List<String> urls; // URL principale + secours
  final int? streamId; // pour l'EPG en live
  final String plot; // résumé de l'épisode (infos en pause)
  final Map<String, dynamic> meta; // infos pour "continuer à regarder"

  PlayItem({
    required this.kind,
    required this.key,
    required this.title,
    this.subtitle = '',
    this.image = '',
    required this.urls,
    this.streamId,
    this.plot = '',
    this.meta = const {},
  });
}

/// Profil (chacun a son « Continuer à regarder », ses favoris, ses chaînes récentes).
class Profile {
  final String id;
  String name;
  int color; // index dans la palette d'avatars
  int icon; // index dans les dessins d'avatar, -1 = initiale du prénom
  bool kids; // profil enfant : contenus adultes toujours masqués

  Profile({required this.id, required this.name, this.color = 0, this.icon = -1, this.kids = false});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color, 'icon': icon, 'kids': kids};

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: asStr(j['id']),
        name: asStr(j['name']),
        color: asInt(j['color']),
        icon: j['icon'] == null ? -1 : asInt(j['icon']),
        kids: j['kids'] == true,
      );
}

/// Une liste créée par le profil (« Avec maman », « Horreur »…).
class UserList {
  final String id;
  String name;
  final List<String> keys;
  UserList(this.id, this.name, this.keys);
  factory UserList.fromJson(Map j) => UserList(asStr(j['id']), asStr(j['name']), [
        for (final k in j['keys'] is List ? j['keys'] as List : const []) '$k'
      ]);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'keys': keys};
}
