// test/warmup_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/utils/warmup.dart';

int _n = 0;

WorkoutSet _s(double kg, int reps, {String kind = 'normal'}) =>
    WorkoutSet(id: 's${_n++}', workoutId: 'w', exerciseId: 'e', exerciseOrder: 0, setOrder: _n, kind: kind, weightKg: kg, reps: reps, done: true);

List<int> _ramps(List<WorkoutSet> sets) {
  final Set<String> ids = rampUpSetIds(sets);
  return <int>[
    for (int i = 0; i < sets.length; i++)
      if (ids.contains(sets[i].id)) i,
  ];
}

void main() {
  test('séances réelles : montées repérées, séries de travail intactes', () {
    expect(_ramps(<WorkoutSet>[_s(73, 10), _s(86, 5), _s(100, 12), _s(100, 12)]), <int>[0, 1]);
    expect(_ramps(<WorkoutSet>[_s(45, 12, kind: 'warmup'), _s(59, 2), _s(59, 12), _s(66, 10)]), <int>[1]);
    expect(_ramps(<WorkoutSet>[_s(32, 8, kind: 'warmup'), _s(52, 5), _s(59, 12), _s(66, 10)]), <int>[1]);
  });

  test('séries de travail classiques : rien', () {
    expect(_ramps(<WorkoutSet>[_s(100, 8), _s(100, 10)]), isEmpty); // reps en hausse, pas doublées
    expect(_ramps(<WorkoutSet>[_s(80, 10), _s(85, 10), _s(90, 8)]), isEmpty); // pyramide serrée
    expect(_ramps(<WorkoutSet>[_s(100, 8), _s(100, 8), _s(70, 12)]), isEmpty); // série allégée à la fin
    expect(_ramps(<WorkoutSet>[_s(60, 12)]), isEmpty);
    expect(_ramps(<WorkoutSet>[_s(60, 10), _s(60, 10), _s(60, 10), _s(70, 10)]), isEmpty); // séries droites puis montée
    expect(_ramps(<WorkoutSet>[_s(60, 10), _s(65, 10), _s(70, 10)]), isEmpty); // pyramide montante
    expect(_ramps(<WorkoutSet>[_s(60, 10), _s(60, 10), _s(70, 12)]), isEmpty); // série refaite = série de travail
  });

  test('gros écart de charge à reps égales : montée', () {
    expect(_ramps(<WorkoutSet>[_s(50, 10), _s(100, 10), _s(100, 10)]), <int>[0]);
    expect(_ramps(<WorkoutSet>[_s(60, 8), _s(66, 10), _s(66, 10)]), <int>[0]); // +10 % et plus de reps
  });

  test('arrêt à la première série de travail', () {
    expect(_ramps(<WorkoutSet>[_s(100, 8), _s(50, 5), _s(100, 10)]), isEmpty);
  });

  test('dégressive ou échec : ni touchée ni prise comme référence', () {
    expect(_ramps(<WorkoutSet>[_s(60, 5), _s(100, 12, kind: 'drop')]), isEmpty);
    expect(_ramps(<WorkoutSet>[_s(60, 5, kind: 'failure'), _s(100, 12)]), isEmpty);
  });
}
