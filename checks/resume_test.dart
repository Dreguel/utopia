// Reprise de lecture, pour de vrai : le lecteur d'UTOPIA (mpv) face à de faux serveurs IPTV.
// Nécessite libmpv et ffmpeg (installés par GitHub Actions) ; ignoré sinon.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/native.dart';
import 'package:onde/core/errors.dart';
import 'package:onde/core/models.dart';
import 'package:onde/player/player_screen.dart';
import 'package:onde/player/relay.dart';
import 'package:onde/player/thumbs.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Binding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false; // vrai réseau local
}

enum Mode { normal, uneConnexion, sansSaut, panne }

/// Serveur de films : normal, limité à une connexion, ou qui ignore les sauts.
Future<HttpServer> serve(File film, Mode mode) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final size = await film.length();
  var active = 0;
  final clock = Stopwatch()..start();
  bool down() => mode == Mode.panne && clock.elapsed.inSeconds > 8 && clock.elapsed.inSeconds < 50;
  server.listen((req) async {
    final refused = mode == Mode.uneConnexion && active > 0;
    final range = RegExp(r'bytes=(\d+)').firstMatch(req.headers.value('range') ?? '');
    final jump = mode != Mode.sansSaut && range != null;
    final from = jump ? int.parse(range[1]!) : 0;
    // Connexion brute : on voit tout de suite quand le lecteur raccroche
    final socket = await req.response.detachSocket(writeHeaders: false);
    socket.done.ignore(); // le lecteur raccroche quand il veut : normal
    if (down()) return socket.destroy();
    if (refused) {
      socket.write('HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n');
      await socket.close();
      return;
    }
    active++;
    var gone = false;
    socket.listen((_) {}, onDone: () => gone = true, onError: (_) => gone = true);
    final f = await film.open();
    try {
      socket.write('HTTP/1.1 ${jump ? '206 Partial Content' : '200 OK'}\r\nContent-Type: video/x-matroska\r\n'
          'Content-Length: ${size - from}\r\n'
          '${mode == Mode.sansSaut ? '' : 'Accept-Ranges: bytes\r\n'}'
          '${jump ? 'Content-Range: bytes $from-${size - 1}/$size\r\n' : ''}'
          'Connection: close\r\n\r\n');
      await f.setPosition(from);
      // Débit limité : la connexion reste ouverte, comme sur un vrai serveur
      while (!gone && !down()) {
        final b = await f.read(32 * 1024);
        if (b.isEmpty) break;
        socket.add(b);
        await socket.flush();
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
    } catch (_) {
    } finally {
      active--;
      await f.close();
      socket.destroy();
    }
  });
  return server;
}

void main() {
  _Binding();
  final tools = Platform.isLinux && Process.runSync('which', ['ffmpeg']).exitCode == 0 &&
      Process.runSync('sh', ['-c', 'ldconfig -p | grep -q libmpv']).exitCode == 0;
  late File film;

  setUpAll(() async {
    if (!tools) return;
    MediaKit.ensureInitialized();
    PlayerScreen.headless = true;
    film = File('${Directory.systemTemp.createTempSync('utopia').path}/film.mkv');
    final r = await Process.run('ffmpeg', [
      '-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=s=320x180:r=25', '-f', 'lavfi', '-i', 'sine=440', '-t', '1800', //
      '-c:v', 'libx264', '-preset', 'ultrafast', '-b:v', '500k', '-g', '100', '-c:a', 'aac', film.path,
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    await AppState.I.init();
  });

  // (seulement les secondes passées, pas la position exacte : elle avance pendant le test)
  Future<int> watch(WidgetTester tester, Mode mode, {int from = 900, int secs = 26, int parasites = 0, int tard = 6, File? file, Map<int, List<LogicalKeyboardKey>> keys = const {}}) async {
    ErrorLog.entries.clear();
    Relay.hosts.clear();
    final server = await serve(file ?? film, mode);
    final s = AppState.I;
    s.progress = {if (from > 0) 'movie:1': {'type': 'movie', 'id': 1, 'pos': from, 'dur': 1800, 'done': false, 'at': 1}};
    await tester.pumpWidget(MaterialApp(
      home: PlayerScreen(playlist: [
        PlayItem(
          kind: MediaKind.movie,
          key: 'movie:1',
          title: 'Film',
          urls: ['http://127.0.0.1:${server.port}/movie/1.mkv'],
          meta: const {'type': 'movie', 'id': 1},
        ),
        if (keys.isNotEmpty)
          PlayItem(
            kind: MediaKind.movie,
            key: 'movie:2',
            title: 'Suite',
            urls: ['http://127.0.0.1:${server.port}/movie/2.mkv'],
            meta: const {'type': 'movie', 'id': 2},
          ),
      ]),
    ));
    var near = 0;
    final end = DateTime.now().add(Duration(seconds: secs));
    var tick = 0;
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 200));
      for (final k in keys[tick++] ?? const <LogicalKeyboardKey>[]) {
        await tester.sendKeyEvent(k);
      }
      // Comme media_kit_video 1.3.1 sur Android : retour à 0 dès que l'écran vidéo est prêt
      final player = (tester.state(find.byType(PlayerScreen)) as dynamic).player as Player;
      // (vu sur une TV : environ 3 s après être arrivé au bon endroit)
      if (parasites > 0 && player.state.position.inSeconds >= from - 5) near++;
      if (near == tard) {
        near = 0;
        parasites--;
        await player.seek(Duration.zero);
        await tester.pump(const Duration(milliseconds: 700));
      }
    }
    expect(find.text('Lecture impossible'), findsNothing, reason: ErrorLog.entries.join('\n'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await server.close(force: true);
    debugPrint('$mode → ${s.progress['movie:1']?['pos']}\n${ErrorLog.entries.join('\n')}');
    return asInt(s.progress['movie:1']?['pos']);
  }

  const limit = Timeout(Duration(minutes: 3));

  test('épisode de 4 minutes fini au générique : la saison 2 prend la suite', () async {
    final s = AppState.I;
    Map<String, dynamic> meta(int season, int ep) => {'type': 'episode', 'seriesId': 7, 'season': season, 'ep': ep, 'epId': '$season$ep'};
    s.progress = {};
    const dur = Duration(minutes: 4);
    await s.saveProgress('ep:15', const Duration(seconds: 150), dur, meta(1, 5));
    expect(s.isWatched('ep:15'), isFalse);
    await s.saveProgress('ep:15', const Duration(seconds: 200), dur, meta(1, 5));
    expect(s.isWatched('ep:15'), isTrue);
    await s.setUpNext('ep:21', meta(2, 1), dur.inSeconds);
    expect(s.continueWatching.single.key, 'ep:21');
    // Série normale : passée à la main pendant le générique
    await s.saveProgress('ep:21', const Duration(minutes: 40), const Duration(minutes: 45), meta(2, 1));
    expect(s.isWatched('ep:21'), isFalse);
    await s.saveProgress('ep:21', const Duration(minutes: 40), const Duration(minutes: 45), meta(2, 1), ended: true);
    expect(s.isWatched('ep:21'), isTrue);
  });

  testWidgets('serveur normal : reprend à 15:00', (tester) async {
    expect(await watch(tester, Mode.normal), inInclusiveRange(905, 960));
    expect(ErrorLog.entries.join(), isNot(contains('Image')));
  }, skip: !tools, timeout: limit);

  testWidgets('le moteur vidéo revient à 0 tout seul : on retourne à 15:00', (tester) async {
    expect(await watch(tester, Mode.normal, parasites: 2), inInclusiveRange(903, 960));
  }, skip: !tools, timeout: limit);

  testWidgets('retour à 0 juste après être arrivé : on retourne à 15:00', (tester) async {
    expect(await watch(tester, Mode.normal, parasites: 1, tard: 14), inInclusiveRange(903, 960));
  }, skip: !tools, timeout: limit);

  testWidgets('serveur à une seule connexion : reprend aussi à 15:00', (tester) async {
    expect(await watch(tester, Mode.uneConnexion), inInclusiveRange(903, 960));
    expect(Relay.hosts, contains('127.0.0.1'));
  }, skip: !tools, timeout: limit);

  testWidgets('serveur sans saut : lit quand même, sans perdre la position', (tester) async {
    expect(await watch(tester, Mode.sansSaut, secs: 45), 900);
    expect(ErrorLog.entries.join(), contains('ÉCHEC'));
  }, skip: !tools, timeout: limit);

  testWidgets('coupure du réseau en plein film : reprend là où on en était', (tester) async {
    expect(await watch(tester, Mode.panne, secs: 85), inInclusiveRange(925, 990));
  }, skip: !tools, timeout: limit);

  testWidgets('film jamais vu : part du début et se sauvegarde', (tester) async {
    expect(await watch(tester, Mode.uneConnexion, from: 0, secs: 34), inInclusiveRange(21, 40));
  }, skip: !tools, timeout: limit);

  // Fichier dont l'image est détruite (ou absente) : le son avance seul
  Future<File> broken(List<String> args) async {
    final f = File('${film.parent.path}/sans_image.mkv');
    final r = await Process.run('ffmpeg', ['-v', 'error', '-y', '-i', film.path, '-t', '120', '-c', 'copy', ...args, f.path]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    return f;
  }

  testWidgets('image indéchiffrable : essaie les autres décodages, puis le dit', (tester) async {
    final f = (await tester.runAsync(() => broken(['-bsf:v', 'noise=amount=1'])))!;
    expect(await watch(tester, Mode.normal, from: 0, secs: 45, file: f), greaterThan(21));
    expect(ErrorLog.entries.join(), allOf(contains('Compatible'), contains('Sans la puce vidéo'), contains('illisible ici')));
  }, skip: !tools, timeout: limit);

  testWidgets('fichier sans vidéo : dit que ça vient du serveur', (tester) async {
    final f = (await tester.runAsync(() => broken(['-vn'])))!;
    await watch(tester, Mode.normal, from: 0, secs: 20, file: f);
    expect(ErrorLog.entries.join(), contains('ne contient pas de vidéo'));
  }, skip: !tools, timeout: limit);

  testWidgets('avance rapide pendant le chargement : la reprise est gardée', (tester) async {
    expect(await watch(tester, Mode.normal, keys: {0: [LogicalKeyboardKey.mediaFastForward]}), inInclusiveRange(903, 960));
  }, skip: !tools, timeout: limit);

  testWidgets('avance rapide puis épisode suivant : le suivant part du début', (tester) async {
    await watch(tester, Mode.normal, secs: 45, keys: {50: [LogicalKeyboardKey.mediaFastForward, LogicalKeyboardKey.mediaTrackNext]});
    expect(asInt(AppState.I.progress['movie:2']?['pos']), inInclusiveRange(21, 45));
  }, skip: !tools, timeout: limit);

  /// Le film se lit en entier pendant qu'on demande des aperçus : pas un octet perdu, jamais deux connexions.
  Future<void> apercus(WidgetTester tester, Mode mode) => tester.runAsync(() async {
        final server = await serve(film, mode);
        final url = 'http://127.0.0.1:${server.port}/movie/1.mkv';
        final relay = mode == Mode.uneConnexion ? await Relay.start(url, 'essai') : null;
        final got = BytesBuilder();
        var reading = true;
        await Future<void>.delayed(Duration.zero);
      final reader = () async {
          final c = HttpClient();
          final r = await (await c.getUrl(Uri.parse(relay?.url ?? url))).close();
          await for (final b in r.timeout(const Duration(seconds: 30))) {
            got.add(b);
            if (got.length > 12 << 20) break;
          }
          reading = false;
          c.close(force: true);
        }();
        final t = Thumbs(url, relay), seen = <String>{};
        t.onShot = (s) => seen.add('${s.at.inSeconds}:${s.width}x${s.height}:${Object.hashAll(s.pixels.take(40000))}');
        for (final at in const [300, 900, 1500]) {
          final clock = Stopwatch()..start();
          t.want(Duration(seconds: at));
          while (!t.ready.value && clock.elapsed.inSeconds < 20) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
          debugPrint('aperçu $mode $at s : ${t.ready.value ? '${clock.elapsedMilliseconds} ms' : 'RIEN'}');
          expect(t.ready.value, isTrue, reason: 'aperçu à $at s');
          t.done();
          await Future<void>.delayed(const Duration(milliseconds: 800));
        }
        expect(seen.map((s) => s.split(':').last).toSet().length, greaterThanOrEqualTo(3), reason: 'images différentes : $seen');
        expect(seen.first, contains('320x180'));
        await reader;
        expect(reading, isFalse);
        final real = await film.openRead(0, got.length).fold<BytesBuilder>(BytesBuilder(), (a, b) => a..add(b));
        expect(listEquals(got.takeBytes(), real.takeBytes()), isTrue, reason: 'le film a été abîmé par les aperçus');
        t.dispose();
        relay?.close();
        await server.close(force: true);
      });

  // Encodés comme de vrais films : images de référence croisées, une image clé toutes les 10 s, gros débit
  for (final (nom, taille, codec) in const [
    ('1080p', '1920x1080', ['-c:v', 'libx264', '-preset', 'veryfast', '-bf', '3', '-b:v', '8M', '-maxrate', '8M', '-bufsize', '8M', '-pix_fmt', 'yuv420p']),
    ('4K HEVC', '3840x2160', ['-c:v', 'libx265', '-preset', 'ultrafast', '-b:v', '16M', '-pix_fmt', 'yuv420p10le', '-x265-params', 'log-level=error:bframes=4:open-gop=1']),
  ]) {
    testWidgets('aperçus : vrai film $nom', (tester) => tester.runAsync(() async {
          final d = film.parent.path;
          Future<void> ff(List<String> a) async {
            final r = await Process.run('ffmpeg', ['-v', 'error', '-y', ...a]);
            expect(r.exitCode, 0, reason: '${r.stderr}');
          }

          await ff(['-f', 'lavfi', '-i', 'testsrc2=s=$taille:r=24', '-t', '30', '-vf', 'noise=alls=12:allf=t', ...codec, '-g', '240', '-keyint_min', '240', '$d/court.mkv']);
          await ff(['-stream_loop', '9', '-i', '$d/court.mkv', '-c', 'copy', '$d/vrai.mkv']);
          for (final skip in const ['nonkey', 'default']) {
            Thumbs.skip = skip;
            final server = await serve(File('$d/vrai.mkv'), Mode.normal);
            final t = Thumbs('http://127.0.0.1:${server.port}/movie/1.mkv', null);
            for (final at in const [45, 125, 215]) {
              final clock = Stopwatch()..start();
              t.want(Duration(seconds: at));
              while (!t.ready.value && clock.elapsed.inSeconds < 14) {
                await Future<void>.delayed(const Duration(milliseconds: 30));
              }
              debugPrint('vrai film $nom, $skip, $at s : ${t.ready.value ? '${clock.elapsedMilliseconds} ms' : 'RIEN'}');
              if (skip == 'default') expect(clock.elapsed.inSeconds, lessThan(8), reason: 'aperçu trop lent');
              t.done();
              await Future<void>.delayed(const Duration(milliseconds: 1500));
            }
            t.dispose();
            await server.close(force: true);
          }
        }), skip: !tools, timeout: limit);
  }

  testWidgets('aperçus en image', (tester) => apercus(tester, Mode.normal), skip: !tools, timeout: limit);
  testWidgets('aperçus avec une seule connexion : le film continue', (tester) => apercus(tester, Mode.uneConnexion), skip: !tools, timeout: limit);

  testWidgets("TV : aller jusqu'au format de l'image sans perdre la sélection", (tester) async {
    Native.isTv = true;
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(() {
      Native.isTv = false;
      tester.view.reset();
    });
    String focus() {
      final out = <String>[];
      void lit(Element e) {
        if (e.widget is Text) out.add((e.widget as Text).data ?? '');
        e.visitChildren(lit);
      }

      final f = FocusManager.instance.primaryFocus;
      (f?.context as Element?)?.visitChildren(lit);
      return '${f?.debugLabel} ${out.join(' ')}';
    }

    final server = (await tester.runAsync(() => serve(film, Mode.normal)))!;
    await tester.pumpWidget(MaterialApp(
      home: PlayerScreen(playlist: [
        PlayItem(kind: MediaKind.movie, key: 'movie:9', title: 'Film', urls: ['http://127.0.0.1:${server.port}/movie/9.mkv'], meta: const {'type': 'movie', 'id': 9}),
      ]),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    final vus = <String>[focus()];
    for (final k in [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowLeft]) {
      await tester.sendKeyEvent(k);
      await tester.pump(const Duration(milliseconds: 60));
      vus.add(focus());
    }
    debugPrint('parcours : ${vus.join(' > ')}');
    expect(vus[2], contains('Audio'));
    expect(vus[3], contains('Original'));
    expect(vus[4], contains('Vitesse'));
    expect(vus[6], contains('Audio'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(() => server.close(force: true));
  }, skip: !tools, timeout: limit);
}
