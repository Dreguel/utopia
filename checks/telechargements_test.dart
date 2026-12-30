// Téléchargements : coupures, reprise, une seule connexion, serveur qui refuse, vidéo lue en même temps.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/downloads.dart';
import 'package:onde/core/launcher.dart';
import 'package:onde/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final film = List<int>.generate(3 * 1024 * 1024 + 123, (i) => (i * 31 + i ~/ 7) & 255);
  late HttpServer server;
  late Directory dir;
  var demandes = <String>[], enMeme = 0, pireEnMeme = 0;
  // Réponse particulière à la énième demande (0 = la première)
  Future<bool> Function(int n, HttpRequest r)? caprice;
  var lent = false;

  /// Moins d'octets qu'annoncé : la connexion se casse net.
  Future<void> coupe(HttpRequest r) async {
    try {
      await r.response.close();
    } catch (_) {}
  }

  Future<void> repond(HttpRequest r) async {
    final n = demandes.length;
    final range = r.headers.value('range');
    demandes.add(range ?? 'tout');
    enMeme++;
    pireEnMeme = math.max(pireEnMeme, enMeme);
    try {
      if (caprice != null && await caprice!(n, r)) return;
      final from = range == null ? 0 : int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
      r.response.headers.set('content-type', 'video/x-matroska');
      if (from >= film.length) {
        r.response.statusCode = 416;
        return await r.response.close().then((_) {});
      }
      if (range != null) {
        r.response.statusCode = 206;
        r.response.headers.set('content-range', 'bytes $from-${film.length - 1}/${film.length}');
      }
      r.response.contentLength = film.length - from;
      for (var i = from; i < film.length; i += 128 * 1024) {
        r.response.add(film.sublist(i, math.min(i + 128 * 1024, film.length)));
        await r.response.flush();
        if (lent) await Future<void>.delayed(const Duration(milliseconds: 40));
      }
      await r.response.close();
    } catch (_) {
    } finally {
      enMeme--;
    }
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    NetImage.offline = true;
    HttpOverrides.global = null;
    await AppState.I.init();
  });

  setUp(() async {
    setupCatalog();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(repond);
    dir = await Directory.systemTemp.createTemp('utopia_dl');
    demandes = [];
    enMeme = pireEnMeme = 0;
    caprice = null;
    lent = false;
    Downloads.debugOn = true;
    Downloads.debugDir = dir;
    Downloads.retryBase = const Duration(milliseconds: 60);
    Downloads.debugUrls = (x) => ['http://127.0.0.1:${server.port}/${x.key}.mkv'];
    await Downloads.I.init();
  });

  tearDown(() async {
    await Downloads.I.debugReset();
    await server.close(force: true);
    Downloads.debugOn = Downloads.debugDir = null;
    Downloads.debugUrls = null;
    await dir.delete(recursive: true);
  });

  final m = <int>[1001, 1002, 1003];
  int ajoute([int n = 1]) => Downloads.I.add([for (final id in m.take(n)) (Launcher.movieItem(AppState.I.movieById[id]!), 'mkv')]);

  Future<void> attend(bool Function() ok, String quoi) async {
    for (var i = 0; i < 300; i++) {
      if (ok()) return;
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    fail('$quoi : ${[for (final x in Downloads.I.items) '${x.key} ${x.state.name} ${x.got}/${x.total} ${x.error}']} · $demandes');
  }

  Future<void> entier(String key) async {
    final u = Downloads.I.local(key);
    expect(u, startsWith('file://'));
    expect(await File.fromUri(Uri.parse(u!)).readAsBytes(), film, reason: 'fichier identique à l’original');
  }

  test('un film entier, puis lisible sans internet', () async {
    expect(ajoute(), 1);
    expect(ajoute(), 0, reason: 'déjà là');
    expect(Downloads.I.local('movie:1001'), isNull, reason: 'pas encore complet');
    await attend(() => Downloads.I.ready.length == 1, 'fini');
    await entier('movie:1001');
    expect(Downloads.I.items.single.total, film.length);
    // Aucune adresse ni mot de passe dans le fichier de suivi
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final liste = await File('${dir.path}/liste.json').readAsString();
    expect(liste, isNot(contains(AppState.I.current!.password)));
    expect(liste, isNot(contains('http://127')));
  });

  test('coupures en plein milieu : reprend au même octet', () async {
    caprice = (n, r) async {
      if (n > 2) return false;
      final from = r.headers.value('range') == null ? 0 : int.parse(RegExp(r'bytes=(\d+)-').firstMatch(r.headers.value('range')!)!.group(1)!);
      if (from > 0) {
        r.response.statusCode = 206;
        r.response.headers.set('content-range', 'bytes $from-${film.length - 1}/${film.length}');
      }
      r.response.contentLength = film.length - from;
      r.response.add(film.sublist(from, from + 500 * 1024));
      await r.response.flush();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await coupe(r);
      return true;
    };
    ajoute();
    await attend(() => Downloads.I.ready.length == 1, 'fini malgré trois coupures');
    await entier('movie:1001');
    expect(demandes.length, greaterThanOrEqualTo(4));
    expect(demandes.last, startsWith('bytes='));
  });

  test('un seul à la fois, dans l’ordre', () async {
    lent = true;
    expect(ajoute(3), 3);
    await attend(() => Downloads.I.ready.length == 3, 'les trois');
    expect(pireEnMeme, lessThan(3)); // (le serveur note la fin du précédent un instant après)
    for (final id in m) {
      await entier('movie:$id');
    }
  });

  test('vidéo regardée en ligne : la connexion est rendue, puis ça reprend', () async {
    lent = true;
    ajoute();
    await attend(() => Downloads.I.items.single.got > 300 * 1024, 'démarré');
    expect(Downloads.I.hold(), isTrue);
    await attend(() => enMeme == 0, 'connexion libérée');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final n = demandes.length, got = Downloads.I.items.single.got;
    expect(Downloads.I.items.single.state, DlState.wait);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(demandes.length, n, reason: 'rien ne repart pendant la vidéo');
    Downloads.I.release();
    await attend(() => Downloads.I.ready.length == 1, 'fini après la vidéo');
    expect(demandes.last, 'bytes=$got-');
    await entier('movie:1001');
  });

  test('pause, reprise, suppression', () async {
    lent = true;
    ajoute(2);
    await attend(() => Downloads.I.items.first.got > 200 * 1024, 'démarré');
    final a = Downloads.I.items.first, b = Downloads.I.items.last;
    Downloads.I.pause(a);
    await attend(() => b.state == DlState.run, 'le suivant prend la place');
    expect(a.state, DlState.pause);
    final fichier = File(Downloads.I.path(b));
    await Downloads.I.remove(b);
    expect(await fichier.exists(), isFalse, reason: 'fichier effacé');
    Downloads.I.resume(a);
    await attend(() => a.done, 'fini');
    await entier('movie:1001');
  });

  test('serveur qui refuse d’abord (connexion pas encore libérée), puis accepte', () async {
    caprice = (n, r) async {
      if (n > 2) return false;
      r.response.statusCode = 403;
      await r.response.close();
      return true;
    };
    ajoute();
    await attend(() => Downloads.I.ready.length == 1, 'fini');
    await entier('movie:1001');
  });

  test('refus définitif et page web à la place du film : un message clair, puis Réessayer marche', () async {
    caprice = (n, r) async {
      if (n.isEven) {
        r.response.headers.contentType = ContentType.html;
        r.response.write('<html>non</html>');
      } else {
        r.response.statusCode = 404;
      }
      await r.response.close();
      return true;
    };
    ajoute();
    final x = Downloads.I.items.single;
    await attend(() => x.state == DlState.error, 'en échec');
    expect(x.error, anyOf(contains('plus disponible'), contains('pas envoyé')));
    expect(Downloads.I.local(x.key), isNull);
    caprice = null;
    Downloads.I.resume(x);
    await attend(() => x.done, 'réessayé');
    await entier(x.key);
  });

  test('serveur qui ne sait pas reprendre : repart du début sans abîmer le fichier', () async {
    caprice = (n, r) async {
      r.response.contentLength = film.length;
      if (n == 0) {
        r.response.add(film.sublist(0, 700 * 1024));
        await r.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await coupe(r);
        return true;
      }
      r.response.add(film);
      await r.response.close();
      return true;
    };
    ajoute();
    await attend(() => Downloads.I.ready.length == 1, 'fini');
    await entier('movie:1001');
  });

  test('appli fermée au milieu : tout est retrouvé et terminé à la réouverture', () async {
    lent = true;
    ajoute(2);
    await attend(() => Downloads.I.items.first.got > 300 * 1024, 'démarré');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final liste = await File('${dir.path}/liste.json').readAsString();
    await Downloads.I.debugReset();
    await File('${dir.path}/liste.json').writeAsString(liste);
    lent = false;
    await Downloads.I.init();
    expect(Downloads.I.items.length, 2);
    await attend(() => Downloads.I.ready.length == 2, 'finis');
    await entier('movie:1001');
    await entier('movie:1002');
  });

  test('liste abîmée, fichier disparu, compte retiré : rien ne plante', () async {
    await Downloads.I.debugReset();
    final a = AppState.I.current!.id;
    await File('${dir.path}/vieux.mkv').writeAsBytes([1, 2, 3]);
    await File('${dir.path}/liste.json').writeAsString(jsonEncode({
      'items': [
        3, {}, {'key': 'movie:1', 'file': '../../dehors.mkv', 'account': a},
        {'key': 'movie:9', 'file': 'vieux.mkv', 'account': 'parti', 'state': 'done'},
        {'key': 'movie:1001', 'file': 'perdu.mkv', 'account': a, 'state': 'done', 'total': 50, 'meta': {'type': 'movie', 'id': 1001}, 'ext': 'mkv'},
      ]
    }));
    await Downloads.I.init();
    expect(Downloads.I.items.length, 1);
    expect(await File('${dir.path}/vieux.mkv').exists(), isFalse);
    await attend(() => Downloads.I.ready.length == 1, 'le fichier disparu est repris');
    await entier('movie:1001');
    await Downloads.I.debugReset();
    await File('${dir.path}/liste.json').writeAsString('n’importe quoi');
    await Downloads.I.init();
    expect(Downloads.I.items, isEmpty);
    expect(ajoute(), 1);
  });
}
