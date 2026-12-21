// Reprise de lecture, pour de vrai : le lecteur d'UTOPIA (mpv) face à de faux serveurs IPTV.
// Nécessite libmpv et ffmpeg (installés par GitHub Actions) ; ignoré sinon.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/errors.dart';
import 'package:onde/core/models.dart';
import 'package:onde/player/player_screen.dart';
import 'package:onde/player/relay.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Binding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false; // vrai réseau local
}

enum Mode { normal, uneConnexion, sansSaut }

/// Serveur de films : normal, limité à une connexion, ou qui ignore les sauts.
Future<HttpServer> serve(File film, Mode mode) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final size = await film.length();
  var active = 0;
  server.listen((req) async {
    final res = req.response;
    if (mode == Mode.uneConnexion && active > 0) {
      res.statusCode = 403;
      await res.close();
      return;
    }
    active++;
    RandomAccessFile? f;
    try {
      final range = RegExp(r'bytes=(\d+)').firstMatch(req.headers.value('range') ?? '');
      final from = mode == Mode.sansSaut || range == null ? 0 : int.parse(range[1]!);
      res.statusCode = from > 0 || range != null && mode != Mode.sansSaut ? 206 : 200;
      if (mode != Mode.sansSaut) {
        res.headers
          ..set('accept-ranges', 'bytes')
          ..set('content-range', 'bytes $from-${size - 1}/$size');
      }
      res.contentLength = size - from;
      res.bufferOutput = false;
      f = await film.open();
      await f.setPosition(from);
      // Débit limité : la connexion reste ouverte, comme sur un vrai serveur
      while (true) {
        final b = await f.read(32 * 1024);
        if (b.isEmpty) break;
        res.add(b);
        await res.flush();
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      await res.close();
    } catch (_) {
    } finally {
      await f?.close();
      active--;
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
    SharedPreferences.setMockInitialValues({});
    await AppState.I.init();
  });

  // (seulement les secondes passées, pas la position exacte : elle avance pendant le test)
  Future<int> watch(WidgetTester tester, Mode mode, {int from = 900, int secs = 26}) async {
    ErrorLog.entries.clear();
    Relay.hosts.clear();
    final server = await serve(film, mode);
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
      ]),
    ));
    final end = DateTime.now().add(Duration(seconds: secs));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Lecture impossible'), findsNothing, reason: ErrorLog.entries.join('\n'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await server.close(force: true);
    debugPrint('$mode → ${s.progress['movie:1']?['pos']}\n${ErrorLog.entries.join('\n')}');
    return asInt(s.progress['movie:1']?['pos']);
  }

  const limit = Timeout(Duration(minutes: 3));

  testWidgets('serveur normal : reprend à 15:00', (tester) async {
    expect(await watch(tester, Mode.normal), inInclusiveRange(905, 960));
  }, skip: !tools, timeout: limit);

  testWidgets('serveur à une seule connexion : reprend aussi à 15:00', (tester) async {
    expect(await watch(tester, Mode.uneConnexion), inInclusiveRange(903, 960));
    expect(Relay.hosts, contains('127.0.0.1'));
  }, skip: !tools, timeout: limit);

  testWidgets('serveur sans saut : lit quand même, sans perdre la position', (tester) async {
    expect(await watch(tester, Mode.sansSaut, secs: 45), 900);
    expect(ErrorLog.entries.join(), contains('ÉCHEC'));
  }, skip: !tools, timeout: limit);

  testWidgets('film jamais vu : part du début et se sauvegarde', (tester) async {
    expect(await watch(tester, Mode.uneConnexion, from: 0, secs: 34), inInclusiveRange(21, 40));
  }, skip: !tools, timeout: limit);
}
