import 'package:flutter_test/flutter_test.dart';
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
}
