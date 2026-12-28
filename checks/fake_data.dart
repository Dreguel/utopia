// Données factices partagées par les tests et les captures d'écran.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/models.dart';
import 'package:onde/core/segments.dart';
import 'package:onde/core/tmdb.dart';
import 'package:onde/core/watch_log.dart';
import 'package:onde/core/xtream_api.dart';
class Device {
  final String name;
  final double w, h, dpr;
  const Device(this.name, this.w, this.h, this.dpr);
  bool get tv => w >= 900;
}

const devices = [
  Device('iPhone SE', 320, 568, 2),
  Device('iPhone 15', 393, 852, 3),
  Device('Android paysage', 852, 393, 2.75),
  Device('iPad', 820, 1180, 2),
  Device('iPad paysage', 1180, 820, 2),
  Device('Fire TV 1080p', 960, 540, 2),
  Device('TV 4K', 1920, 1080, 2),
];

const longTitle = 'Le Seigneur des Anneaux : La Communauté de l\'Anneau (Version Longue Intégrale) 4K HDR MULTI';

class FakeApi extends XtreamApi {
  FakeApi(Account a) : super(a, userAgent: 'test');

  @override
  Future<AccountStatus> authenticate() async => AccountStatus('Active', DateTime(2027, 6, 1), 1, 2);

  @override
  Future<List<EpgEntry>> archiveEpg(int streamId) async {
    final now = DateTime.now();
    final base = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 2));
    return [
      for (var h = 0; h < 72; h += 2)
        EpgEntry(h % 6 == 0 ? 'Le grand journal du soir — édition spéciale' : 'Programme numéro $h',
            'Un résumé du programme pour vérifier la mise en page.', base.add(Duration(hours: h)),
            base.add(Duration(hours: h + 2)),
            rawStart: '', archive: true),
    ];
  }

  @override
  Future<MovieInfo> movieInfo(int id) async => MovieInfo(
        plot: 'Un résumé assez long pour tester le retour à la ligne. ' * 6,
        genre: 'Aventure, Fantastique, Action, Drame',
        cast: 'Acteur Numéro Un, Actrice Numéro Deux, Acteur Trois, Actrice Quatre, Acteur Cinq',
        director: 'Une Réalisatrice',
        releaseDate: '2001-12-19',
        duration: '03:48:00',
        backdrop: 'test://backdrop/${id % 6}',
        poster: '',
        rating: 8.8,
        trailer: '',
      );

  @override
  Future<SeriesInfo> seriesInfo(int id) async => SeriesInfo(
        plot: 'Une série avec un résumé plutôt long pour vérifier la mise en page. ' * 4,
        cast: 'Plein de monde, vraiment beaucoup de monde dans cette série',
        genre: 'Drame, Thriller',
        backdrop: '',
        releaseDate: '2019',
        seasons: {
          for (var s = 1; s <= (id == 5003 ? 20 : 3); s++)
            s: [
              for (var e = 1; e <= 8; e++)
                Episode(
                  id: '$id$s$e',
                  season: s,
                  number: e,
                  title: e == 2 ? 'Ma Série - S0${s}E0$e - $longTitle' : 'Épisode $e',
                  extension: 'mkv',
                  plot: 'Résumé de l\'épisode $e. ' * 5,
                  image: '',
                  durationSecs: 2700,
                ),
            ],
        },
      );

  @override
  Future<List<EpgEntry>> shortEpg(int streamId, {int limit = 4}) async {
    final now = DateTime.now();
    return [
      EpgEntry('Journal de 20 heures avec un titre vraiment très long', 'Description du programme ' * 5,
          now.subtract(const Duration(minutes: 20)), now.add(const Duration(minutes: 25))),
      EpgEntry('Film du soir', '', now.add(const Duration(minutes: 25)), now.add(const Duration(hours: 2))),
    ];
  }
}

Future<void> loadFonts() async {
  Future<ByteData> f(String p) async => ByteData.sublistView(File(p).readAsBytesSync());
  for (final family in ['Inter', 'Roboto']) {
    final loader = FontLoader(family);
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) {
      loader.addFont(f('assets/fonts/Inter-$w.ttf'));
    }
    await loader.load();
  }
  // Icônes Material (pour des captures d'écran fidèles)
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      final l = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
      await l.load();
    }
  }
}

// Quelques vraies chaînes de sport (catégorie Sport rangée par paquets)
const _sportNames = {
  6: 'FR | CANAL+ FHD',
  7: 'beIN SPORTS 1 FHD',
  10: 'beIN SPORTS 2 FHD',
  13: 'CANAL+ SPORT 360',
  16: 'RMC SPORT 1',
  19: 'SPORT TV 1 HD',
  22: 'Sky Sports Main Event',
};

void setupCatalog() {
  final account = Account(name: 'Mon IPTV', server: 'http://exemple.com:8080', username: 'user', password: 'pass');
  final liveCats = [
    XCategory('1', 'FRANCE | Généralistes'),
    XCategory('2', 'SPORTS | beIN, Canal+, RMC Sport et autres'),
    XCategory('3', 'XXX Adultes'),
  ];
  final live = [
    for (var i = 1; i <= 60; i++)
      LiveChannel(
        id: i,
        name: i == 3 ? 'FR | $longTitle' : _sportNames[i] ?? 'FR | Chaîne $i HD',
        logo: 'test://logo/${i % 8}',
        categoryId: '${(i % 3) + 1}',
        epgId: '',
        num: i,
        hasArchive: i % 4 == 0,
        archiveDays: i % 4 == 0 ? 5 : 0,
      ),
  ];
  final vodCats = [for (var i = 1; i <= 25; i++) XCategory('v$i', i == 2 ? 'FILMS | $longTitle' : 'Films catégorie $i')];
  final movies = [
    for (var i = 1; i <= 160; i++)
      Movie(
        id: 1000 + i,
        name: i % 7 == 0 ? longTitle : 'Film numéro $i',
        poster: 'test://poster/${i % 8}',
        categoryId: 'v${(i % 25) + 1}',
        rating: (i % 10).toDouble(),
        extension: 'mkv',
        // Les derniers films sont « nouveaux » (badge)
        added: i > 155 ? DateTime.now().millisecondsSinceEpoch ~/ 1000 - 3600 : i,
      ),
  ];
  final seriesCats = [for (var i = 1; i <= 8; i++) XCategory('s$i', 'Séries $i')];
  final series = [
    for (var i = 1; i <= 50; i++)
      Series(
        id: 5000 + i,
        name: i % 5 == 0 ? longTitle : 'Série $i',
        poster: 'test://poster/${(i + 3) % 8}',
        categoryId: 's${(i % 8) + 1}',
        rating: 7.5,
        plot: 'Résumé',
        genre: 'Drame',
        year: '2020',
        backdrop: i % 2 == 0 ? 'test://backdrop/${i % 6}' : '',
        lastModified: i,
      ),
  ];
  // Top 10 sans réseau : quelques titres présents dans le catalogue
  Segments.offline = true;
  Tmdb.debugTrending = {
    'movie': [for (final n in [3, 12, 7, 25, 40, 1, 9, 18, 33, 2]) TmdbItem(n, 'Film numéro $n', '', '')],
    'tv': [for (final n in [2, 4, 6, 8, 11, 13]) TmdbItem(n, 'Série $n', '', '')],
  };
  AppState.I.profiles = [Profile(id: 'p0', name: 'Moi')];
  AppState.I.profile = AppState.I.profiles.first;
  AppState.I.profileChosen = true;
  AppState.I.debugSetup(
    account: account,
    fakeApi: FakeApi(account),
    liveCats: liveCats,
    live: live,
    vodCats: vodCats,
    movies: movies,
    seriesCats: seriesCats,
    series: series,
  );
  // Un peu de « Continuer à regarder », de favoris et de vus
  final s = AppState.I;
  s.progress.clear();
  s.tastes = {};
  s.lists = [];
  s.progress['movie:1007'] = {
    'type': 'movie', 'id': 1007, 'ext': 'mkv', 'title': longTitle, 'image': 'test://backdrop/1', 'pos': 1200, 'dur': 7000,
    'done': false, 'at': 2,
  };
  s.progress['ep:500212'] = {
    'type': 'episode', 'seriesId': 5001, 'title': 'Série 1', 'image': 'test://backdrop/3', 'sub': 'S1 · É2  $longTitle',
    'epId': '500212', 'pos': 600, 'dur': 2700, 'done': false, 'at': 3,
  };
  s.progress['movie:1003'] = {'pos': 0, 'dur': 5000, 'done': true, 'at': 1};
  s.favorites.addAll({'movie:1001', 'series:5002', 'live:1', 'live:4'});
}

/// La taille d'un vrai abonnement.
void grosCatalogue() {
  setupCatalog();
  const mots = ['Aventure', 'Nuit', 'Retour', 'Maison', 'Guerre', 'Amour', 'Secret', 'Dernier', 'Monde', 'Rouge', 'Ombre', 'Course'];
  final account = AppState.I.current!;
  AppState.I.debugSetup(
    account: account,
    fakeApi: FakeApi(account),
    liveCats: [for (var i = 0; i < 180; i++) XCategory('$i', i % 9 == 0 ? 'SPORTS | Pays $i' : 'FR | Bouquet $i')],
    live: [
      for (var i = 1; i <= 12000; i++)
        LiveChannel(id: i, name: _sportNames[i % 40] ?? 'FR | Chaîne ${mots[i % 12]} $i HD', logo: 'test://logo/${i % 8}', categoryId: '${i % 180}', epgId: '', num: i, hasArchive: i % 4 == 0, archiveDays: i % 4 == 0 ? 5 : 0),
    ],
    vodCats: [for (var i = 0; i < 150; i++) XCategory('v$i', i % 6 == 0 ? 'NETFLIX $i' : '${mots[i % 12]} $i')],
    movies: [
      for (var i = 1; i <= 60000; i++)
        Movie(id: 1000 + i, name: 'FR - Film ${mots[i % 12]} et ${mots[i % 7]} $i (${1980 + i % 46})', poster: 'test://poster/${i % 8}', categoryId: 'v${i % 150}', rating: (i % 90) / 10, extension: 'mkv', added: 1700000000 + i * 60),
    ],
    seriesCats: [for (var i = 0; i < 90; i++) XCategory('s$i', i % 6 == 0 ? 'ANIMES $i' : 'Séries ${mots[i % 12]} $i')],
    series: [
      for (var i = 1; i <= 15000; i++)
        Series(id: 500000 + i, name: 'FR - Série ${mots[i % 12]} $i', poster: 'test://poster/${i % 8}', categoryId: 's${i % 90}', rating: 7.5, plot: 'Résumé', genre: i % 3 == 0 ? 'Drame' : 'Comédie', year: '2020', backdrop: i % 2 == 0 ? 'test://backdrop/${i % 6}' : '', lastModified: 1700000000 + i * 60),
    ],
  );
}

/// Une année bien remplie, avec des titres trop longs.
YearStats fakeYear() => YearStats(
      year: 2026,
      seconds: 1284 * 3600 + 1500,
      days: 287,
      movies: [for (var i = 0; i < 5; i++) YearTitle('movie:$i', i == 1 ? longTitle : 'Film $i', 'test://$i', 9000 - i * 900)],
      series: [for (var i = 0; i < 5; i++) YearTitle('series:$i', i == 0 ? longTitle : 'Série $i', 'test://$i', 190000 - i * 9000)],
      channels: const [YearTitle('live:1', 'FR | CANAL+ SPORT 360 FHD', '', 50000)],
      moviesDone: 143,
      episodesDone: 1012,
      genres: const [('Science-fiction', 500000), ('Documentaire', 200000), ('Comédie', 90000), ('Policier', 30000), ('Drame', 900)],
      bestDay: (DateTime(2026, 9, 23), 52000),
      marathon: (DateTime(2026, 9, 23), longTitle, 14),
      hour: 23,
      weekday: 3,
    );
