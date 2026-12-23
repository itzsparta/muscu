// test/trend_chart_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/features/exercises/presentation/widgets/trend_chart.dart';

void main() {
  test('moyenne mobile : fenêtre de N jours qui finit à chaque point, trous compris', () {
    const int d = 86400;
    final List<(int, double)> pts = <(int, double)>[(0, 10), (1 * d, 20), (2 * d, 30), (9 * d, 40)];
    final List<double> avg = <double>[for (final (int, double) p in movingAverage(pts, 7)) p.$2];
    expect(avg, <double>[10, 15, 20, 40]); // au jour 9, les jours 0 à 2 sont sortis de la fenêtre
    expect(movingAverage(pts, 1).map(((int, double) p) => p.$2), <double>[10, 20, 30, 40]);
    expect(movingAverage(<(int, double)>[], 7), isEmpty);
  });
}
