import 'package:flutter/material.dart';

import 'app_state.dart';
import 'mcu.dart';
import 'models.dart';
import 'tmdb.dart';

/// Une plateforme de streaming (Netflix, Disney+…) : on range les films et séries
/// du serveur selon l'endroit où ils sont diffusés.
class StreamPlatform {
  final String id;
  final String name;
  final int tmdb; // identifiant « watch provider » TMDB (France)
  final RegExp cat; // catégories du serveur qui portent ce nom
  final List<Color> colors; // couleurs de la vignette (pas de logo officiel)
  const StreamPlatform(this.id, this.name, this.tmdb, this.cat, this.colors);
}

final platforms = <StreamPlatform>[
  StreamPlatform('netflix', 'Netflix', 8, RegExp(r'netflix|\bnf\b', caseSensitive: false), const [Color(0xFF8E0B12), Color(0xFF1A0204)]),
  StreamPlatform('prime', 'Prime Video', 119, RegExp(r'prime|amazon', caseSensitive: false), const [Color(0xFF1A98FF), Color(0xFF06243F)]),
  StreamPlatform('disney', 'Disney+', 337, RegExp(r'disney', caseSensitive: false), const [Color(0xFF1B3B9C), Color(0xFF07112E)]),
  StreamPlatform('apple', 'Apple TV+', 350, RegExp(r'apple\s*tv', caseSensitive: false), const [Color(0xFF6B6B70), Color(0xFF111113)]),
  StreamPlatform('canal', 'Canal+', 381, RegExp(r'canal\s*\+|canal plus|mycanal', caseSensitive: false), const [Color(0xFF3A3A3A), Color(0xFF050505)]),
  StreamPlatform('max', 'Max', 1899, RegExp(r'\bmax\b|hbo', caseSensitive: false), const [Color(0xFF2F2BE0), Color(0xFF0B0A3A)]),
  StreamPlatform('paramount', 'Paramount+', 531, RegExp(r'paramount', caseSensitive: false), const [Color(0xFF0B5FFF), Color(0xFF041A4A)]),
  StreamPlatform('crunchyroll', 'Crunchyroll', 283, RegExp(r'crunchyroll|anime', caseSensitive: false), const [Color(0xFFF47521), Color(0xFF3A1704)]),
];

class PlatformContent {
  final List<Movie> movies;
  final List<Series> series;
  const PlatformContent(this.movies, this.series);
  int get count => movies.length + series.length;
}

class Platforms extends ChangeNotifier {
  Platforms._();
  static final I = Platforms._();

  int _version = -1;
  bool _loading = false;
  final Map<String, PlatformContent> _byId = {};

  PlatformContent of(String id) => _byId[id] ?? const PlatformContent([], []);

  /// Logo officiel (image fournie par TMDB) de chaque plateforme, s'il est connu.
  final Map<String, String> logos = {};

  /// Animés (japonais) de ton serveur : séries et films.
  PlatformContent anime = const PlatformContent([], []);
  static final _animeCat = RegExp(r'(?<!dessins? )anim[eé]|manga|crunchyroll|\badn\b', caseSensitive: false);

  /// Marvel : ton marathon, dans l'ordre de ta liste (pas une plateforme de streaming).
  static final marvel = StreamPlatform('marvel', 'Marvel', 0, RegExp(r'^$'), const [Color(0xFFE62429), Color(0xFF3A0507)]);

  /// Plateformes qui ont au moins quelques titres sur ton serveur (Marvel juste après Disney+).
  List<StreamPlatform> get available {
    final out = <StreamPlatform>[];
    for (final p in platforms) {
      if (of(p.id).count >= 3) out.add(p);
      if (p.id == 'disney' && Mcu.foundCount >= 3) out.add(marvel);
    }
    return out;
  }

  int countOf(String id) => id == 'marvel' ? Mcu.foundCount : of(id).count;

  /// Calcule (une fois par catalogue) : catégories du serveur nommées d'après la plateforme,
  /// puis titres populaires de la plateforme (TMDB) retrouvés dans ton catalogue.
  Future<void> ensure() async {
    final s = AppState.I;
    if (_version == s.catalogVersion || _loading || s.movies.isEmpty && s.series.isEmpty) return;
    _loading = true;
    final v = s.catalogVersion;
    try {
      await TitleIndex.ensure();
      for (final p in platforms) {
        final mIds = <int>{}, sIds = <int>{};
        final movies = <Movie>[], series = <Series>[];
        // « Action (Netflix | Prime | Disney…) » range tout ensemble : elle ne dit pas d'où vient chaque titre
        bool only(String n) => p.cat.hasMatch(n) && platforms.where((x) => x.cat.hasMatch(n)).length == 1;
        final mCats = {for (final c in s.vodCats) if (only(c.name)) c.id};
        final sCats = {for (final c in s.seriesCats) if (only(c.name)) c.id};
        if (Tmdb.available) {
          for (final (i, it) in (await Tmdb.provider('movie', p.tmdb)).indexed) {
            await TitleIndex.breathe(i);
            final m = TitleIndex.movie(it);
            if (m != null && mIds.add(m.id)) movies.add(m);
          }
          for (final (i, it) in (await Tmdb.provider('tv', p.tmdb)).indexed) {
            await TitleIndex.breathe(i);
            final x = TitleIndex.series(it);
            if (x != null && sIds.add(x.id)) series.add(x);
          }
        }
        if (mCats.isNotEmpty) {
          for (final m in s.movies) {
            if (mCats.contains(m.categoryId) && mIds.add(m.id)) movies.add(m);
          }
        }
        if (sCats.isNotEmpty) {
          for (final x in s.series) {
            if (sCats.contains(x.categoryId) && sIds.add(x.id)) series.add(x);
          }
        }
        _byId[p.id] = PlatformContent(movies, series);
        // Rend la main à l'affichage entre deux plateformes (tout d'un bloc = saccade au démarrage)
        if (Tmdb.key.isNotEmpty) await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      // Logos officiels
      if (Tmdb.available) {
        final l = await Tmdb.providerLogos();
        for (final p in platforms) {
          final u = l[p.tmdb];
          if (u != null) logos[p.id] = u;
        }
      }
      // Animés : catégories « anime / manga » du serveur + animés japonais populaires (TMDB)
      final am = <Movie>[], as_ = <Series>[];
      final amIds = <int>{}, asIds = <int>{};
      if (Tmdb.available) {
        const ja = {'with_genres': '16', 'with_original_language': 'ja'};
        for (final it in await Tmdb.discover('tv', ja, pages: 5)) {
          final x = TitleIndex.series(it);
          if (x != null && asIds.add(x.id)) as_.add(x);
        }
        for (final it in await Tmdb.discover('movie', ja, pages: 3)) {
          final m = TitleIndex.movie(it);
          if (m != null && amIds.add(m.id)) am.add(m);
        }
      }
      final aSc = {for (final c in s.seriesCats) if (_animeCat.hasMatch(c.name)) c.id};
      final aMc = {for (final c in s.vodCats) if (_animeCat.hasMatch(c.name)) c.id};
      for (final x in s.series) {
        if (aSc.contains(x.categoryId) && asIds.add(x.id)) as_.add(x);
      }
      for (final m in s.movies) {
        if (aMc.contains(m.categoryId) && amIds.add(m.id)) am.add(m);
      }
      anime = PlatformContent(am, as_);
      await Mcu.matches();
      if (Tmdb.available) {
        final ml = await Tmdb.companyLogo(420);
        if (ml != null) logos['marvel'] = ml;
      }
      _version = v;
      notifyListeners();
    } catch (_) {
    } finally {
      _loading = false;
    }
  }
}
