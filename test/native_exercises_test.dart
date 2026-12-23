// test/native_exercises_test.dart
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/seed_exercises.dart';

void main() {
  test('un exercice perso sous un ancien nom est fusionné dans l\'exercice natif', () async {
    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    addTearDown(db.close);
    // État d'une installation antérieure : pas d'exercices natifs récents, un exercice créé à la main avec une série.
    final int adductorIndex = kSeedExercises.indexWhere(((String, String, String) e) => e.$1 == 'Adducteurs machine');
    await (db.delete(db.exercises)..where(($ExercisesTable t) => t.id.isIn(<String>['seed-$adductorIndex']))).go();
    await db.into(db.exercises).insert(ExercisesCompanion.insert(id: 'perso-1', name: 'adducteurs', updatedAt: 5, dirty: const Value<bool>(false)));
    await db.into(db.workouts).insert(WorkoutsCompanion.insert(id: 'w1', name: 'legs', startTs: 1, endTs: const Value<int?>(2), updatedAt: 5, dirty: const Value<bool>(false)));
    await db.into(db.workoutSets).insert(
          WorkoutSetsCompanion.insert(id: 's1', workoutId: 'w1', exerciseId: 'perso-1', exerciseOrder: 0, setOrder: 0, done: const Value<bool>(true)),
        );

    await db.addMissingSeeds();

    final WorkoutSet set = await (db.select(db.workoutSets)..where(($WorkoutSetsTable t) => t.id.equals('s1'))).getSingle();
    expect(set.exerciseId, 'seed-$adductorIndex');
    final Exercise old = await (db.select(db.exercises)..where(($ExercisesTable t) => t.id.equals('perso-1'))).getSingle();
    expect(old.deleted, isTrue);
    expect(old.dirty, isTrue);
    final Workout w = await (db.select(db.workouts)..where(($WorkoutsTable t) => t.id.equals('w1'))).getSingle();
    expect(w.dirty, isTrue);
    final Exercise native = await (db.select(db.exercises)..where(($ExercisesTable t) => t.id.equals('seed-$adductorIndex'))).getSingle();
    expect(native.muscle, 'adducteurs');

    // Deuxième passage : rien ne bouge.
    await db.addMissingSeeds();
    expect((await db.select(db.exercises).get()).where((Exercise e) => e.name == 'Adducteurs machine'), hasLength(1));
  });
}
