import 'dart:ui' as ui;
// La vraie appli, déjà connectée au faux serveur (outils/serveur.py), qui raconte au robot ce qu'elle
// affiche et lui obéit. Jamais incluse dans l'appli publiée.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:http/http.dart' as http;
import 'package:onde/widgets/intro.dart';
import 'package:onde/widgets/snow.dart';
import 'package:onde/widgets/intro_films.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/downloads.dart';
import 'package:onde/core/errors.dart';
import 'package:onde/core/event_show.dart';
import 'package:onde/core/launcher.dart';
import 'package:onde/core/look.dart';
import 'package:onde/core/models.dart';
import 'package:onde/main.dart' as appli;
import 'package:onde/player/player_screen.dart';
import 'package:onde/widgets/look_panel.dart';
import 'package:onde/core/reminders.dart';
import 'package:onde/core/sync.dart';
import 'package:onde/screens/match_screen.dart';
import 'package:onde/screens/quiz_screen.dart';
import 'package:onde/widgets/screensaver.dart';
import 'package:onde/widgets/sync_offer.dart';
import 'package:onde/screens/sync_screen.dart';
import 'package:onde/player/bedtime.dart';
import 'package:onde/player/dual_screen.dart';
import 'package:onde/screens/downloads_screen.dart';
import 'package:onde/screens/guide_screen.dart';
import 'package:onde/screens/matches_screen.dart';
import 'package:onde/screens/teams_screen.dart';
import 'package:onde/screens/speed_screen.dart';
import 'package:onde/screens/catalog_screen.dart';
import 'package:onde/screens/surprise_screen.dart';
import 'package:onde/screens/year_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../checks/fake_tmdb.dart';

const serveur = String.fromEnvironment('SERVEUR', defaultValue: 'http://10.0.2.2:8099');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  // Un mot de passe par installation : deux essais en même temps ne se voient pas dans la synchro
  final passe = prefs.getString('essai.passe') ?? 'e${DateTime.now().microsecondsSinceEpoch}';
  await prefs.setString('essai.passe', passe);
  final compte = Account(name: 'Essai', server: serveur, username: 'essai', password: passe);
  await prefs.setString('accounts', jsonEncode([compte.toJson()]));
  await prefs.setString('currentAccount', compte.id);
  Timer(const Duration(seconds: 2), () {
    final avant = FlutterError.onError;
    FlutterError.onError = (d) {
      final ou = RegExp(r'lib/\S+\.dart:\d+:\d+').allMatches(d.toString()).map((m) => m[0]).take(3).join(' ');
      if (ou.isNotEmpty) _details.add('${d.exceptionAsString().split('\n').first} → $ou');
      avant?.call(d);
    };
  });
  Timer.periodic(const Duration(milliseconds: 700), (_) => _raconte());
  await appli.main();
}

final _details = <String>{};
bool _occupe = false;
Future<void> _raconte() async {
  if (_occupe) return;
  _occupe = true;
  try {
    final r = await http.post(Uri.parse('$serveur/etat'), body: jsonEncode(_etat())).timeout(const Duration(seconds: 25)) /* un simulateur figé ne perd pas les ordres */;
    for (final o in jsonDecode(r.body) as List) {
      _obeit('$o');
    }
  } catch (e) {
    debugPrint('ESSAI $e');
  }
  _occupe = false;
}

BuildContext? _nav;
dynamic _lecteur;

Map<String, dynamic> _etat() {
  final textes = <Map<String, dynamic>>[];
  _lecteur = null;
  final ratio = WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;
  final ecran = WidgetsBinding.instance.platformDispatcher.views.first.physicalSize;
  void visite(Element e) {
    if (e is StatefulElement && e.state is NavigatorState) _nav ??= e;
    if (e is StatefulElement && e.widget is PlayerScreen) _lecteur = e.state;
    final ro = e.renderObject;
    if (e is RenderObjectElement && ro is RenderParagraph && ro.attached && ro.hasSize) {
      final c = ro.localToGlobal(ro.size.center(Offset.zero)) * ratio;
      final t = ro.text.toPlainText().trim();
      if (t.isNotEmpty && c.dx > 0 && c.dy > 0 && c.dx < ecran.width && c.dy < ecran.height && textes.length < 160) {
        textes.add({'t': t.length > 80 ? t.substring(0, 80) : t, 'x': c.dx.round(), 'y': c.dy.round()});
      }
    }
    e.debugVisitOnstageChildren(visite);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visite);
  final f = FocusManager.instance.primaryFocus;
  final lus = <String>[];
  void lit(Element e) {
    if (e.widget is Text && lus.length < 4) lus.add((e.widget as Text).data ?? '');
    e.visitChildren(lit);
  }

  (f?.context as Element?)?.visitChildren(lit);
  final zone = f?.context == null ? null : f!.rect;
  return {
    'textes': textes,
    'focus': f == null
        ? null
        : {'nom': f.debugLabel ?? '', 'textes': lus, 'fige': f is FocusScopeNode, if (zone != null) 'zone': [zone.left.round(), zone.top.round(), zone.width.round(), zone.height.round()]},
    'erreurs': ErrorLog.entries,
    'details': _details.take(12).toList(),
    'passe': AppState.I.current?.password ?? '',
    'catalogue': {'films': AppState.I.movieById.length, 'series': AppState.I.seriesById.length, 'chaines': AppState.I.channelById.length},
    'progression': AppState.I.progress,
    'telecharges': [for (final x in Downloads.I.items) {'cle': x.key, 'etat': x.state.name, 'recu': x.got, 'total': x.total, 'erreur': x.error}],
    'hors_ligne': AppState.I.offline,
    if (_lecteur != null) 'lecteur': _lecture(_lecteur),
  };
}

Map<String, dynamic> _lecture(dynamic l) {
  final s = l.player.state;
  return {
    'titre': l.item.title,
    'sous': l.item.subtitle,
    'cle': l.item.key,
    'position': s.position.inMilliseconds / 1000,
    'duree': s.duration.inMilliseconds / 1000,
    'joue': s.playing,
    'charge': s.buffering,
    'largeur': s.width,
    'audio': '${s.track.audio.id} ${s.track.audio.language} ${s.track.audio.title}',
    'sous_titres': '${s.track.subtitle.id} ${s.track.subtitle.title}',
    'erreur': l.fatalError,
    'reconnexion': l.reconnecting,
    'commandes': l.controlsVisible,
  };
}

/// film:1 · episode:serie:saison:numero · chaine:3 · aller:120 (secondes) · fermer · reglage:cle:valeur
Future<void> _obeit(String ordre) async {
  final p = ordre.split(':'), s = AppState.I, ctx = _nav;
  if (ctx == null || !ctx.mounted) return;
  int n(int i) => int.parse(p[i]);
  switch (p[0]) {
    case 'film':
      Launcher.playMovie(ctx, s.movieById[n(1)]!);
    case 'episode':
      final serie = s.seriesById[n(1)]!;
      final infos = await s.api!.seriesInfo(serie.id);
      if (!ctx.mounted) return;
      Launcher.playEpisode(ctx, serie, infos, infos.seasons[n(2)]!.firstWhere((e) => e.number == n(3)));
    case 'chaine':
      Launcher.playChannels(ctx, s.channelById.values.take(30).toList(), n(1));
    case 'decodeur':
      await _lecteur?.chooseDecoder(n(1));
    case 'pause':
      _lecteur?.player.pause();
    case 'aller':
      _lecteur?.player.seek(Duration(seconds: n(1)));
    case 'fermer':
      (ctx as StatefulElement).state is NavigatorState ? ((ctx).state as NavigatorState).popUntil((r) => r.isFirst) : null;
    case 'intro': // avec les affiches du faux serveur
      await FilmWall.prepare(force: true);
      await s.setOpt(s.introKey, p.length > 1 ? p[1] : 'biblio'); // la clé change pendant Noël
      UtopiaIntro.force = true;
      if (ctx.mounted) Navigator.of(ctx).push(PageRouteBuilder(pageBuilder: (c, a, b) => const UtopiaIntro(child: SizedBox.expand(child: ColoredBox(color: Color(0xFF00FF00))))));
    case 'annee': // une année entière inventée, pour voir l'écran
      final films = s.movies.take(40).toList(), series = s.series.take(6).toList(), an = yearToTell();
      for (final (i, m) in films.indexed) {
        s.progress['movie:${m.id}'] = {'type': 'movie', 'id': m.id, 'title': m.name, 'image': m.poster, 'pos': 6600, 'dur': 6600, 'done': true, 'at': DateTime(an, 1 + i % 11, 1 + i % 27, 21).millisecondsSinceEpoch};
      }
      for (var i = 0; i < 120; i++) {
        final x = series[i % 5 == 0 ? i % series.length : 0];
        s.progress['ep:9$i'] = {'type': 'episode', 'seriesId': x.id, 'epId': '9$i', 'title': x.name, 'poster': x.poster, 'image': '', 'pos': 2700, 'dur': 2700, 'done': true, 'at': DateTime(an, 3 + i ~/ 20, 1 + i ~/ 8, 20 + i % 3).millisecondsSinceEpoch};
      }
      await s.saveProgress('movie:9999', const Duration(minutes: 9), const Duration(hours: 2), {'type': 'movie', 'id': 9999, 'title': 'x'}); // gardé sur l'appareil
      if (ctx.mounted) openYear(ctx);
    case 'tmdb': // réponses inventées : acteurs, sagas, recommandations
      fauxTmdb();
      await s.setTaste('movie:${s.movies[30].id}', 1);
      final l = await s.addList('Avec maman');
      for (final m in s.movies.skip(50).take(6)) {
        await s.toggleInList(l, 'movie:${m.id}');
      }
    case 'serie':
      final f = s.movieById[1]!, g = s.movieById[6]!;
      EventShow.debugFetch = () async => {
            'slug': 'essai', 'titre': 'Série d’essai', 'resume': 'Deux vidéos pour vérifier.', 'fin': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch, //
            'affiche': f.poster, 'fond': f.poster,
            'episodes': [for (final (i, m) in [f, g].indexed) {'n': i + 1, 'titre': 'Épisode ${i + 1}', 'image': m.poster, 'id': s.api!.movieUrls(m.id, m.extension).first}],
          };
      await EventShow.I.load();
    case 'telechargements':
      if (ctx.mounted) openDownloads(ctx);
    case 'fiche':
      if (ctx.mounted) Menus.openMovie(ctx, s.movieById[n(1)]!);
    case 'serie':
      if (ctx.mounted) Menus.openSeries(ctx, s.seriesById[n(1)]!);
    case 'guide':
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const GuideScreen()));
    case 'matchs':
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const MatchesScreen()));
    case 'debit':
      SpeedTest.internet = Uri.parse('$serveur/movie/essai/essai/1.mp4');
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const SpeedScreen()));
    case 'deux':
      final c = s.channels;
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => DualScreen(left: c[n(1)], right: c[n(2)])));
    case 'rappel': // un programme qui commence dans une minute
      final c = s.channels[3], t = DateTime.now().add(const Duration(seconds: 65));
      await Reminders.I.toggle(c, EpgEntry('Le match de ce soir', '', t, t.add(const Duration(hours: 2))));
    case 'equipes':
      if (p.length > 1) return s.toggleFav('team:${p.sublist(1).join(':')}');
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const TeamsScreen()));
    case 'match':
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const MatchScreen()));
    case 'synchro':
      if (p.length > 1 && p[1] == 'neuf') { // comme un appareil où l'appli vient d'être installée
        await Sync.I.unlink();
        await (await SharedPreferences.getInstance()).remove('sync.asked|${s.scope}');
        if (ctx.mounted) unawaited(offerSync(ctx));
        return;
      }
      if (p.length > 1) return Sync.I.unlink(erase: true);
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const SyncScreen()));
    case 'veille':
      if (ctx.mounted) Screensaver.show(ctx);
    case 'quiz':
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const QuizScreen()));
    case 'enfant': // une limite atteinte
      s.profile.kids = p[1] == '1';
      await s.setOpt('kidLimit#${s.profile.id}', p[1] == '1' ? 1 : 0);
    case 'theme':
      await s.applyLook(builtInThemes.firstWhere((t) => t.id == p[1]).look);
    case 'surprise':
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const SurpriseScreen()));
    case 'catalogue':
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const Scaffold(body: CatalogScreen(kind: CatalogKind.movies))));
    case 'minuterie': // en secondes
      Bedtime.at = DateTime.now().add(Duration(seconds: n(1)));
    case 'profil':
      await s.addProfile(p[1], 1, false);
    case 'apparence':
      if (ctx.mounted) Navigator.of(ctx).push(MaterialPageRoute(builder: (c) => Scaffold(body: ListView(padding: const EdgeInsets.all(28), children: lookPickers(c)))));
    case 'neige':
      final l = s.look; // 0 : sans neige, 1 : avec
      await s.applyLook(l.copyWith(snow: p[1] == '1'));
      Snow.I.fallen = 900;
    case 'mesure': // temps de calcul et de dessin de chaque image pendant 10 s
      final b = <int>[], d = <int>[];
      void note(List<ui.FrameTiming> l) {
        for (final f in l) {
          b.add(f.buildDuration.inMicroseconds);
          d.add(f.rasterDuration.inMicroseconds);
        }
      }
      SchedulerBinding.instance.addTimingsCallback(note);
      await Future.delayed(const Duration(seconds: 10));
      SchedulerBinding.instance.removeTimingsCallback(note);
      b.sort();
      d.sort();
      String mid(List<int> v) => v.isEmpty ? '-' : (v[v.length ~/ 2] / 1000).toStringAsFixed(1);
      debugPrint('MESURE ${p.length > 1 ? p[1] : ''} images=${d.length} calcul=${mid(b)} dessin=${mid(d)} occupe=${(d.fold(0, (a, x) => a + x) / 1e5).round()}%');
    case 'reglage':
      await s.setOpt(p[1], int.tryParse(p[2]) ?? (p[2] == 'true' ? true : p[2] == 'false' ? false : p[2]));
  }
}
