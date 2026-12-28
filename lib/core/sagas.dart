import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'models.dart';
import 'tmdb.dart';

/// Une saga : les films de l'abonnement, dans l'ordre de sortie.
class Saga {
  final int id;
  final String name, poster;
  final int total; // films sortis, présents ou non sur le serveur
  final List<(int, Movie)> films; // numéro dans la saga, film
  const Saga(this.id, this.name, this.poster, this.total, this.films);

  /// Le premier pas encore vu (ou le premier).
  int get next {
    final i = films.indexWhere((f) => !AppState.I.isWatched('movie:${f.$2.id}'));
    return i < 0 ? 0 : i;
  }
}

class Sagas {
  /// Recherchées par leur nom : TMDB donne la vraie liste des films, à jour.
  static const _known = [
    'Harry Potter', 'Star Wars', 'Le Seigneur des anneaux', 'Le Hobbit', 'James Bond', 'Fast and Furious', 'Jurassic Park', 'Indiana Jones',
    'Pirates des Caraïbes', 'Mission : Impossible', 'Matrix', 'Hunger Games', 'Twilight', 'John Wick', 'Rocky', 'Creed', 'Rambo', 'Alien', 'Predator',
    'Terminator', 'Die Hard', 'Retour vers le futur', 'Le Parrain', 'Jason Bourne', 'The Dark Knight', 'Spider-Man', 'X-Men', 'Avengers', 'Iron Man',
    'Thor', 'Captain America', 'Les Gardiens de la galaxie', 'Deadpool', 'Venom', 'Transformers', 'La Planète des singes', 'Mad Max', 'Men in Black',
    'Maman, j’ai raté l’avion', 'Toy Story', 'Shrek', 'L’Âge de glace', 'Moi, moche et méchant', 'Les Minions', 'Dragons', 'Kung Fu Panda', 'Madagascar',
    'Hôtel Transylvanie', 'Cars', 'Astérix et Obélix', 'Taxi', 'Saw', 'Conjuring', 'Scream', 'Insidious', 'Avatar', 'Dune', 'Kingsman', 'Ocean',
    'Bad Boys', 'Very Bad Trip', 'American Pie', 'Sherlock Holmes', 'Le Labyrinthe', 'Divergente', 'Narnia', 'La Nuit au musée', 'Paddington', 'Sonic',
  ];

  static final _mem = <int, Saga?>{};
  static int _version = -1;

  static Future<Saga?> byId(int id) async {
    if (_version != AppState.I.catalogVersion) {
      _mem.clear();
      _version = AppState.I.catalogVersion;
    }
    if (_mem.containsKey(id)) return _mem[id];
    final c = await Tmdb.collection(id);
    if (c == null) return null;
    await TitleIndex.ensure();
    final films = <(int, Movie)>[], seen = <int>{};
    for (final (i, it) in c.parts.indexed) {
      final m = TitleIndex.movie(it, strict: true);
      if (m != null && seen.add(m.id)) films.add((i + 1, m));
    }
    return _mem[id] = films.length < 2 ? null : Saga(id, c.name, c.poster, c.parts.length, films);
  }

  static Future<Saga?> ofMovie(Movie m, int tmdb) async {
    if (!Tmdb.available) return null;
    final id = await Tmdb.collectionOf(tmdb > 0 ? tmdb : await Tmdb.findMovie(m.name, yearOf(m.name)) ?? 0);
    return id <= 0 ? null : byId(id);
  }

  /// Toutes les sagas de l'abonnement. [onSome] : au fur et à mesure (une par une, cela prend quelques secondes).
  static Future<List<Saga>> all({void Function(List<Saga>)? onSome}) async {
    if (!Tmdb.available) return const [];
    final prefs = await SharedPreferences.getInstance();
    const k = 'tmdb.sagas';
    var ids = <int>[];
    try {
      final j = jsonDecode(prefs.getString(k) ?? '{}') as Map;
      if (DateTime.now().millisecondsSinceEpoch - asInt(j['at']) < 30 * 24 * 3600 * 1000) ids = [for (final i in j['ids'] as List) asInt(i)];
    } catch (_) {}
    if (ids.isEmpty) {
      for (var i = 0; i < _known.length; i += 6) {
        final got = await Future.wait([for (final n in _known.skip(i).take(6)) Tmdb.findCollection(n)]);
        ids.addAll([for (final g in got) if (g != null && !ids.contains(g)) g]);
      }
      if (ids.length > _known.length ~/ 2) {
        await prefs.setString(k, jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'ids': ids}));
      }
    }
    final out = <Saga>[];
    for (var i = 0; i < ids.length; i += 6) {
      final got = await Future.wait(ids.skip(i).take(6).map(byId));
      out.addAll(got.whereType<Saga>());
      onSome?.call([...out]);
    }
    return out;
  }
}
