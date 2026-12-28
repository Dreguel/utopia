import 'app_state.dart';
import 'models.dart';
import 'tmdb.dart';

/// Une ligne de l'accueil : des films ou des séries d'un même genre.
class GenreRow {
  final String title;
  final List<Movie> movies;
  final List<Series> series;
  const GenreRow(this.title, {this.movies = const [], this.series = const []});
  int get count => movies.length + series.length;
}

/// Lignes par genre de l'accueil. Les catégories du serveur (« 100% DOLBY VISION », « UHD IMAX », « 3D »,
/// « FILMS RÉCEMMENT AJOUTÉS » en double…) disent comment le fichier est rangé, pas ce qu'on a envie de
/// voir : on prend les titres populaires de chaque genre et on garde ceux qui sont sur le serveur.
class Genres {
  static const _all = [
    ('Action et aventure', 'movie', '28|12', r'action|aventure'),
    ('Comédies', 'movie', '35', r'com[eé]die|humour'),
    ('Séries policières', 'tv', '80', r'polici|crime|thriller'),
    ('Thrillers', 'movie', '53|80', r'thriller|polici|crime|suspense'),
    ('Séries fantastiques et science-fiction', 'tv', '10765', r'fantast|science|sci.?fi|s-?f\b'),
    ('À voir en famille', 'movie', '10751', r'famil|enfant|animation|kids|jeunesse'),
    ('Science-fiction et fantastique', 'movie', '878|14', r'science|sci.?fi|fantast|s-?f\b'),
    ('Séries comiques', 'tv', '35', r'com[eé]die|humour|sitcom'),
    ('Drames', 'movie', '18', r'drame|drama'),
    ('Séries dramatiques', 'tv', '18', r'drame|drama'),
    ('Horreur', 'movie', '27', r'horreur|horror|[eé]pouvante'),
  ];

  /// Profil enfant : pas d'horreur ni de policiers sur l'accueil.
  static const _kids = [
    ('À voir en famille', 'movie', '10751', r'famil|enfant|animation|kids|jeunesse'),
    ('Séries pour enfants', 'tv', '10762|16', r'enfant|kids|jeunesse|dessins?.anim|animation'),
  ];

  static const _least = 6, _most = 30;

  /// Rangements techniques du serveur : jamais une ligne de l'accueil.
  static final technical = RegExp(
      r'r[eé]cent|ajout|nouveau|4k|uhd|hdr|dolby|imax|\b3d\b|\bfhd\b|hevc|multi\b|vost|oscar|netflix|prime|disney|hbo|apple|paramount|starz|hulu|canal|crunchyroll|anim[eé]s?\b|manga|adult|xxx|\+18',
      caseSensitive: false);

  static Future<List<GenreRow>> load() async {
    final s = AppState.I, version = s.catalogVersion;
    final rows = <GenreRow>[];
    // Un titre n'apparaît qu'une fois : la même affiche sur trois lignes de suite n'apporte rien
    final seenM = <int>{}, seenS = <int>{};
    if (Tmdb.available) await TitleIndex.ensure();
    for (final (title, type, ids, words) in s.profile.kids ? _kids : _all) {
      if (version != s.catalogVersion) return const [];
      final movies = <Movie>[], series = <Series>[];
      if (Tmdb.available) {
        final found = await Tmdb.discover(type, {'with_genres': ids, 'vote_count.gte': type == 'tv' ? '80' : '250', if (type == 'tv' || ids == '10751') 'without_original_language': 'ja'}, pages: 3);
        for (final (i, it) in found.indexed) {
          await TitleIndex.breathe(i);
          if (type == 'movie') {
            final m = TitleIndex.movie(it);
            if (m != null && !seenM.contains(m.id) && !movies.contains(m)) movies.add(m);
          } else {
            final x = TitleIndex.series(it);
            if (x != null && !seenS.contains(x.id) && !series.contains(x)) series.add(x);
          }
        }
      }
      if (movies.length + series.length < _least) {
        // Pas d'internet ou titres introuvables : la catégorie du serveur qui porte ce genre
        final re = RegExp(words, caseSensitive: false);
        bool good(XCategory c) => re.hasMatch(c.name) && !technical.hasMatch(c.name);
        if (type == 'movie') {
          final cats = {for (final c in s.vodCats) if (good(c)) c.id};
          movies.addAll(s.movies.where((m) => cats.contains(m.categoryId) && !seenM.contains(m.id) && !movies.contains(m)).take(_most));
        } else {
          final cats = {for (final c in s.seriesCats) if (good(c)) c.id};
          series.addAll(s.series.where((x) => cats.contains(x.categoryId) && !seenS.contains(x.id) && !series.contains(x)).take(_most));
        }
      }
      if (movies.length + series.length < _least) continue;
      final row = GenreRow(title, movies: movies.take(_most).toList(), series: series.take(_most).toList());
      seenM.addAll(row.movies.map((m) => m.id));
      seenS.addAll(row.series.map((x) => x.id));
      rows.add(row);
    }
    return rows;
  }
}
