// Envoi d'un film du téléphone à la TV, et relais pour Chromecast : de vraies connexions sur cette machine.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/cast_proxy.dart';
import 'package:onde/core/look.dart';
import 'package:onde/core/models.dart';
import 'package:onde/core/tv_link.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Binding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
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
