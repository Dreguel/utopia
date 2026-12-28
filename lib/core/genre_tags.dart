import 'app_state.dart';
import 'models.dart';

/// Reconnaît un genre dans ce que dit le serveur (« Action / Aventure », « FR| POLICIER », « Comedy »).
class GenreTags {
  /// (nom affiché, genres TMDB des films, genres TMDB des séries, mots)
  static final all = <(String, String, String, RegExp)>[
    for (final (n, m, t, w) in const [
      ('Action', '28', '10759', r'\baction'),
      ('Aventure', '12', '10759', r'aventure|adventure'),
      ('Comédie', '35', '35', r'com[eé]d|humour|sitcom'),
      ('Policier', '80', '80', r'polici|crime|enqu[eê]te'),
      ('Thriller', '53', '9648', r'thriller|suspense|myst[eè]re|mystery'),
      ('Science-fiction', '878', '10765', r'science.?fic|sci.?fi|\bs-?f\b'),
      ('Fantastique', '14', '10765', r'fantas'),
      ('Horreur', '27', '9648', r'horreur|horror|[eé]pouvante'),
      ('Drame', '18', '18', r'drame|drama'),
      ('Romance', '10749', '10766', r'romance|romantique|amour'),
      ('Animation', '16', '16', r'anim[ae]|dessin|manga|cartoon'),
      ('Famille', '10751', '10751', r'famil|enfant|kids|jeunesse|children'),
      ('Documentaire', '99', '99', r'docu'),
      ('Guerre', '10752', '10768', r'guerre|\bwar\b'),
      ('Western', '37', '37', r'western'),
      ('Histoire', '36', '10768', r'histori|biopic|biograph'),
      ('Musique', '10402', '10764', r'music|musique|concert'),
    ])
      (n, m, t, RegExp(w, caseSensitive: false)),
  ];

  static List<String> of(String text) => text.isEmpty ? const [] : [for (final g in all) if (g.$4.hasMatch(text)) g.$1];

  static int _version = -1;
  static Map<String, List<String>> _cats = {};

  /// Genres d'une catégorie du serveur, retenus (il y en a une centaine pour 60 000 titres).
  static List<String> ofCategory(String type, String id) {
    final s = AppState.I;
    if (_version != s.catalogVersion) {
      _version = s.catalogVersion;
      _cats = {
        for (final c in s.vodCats) 'vod:${c.id}': of(c.name),
        for (final c in s.seriesCats) 'series:${c.id}': of(c.name),
      };
    }
    return _cats['$type:$id'] ?? const [];
  }

  static List<String> ofMovie(Movie m) {
    final info = AppState.I.cachedMovieInfo(m.id);
    final known = of(info?.genre ?? '');
    return known.isNotEmpty ? known : ofCategory('vod', m.categoryId);
  }

  static List<String> ofSeries(Series x) {
    final known = of(x.genre);
    return known.isNotEmpty ? known : ofCategory('series', x.categoryId);
  }

  /// « movie:12 » ou « series:34 ».
  static List<String> ofKey(String key) {
    final id = int.tryParse(key.substring(key.indexOf(':') + 1));
    if (key.startsWith('movie:')) {
      final m = AppState.I.movieById[id];
      return m == null ? const [] : ofMovie(m);
    }
    if (key.startsWith('series:')) {
      final x = AppState.I.seriesById[id];
      return x == null ? const [] : ofSeries(x);
    }
    return const [];
  }
}
