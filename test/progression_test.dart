// test/progression_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/utils/progression.dart';

WorkoutSet _s(double kg, int reps, {String kind = 'normal', double? rpe}) => WorkoutSet(
      id: '$kg-$reps-$kind',
      workoutId: 'w',
      exerciseId: 'e',
      exerciseOrder: 0,
      setOrder: 0,
      kind: kind,
      weightKg: kg,
      reps: reps,
      rpe: rpe,
      done: true,
    );

void main() {
  test('sous le haut de la fourchette : même charge, une répétition de plus', () {
    final ProgressionHint? h = progressionHint(<WorkoutSet>[_s(20, 10, kind: 'warmup'), _s(60, 10), _s(70, 10), _s(70, 10)]);
    expect(h!.increase, isFalse);
    expect(h.text, 'Objectif : 70 kg × 11');
  });

  test('12 répétitions sur toutes les séries à la charge max : monter', () {
    final ProgressionHint? h = progressionHint(<WorkoutSet>[_s(100, 12), _s(100, 12)]);
    expect(h!.increase, isTrue);
    expect(h.text, contains('100 kg × 12'));
  });

  test('une série sous 12 à la charge max bloque la montée', () {
    expect(progressionHint(<WorkoutSet>[_s(100, 12), _s(100, 9)])!.increase, isFalse);
  });

  test('3 répétitions en réserve ou plus sur toutes les séries : trop facile, monter', () {
    final ProgressionHint? h = progressionHint(<WorkoutSet>[_s(70, 10, rpe: 7), _s(70, 10, rpe: 6)]);
    expect(h!.increase, isTrue);
    expect(h.text, contains('3+ rép. en réserve'));
    expect(progressionHint(<WorkoutSet>[_s(70, 10, rpe: 7), _s(70, 10, rpe: 9)])!.increase, isFalse);
  });

  test('réserve notée sur une partie des séries seulement : pas de montée', () {
    // 100 × 10 notée facile, puis deux séries non notées dont une à 8 reps : rien ne dit que tout était facile.
    final ProgressionHint? h = progressionHint(<WorkoutSet>[_s(100, 10, rpe: 6), _s(100, 10), _s(100, 8)]);
    expect(h!.increase, isFalse);
    expect(h.text, 'Objectif : 100 kg × 11');
  });

  test('objectif plafonné au haut de la fourchette', () {
    expect(progressionHint(<WorkoutSet>[_s(100, 13), _s(100, 9)])!.text, 'Objectif : 100 kg × 12');
    expect(progressionHint(<WorkoutSet>[_s(100, 12), _s(100, 9)])!.text, 'Objectif : 100 kg × 12');
  });

  test('charge non entière affichée avec sa vraie précision', () {
    expect(progressionHint(<WorkoutSet>[_s(61.25, 10), _s(61.25, 10)])!.text, 'Objectif : 61,25 kg × 11');
    expect(progressionHint(<WorkoutSet>[_s(102.5, 12), _s(102.5, 12)])!.text, contains('102,5 kg × 12'));
  });

  test('échauffements seuls ou séance vide : pas de conseil', () {
    expect(progressionHint(<WorkoutSet>[]), isNull);
    expect(progressionHint(<WorkoutSet>[_s(20, 10, kind: 'warmup')]), isNull);
  });

  test('RIR ↔ RPE', () {
    expect(rpeFromRir(2), 8);
    expect(rirOf(_s(1, 1, rpe: 8)), 2);
    expect(rirOf(_s(1, 1)), isNull);
  });
}
