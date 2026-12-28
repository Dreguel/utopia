// Réponses TMDB inventées, construites sur les titres du catalogue chargé.
import 'package:onde/core/app_state.dart';
import 'package:onde/core/models.dart';
import 'package:onde/core/tmdb.dart';

void fauxTmdb() {
  Tmdb.reset();
  Map<String, dynamic> film(Movie m, [String? date]) => {'id': m.id, 'title': showTitle(m.name), 'original_title': '', 'release_date': date ?? '', 'media_type': 'movie', 'vote_count': 500 - m.id % 400, 'character': 'Rôle ${m.id}'};
  Map<String, dynamic> serie(Series x) => {'id': x.id, 'name': showTitle(x.name), 'original_name': '', 'first_air_date': '', 'media_type': 'tv', 'vote_count': 90, 'character': 'Rôle'};
  Tmdb.debugGet = (path, q) {
    final s = AppState.I, p = path.split('/');
    final films = s.movies.take(60).toList(), series = s.series.take(30).toList();
    if (path.startsWith('/search/collection')) return {'results': [{'id': 700 + '${q['query']}'.length, 'name': '${q['query']} - Saga'}]};
    if (path.startsWith('/search/movie')) return {'results': [film(films[1])]};
    if (path.startsWith('/search/tv')) return {'results': [serie(series[1])]};
    if (path.startsWith('/collection/')) {
      final n = int.parse(p[2]) % 7;
      return {
        'name': 'Les Aventuriers du vendredi - Saga', 'poster_path': '',
        'parts': [for (var i = 0; i < 6; i++) film(films[(n * 5 + i * 3) % films.length], '${2001 + i}-05-04'), {'id': 1, 'title': 'Pas encore sorti', 'release_date': '2099-01-01'}],
      };
    }
    if (path.startsWith('/person/')) {
      return {
        'name': 'Actrice Numéro ${p[2]}', 'biography': 'Née un soir de pluie, elle tourne dès ses douze ans. ' * 9, 'birthday': '1975-06-01', 'place_of_birth': 'Bordeaux, France', 'profile_path': '',
        'combined_credits': {'cast': [for (final m in films.take(22)) film(m), for (final x in series.take(5)) serie(x), {...serie(series[9]), 'character': 'Self - Guest'}]},
      };
    }
    if (path.endsWith('credits')) return {'cast': [for (var i = 1; i <= 12; i++) {'id': i, 'name': i == 2 ? 'Jean-Christophe Alexandre de la Rochefoucauld' : 'Acteur Numéro $i', 'character': 'Personnage au nom très long $i', 'profile_path': ''}]};
    if (path.contains('/season/')) return {'overview': 'Résumé de toute la saison ${p[4]}. ' * 4, 'episodes': [for (var i = 1; i <= 30; i++) {'episode_number': i, 'name': 'Titre TMDB $i', 'overview': 'Ce qui se passe dans l’épisode $i. ' * 5}]};
    if (path.endsWith('/recommendations') || path.endsWith('/similar')) {
      return {'results': p[1] == 'movie' ? [for (final m in films.skip(20)) film(m)] : [for (final x in series.skip(8)) serie(x)]};
    }
    if (path.startsWith('/movie/')) return {'belongs_to_collection': {'id': 703}};
    return null;
  };
}
