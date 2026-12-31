// Lecture de réponses abîmées : aucune ne doit faire perdre tout un catalogue ni planter.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:onde/core/airdates.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/subs_online.dart';
import 'package:onde/screens/match_screen.dart';
import 'package:onde/core/look.dart';
import 'package:onde/core/models.dart';
import 'package:onde/core/secrets.dart';
import 'package:onde/core/genre_tags.dart';
import 'package:onde/core/kid_time.dart';
import 'package:onde/core/matches.dart';
import 'package:onde/core/teams.dart';
import 'package:onde/core/quiz.dart';
import 'package:onde/widgets/screensaver.dart';
import 'package:onde/core/reco.dart';
import 'package:onde/core/reminders.dart';
import 'package:onde/core/room.dart';
import 'package:onde/core/spare.dart';
import 'package:onde/core/sync.dart';
import 'package:onde/screens/speed_screen.dart';
import 'package:onde/core/shelf.dart';
import 'package:onde/core/shelves.dart';
import 'package:onde/core/tmdb.dart';
import 'package:onde/core/watch_log.dart';
import 'package:onde/player/bedtime.dart';
import 'package:onde/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'donnees_tordues.dart';
import 'fake_data.dart';
import 'fake_tmdb.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    NetImage.offline = true;
    await AppState.I.init();
  });
  test('rayons : des noms de catégories comme en vrai', () {
    String rayon(String n) {
      final x = Shelves.build([XCategory('1', n)]).single;
      return '${x.group} / ${x.title}';
    }

    const attendu = {
      'FR | ACTION': 'genres / Action',
      '|FR| FILMS ACTION / AVENTURE': 'genres / Action',
      'VF - Comédie (MULTI)': 'genres / Comédies',
      'FILMS THRILLER/POLICIER FHD': 'genres / Policiers',
      '100% DOLBY VISION': 'qualite / Dolby Vision',
      'UHD IMAX': 'qualite / IMAX',
      'FILMS 3D': 'qualite / 3D',
      'FR | FILMS 4K HDR': 'qualite / 4K et HDR',
      'FILMS RÉCEMMENT AJOUTÉS': 'decouvrir / Nouveautés du serveur',
      'BOX OFFICE 2026': 'decouvrir / Box-office',
      'OSCARS 2025': 'decouvrir / Films primés',
      'NETFLIX SERIES': 'plateformes / Netflix',
      'SÉRIES (Netflix | Prime | Disney)': 'autres / Netflix Prime Disney',
      'ANIMES VOSTFR': 'genres / Animés japonais',
      'DESSINS ANIMÉS': 'genres / Animation',
      'PT | FILMES AÇÃO': 'pays / Portugal',
      'PORTUGAL FILMES': 'pays / Portugal',
      'UK | MOVIES': 'pays / Royaume-Uni',
      'BOLLYWOOD': 'pays / Inde',
      'SPECTACLES ET HUMOUR': 'genres / Comédies',
      'SPECTACLES': 'autres / Spectacles',
      '★ LES INCONTOURNABLES ★': 'autres / Les incontournables',
    };
    final faux = [for (final e in attendu.entries) if (rayon(e.key) != e.value) '${e.key} : ${rayon(e.key)} (attendu ${e.value})'];
    expect(faux, isEmpty);
    // Deux catégories du même genre : un seul rayon
    final l = Shelves.build([XCategory('1', 'FR | ACTION'), XCategory('2', 'ACTION (MULTI) FHD'), XCategory('3', 'COMEDIE')]);
    expect(l.map((x) => '${x.title}${x.cats}'), ['Action{1, 2}', 'Comédies{3}']);
  });

  test('chaînes : une seule fois, au bon endroit, la bonne qualité', () {
    var id = 0;
    LiveChannel ch(String n, String cat) => LiveChannel(id: ++id, name: n, logo: '', categoryId: cat, epgId: '', num: id, hasArchive: false, archiveDays: 0);
    final l = [
      ch('##### FRANCE #####', '1'), ch('FR| TF1 SD', '1'), ch('FR| TF1 FHD', '1'), ch('FR| TF1 HD', '1'), ch('FR| TF1 4K', '1'), ch('FR| M6 HD', '1'), ch('FR| TF1 SERIES FILMS HD', '1'),
      ch('FR| FRANCE 2 HD', '1'), ch('FR| BFM TV FHD', '1'), ch('FR| beIN SPORTS 1 FHD', '2'), ch('FR| beIN SPORTS 1 HD', '2'), ch('FR| CINE+ PREMIER HD', '3'), ch('FR| GULLI', '1'),
      ch('PT| RTP 1 HD', '4'), ch('PT| RTP 1 FHD', '4'), ch('UK| BBC ONE HD', '5'), ch('RTP 2', '4'), ch('FR| CANAL+ FHD', '3'), ch('FR| CANAL+ SERIES FHD', '3'),
    ];
    final r = LiveShelves.sort((l, {'1': 'FR | GENERALISTES', '2': 'FR | SPORTS', '3': 'FR | CINEMA', '4': 'PT | GERAL', '5': 'UK | GENERAL'}));
    final vu = {for (final (_, t, x) in r) t: [for (final (_, n, ids) in x) '$n${ids.length > 1 ? ' x${ids.length}' : ''}'].join(', ')};
    expect(vu, {
      'Généralistes': 'TF1 x4, FRANCE 2, CANAL+, M6, GULLI, BFM TV, TF1 SERIES FILMS',
      'Cinéma': 'CINE+ PREMIER, CANAL+ SERIES',
      'Sport': 'beIN SPORTS 1 x2',
      'Info': 'BFM TV',
      'Enfants': 'GULLI',
      'Portugal': 'RTP 1 x2, RTP 2',
      'Royaume-Uni': 'BBC ONE',
    });
    final tf1 = r.first.$3.first;
    expect([for (final i in tf1.$3) l[i - 1].name], ['FR| TF1 FHD', 'FR| TF1 HD', 'FR| TF1 4K', 'FR| TF1 SD']);
    expect(LiveShelves.shortQualities([for (final i in tf1.$3) l[i - 1]]), ['FHD', 'HD', '4K', 'SD']);
  });

  test('année d’une date écrite n’importe comment', () {
    expect(yearOf('2020-02-01'), '2020');
    expect(yearOf('12/03/1999'), '1999');
    expect(yearOf('👩‍👩‍👧‍👦🇵🇹'), '');
  });
  test('ton année : suivi exact et historique d’avant, sans rien compter deux fois', () async {
    setupCatalog();
    final s = AppState.I, w = WatchLog.I;
    s.progress.clear();
    final jour = DateTime(2025, 11, 7, 21, 15);
    const ep = {'type': 'episode', 'seriesId': 5001, 'poster': 'p'};
    for (var i = 0; i < 360; i++) {
      await w.watched('ep:1', 'Série 1', '', ep, 10, now: jour);
    }
    for (final e in ['ep:1', 'ep:2', 'ep:3']) {
      await w.finished(e, ep, now: jour);
    }
    // Avant le suivi : pris dans l'historique ; après : déjà compté, ignoré
    s.progress['movie:1001'] = {'type': 'movie', 'id': 1001, 'title': 'FR| Film numéro 1 (2019)', 'pos': 0, 'dur': 7200, 'done': true, 'at': DateTime(2025, 5, 2, 14).millisecondsSinceEpoch};
    s.progress['movie:1002'] = {'type': 'movie', 'id': 1002, 'title': 'Vieux', 'pos': 0, 'dur': 7200, 'done': true, 'at': DateTime(2024, 5, 2).millisecondsSinceEpoch};
    s.progress['ep:1'] = {...ep, 'pos': 3600, 'dur': 3600, 'done': true, 'at': jour.millisecondsSinceEpoch};
    final y = await w.year(2025);
    expect(y.seconds, 3600 + 7200);
    expect((y.moviesDone, y.episodesDone, y.days), (1, 3, 2));
    expect(y.series.single.key, 'series:5001');
    expect(y.genres.first.$1, 'Drame');
    expect(y.marathon!.$3, 3);
    expect(y.bestDay!.$1, DateTime(2025, 5, 2));
    expect(y.enough, isTrue);
    // Relu depuis l'appareil
    w.forget();
    expect((await w.year(2025)).seconds, y.seconds);
    expect((await w.year(2023)).enough, isFalse);
  });
  test('trier et filtrer', () async {
    setupCatalog();
    final s = AppState.I;
    final az = await const Sift(sort: 'az').movies(s.movies);
    expect(az.length, s.movies.length);
    expect(az.first.name, startsWith('Film numéro 1'));
    final n = await const Sift(sort: 'note', note: 8).movies(s.movies);
    expect(n.first.rating, 9);
    expect(n.every((m) => m.rating >= 8), isTrue);
    expect((await const Sift(unseen: true).movies(s.movies)).any((m) => m.id == 1003), isFalse);
    expect((await const Sift(genre: 'Drame', decade: 2020).series(s.series)).length, s.series.length);
    expect(await const Sift(genre: 'Horreur').series(s.series), isEmpty);
    expect(Sift.inDecade('1975', 1) && Sift.inDecade('1999', 1990) && !Sift.inDecade('', 1), isTrue);
    expect(GenreTags.of('FR| POLICIER / THRILLER'), ['Policier', 'Thriller']);
    expect(GenreTags.of('Comédie, Action & Adventure'), ['Action', 'Aventure', 'Comédie']);
  });
  test('recommandé pour toi : ses goûts, jamais ce qu’il a déjà vu ou refusé', () async {
    setupCatalog();
    fauxTmdb();
    addTearDown(() => Tmdb.debugGet = null);
    final s = AppState.I;
    await s.setTaste('movie:1002', 1);
    var r = await Reco.load();
    expect(r.titles.length, greaterThan(8));
    expect(r.titles.whereType<Movie>(), isNotEmpty);
    expect(r.because, 'Parce que tu as aimé Film numéro 2');
    bool propose(int id) => r.titles.any((o) => o is Movie && o.id == id);
    for (final non in [1002, 1003, 1007, 1001]) {
      expect(propose(non), isFalse, reason: '$non déjà connu');
    }
    final refus = (r.titles.firstWhere((o) => o is Movie) as Movie).id;
    await s.setTaste('movie:$refus', -1);
    r = await Reco.load();
    expect(propose(refus), isFalse);
    // Sans internet : les genres qu'il aime
    Tmdb.debugGet = null;
    Tmdb.debugTrending = null;
    await s.setTaste('movie:1004', 1);
    expect(() => Reco.load(), returnsNormally);
  });
  test('listes à soi et avis : gardés par profil', () async {
    setupCatalog();
    final s = AppState.I;
    final l = await s.addList('  Avec maman ');
    await s.toggleInList(l, 'movie:1001');
    await s.toggleInList(l, 'series:5001');
    await s.toggleInList(l, 'movie:1001');
    await s.setTaste('series:5001', -1);
    await s.renameList(l, 'Dimanche');
    final p = await SharedPreferences.getInstance();
    expect(p.getString('lists|${s.scope}'), contains('Dimanche'));
    expect(UserList.fromJson(jsonDecode(p.getString('lists|${s.scope}')!)[0] as Map).keys, ['series:5001']);
    expect(p.getString('taste|${s.scope}'), '{"series:5001":-1}');
    await s.removeList(l);
    expect(s.lists, isEmpty);
    expect(UserList.fromJson({'keys': 3}).keys, isEmpty);
  });
  test('matchs : reconnus dans le guide, le reste non', () {
    for (final (t, d, a, b) in [
      ('Football : Ligue 1. Paris SG - Marseille', '', 'Paris SG', 'Marseille'),
      ('PSG / OM (Ligue 1, 17e journée)', 'Football', 'PSG', 'OM'),
      ('Football - Champions League: Real Madrid vs FC Barcelona', '', 'Real Madrid', 'FC Barcelona'),
      ('Futebol: FC Porto x Benfica - Liga Portugal', '', 'FC Porto', 'Benfica'),
      ('Rugby : Top 14', 'Toulouse - La Rochelle. Match de la 12e journée.', 'Toulouse', 'La Rochelle'),
      ('EN DIRECT : Ligue 2 | Bordeaux – Saint-Étienne', '', 'Bordeaux', 'Saint-Étienne'),
      ('Tennis : ATP Masters 1000. Sinner contre Alcaraz', '', 'Sinner', 'Alcaraz'),
    ]) {
      final m = Matches.parse(t, d);
      expect((m?.$1, m?.$2), (a, b), reason: t);
    }
    for (final t in ['Triathlon : T100 World Tour 2026 - Spain', 'Journal de 20 heures', 'Fast & Furious - Tokyo Drift', 'Ligue 1 : le magazine PSG - OM', 'Résumé : Porto - Benfica', 'Le Seigneur des anneaux - Les deux tours', '19:00 - 20:00', '', 'Football : multiplex Ligue 1']) {
      expect(Matches.parse(t, 'Un film avec des gens - et des choses'), isNull, reason: t);
    }
    LiveChannel ch(int i) => LiveChannel(id: i, name: 'C$i', logo: '', categoryId: '1', epgId: '', num: i, hasArchive: false, archiveDays: 0);
    final h = DateTime(2026, 12, 28, 21);
    EpgEntry p(String t, int min) => EpgEntry(t, '', h.add(Duration(minutes: min)), h.add(Duration(minutes: min + 120)));
    final g = Matches.group([(ch(1), p('Football : Ligue 1. PSG - OM', 0)), (ch(2), p('Ligue 1 : OM / PSG', -15)), (ch(3), p('Football : Lens - Lille', 5)), (ch(1), p('Football : Ligue 1. PSG - OM', 0))], from: h, to: h.add(const Duration(hours: 6)));
    expect(g.length, 2);
    expect(g.first.on.map((x) => x.$1.id), [1, 2]);
  });
  test('mes équipes : noms du guide, sports, sélections, féminines, courses', () {
    Team t(String key) => Teams.of('team:$key')!;
    // Pas deux fois la même clé, et chaque équipe se reconnaît elle-même
    final cles = [for (final s in Teams.all) for (final k in s.kinds) for (final (_, l) in k.groups) for (final x in l) x.key];
    expect(cles.toSet().length, cles.length);
    for (final k in cles) {
      final x = Teams.of(k)!;
      expect(x.key, k);
      expect(x.named(x.name), isTrue, reason: k);
      if (x.kind == 'sel') expect(x.flag, isNotEmpty, reason: k);
    }
    final psg = t('foot.club.paris-saint-germain'), porto = t('foot.club.porto'), sporting = t('foot.club.sporting');
    for (final n in ['PSG', 'Paris SG', 'Paris Saint-Germain', 'Paris Saint-Germain FC']) {
      expect(psg.named(n), isTrue, reason: n);
    }
    for (final n in ['Paris FC', 'Paris', 'PSG U19', 'PSG féminines', 'Paris Saint-Germain (F)']) {
      expect(psg.named(n), isFalse, reason: n);
    }
    expect([porto.named('FC Porto'), porto.named('F.C. Porto'), porto.named('Porto B'), sporting.named('Sporting CP'), sporting.named('Sporting Braga'), sporting.named('Sporting Gijon')], [true, true, false, true, false, false]);
    expect(t('foot.club.inter-milan').named('Inter Miami'), isFalse);
    expect(t('foot.club.real-madrid').named('Real Sociedad'), isFalse);
    expect(t('foot.club.marseille').named('Olympique de Marseille'), isTrue);

    LiveChannel ch(int i) => LiveChannel(id: i, name: 'C$i', logo: '', categoryId: '1', epgId: '', num: i, hasArchive: false, archiveDays: 0);
    final h = DateTime(2026, 12, 28, 21);
    var i = 0;
    List<Fixture> lit(String titre, List<Team> l, [String d = '']) => [
          for (final f in Matches.group([(ch(++i), EpgEntry(titre, d, h, h.add(const Duration(hours: 2))))], from: h, to: h.add(const Duration(hours: 6)), follow: l))
            if (Teams.wants(f, l)) f
        ];
    final foot = t('foot.sel.france'), rugby = t('rugby.sel.france'), filles = t('foot.sel.france-feminine');
    expect(lit('Football : Ligue des nations. France - Portugal', [foot]), hasLength(1));
    expect(lit('Football : Ligue des nations. France - Portugal', [rugby]), isEmpty);
    expect(lit('Rugby : Tournoi des Six Nations. France - Irlande', [foot]), isEmpty);
    expect(lit('Rugby : Tournoi des Six Nations. France - Irlande', [rugby]), hasLength(1));
    expect(lit('Football : Ligue des nations. France - Espagne (F)', [foot]), isEmpty);
    expect(lit('Football : Ligue des nations. France - Espagne (F)', [filles]), hasLength(1));
    expect(lit('Football féminin : France - Espagne', [filles]), hasLength(1));
    expect(lit('Basket : NBA. San Antonio Spurs - LA Lakers', [t('basket.club.los-angeles-lakers')]), hasLength(1));
    expect(lit('Tennis : ATP Masters 1000. Sinner contre Alcaraz', [t('tennis.joueur.carlos-alcaraz')]), hasLength(1));
    expect(lit('Formule 1 : Grand Prix de Monaco', [t('f1.pilote.charles-leclerc')]), hasLength(1));
    expect(lit('Formule 1 : Grand Prix de Monaco', [psg]), isEmpty);
    expect(lit('MotoGP : Grand Prix de France', [t('f1.pilote.charles-leclerc')]), isEmpty);
    expect(lit('Cyclisme : Tour de France, 12e étape', [t('velo.comp.tour-france')]).single.title, contains('Tour de France'));
    expect(lit('UFC Fight Night', [t('combat.combattant.ciryl-gane')], 'Ciryl Gane en tête d’affiche.'), hasLength(1));
    expect(lit('UFC Fight Night', [t('combat.combattant.ilia-topuria')], 'Ciryl Gane en tête d’affiche.'), isEmpty);
    // Un nom ajouté à la main
    final village = Teams.of(Teams.own('foot', 'club', 'US Orléans').key)!;
    expect(village.mine && village.name == 'US Orléans', isTrue);
    expect(lit('Football : National. US Orléans - Sochaux', [village]), hasLength(1));
    expect(Teams.of('team:inconnu.club.+X'), isNull);
    expect(Teams.of('movie:12'), isNull);
  });
  test('chaîne de secours : même chaîne, autre qualité, même pays', () {
    setupCatalog();
    expect(Spare.base('FR| TF1 FHD'), Spare.base('FR| TF1 HD ᴴᴰ'));
    expect(Spare.base('FR| TF1 HEVC 50fps'), Spare.base('FR| TF1'));
    expect(Spare.base('Canal+ Sport'), isNot(Spare.base('Canal+')));
    expect(Spare.base('France 2 HD'), isNot(Spare.base('France 3 HD')));
    expect(Spare.of(AppState.I.channels.first), isA<List<LiveChannel>>());
  });
  test('rappels : une fois, à l’heure, gardés', () async {
    setupCatalog();
    final r = Reminders.I, c = AppState.I.channels.first, vus = <String>[];
    r.onDue = (x) => vus.add(x.title);
    addTearDown(() => r.onDue = null);
    final t = DateTime.now().add(const Duration(hours: 1)), e = EpgEntry('Le match', '', t, t.add(const Duration(hours: 2)));
    expect(await r.toggle(c, e), isTrue);
    expect(r.has(c.id, t), isTrue);
    r.tick(t.subtract(const Duration(minutes: 5)));
    expect(vus, isEmpty);
    r.tick(t.subtract(const Duration(seconds: 40)));
    r.tick(t.add(const Duration(minutes: 1)));
    expect(vus, ['Le match']);
    r.tick(t.add(const Duration(minutes: 11)));
    expect(r.list, isEmpty);
    await r.toggle(c, e);
    expect(await r.toggle(c, e), isFalse);
    expect(Reminders.when(DateTime(2026, 12, 29, 21), DateTime(2026, 12, 28, 23)), 'demain à 21:00');
  });
  test('test de connexion : la bonne conclusion', () {
    SpeedTest t(bool? n, bool? s, bool? f, bool? c, {double net = 50, double srv = 200, double film = 20}) => SpeedTest()
      ..net.ok = n
      ..net.value = net
      ..server.ok = s
      ..server.value = srv
      ..film.ok = f
      ..film.value = film
      ..channel.ok = c;
    expect(t(true, true, true, true).verdict, 'Tout va bien.');
    expect(t(false, false, false, false, net: 0, srv: 0, film: 0).verdict, contains('Pas d’internet'));
    expect(t(false, true, true, true, net: 3).verdict, contains('ta connexion qui est lente'));
    expect(t(true, false, false, false, srv: 0, film: 0).verdict, contains('ne répond pas'));
    expect(t(true, true, false, true, film: 2).verdict, contains('envoie lentement'));
    expect(t(true, true, false, false, film: 0).verdict, contains('refuse'));
    expect(t(true, true, true, false).verdict, contains('sauf cette chaîne'));
  });
  group('synchro', () {
    Map<String, dynamic> e(int at, {int pos = 100}) => {'type': 'movie', 'pos': pos, 'dur': 6000, 'done': false, 'at': at};
    Map<String, dynamic> v({Map p = const {}, List f = const [], Map t = const {}, List l = const [], List c = const []}) => {'p': p, 'f': f, 't': t, 'l': l, 'c': c, 'w': {}, 'd': {}};
    Map liste(String id, String n, List<String> k) => {'id': id, 'name': n, 'keys': k};

    test('première liaison : tout est réuni, le plus récent gagne', () {
      final m = SyncMerge.all(null, v(p: {'a': e(5, pos: 50), 'b': e(1)}, f: ['x', 'y'], l: [liste('1', 'Dimanche', ['a'])]), v(p: {'a': e(9, pos: 90), 'c': e(2)}, f: ['y', 'z'], l: [liste('2', 'dimanche', ['b'])]));
      expect((m['p'] as Map).keys.toSet(), {'a', 'b', 'c'});
      expect(m['p']['a']['pos'], 90);
      expect((m['f'] as List).toSet(), {'x', 'y', 'z'});
      expect(m['l'], [{'id': '2', 'name': 'Dimanche', 'keys': ['a', 'b']}]);
    });
    test('ensuite : ajouts et retraits des deux côtés', () {
      final commun = v(p: {'a': e(5), 'b': e(5), 'c': e(5)}, f: ['x', 'y'], t: {'k': 1}, l: [liste('1', 'A', ['m', 'n'])]);
      final base = SyncMerge.base(commun);
      final moi = v(p: {'b': e(5), 'c': e(8)}, f: ['x', 'n'], t: {'k': -1}, l: [liste('1', 'Renommée', ['m', 'n', 'o'])]);
      final lui = v(p: {'a': e(5), 'c': e(5), 'd': e(9)}, f: ['x', 'y', 'z'], t: {'k': 1, 'q': 1}, l: [liste('1', 'A', ['n']), liste('9', 'B', ['w'])]);
      final m = SyncMerge.all(base, moi, lui);
      expect((m['p'] as Map).keys.toSet(), {'c', 'd'}, reason: 'a retiré ici, b retiré là-bas');
      expect(m['p']['c']['at'], 8);
      expect((m['f'] as List).toSet(), {'x', 'n', 'z'});
      expect(m['t'], {'k': -1, 'q': 1});
      expect((m['l'] as List).first, {'id': '1', 'name': 'Renommée', 'keys': ['n', 'o']});
      expect((m['l'] as List).length, 2);
      // Relancé depuis : le retrait de l'autre ne l'efface pas
      expect((SyncMerge.all(base, v(p: {'a': e(7)}), v())['p'] as Map).keys, ['a']);
      // Dans l'autre sens, même résultat ; et refaire la fusion ne change plus rien
      expect(SyncMerge.same(SyncMerge.all(SyncMerge.base(m), m, m), m), isTrue);
    });
    test('un appareil qui a tout perdu ne vide pas les autres', () {
      final plein = v(p: {for (var i = 0; i < 12; i++) 'm$i': e(5)}, f: [for (var i = 0; i < 9; i++) 'f$i']), base = SyncMerge.base(plein);
      for (final m in [SyncMerge.all(base, v(), plein), SyncMerge.all(base, plein, v())]) {
        expect((m['p'] as Map).length, 12);
        expect((m['f'] as List).length, 9);
      }
      // Un seul retrait compte toujours
      expect((SyncMerge.all(base, v(p: {...plein['p'] as Map}..remove('m3'), f: plein['f'] as List), plein)['p'] as Map).length, 11);
    });
    test('chiffrement : illisible sans le code, codes propres', () async {
      final r = await Room.open('7KQ2M-X9FTP', 'compte'), autre = await Room.open('7KQ2MX9FTQ', 'compte'), ailleurs = await Room.open('7KQ2MX9FTP', 'autre compte');
      expect(r.id.length, 64);
      expect({r.id, autre.id, ailleurs.id}.length, 3);
      expect((await Room.open(' 7kq2mx9ftp ', 'compte')).id, r.id);
      final t = await Room.seal({'titre': 'Secret'}, r.secret);
      expect(t, isNot(contains('Secret')));
      expect(await Room.unseal(t, r.secret), {'titre': 'Secret'});
      expect(() => Room.unseal(t, autre.secret), throwsA(anything));
      expect(Room.newCode(10), matches(RegExp('^[${Room.alphabet}]{10}\$')));
    });
    test('nouvel appareil : le profil déjà synchronisé est retrouvé sans code', () async {
      setupCatalog();
      final salles = <String, (int, String)>{};
      Room.debugCall = (f, a) async {
        final id = a['p_id'] as String, s = salles[id];
        if (f == 'utopia_effacer') return salles.remove(id) == null ? null : null;
        if (f == 'utopia_lire') return s == null ? null : {'rev': s.$1, if (s.$1 > (a['p_rev'] as int)) 'contenu': s.$2};
        if ((s?.$1 ?? 0) != a['p_rev']) return {'ok': false, 'rev': s!.$1, 'contenu': s.$2};
        salles[id] = ((s?.$1 ?? 0) + 1, a['p_contenu'] as String);
        return {'ok': true, 'rev': salles[id]!.$1};
      };
      final s = AppState.I, y = Sync.I, p = await SharedPreferences.getInstance();
      addTearDown(() {
        y.stop();
        Room.debugCall = null;
      });
      await y.open();
      expect(await y.find(), isEmpty);
      expect(await y.link('7KQ2MX9FTP', create: true), isNull);
      for (var i = 0; i < 60 && salles.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(salles.length, 2, reason: 'le profil et l’annuaire');
      expect(await y.find(), isEmpty, reason: 'déjà relié ici');
      for (final v in salles.entries) {
        expect(v.key, isNot(contains(s.current!.username)));
        expect(v.value.$2, isNot(contains('7KQ2MX9FTP')));
      }
      // Le même abonnement sur un appareil tout neuf
      await p.remove('sync|${s.scope}');
      await p.remove('syncbase|${s.scope}');
      await y.open();
      expect(y.on, isFalse);
      final l = await y.find();
      expect(l.single.name, s.profile.name);
      expect(l.single.devices, isNotEmpty);
      expect(await y.link(l.single.code), isNull);
      expect(y.on, isTrue);
      // Un autre abonnement ne voit rien
      final ici = s.current!;
      s.current = Account(name: 'x', server: ici.server, username: ici.username, password: 'autre');
      expect(await y.find(), isEmpty);
      s.current = ici;
      // Tout effacer : il disparaît aussi de l'annuaire
      await y.unlink(erase: true);
      for (var i = 0; i < 40 && (await y.find()).isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(await y.find(), isEmpty);
    });
    test('deux appareils, une coupure et un effacement', () async {
      setupCatalog();
      final salles = <String, (int, String)>{};
      var coupe = false;
      Room.debugCall = (f, a) async {
        if (coupe) throw const SocketException('coupé');
        final id = a['p_id'] as String, s = salles[id];
        if (f == 'utopia_effacer') return salles.remove(id) == null ? null : null;
        if (f == 'utopia_lire') return s == null ? null : {'rev': s.$1, if (s.$1 > (a['p_rev'] as int)) 'contenu': s.$2};
        if ((s?.$1 ?? 0) != a['p_rev']) return {'ok': false, 'rev': s!.$1, 'contenu': s.$2};
        salles[id] = ((s?.$1 ?? 0) + 1, a['p_contenu'] as String);
        return {'ok': true, 'rev': salles[id]!.$1};
      };
      final s = AppState.I, y = Sync.I;
      addTearDown(() {
        y.stop();
        Room.debugCall = null;
      });
      await y.open();
      expect(y.on, isFalse);
      expect(await y.link('ABCDE'), contains('10'));
      expect(await y.link('7KQ2MX9FTP'), contains('n’existe pas'));
      expect(await y.link('7KQ2MX9FTP', create: true), isNull);
      expect(y.on, isTrue);
      final salle = await Room.open('7KQ2MX9FTP', 'synchro 2');
      var (rev, data) = await salle.read();
      expect((data['p'] as Map).containsKey('movie:1007'), isTrue);
      expect(jsonEncode(data), isNot(contains(s.current!.password)));
      // L'autre appareil avance un film, en retire un et ajoute un favori
      data['p']['movie:1050'] = {'type': 'movie', 'id': 1050, 'title': 'De la chambre', 'pos': 900, 'dur': 6000, 'done': false, 'at': DateTime.now().millisecondsSinceEpoch};
      (data['p'] as Map).remove('movie:1007');
      (data['f'] as List).add('movie:1050');
      (data['w'] as Map)['autre'] = {'2024': {'from': 1, 'd': {'0101': 7200}, 'h': {'1-20': 7200}, 't': {'movie:1050': {'n': 'De la chambre', 'i': '', 's': 7200}}, 'f': {}}};
      expect((await salle.write(rev, data)).$1, isTrue);
      await y.sync();
      expect(s.progressFor('movie:1050')?['pos'], 900);
      expect(s.progressFor('movie:1007'), isNull);
      expect(s.isFav('movie:1050'), isTrue);
      expect((await WatchLog.I.year(2024)).seconds, 7200);
      // Rien de neuf : rien n'est renvoyé
      final avant = salles[salle.id]!.$1;
      await y.sync();
      expect(salles[salle.id]!.$1, avant);
      // Coupure, changement, retour
      coupe = true;
      await s.toggleFav('movie:1060');
      await y.sync();
      expect(y.error, isNotEmpty);
      coupe = false;
      await y.sync();
      (rev, data) = await salle.read();
      expect(data['f'], contains('movie:1060'));
      // La même adresse de serveur écrite autrement sur l'autre appareil : le code marche quand même
      final ici = s.current!;
      s.current = Account(name: ici.name, server: '${ici.server.replaceFirst('http:', 'https:')}:8443', username: ici.username, password: ici.password);
      expect(await y.link('7kq2m-x9ftp'), isNull);
      expect(y.on, isTrue);
      s.current = ici;
      await y.open();
      expect(y.on, isTrue);
      // Un autre abonnement, avec d'autres films : refusé, avec la raison
      final autre = await Room.open('ZZZZZZZZZZ', 'synchro 2');
      await autre.write(0, {'k': {for (var i = 0; i < 40; i++) '${1000 + i}': 'autrefilm$i'}});
      expect(await y.link('ZZZZZZZZZZ'), contains('abonnement différent'));
      expect(Sync.sameCatalogue(Sync.catalogue()), isTrue);
      // Relié avec l'ancienne version : même code, l'appareil rejoint la nouvelle adresse tout seul
      final p = await SharedPreferences.getInstance(), vieux = await Room.open('7KQ2MX9FTP', ici.id);
      await p.setString('sync|${s.scope}', jsonEncode({'code': '7KQ2MX9FTP', 'id': vieux.id, 'key': base64.encode(vieux.secret)}));
      await y.open();
      await s.toggleFav('movie:1070');
      await y.sync();
      expect((await salle.read()).$2['f'], contains('movie:1070'));
      // Effacé depuis l'autre appareil : on garde tout ici
      final n = s.progress.length;
      await salle.erase();
      await y.sync();
      expect((y.on, s.progress.length), (false, n));
    });
  });
  test('on regarde quoi : un match quand tout le monde aime', () {
    const c = [MatchCard('movie:1', 'A', '2001', '', 7), MatchCard('movie:2', 'B', '', '', 0), MatchCard('series:3', 'C', '', '', 0)];
    final seul = MatchGame(c, {'moi': {'movie:1': true}});
    expect(seul.matches, isEmpty);
    final lui = MatchGame.fromJson(jsonDecode(jsonEncode(MatchGame(c, {'moi': {}, 'lui': {'movie:1': true, 'movie:2': false}}).toJson())) as Map);
    final g = seul.merge(lui);
    expect(g.matches.map((x) => x.key), ['movie:1']);
    expect(g.votes['moi'], {'movie:1': true});
    expect(g.merge(MatchGame(c, {'trois': {}})).matches, isEmpty);
    setupCatalog();
    expect((MatchCard('movie:1001', 'Film numéro 1', '', '', 0).local as Movie).id, 1001);
  });
  test('sorties d’épisodes : séries suivies, à 19 h', () async {
    setupCatalog();
    final s = AppState.I, now = DateTime.now();
    s.progress['ep:1'] = {'type': 'episode', 'seriesId': 5009, 'at': now.millisecondsSinceEpoch};
    s.progress['ep:2'] = {'type': 'episode', 'seriesId': 5010, 'at': now.subtract(const Duration(days: 200)).millisecondsSinceEpoch};
    expect(AirDates.followed().map((x) => x.id), [5009, 5002]);
    expect(AirDates.moment('2027-01-04', DateTime(2026, 12, 28)), DateTime(2027, 1, 4, 19));
    expect(AirDates.moment('2026-12-28', DateTime(2026, 12, 28, 20)), isNull);
    expect(AirDates.moment(''), isNull);
  });
  test('sous-titres en ligne : français d’abord, vieux fichiers lisibles', () async {
    await AppState.I.setOpt('subsKey', 'cle');
    addTearDown(() => SubsOnline.debugClient = null);
    Map sub(int id, String l, int n, {bool ai = false}) => {'attributes': {'language': l, 'download_count': n, 'release': 'R$id', 'ai_translated': ai, 'files': [{'file_id': id}]}};
    SubsOnline.debugClient = MockClient((r) async {
      expect(r.url.query, contains('parent_tmdb_id=99'));
      expect(r.headers['Api-Key'], 'cle');
      return http.Response(jsonEncode({'data': [sub(1, 'en', 900), sub(2, 'fr', 5), sub(3, 'fr', 80), sub(4, 'fr', 999, ai: true), {'attributes': {}}]}), 200);
    });
    expect((await SubsOnline.search(tmdb: 99, season: 1, episode: 2)).map((x) => x.file), [3, 2, 4, 1]);
    expect(SubsOnline.text([0x4C, 0x92, 0xE9, 0x74, 0xE9]), 'L’été');
    expect(SubsOnline.text(utf8.encode('été')), 'été');
  });
  test('temps d’écran : limite du jour, heure du coucher, rallonge', () async {
    setupCatalog();
    final s = AppState.I, avant = s.profile, d = DateTime(2026, 11, 4, 17);
    s.profile = Profile(id: 'gosse', name: 'Tom', kids: true);
    addTearDown(() {
      s.profile = avant;
      WatchLog.I.forget();
    });
    WatchLog.I.forget();
    expect(await KidTime.left(now: d), isNull);
    await s.setOpt('kidLimit#gosse', 60);
    expect(await KidTime.left(now: d), const Duration(hours: 1));
    await WatchLog.I.watched('movie:1001', 'F', '', const {'type': 'movie'}, 50 * 60, now: d);
    expect(await KidTime.left(now: d), const Duration(minutes: 10));
    expect(await KidTime.left(now: d, extra: 700), Duration.zero);
    await KidTime.extend(15, now: d);
    expect(await KidTime.left(now: d), const Duration(minutes: 25));
    expect(await KidTime.left(now: d.add(const Duration(days: 1))), const Duration(hours: 1), reason: 'le lendemain, tout repart');
    await s.setOpt('kidLimit#gosse', 0);
    await s.setOpt('kidNight#gosse', 1230);
    expect(await KidTime.left(now: DateTime(2026, 11, 5, 20)), const Duration(minutes: 30));
    expect(await KidTime.left(now: DateTime(2026, 11, 5, 21)), Duration.zero);
    expect(await KidTime.left(now: DateTime(2026, 11, 5, 3)), Duration.zero);
    await KidTime.extend(15, now: DateTime(2026, 11, 5, 21));
    expect(await KidTime.left(now: DateTime(2026, 11, 5, 21, 5)), const Duration(minutes: 10));
    s.profile = avant;
    expect(await KidTime.left(now: d), isNull, reason: 'les adultes ne sont pas concernés');
  });
  test('quiz : une seule bonne réponse, jamais le titre dans le résumé', () {
    final l = [for (var i = 0; i < 30; i++) QuizTitle(i, 'Titre Fameux $i', '${1980 + i}', 'Dans Titre Fameux $i, un héros part à l’aventure et rien ne se passe comme prévu, vraiment rien.', i.isEven ? 'img$i' : '')];
    for (var g = 0; g < 40; g++) {
      final q = Quiz.build(l, 12, math.Random(g), actors: {for (var i = 0; i < 30; i++) i: 'Acteur $i'}, otherActors: [for (var i = 0; i < 30; i++) 'Acteur $i']);
      expect(q.length, 12);
      expect(q.map((x) => x.kind).toSet().length, greaterThan(2));
      for (final x in q) {
        expect(x.choices.toSet().length, 4, reason: '${x.choices}');
        expect(x.right, inInclusiveRange(0, 3));
        if (x.kind == AskKind.plot) expect(x.text.toLowerCase(), isNot(contains('fameux')));
        if (x.kind == AskKind.picture) expect(x.image, isNotEmpty);
      }
    }
    expect(Quiz.build(l.take(2).toList(), 5, math.Random(1)), everyElement(predicate((QuizAsk x) => x.kind == AskKind.year)));
    expect([Quiz.points(true, 0), Quiz.points(true, 1), Quiz.points(false, 0)], [200, 100, 0]);
  });
  test('écran de veille : de vraies images, sans doublon', () {
    setupCatalog();
    final l = Screensaver.pick();
    expect(l.length, greaterThan(2));
    expect(l.map((p) => p.$1).toSet().length, l.length);
  });
  test('minuterie', () {
    final t = DateTime(2026, 12, 28, 23);
    Bedtime.minutes(30, now: t);
    expect(Bedtime.due(t.add(const Duration(minutes: 29))), isFalse);
    expect(Bedtime.due(t.add(const Duration(minutes: 30))), isTrue);
    Bedtime.afterCurrent();
    expect((Bedtime.at, Bedtime.on), (null, true));
    Bedtime.off();
    expect(Bedtime.on, isFalse);
  });
  test('fêtes : les bonnes dates, et l’apparence revient après', () async {
    expect([for (final y in [2026, 2027, 2028, 2030]) AppState.easter(y)], [DateTime(2026, 4, 5), DateTime(2027, 3, 28), DateTime(2028, 4, 16), DateTime(2030, 4, 21)]);
    String? f(int m, int d) => AppState.feteOf(DateTime(2027, m, d, 23, 30));
    expect([f(2, 13), f(2, 14), f(2, 15), f(3, 27), f(3, 28), f(3, 29), f(3, 30), f(6, 21), f(6, 23), f(10, 29), f(10, 31), f(11, 1), f(12, 25)],
        [null, 'valentin', null, null, 'paques', 'paques', null, 'ete', null, null, 'halloween', null, 'noel']);
    setupCatalog();
    final s = AppState.I;
    addTearDown(() => AppState.clock = null);
    AppState.clock = () => DateTime(2027, 10, 29, 12);
    s.checkSeason();
    await s.applyLook(const Look(uiSize: 2));
    AppState.clock = () => DateTime(2027, 10, 31, 12);
    s.checkSeason();
    expect((s.look.fall, s.look.uiSize, s.lookName, s.introStyle), ('halloween', 2, 'UTOPIA HALLOWEEN', 'halloween'));
    await s.setOpt('seasonThemes', false);
    s.checkSeason();
    expect((s.look.fall, s.introStyle), ('', 'eclipse'));
    await s.setOpt('seasonThemes', true);
    AppState.clock = () => DateTime(2027, 11, 1, 0, 5);
    s.checkSeason();
    expect(s.look.sameAs(const Look(uiSize: 2)), isTrue);
    await s.applyLook(const Look());
  });
  test('Noël se met tout seul les 24 et 25, puis l’apparence habituelle revient', () async {
    final s = AppState.I;
    addTearDown(() => AppState.clock = null);
    setupCatalog();
    AppState.clock = () => DateTime(2026, 12, 23, 23, 59);
    await s.applyLook(const Look(uiSize: 2, cardRadius: 20).withColor('primary', const Color(0xFF3B82F6)));
    final mien = s.look.encode();
    expect(s.introStyle, 'eclipse');
    await s.setOpt('introStyle', '3d');
    expect(s.introStyle, '3d');
    AppState.clock = () => DateTime(2026, 12, 24, 0, 1);
    s.checkSeason();
    expect(s.look.snow, isTrue);
    expect(s.lookName, 'UTOPIA NOËL');
    expect(s.introStyle, 'noel');
    expect((s.look.uiSize, s.look.cardRadius), (2, 20), reason: 'ses autres réglages restent');
    await s.applyLook(s.look.copyWith(cardGap: 25)); // une retouche pendant Noël…
    AppState.clock = () => DateTime(2026, 12, 25, 23, 59);
    s.checkSeason();
    expect(s.look.cardGap, 25);
    AppState.clock = () => DateTime(2026, 12, 26, 0, 1);
    s.checkSeason();
    expect(s.look.encode(), mien, reason: '…ne change rien à l’apparence habituelle');
    expect(s.introStyle, '3d', reason: 'son choix d’intro revient aussi');
    await s.setOpt('introStyle', 'auto');
    expect(s.introStyle, 'eclipse');
    await s.applyLook(const Look());
  });
  test('l’intro du Nouvel An passe toute seule le 31 et le 1er, et seulement ces jours-là', () async {
    final s = AppState.I;
    addTearDown(() => AppState.clock = null);
    setupCatalog();
    void le(int a, int m, int j, [int h = 12, int min = 0]) {
      AppState.clock = () => DateTime(a, m, j, h, min);
      s.checkSeason();
    }

    le(2026, 12, 30, 23, 59);
    await s.setOpt('introStyle', '3d');
    expect(s.introStyle, '3d');
    le(2026, 12, 31, 0, 0);
    expect(s.introStyle, 'nouvelan', reason: 'même si une autre intro est choisie');
    le(2027, 1, 1, 23, 59);
    expect(s.introStyle, 'nouvelan');
    await s.setOpt(s.introKey, 'eclipse'); // on peut quand même en changer ce jour-là
    expect(s.introStyle, 'eclipse');
    le(2027, 1, 2, 0, 0);
    expect(s.introStyle, '3d', reason: 'son choix habituel revient');
    await s.setOpt('introStyle', 'auto');
    expect(s.introStyle, 'eclipse');
    le(2027, 12, 31);
    expect(s.introStyle, 'eclipse', reason: 'le film montre 2027 : pas pour une autre année');
  });
  test('emoji coupés en deux par le serveur', () {
    expect(asStr('Film \ud83d'), 'Film ');
    expect(asStr('\udcfa Télé'), ' Télé');
    expect(asStr('🎬 Film 🇵🇹'), '🎬 Film 🇵🇹');
  });
  testWidgets('initiales d’un nom qui commence par un emoji', (t) async {
    await t.pumpWidget(const MaterialApp(home: SizedBox(width: 200, height: 200, child: NetImage('', label: '🎬🍿 📺📺 Canal'))));
    expect(t.takeException(), isNull);
    expect(find.textContaining('🎬'), findsOneWidget);
  });
  test('un champ bizarre ne fait pas perdre tout le catalogue', () {
    final c = lireTordu();
    expect(c.errors, isEmpty);
    expect(c.movies!.length, greaterThan(100));
    expect(c.series!.length, 60);
    expect(c.live!.length, 90);
  });
  test('nombres impossibles', () {
    for (final v in bizarres) {
      expect(() => asInt(v), returnsNormally, reason: '$v');
      expect(asDouble(v).isFinite, isTrue, reason: '$v');
      expect(() => imageFrom(v), returnsNormally, reason: '$v');
    }
  });
  test('fiches de 300 films et séries bizarres', () {
    for (var i = 0; i < 300; i++) {
      expect(() => MovieInfo.fromJson(infosFilm(i)), returnsNormally, reason: 'film $i');
      expect(() => SeriesInfo.fromJson(infosSerie(i)), returnsNormally, reason: 'série $i ${jsonEncode(infosSerie(i))}');
    }
  });
  test('réponses coupées en plein milieu ou qui ne sont pas du JSON', () {
    final bon = films();
    for (final t in ['', ' ', '[]', '{}', '[', '[null]', '[1,2]', '["a"]', '{"a":1}', '<html>502</html>', bon.substring(0, bon.length ~/ 2), '[{"stream_id":1}]']) {
      for (final s in ['live_cats', 'vod_cats', 'series_cats', 'live', 'vod', 'series']) {
        expect(() => readCatalog((null, {s: Uint8List.fromList(utf8.encode(t))}, <String>{})), returnsNormally, reason: '$s : $t');
      }
    }
  });
  test('adresses de serveur tapées n’importe comment', () {
    for (final v in [...bizarres.map((x) => '$x'), 'exemple.com:abc', 'http://', '://', 'http://a:b@c:80/x?y=1', 'HTTP://EXEMPLE.com:8080/get.php?username=a&password=b', 'http://[::1]:80']) {
      expect(() => Account.normalizeServer(v), returnsNormally, reason: v);
    }
  });
  test('identifiants jamais visibles dans les messages', () {
    for (final t in [
      "ClientException with SocketException: Failed host lookup, uri=http://serveur.tv:8080/player_api.php?username=Dupont&password=Secret9&action=get_series",
      'Failed to open http://serveur.tv:8080/movie/Dupont/Secret9/1234.mkv.',
      'Failed to open http://serveur.tv/Dupont/Secret9/1234',
      'http://serveur.tv/live/Dupont/Secret9/77.ts puis http://serveur.tv/timeshift/Dupont/Secret9/60/2026-12-22:20-30/8.ts',
      'https://serveur.tv/streaming/timeshift.php?username=Dupont&password=Secret9&stream=3',
      'http://Dupont:Secret9@serveur.tv/x',
    ]) {
      final r = sansSecrets(t);
      expect(r, isNot(contains('Dupont')), reason: r);
      expect(r, isNot(contains('Secret9')), reason: r);
      expect(r, contains('serveur.tv'));
    }
    expect(sansSecrets('Lecture « Film 12 » : reconnexion n°2'), 'Lecture « Film 12 » : reconnexion n°2');
    expect(sansSecrets('https://image.tmdb.org/t/p/w500/abc.jpg'), contains('tmdb'));
  });
}
