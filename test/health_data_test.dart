// test/health_data_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/sync/health_data.dart';

void main() {
  test('lit la réponse du serveur et ignore les points mal formés', () {
    final HealthData h = HealthData.parse(
      '{"from":"2026-11-01","to":"2026-11-22","series":{"weight_kg":[{"day":"2026-11-20","value":78.4},{"day":"x","value":1},{"day":"2026-11-21"}],'
      '"gym_visits":[{"day":"2026-11-20","value":1},{"day":"2026-11-21","value":0}]}}',
    )!;
    expect(h.of('weight_kg'), <(DateTime, double)>[(DateTime(2026, 11, 20), 78.4)]);
    expect(h.gymVisits, <DateTime, int>{DateTime(2026, 11, 20): 1, DateTime(2026, 11, 21): 0});
    expect(h.of('fat_pct'), isEmpty);
  });

  test('JSON invalide ou autre forme : null', () {
    expect(HealthData.parse('{'), isNull);
    expect(HealthData.parse('[]'), isNull);
    expect(HealthData.parse('{"series":3}'), isNull);
  });
}
