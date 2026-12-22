import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'core/app_state.dart';
import 'core/native.dart';
import 'player/voice.dart';

const ch = MethodChannel('onde/update');
void p(String m) => print('PERF $m');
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
  for (final f in ['stereo.m4a', 'dolby.mp4', 'dolbyplus.mp4']) {
    for (final mode in [0, 1, 2]) {
      await AppState.I.setOpt('voice', mode);
      final pl = Player();
      pl.stream.error.listen((e) => p('ERREUR $e'));
      await Voice.apply(pl);
      await pl.open(Media('http://10.0.2.2:8123/$f'));
      await until(pl, 1.5);
      final voix = await level(2000);
      await until(pl, 5.5);
      final boum = await level(2000);
      final d = pl.platform as dynamic;
      p('$f mode $mode : voix $voix dB, explosion $boum dB, ecart ${(boum - voix).toStringAsFixed(1)} ; ao=${await d.getProperty('current-ao')} canaux=${await d.getProperty('audio-params/channel-count')} position ${pl.state.position}');
      if (f == 'stereo.m4a' && mode == 0) {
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
