// test/move_exercise_test.dart
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';

void main() {
  late AppDatabase db;
  late MuscuRepository repo;

  setUp(() {
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    repo = MuscuRepository(db);
  });
  tearDown(() => db.close());

  Future<List<String>> order(String w) async => <String>[for (final WorkoutExerciseBlock b in (await repo.watchWorkoutDetail(w).first)!.blocks) b.exercise.id];

  test('monter et descendre échangent deux exercices, séries comprises', () async {
    final String w = await repo.startWorkout(name: 'Test');
    await repo.addExerciseToWorkout(w, 'seed-0', sets: 2);
    await repo.addExerciseToWorkout(w, 'seed-1', sets: 3);
    await repo.addExerciseToWorkout(w, 'seed-2');

    await repo.moveExercise(w, 1, -1);
    expect(await order(w), <String>['seed-1', 'seed-0', 'seed-2']);
    final WorkoutDetail d = (await repo.watchWorkoutDetail(w).first)!;
    expect(d.blocks.first.sets.length, 3);

    await repo.moveExercise(w, 1, 1);
    expect(await order(w), <String>['seed-1', 'seed-2', 'seed-0']);

    await repo.moveExercise(w, 0, -1);
    expect(await order(w), <String>['seed-1', 'seed-2', 'seed-0']);
  });
}
