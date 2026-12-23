// lib/core/db/database.dart
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../utils/warmup.dart';
import 'seed_exercises.dart';

part 'database.drift.dart';

// Base locale : source de vérité pendant la séance (hors ligne d'abord).
// updatedAt = ms (dernière écriture gagne), dirty = à pousser au serveur, deleted = suppression logique.

class Exercises extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get muscle => text().withDefault(const Constant('autre'))();
  TextColumn get equipment => text().withDefault(const Constant('autre'))();

  /// Note fixe de l'exercice (réglage machine, placement des pieds…), affichée à chaque séance.
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get updatedAt => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

class Routines extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  /// [{"exercise_id":"…","sets":3}]
  TextColumn get itemsJson => text()();
  IntColumn get updatedAt => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

class Workouts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  /// epoch s
  IntColumn get startTs => integer()();
  /// null = séance en cours (jamais poussée au serveur)
  IntColumn get endTs => integer().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get updatedAt => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

class WorkoutSets extends Table {
  TextColumn get id => text()();
  TextColumn get workoutId => text()();
  TextColumn get exerciseId => text()();
  /// Ordre de l'exercice dans la séance, puis de la série dans l'exercice.
  IntColumn get exerciseOrder => integer()();
  IntColumn get setOrder => integer()();
  /// normal | warmup | drop | failure
  TextColumn get kind => text().withDefault(const Constant('normal'))();
  RealColumn get weightKg => real().nullable()();
  IntColumn get reps => integer().nullable()();
  RealColumn get rpe => real().nullable()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();

  /// Groupe de superset de l'exercice (null = seul), identique pour toutes ses séries.
  IntColumn get superset => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('MetaEntry')
class MetaEntries extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{key};
}

@DriftDatabase(tables: <Type>[Exercises, Routines, Workouts, WorkoutSets, MetaEntries])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'muscu'));

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await customStatement('CREATE INDEX idx_sets_workout ON workout_sets (workout_id)');
          await customStatement('CREATE INDEX idx_sets_exercise ON workout_sets (exercise_id)');
          await batch((Batch b) {
            for (int i = 0; i < kSeedExercises.length; i++) {
              final (String name, String muscle, String equipment) = kSeedExercises[i];
              b.insert(
                exercises,
                ExercisesCompanion.insert(
                  id: 'seed-$i',
                  name: name,
                  muscle: Value<String>(muscle),
                  equipment: Value<String>(equipment),
                  updatedAt: 1,
                ),
              );
            }
          });
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) await m.addColumn(workoutSets, workoutSets.superset);
          // Colonne avant addMissingSeeds : ses requêtes lisent déjà notes.
          if (from < 4) await m.addColumn(exercises, exercises.notes);
          if (from < 3) await addMissingSeeds();
          if (from < 5) {
            final List<Workout> done = await (select(workouts)..where(($WorkoutsTable t) => t.endTs.isNotNull() & t.deleted.equals(false))).get();
            for (final Workout w in done) {
              await markRampUps(w.id);
            }
          }
        },
      );

  /// Passe en échauffement les séries de montée en charge de la séance (voir [rampUpSetIds]).
  /// La séance est marquée à pousser si une série change. Renvoie le nombre de séries modifiées.
  Future<int> markRampUps(String workoutId) async {
    final List<WorkoutSet> sets = await (select(workoutSets)
          ..where(($WorkoutSetsTable t) => t.workoutId.equals(workoutId))
          ..orderBy(<OrderClauseGenerator<$WorkoutSetsTable>>[
            ($WorkoutSetsTable t) => OrderingTerm.asc(t.exerciseOrder),
            ($WorkoutSetsTable t) => OrderingTerm.asc(t.setOrder),
          ]))
        .get();
    final Set<String> ids = <String>{};
    for (final int order in sets.map((WorkoutSet s) => s.exerciseOrder).toSet()) {
      ids.addAll(rampUpSetIds(sets.where((WorkoutSet s) => s.exerciseOrder == order).toList()));
    }
    if (ids.isEmpty) return 0;
    await (update(workoutSets)..where(($WorkoutSetsTable t) => t.id.isIn(ids))).write(const WorkoutSetsCompanion(kind: Value<String>('warmup')));
    await (update(workouts)..where(($WorkoutsTable t) => t.id.equals(workoutId)))
        .write(WorkoutsCompanion(updatedAt: Value<int>(DateTime.now().millisecondsSinceEpoch), dirty: const Value<bool>(true)));
    return ids.length;
  }

  Future<String?> getMeta(String key) async =>
      (await (select(metaEntries)..where(($MetaEntriesTable t) => t.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setMeta(String key, String value) =>
      into(metaEntries).insertOnConflictUpdate(MetaEntriesCompanion.insert(key: key, value: value));

  /// Ajoute les exercices du catalogue apparus après l'installation. Un exercice créé à la main sous un ancien nom
  /// (voir [kSeedAliases]) est fusionné : ses séries passent sur l'exercice natif, puis il est supprimé.
  @visibleForTesting
  Future<void> addMissingSeeds() async {
    String key(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
    final int now = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      final List<Exercise> all = await select(exercises).get();
      for (int i = 0; i < kSeedExercises.length; i++) {
        final String id = 'seed-$i';
        if (all.any((Exercise e) => e.id == id)) continue;
        final (String name, String muscle, String equipment) = kSeedExercises[i];
        await into(exercises).insert(
          ExercisesCompanion.insert(id: id, name: name, muscle: Value<String>(muscle), equipment: Value<String>(equipment), updatedAt: now),
        );
        final Set<String> names = <String>{key(name), for (final String a in kSeedAliases[name] ?? <String>[]) key(a)};
        for (final Exercise old in all.where((Exercise e) => !e.deleted && !e.id.startsWith('seed-') && names.contains(key(e.name)))) {
          final List<String> touched = (await (selectOnly(workoutSets, distinct: true)
                    ..addColumns(<Expression<Object>>[workoutSets.workoutId])
                    ..where(workoutSets.exerciseId.equals(old.id)))
                  .map((TypedResult r) => r.read(workoutSets.workoutId)!)
                  .get());
          await (update(workoutSets)..where(($WorkoutSetsTable t) => t.exerciseId.equals(old.id))).write(WorkoutSetsCompanion(exerciseId: Value<String>(id)));
          await (update(workouts)..where(($WorkoutsTable t) => t.id.isIn(touched)))
              .write(WorkoutsCompanion(updatedAt: Value<int>(now), dirty: const Value<bool>(true)));
          await (update(exercises)..where(($ExercisesTable t) => t.id.equals(old.id)))
              .write(ExercisesCompanion(deleted: const Value<bool>(true), updatedAt: Value<int>(now), dirty: const Value<bool>(true)));
        }
      }
    });
  }

}
