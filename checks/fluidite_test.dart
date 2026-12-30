import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/models.dart';
import 'package:onde/player/smooth.dart';

void main() {
  Duration s(int n) => Duration(seconds: n);
  test('film fluide : on ne touche à rien', () {
    final x = Smooth();
    for (var i = 0; i < 20; i++) {
      expect(x.add(i ~/ 4, s(4 * i), 24), isFalse);
    }
    expect(x.worst, lessThan(.06));
  });
  test('saccades : il faut deux morceaux de suite', () {
    final x = Smooth();
    expect(x.add(0, s(10), 24), isFalse);
    expect(x.add(48, s(14), 24), isFalse);
    expect(x.lost, .5);
    expect(x.add(96, s(18), 24), isTrue);
  });
  test('un saut ou un nouveau film ne compte pas', () {
    final x = Smooth();
    x.add(0, s(10), 24);
    expect(x.add(90, s(600), 24), isFalse);
    expect(x.add(140, s(604), 24), isFalse);
    expect(x.add(2, s(608), 24), isFalse);
    expect(x.add(50, s(612), 24), isFalse);
  });
  test('les plus récents : même résultat qu’un tri complet, dans tous les ordres', () {
    for (final l in [
      [for (var i = 0; i < 5000; i++) i],
      [for (var i = 0; i < 5000; i++) 5000 - i],
      [for (var i = 0; i < 5000; i++) i * 7919 % 97],
      <int>[3, 1, 2],
    ]) {
      final want = l.indexed.toList()..sort((a, b) => a.$2 == b.$2 ? a.$1 - b.$1 : b.$2 - a.$2);
      expect(topBy(l.indexed, 300, (e) => e.$2), want.take(300));
    }
  });
  test('fréquence de la TV calée sur la vidéo', () {
    const tv = {1: 60.0, 2: 59.94, 3: 50.0, 4: 24.0, 5: 23.976};
    expect(bestScreen(24, 1, tv), 4);
    expect(tv[bestScreen(23.976, 1, tv)], closeTo(24, .1));
    expect(bestScreen(25, 1, tv), 3);
    expect(bestScreen(50, 1, tv), 3);
    expect(bestScreen(30, 1, tv), isNull, reason: 'déjà bon');
    expect(bestScreen(25, 3, tv), isNull, reason: 'déjà bon');
    expect(bestScreen(24, 1, {1: 60.0}), isNull, reason: 'TV à une seule fréquence');
    expect(bestScreen(24, 1, {1: 60.0, 2: 48.0, 3: 24.0}), 2);
    expect(bestScreen(0, 1, tv), isNull);
  });
}
