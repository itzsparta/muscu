// test/session_tools_test.dart
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/utils/plates.dart';
import 'package:muscu/core/utils/routine_sync.dart';

void main() {
  group('disques', () {
    test('décompose par côté, du plus lourd au plus léger', () {
      expect(platesPerSide(85, 20), <double>[25, 5, 2.5]);
      expect(platesPerSide(20, 20), <double>[]);
      expect(platesPerSide(62.5, 20), <double>[20, 1.25]);
    });

    test('charge impossible ou sous la barre', () {
      expect(platesPerSide(15, 20), isNull);
      expect(platesPerSide(21, 20), isNull);
    });
  });

  group('base', () {
    late AppDatabase db;
    late MuscuRepository repo;

    setUp(() {
      db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
      repo = MuscuRepository(db);
    });
    tearDown(() => db.close());

    Future<WorkoutDetail> detail(String w) async => (await repo.watchWorkoutDetail(w).first)!;

    Future<void> doSet(WorkoutSet s, double kg, int reps) => repo.updateSet(s, weightKg: Value<double?>(kg), reps: Value<int?>(reps), done: true);

    test('records : première fois sans record, puis charge battue', () async {
      final String w1 = await repo.startWorkout(name: 'A');
      await repo.addExerciseToWorkout(w1, 'seed-0');
      final ExerciseBests none = await repo.bests('seed-0', excludeWorkoutId: w1, beforeTs: 1 << 40);
      expect(none.sessions, 0);
      await doSet((await detail(w1)).blocks.first.sets.first, 80, 5);
      await repo.finishWorkout(w1);
      await (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(w1))).write(const WorkoutsCompanion(startTs: Value<int>(1000)));

      final String w2 = await repo.startWorkout(name: 'A');
      await repo.addExerciseToWorkout(w2, 'seed-0', sets: 2);
      final ExerciseBests b = await repo.bests('seed-0', excludeWorkoutId: w2, beforeTs: (await detail(w2)).workout.startTs);
      expect(b.sessions, 1);
      expect(b.bestWeight, 80);
      final List<WorkoutSet> sets = (await detail(w2)).blocks.first.sets;
      await doSet(sets[0], 80, 5);
      await doSet(sets[1], 82.5, 3);
      final List<WorkoutSet> done = (await detail(w2)).blocks.first.sets;
      expect(b.beatenBy(done[0]), isFalse);
      expect(b.beatenBy(done[1]), isTrue);

      await repo.finishWorkout(w2);
      final WorkoutRecap recap = await repo.recap(await detail(w2));
      expect(recap.records, hasLength(1));
      expect(recap.previousVolumeKg, 400);
    });

    test('records 1RM : même série refaite pas un record, une vieille série de 12 reps ne bloque rien', () async {
      final String w1 = await repo.startWorkout(name: 'A');
      await repo.addExerciseToWorkout(w1, 'seed-0', sets: 2);
      final List<WorkoutSet> s1 = (await detail(w1)).blocks.first.sets;
      // 102,5 × 12 d'abord : placée après, elle ferait passer 80 × 5 en échauffement automatique.
      await doSet(s1[0], 102.5, 12); // hors 1-10 reps : pas de 1RM (143,5 sinon)
      await doSet(s1[1], 80, 5); // 1RM 93,33 arrondi à 93,5
      await repo.finishWorkout(w1);
      await (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(w1))).write(const WorkoutsCompanion(startTs: Value<int>(1000)));

      final String w2 = await repo.startWorkout(name: 'A');
      await repo.addExerciseToWorkout(w2, 'seed-0', sets: 2);
      final ExerciseBests b = await repo.bests('seed-0', excludeWorkoutId: w2, beforeTs: (await detail(w2)).workout.startTs);
      expect(b.bestOneRm, 93.5);
      final List<WorkoutSet> s2 = (await detail(w2)).blocks.first.sets;
      await doSet(s2[0], 80, 5);
      await doSet(s2[1], 90, 3); // 99 kg : sous la charge max 102,5 mais au-dessus du 1RM 93,5
      final List<WorkoutSet> done = (await detail(w2)).blocks.first.sets;
      expect(b.beatenBy(done[0]), isFalse);
      expect(b.beatenBy(done[1]), isTrue);
    });

    test('remplacer sans série validée change l\'exercice sur place', () async {
      final String w = await repo.startWorkout(name: 'B');
      await repo.addExerciseToWorkout(w, 'seed-0', sets: 2);
      await repo.addExerciseToWorkout(w, 'seed-1');
      await repo.updateSet((await detail(w)).blocks.first.sets.first, weightKg: const Value<double?>(60));
      await repo.replaceExercise(w, 0, 'seed-5');
      final WorkoutDetail d = await detail(w);
      expect(<String>[for (final WorkoutExerciseBlock b in d.blocks) b.exercise.id], <String>['seed-5', 'seed-1']);
      expect(d.blocks.first.sets, hasLength(2));
      expect(d.blocks.first.sets.first.weightKg, isNull);
    });

    test('remplacer après une série validée garde la série sur l\'ancien exercice', () async {
      final String w = await repo.startWorkout(name: 'C');
      await repo.addExerciseToWorkout(w, 'seed-0', sets: 3);
      await repo.addExerciseToWorkout(w, 'seed-1');
      await doSet((await detail(w)).blocks.first.sets.first, 60, 8);
      await repo.replaceExercise(w, 0, 'seed-5');
      final WorkoutDetail d = await detail(w);
      expect(<String>[for (final WorkoutExerciseBlock b in d.blocks) b.exercise.id], <String>['seed-0', 'seed-5', 'seed-1']);
      expect(d.blocks[0].sets, hasLength(1));
      expect(d.blocks[1].sets, hasLength(2));
    });

    test('routine : changement détecté, séance identique ignorée', () async {
      final String rid = await repo.saveRoutine(
        name: 'R',
        items: const <RoutineItem>[
          RoutineItem(exerciseId: 'seed-0', sets: 2),
          RoutineItem(exerciseId: 'seed-1', sets: 1),
        ],
      );
      final Routine r = (await repo.routine(rid))!;
      final String w = await repo.startWorkout(routine: r);
      expect(await repo.routineIdOf(w), rid);
      for (final WorkoutExerciseBlock b in (await detail(w)).blocks) {
        for (final WorkoutSet s in b.sets) {
          await doSet(s, 50, 10);
        }
      }
      final List<RoutineItem> before = RoutineItem.listFromJson(r.itemsJson);
      expect(routineChanged(before, routineFromWorkout((await detail(w)).blocks)), isFalse);
      await repo.moveExercise(w, 1, -1);
      expect(routineChanged(before, routineFromWorkout((await detail(w)).blocks)), isTrue);
    });
  });
}
