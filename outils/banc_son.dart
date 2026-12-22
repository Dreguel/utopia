// Banc de mesure du son : joue le même extrait (silence, voix faible, explosion) dans chaque mode et mesure
// le volume qui sort vraiment d'Android. Lancé par outils/lancer.sh son.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:onde/core/app_state.dart';
import 'package:onde/core/native.dart';
import 'package:onde/player/voice.dart';

const ch = MethodChannel('onde/update');
void p(String m) => print('BANC $m');
Future<double> level(int ms) async {
  final v = <double>[];
  final end = DateTime.now().add(Duration(milliseconds: ms));
  while (DateTime.now().isBefore(end)) {
    v.add(((await ch.invokeMethod<int>('rms')) ?? -9999) / 100);
    await Future.delayed(const Duration(milliseconds: 100));
  }
  v.sort();
  return v[v.length ~/ 2];
}
double last = 0;
Future<void> until(Player pl, double s) async {
  for (var i = 0; i < 200 && pl.state.position.inMilliseconds < s * 1000; i++) await Future.delayed(const Duration(milliseconds: 50));
}
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const MaterialApp(home: Text('essai')));
  await Native.init();
  await AppState.I.init();
  p('visualiseur ${await ch.invokeMethod('rmsOn')}');
  for (final f in ['film.m4a', 'film51.mp4']) {
    for (final mode in [0, 3, 1, 2]) {
      await AppState.I.setOpt('voice', mode);
      final pl = Player();
      pl.stream.error.listen((e) => p('ERREUR $e'));
      await Voice.apply(pl);
      await pl.open(Media('http://10.0.2.2:8098/$f'));
      Future<double> part(double a, double b) async { await until(pl, a); final v = <double>[]; while (pl.state.position.inMilliseconds < b * 1000) { v.add(((await ch.invokeMethod<int>('rms')) ?? -9999) / 100); await Future.delayed(const Duration(milliseconds: 25)); } v.sort(); last = v.last; return v[v.length * 6 ~/ 10]; }
      final si = await part(1.0, 2.5), voix = await part(3.3, 7.0);
      await part(8.0, 9.0);
      final boum = last, apres = await part(10.4, 12.8), normale = await part(14.8, 17.2);
      p('silence $si, voix faible $voix, normale $normale, apres $apres, explosion max $boum');
      final d = pl.platform as dynamic;
      p('$f mode $mode : voix $voix dB, explosion $boum dB, ecart ${(boum - voix).toStringAsFixed(1)} ; ao=${await d.getProperty('current-ao')} canaux=${await d.getProperty('audio-params/channel-count')} position ${pl.state.position}');
      if (false) {
        for (final m in [1, 0, 2]) {
          await pl.seek(const Duration(milliseconds: 200));
          await AppState.I.setOpt('voice', m);
          await Voice.apply(pl, playing: true);
          await Future.delayed(const Duration(milliseconds: 1500));
          p('  change en cours de lecture vers $m : voix ${await level(1200)} dB ao=${await d.getProperty('current-ao')}');
        }
      }
      if (mode == 1) p('effets : ${await ch.invokeMethod('fxId')}');
      await pl.dispose();
    }
  }
  p('FIN');
}
