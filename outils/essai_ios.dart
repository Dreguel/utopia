// Essai du transfert en arrière-plan sur iPhone simulé (voir .github/workflows/iphone-essai.yml).
// Pas l'appli entière : juste la file donnée à iOS, et ce qu'il en dit.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:onde/core/native.dart';
import 'package:path_provider/path_provider.dart';

const base = 'http://127.0.0.1:8099';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ColoredBox(color: Color(0xFF113355)));
  final dir = Directory('${(await getApplicationSupportDirectory()).path}/telechargements');
  await dir.create(recursive: true);
  final pas = File('${dir.path}/pas'), n = await pas.exists() ? int.parse(await pas.readAsString()) : 0;
  await pas.writeAsString('${n + 1}');
  Map<String, Object> x(String k) => {'cle': k, 'fichier': '$k.mkv', 'chemin': '${dir.path}/$k.mkv', 'urls': ['$base/$k'], 'total': 0, 'titre': k};
  Future<void> dis(String s) async {
    final c = HttpClient();
    try {
      await (await c.getUrl(Uri.parse('$base/dis?s=${Uri.encodeComponent(s)}'))).close();
    } catch (_) {}
    c.close();
  }

  Future<bool> file(List<String> l, {bool pause = false}) => Native.dlQueue([for (final k in l) x(k)], ua: 'essai', wifi: false, pause: pause);
  await dis('ouverture $n : ${(await Native.dlState())['etats']}');
  if (n == 0) {
    // Début d'un fichier déjà là (ancienne version de l'appli) : on doit finir la suite, pas recommencer
    await File('${dir.path}/b.mkv').writeAsBytes(List.generate(1000000, (i) => (i * 31 + i ~/ 7) & 255));
    await file(['a', 'b', 'c']);
    await Future<void>.delayed(const Duration(seconds: 5));
    await dis('coupé : ${await file(['a', 'b', 'c'], pause: true)}');
    await Future<void>.delayed(const Duration(seconds: 4));
    await dis('pause : ${await Native.dlState()}');
    await file(['a', 'b', 'c']);
  } else {
    await file(['a', 'b', 'c']);
  }
  Timer.periodic(const Duration(seconds: 2), (_) async => dis('${(await Native.dlState())['etats']}'));
}
