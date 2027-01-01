// Envoi d'un film du téléphone à la TV, et relais pour Chromecast : de vraies connexions sur cette machine.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/cast.dart';
import 'package:onde/core/cast_proxy.dart';
import 'package:onde/core/chromecast.dart';
import 'package:onde/core/look.dart';
import 'package:onde/core/models.dart';
import 'package:onde/core/tv_link.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Binding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

/// Un Chromecast pour de faux, qui se comporte comme un vrai : il ne donne rien tant qu'on ne lui demande pas
/// d'ouvrir le lecteur, il affiche déjà son économiseur d'écran, et il colle ou coupe ses messages.
class FauxChromecast {
  FauxChromecast(this.server, {this.refuse = 0});
  final SecureServerSocket server;
  int refuse; // nombre de vidéos refusées avant d'accepter
  final recus = <(String, Map<String, dynamic>)>[];
  SecureSocket? client;

  static Future<FauxChromecast> ouvre({int refuse = 0}) async {
    final d = await Directory.systemTemp.createTemp('cc');
    final r = await Process.run('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', '${d.path}/k', '-out', '${d.path}/c', '-days', '2', '-subj', '/CN=essai']);
    if (r.exitCode != 0) throw '${r.stderr}';
    final c = SecurityContext()
      ..useCertificateChain('${d.path}/c')
      ..usePrivateKey('${d.path}/k');
    final f = FauxChromecast(await SecureServerSocket.bind(InternetAddress.loopbackIPv4, 0, c), refuse: refuse);
    f.server.listen((s) {
      f.client = s;
      var b = <int>[];
      s.listen((d) {
        b.addAll(d);
        while (b.length >= 4) {
          final n = ByteData.sublistView(Uint8List.fromList(b)).getUint32(0);
          if (b.length < n + 4) break;
          f.lit(b.sublist(4, n + 4));
          b = b.sublist(n + 4);
        }
      }, onError: (Object _) {});
    });
    return f;
  }

  List<int> message(String ns, Map<String, dynamic> j) {
    List<int> v(int n) => n < 128 ? [n] : [n & 127 | 128, ...v(n >> 7)];
    List<int> t(int c, String s) => [c << 3 | 2, ...v(utf8.encode(s).length), ...utf8.encode(s)];
    final m = [8, 0, ...t(2, 'receiver-0'), ...t(3, '*'), ...t(4, ns), 40, 0, ...t(6, jsonEncode(j))];
    return [...(ByteData(4)..setUint32(0, m.length)).buffer.asUint8List(), ...m];
  }

  void lit(List<int> m) {
    var i = 0;
    int v() {
      var r = 0, d = 0;
      while (true) {
        final c = m[i++];
        r |= (c & 127) << d;
        if (c < 128) return r;
        d += 7;
      }
    }

    final champs = <int, String>{};
    while (i < m.length) {
      final t = v();
      if (t & 7 == 0) {
        v();
      } else {
        final n = v();
        champs[t >> 3] = utf8.decode(m.sublist(i, i + n));
        i += n;
      }
    }
    final j = jsonDecode(champs[6]!) as Map<String, dynamic>, a = champs[3]!;
    recus.add((a, j));
    const ecran = {'appId': 'E8C28D3C', 'transportId': 'ecran', 'sessionId': 'ecran'};
    if (j['type'] == 'LAUNCH') {
      // Deux messages collés, le second coupé en deux
      final un = message(CcLink.receiver, {'type': 'RECEIVER_STATUS', 'status': {'applications': [ecran]}});
      final deux = message(CcLink.receiver, {'type': 'RECEIVER_STATUS', 'status': {'applications': [ecran, {'appId': j['appId'], 'transportId': 'lecteur-1', 'sessionId': 'seance-1'}]}});
      client!.add([...un, ...deux.take(20)]);
      Future.delayed(const Duration(milliseconds: 80), () => client!.add(deux.skip(20).toList()));
    } else if (j['type'] == 'LOAD') {
      if (refuse-- > 0) return client!.add(message(CcLink.media, {'type': 'LOAD_FAILED'}));
      client!.add(message(CcLink.media, {'type': 'MEDIA_STATUS', 'status': [{'mediaSessionId': 7, 'playerState': 'PLAYING', 'currentTime': j['currentTime'], 'media': {'duration': 5400}}]}));
    }
  }

  Map<String, dynamic>? dernier(String type) => recus.where((r) => r.$2['type'] == type).lastOrNull?.$2;
  CastTarget get cible => CastTarget(id: 'cc', name: 'Salon', kind: TargetKind.chromecast, chromecast: CcDevice(name: 'Salon', host: '127.0.0.1', port: server.port));
}

Future<void> attends(bool Function() ok, {int s = 8}) async {
  for (var i = 0; i < s * 20 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  _Binding();
  final compte = Account(name: 'Essai', server: 'http://127.0.0.1:1', username: 'moi', password: 'secret');

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'accounts': jsonEncode([compte.toJson()]), 'currentAccount': compte.id});
    await AppState.I.init();
  });

  testWidgets('la TV répond au même abonnement, et à lui seul', (t) async {
    await t.pumpWidget(MaterialApp(navigatorKey: TvLink.navigator, home: const Text('accueil')));
    await t.runAsync(() async {
      await TvLink.listen();
      final r = await TvLink.ask('127.0.0.1', '/bonjour');
      expect(r?['app'], 'utopia');
      expect(r?['name'], isNotEmpty);
      final c = HttpClient();
      final q = await c.getUrl(Uri.parse('http://127.0.0.1:${TvLink.port}/bonjour'));
      q.headers.set('x-utopia', 'autre');
      final other = await q.close();
      expect(other.statusCode, 403);
      expect(await utf8.decodeStream(other), isNot(contains('name')));
      expect((await TvLink.ask('127.0.0.1', '/etat'))?['open'], isFalse);
      // Demande absurde : la TV refuse en le disant, sans planter
      final bad = await TvLink.ask('127.0.0.1', '/lire', body: {'key': 'x', 'meta': {}});
      expect(bad?['ok'], isFalse);
      expect(bad?['error'], isNotEmpty);
      expect(await TvLink.knock('127.0.0.1', TvLink.port), isTrue);
      expect(await TvLink.knock('127.0.0.1', 47999), isFalse);
      await TvLink.close();
    });
  });

  testWidgets('Chromecast : se connecte, lance le film au bon endroit, obéit, se ferme', (t) async {
    await t.runAsync(() async {
      final f = await FauxChromecast.ouvre(), c = CastController.I;
      await c.start(f.cible, url: 'http://127.0.0.1:1/movie/u/p/5.mp4', title: 'Film', startAt: 90);
      await attends(() => c.isPlaying);
      expect(c.status, CastStatus.playing, reason: '${c.error}');
      expect(c.duration, 5400);
      final load = f.recus.firstWhere((r) => r.$2['type'] == 'LOAD');
      expect(load.$1, 'lecteur-1'); // pas à l'économiseur d'écran
      expect(load.$2['currentTime'], 90);
      expect(f.recus.where((r) => r.$2['type'] == 'CONNECT').map((r) => r.$1), ['receiver-0', 'lecteur-1']);
      c.playPause();
      await attends(() => f.dernier('PAUSE') != null);
      expect(f.dernier('PAUSE')?['mediaSessionId'], 7);
      c.seekBy(30);
      await attends(() => f.dernier('SEEK') != null);
      expect((f.dernier('SEEK')?['currentTime'] as num).round(), inInclusiveRange(119, 123));
      await c.stop();
      await attends(() => f.dernier('CLOSE') != null);
      expect(f.dernier('STOP')?['sessionId'], 'seance-1');
      expect(c.status, CastStatus.idle);
      await f.server.close();
    });
  });

  testWidgets('Chromecast : adresse refusée, le téléphone prend le relais ; chaîne en direct par le relais', (t) async {
    await t.runAsync(() async {
      final f = await FauxChromecast.ouvre(refuse: 1), c = CastController.I;
      await c.start(f.cible, url: 'http://127.0.0.1:1/movie/u/p/5.mkv', title: 'Film');
      await attends(() => c.isPlaying);
      final loads = [for (final r in f.recus) if (r.$2['type'] == 'LOAD') (r.$2['media'] as Map)['contentUrl'] as String];
      expect(loads.length, 2);
      expect(loads.first, endsWith('/5.mkv'));
      expect(loads.last, isNot(contains('/movie/')));
      expect(c.status, CastStatus.playing);
      await c.start(f.cible, url: 'http://127.0.0.1:1/live/u/p/5.m3u8', title: 'Chaîne', live: true);
      await attends(() => c.isPlaying);
      expect((f.dernier('LOAD')?['media'] as Map)['contentUrl'], allOf(isNot(contains('/live/')), endsWith('.m3u8')));
      // La TV s'éteint : on le dit au lieu de rester bloqué
      f.client!.destroy();
      await attends(() => c.status == CastStatus.error);
      expect(c.error, contains('coupée'));
      await c.stop();
      await f.server.close();
    });
  });

  testWidgets('Chromecast introuvable : un message, pas une attente sans fin', (t) async {
    await t.runAsync(() async {
      final c = CastController.I;
      await c.start(const CastTarget(id: 'x', name: 'Salon', kind: TargetKind.chromecast, chromecast: CcDevice(name: 'Salon', host: '127.0.0.1', port: 1)), url: 'http://127.0.0.1:1/a.mp4', title: 'Film');
      expect(c.status, CastStatus.error);
      await c.stop();
    });
  });

  testWidgets('relais Chromecast : autorisation, listes HLS réécrites, morceaux et sauts', (t) async {
    await t.runAsync(() async {
      final src = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      String? ua;
      src.listen((r) async {
        ua = r.headers.value('user-agent');
        if (r.uri.path == '/live/1.m3u8') {
          await r.response.redirect(Uri.parse('/vrai/liste.m3u8?t=1'));
          return;
        }
        if (r.uri.path == '/vrai/liste.m3u8') {
          r.response.write('#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="cle"\n#EXTINF:5,\nmorceau.ts\n');
        } else {
          final range = r.headers.value('range');
          if (range != null) {
            r.response.statusCode = 206;
            r.response.headers.set('content-range', 'bytes 2-4/5');
          }
          r.response.add(utf8.encode(range == null ? 'ABCDE' : 'CDE'));
        }
        await r.response.close();
      });
      final p = (await CastProxy.start('127.0.0.1', 'UTOPIA-essai'))!;
      final c = HttpClient();
      Future<(HttpClientResponse, String)> get(String u, {String? range}) async {
        final port = Uri.parse(p.urlFor('x')).port;
        final q = await c.getUrl(Uri.parse(u).replace(host: '127.0.0.1', port: port));
        if (range != null) q.headers.set('range', range);
        final r = await q.close();
        return (r, await utf8.decodeStream(r));
      }

      final (r, list) = await get(p.urlFor('http://127.0.0.1:${src.port}/live/1.m3u8'));
      expect(r.headers.value('access-control-allow-origin'), '*');
      expect(ua, 'UTOPIA-essai');
      expect(list, isNot(contains('\nmorceau.ts')));
      final part = list.split('\n').firstWhere((l) => l.startsWith('http'));
      expect((await get(part)).$2, 'ABCDE');
      final (r2, some) = await get(part, range: 'bytes=2-4');
      expect(r2.statusCode, 206);
      expect(some, 'CDE');
      p.close();
      c.close(force: true);
      await src.close(force: true);
    });
  });

  test("accueil : l'ancien ordre d'origine enregistré est remplacé, un ordre choisi est gardé", () {
    final old = Look.fromJson({'railOrder': 'continue,top10,platforms,anime,newepisodes,mychannels,recents,mylist,newmovies,newseries,categories'.split(',')});
    expect(old.railOrder, Look.defaultRailOrder);
    expect(old.railOrder.last, 'anime');
    expect(Look.fromJson({'railOrder': ['anime', 'continue']}).railOrder.first, 'anime');
  });
}
