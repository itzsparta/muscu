// test/superset_test.dart
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/utils/superset.dart';

void main() {
  test('lier deux exercices crée le groupe A', () {
    expect(toggleSupersetLink(<int?>[null, null, null], 0), <int?>[0, 0, null]);
  });

  test('lier au suivant étend un groupe existant (triset)', () {
    expect(toggleSupersetLink(<int?>[0, 0, null], 1), <int?>[0, 0, 0]);
  });

  test('délier au milieu coupe le groupe, sans groupe d\'un seul exercice', () {
    expect(toggleSupersetLink(<int?>[0, 0, 0], 0), <int?>[null, 0, 0]);
    expect(toggleSupersetLink(<int?>[0, 0, 0, 0], 1), <int?>[0, 0, 1, 1]);
  });

  test('deux supersets séparés gardent des lettres distinctes', () {
    final List<int?> g = toggleSupersetLink(toggleSupersetLink(<int?>[null, null, null, null], 0), 2);
    expect(g, <int?>[0, 0, 1, 1]);
    expect(supersetLetter(g[2]!), 'B');
  });

  test('suppression d\'un exercice : renumérotation', () {
    expect(normalizeSupersets(<int?>[3, null, 3]), <int?>[null, null, null]);
    expect(normalizeSupersets(<int?>[null, 5, 5]), <int?>[null, 0, 0]);
  });

  test('le dernier exercice ne peut pas être lié au suivant', () {
    expect(toggleSupersetLink(<int?>[null, null], 1), <int?>[null, null]);
  });

  test('RoutineItem garde le superset en JSON', () {
    final String json = RoutineItem.listToJson(<RoutineItem>[
      const RoutineItem(exerciseId: 'a', sets: 3, superset: 0),
      const RoutineItem(exerciseId: 'b', sets: 3),
    ]);
    final List<RoutineItem> back = RoutineItem.listFromJson(json);
    expect(back.map((RoutineItem i) => i.superset), <int?>[0, null]);
    expect(json.contains('"superset":null'), isFalse);
  });

  test('terminer avec un exercice non fait retire le superset de son partenaire', () async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final MuscuRepository repo = MuscuRepository(db);
    final String wid = await repo.startWorkout();
    await repo.addExerciseToWorkout(wid, 'seed-0');
    await repo.addExerciseToWorkout(wid, 'seed-1');
    await repo.toggleSuperset(wid, 0);
    List<WorkoutSet> sets = await (db.select(db.workoutSets)..where(($WorkoutSetsTable t) => t.workoutId.equals(wid))).get();
    expect(sets.map((WorkoutSet s) => s.superset), <int?>[0, 0]);
    final WorkoutSet first = sets.firstWhere((WorkoutSet s) => s.exerciseOrder == 0);
    await repo.updateSet(first, weightKg: const Value<double?>(50), reps: const Value<int?>(8), done: true);
    await repo.finishWorkout(wid);
    sets = await (db.select(db.workoutSets)..where(($WorkoutSetsTable t) => t.workoutId.equals(wid))).get();
    expect(sets.map((WorkoutSet s) => s.superset), <int?>[null]);
  });
}
