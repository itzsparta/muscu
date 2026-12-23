// lib/core/db/repository.dart
import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../utils/one_rm.dart';
import '../utils/superset.dart';
import '../utils/training_stats.dart';
import 'database.dart';

const Uuid _uuid = Uuid();

String newId() => _uuid.v4();

int nowMs() => DateTime.now().millisecondsSinceEpoch;

int nowS() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// Élément de routine : un exercice et son nombre de séries.
class RoutineItem {
  const RoutineItem({required this.exerciseId, required this.sets, this.superset});

  final String exerciseId;
  final int sets;

  /// Groupe de superset (null = seul).
  final int? superset;

  RoutineItem copyWith({int? sets, int? Function()? superset}) =>
      RoutineItem(exerciseId: exerciseId, sets: sets ?? this.sets, superset: superset == null ? this.superset : superset());

  Map<String, Object> toJson() => <String, Object>{'exercise_id': exerciseId, 'sets': sets, 'superset': ?superset};

  static List<RoutineItem> listFromJson(String json) {
    final Object? decoded = jsonDecode(json);
    if (decoded is! List<Object?>) return <RoutineItem>[];
    return <RoutineItem>[
      for (final Object? e in decoded)
        if (e is Map<String, Object?> && e['exercise_id'] is String)
          RoutineItem(exerciseId: e['exercise_id']! as String, sets: (e['sets'] as num?)?.toInt() ?? 1, superset: (e['superset'] as num?)?.toInt()),
    ];
  }

  static String listToJson(List<RoutineItem> items) =>
      jsonEncode(<Map<String, Object>>[for (final RoutineItem i in items) i.toJson()]);
}

/// Un exercice d'une séance et ses séries, dans l'ordre.
class WorkoutExerciseBlock {
  const WorkoutExerciseBlock({required this.exercise, required this.order, required this.sets});

  final Exercise exercise;
  final int order;
  final List<WorkoutSet> sets;

  int? get superset => sets.isEmpty ? null : sets.first.superset;
}

class WorkoutDetail {
  const WorkoutDetail({required this.workout, required this.blocks});

  final Workout workout;
  final List<WorkoutExerciseBlock> blocks;

  int get doneSets => blocks.fold(0, (int a, WorkoutExerciseBlock b) => a + b.sets.where((WorkoutSet s) => s.done).length);

  double get volumeKg => blocks.fold(
        0,
        (double a, WorkoutExerciseBlock b) =>
            a + b.sets.where((WorkoutSet s) => s.done && s.kind != 'warmup').fold<double>(0.0, (double v, WorkoutSet s) => v + (s.weightKg ?? 0) * (s.reps ?? 0)),
      );
}

class WorkoutSummary {
  const WorkoutSummary({required this.workout, required this.sets, required this.volumeKg, required this.exerciseNames});

  final Workout workout;
  final int sets;
  final double volumeKg;
  final List<String> exerciseNames;
}

/// Meilleure performance d'un exercice sur une séance (pour courbe et records).
class ExerciseSessionStat {
  const ExerciseSessionStat({
    required this.workoutId,
    required this.startTs,
    required this.bestWeight,
    required this.bestOneRm,
    required this.volumeKg,
    required this.bestSet,
  });

  final String workoutId;
  final int startTs;
  final double bestWeight;
  final double? bestOneRm;
  final double volumeKg;
  final String bestSet;
}

/// Meilleures performances passées d'un exercice (records à battre).
class ExerciseBests {
  const ExerciseBests({required this.sessions, required this.bestWeight, this.bestOneRm});

  static const ExerciseBests none = ExerciseBests(sessions: 0, bestWeight: 0);

  /// Séances terminées où l'exercice a été fait : 0 = première fois, aucun record affiché.
  final int sessions;
  final double bestWeight;
  final double? bestOneRm;

  /// Vrai si la série (de travail, validée) bat la charge max ou le 1RM estimé.
  bool beatenBy(WorkoutSet s) {
    if (sessions == 0 || !s.done || s.kind == 'warmup' || s.weightKg == null || s.reps == null || s.reps! < 1) return false;
    if (s.weightKg! > bestWeight) return true;
    final double? e = estimateOneRm(s.weightKg!, s.reps!);
    return e != null && bestOneRm != null && e > bestOneRm! + 0.01;
  }
}

/// Bilan d'une séance terminée : records battus et écart de volume avec la dernière séance du même nom.
class WorkoutRecap {
  const WorkoutRecap({required this.records, this.previousVolumeKg});

  /// Noms des exercices où un record est tombé.
  final List<String> records;
  final double? previousVolumeKg;
}

String _restKey(String exerciseId) => 'rest.ex.$exerciseId';

String _routineKey(String workoutId) => 'workout.routine.$workoutId';

/// Accès aux données de l'app. Toute modification d'une série « touche » sa séance (updatedAt + dirty) :
/// le serveur ne connaît que l'horodatage de la séance.
class MuscuRepository {
  MuscuRepository(this.db);

  final AppDatabase db;

  // ---------- Exercices ----------

  Stream<List<Exercise>> watchExercises() => (db.select(db.exercises)
        ..where(($ExercisesTable t) => t.deleted.equals(false))
        ..orderBy(<OrderClauseGenerator<$ExercisesTable>>[($ExercisesTable t) => OrderingTerm.asc(t.name.collate(Collate.noCase))]))
      .watch();

  Future<Exercise?> exercise(String id) => (db.select(db.exercises)..where(($ExercisesTable t) => t.id.equals(id))).getSingleOrNull();

  Stream<Exercise?> watchExercise(String id) =>
      (db.select(db.exercises)..where(($ExercisesTable t) => t.id.equals(id))).watchSingleOrNull();

  Future<String> saveExercise({String? id, required String name, required String muscle, required String equipment}) async {
    final String eid = id ?? newId();
    await db.into(db.exercises).insertOnConflictUpdate(
          ExercisesCompanion.insert(
            id: eid,
            name: name.trim(),
            muscle: Value<String>(muscle),
            equipment: Value<String>(equipment),
            updatedAt: nowMs(),
            deleted: const Value<bool>(false),
            dirty: const Value<bool>(true),
          ),
        );
    return eid;
  }

  Future<void> deleteExercise(String id) => (db.update(db.exercises)..where(($ExercisesTable t) => t.id.equals(id))).write(
        ExercisesCompanion(deleted: const Value<bool>(true), dirty: const Value<bool>(true), updatedAt: Value<int>(nowMs())),
      );

  Future<void> setExerciseNote(String id, String note) => (db.update(db.exercises)..where(($ExercisesTable t) => t.id.equals(id))).write(
        ExercisesCompanion(notes: Value<String>(note.trim()), dirty: const Value<bool>(true), updatedAt: Value<int>(nowMs())),
      );

  // ---------- Routines ----------

  Stream<List<Routine>> watchRoutines() => (db.select(db.routines)
        ..where(($RoutinesTable t) => t.deleted.equals(false))
        ..orderBy(<OrderClauseGenerator<$RoutinesTable>>[($RoutinesTable t) => OrderingTerm.asc(t.name.collate(Collate.noCase))]))
      .watch();

  Future<Routine?> routine(String id) => (db.select(db.routines)..where(($RoutinesTable t) => t.id.equals(id))).getSingleOrNull();

  Future<String> saveRoutine({String? id, required String name, required List<RoutineItem> items}) async {
    final String rid = id ?? newId();
    await db.into(db.routines).insertOnConflictUpdate(
          RoutinesCompanion.insert(
            id: rid,
            name: name.trim(),
            itemsJson: RoutineItem.listToJson(items),
            updatedAt: nowMs(),
            deleted: const Value<bool>(false),
            dirty: const Value<bool>(true),
          ),
        );
    return rid;
  }

  Future<void> deleteRoutine(String id) => (db.update(db.routines)..where(($RoutinesTable t) => t.id.equals(id))).write(
        RoutinesCompanion(deleted: const Value<bool>(true), dirty: const Value<bool>(true), updatedAt: Value<int>(nowMs())),
      );

  // ---------- Séances ----------

  Stream<Workout?> watchActiveWorkout() => (db.select(db.workouts)
        ..where(($WorkoutsTable t) => t.endTs.isNull() & t.deleted.equals(false))
        ..orderBy(<OrderClauseGenerator<$WorkoutsTable>>[($WorkoutsTable t) => OrderingTerm.desc(t.startTs)])
        ..limit(1))
      .watchSingleOrNull();

  Future<Workout?> activeWorkout() => (db.select(db.workouts)
        ..where(($WorkoutsTable t) => t.endTs.isNull() & t.deleted.equals(false))
        ..limit(1))
      .getSingleOrNull();

  /// Démarre une séance vide ou depuis une routine (séries vides, à remplir).
  Future<String> startWorkout({String name = 'Séance', Routine? routine}) async {
    final String wid = newId();
    await db.transaction(() async {
      await db.into(db.workouts).insert(
            WorkoutsCompanion.insert(id: wid, name: routine?.name ?? name, startTs: nowS(), updatedAt: nowMs()),
          );
      if (routine != null) {
        final List<RoutineItem> items = RoutineItem.listFromJson(routine.itemsJson);
        for (int e = 0; e < items.length; e++) {
          for (int s = 0; s < items[e].sets; s++) {
            await db.into(db.workoutSets).insert(
                  WorkoutSetsCompanion.insert(
                    id: newId(),
                    workoutId: wid,
                    exerciseId: items[e].exerciseId,
                    exerciseOrder: e,
                    setOrder: s,
                    superset: Value<int?>(items[e].superset),
                  ),
                );
          }
        }
        // Lien local séance → routine, pour proposer de mettre la routine à jour à la fin.
        await db.setMeta(_routineKey(wid), routine.id);
      }
    });
    return wid;
  }

  Future<String?> routineIdOf(String workoutId) async {
    final String? id = await db.getMeta(_routineKey(workoutId));
    return id == null || id.isEmpty ? null : id;
  }

  /// Corrige l'heure de début (et de fin pour une séance terminée), en epoch s.
  Future<void> setWorkoutTimes(String workoutId, {required int startTs, int? endTs}) async {
    await (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(workoutId))).write(
          WorkoutsCompanion(
            startTs: Value<int>(startTs),
            endTs: endTs == null ? const Value<int?>.absent() : Value<int?>(endTs),
            updatedAt: Value<int>(nowMs()),
            dirty: const Value<bool>(true),
          ),
        );
  }

  // ---------- Repos par exercice (réglage local) ----------

  Future<int?> exerciseRest(String exerciseId) async => int.tryParse(await db.getMeta(_restKey(exerciseId)) ?? '');

  /// null : revenir à la durée par défaut.
  Future<void> setExerciseRest(String exerciseId, int? seconds) => db.setMeta(_restKey(exerciseId), seconds?.toString() ?? '');

  Future<void> _touchWorkout(String workoutId) => (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(workoutId))).write(
        WorkoutsCompanion(updatedAt: Value<int>(nowMs()), dirty: const Value<bool>(true)),
      );

  Future<void> renameWorkout(String workoutId, {String? name, String? notes}) async {
    await (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(workoutId))).write(
          WorkoutsCompanion(
            name: name == null ? const Value<String>.absent() : Value<String>(name.trim()),
            notes: notes == null ? const Value<String>.absent() : Value<String>(notes),
            updatedAt: Value<int>(nowMs()),
            dirty: const Value<bool>(true),
          ),
        );
  }

  Future<List<WorkoutSet>> _sets(String workoutId) => (db.select(db.workoutSets)
        ..where(($WorkoutSetsTable t) => t.workoutId.equals(workoutId))
        ..orderBy(<OrderClauseGenerator<$WorkoutSetsTable>>[
          ($WorkoutSetsTable t) => OrderingTerm.asc(t.exerciseOrder),
          ($WorkoutSetsTable t) => OrderingTerm.asc(t.setOrder),
        ]))
      .get();

  Future<void> addExerciseToWorkout(String workoutId, String exerciseId, {int sets = 1}) async {
    await db.transaction(() async {
      final List<WorkoutSet> existing = await _sets(workoutId);
      final int order = existing.isEmpty ? 0 : existing.map((WorkoutSet s) => s.exerciseOrder).reduce((int a, int b) => a > b ? a : b) + 1;
      for (int s = 0; s < sets; s++) {
        await db.into(db.workoutSets).insert(
              WorkoutSetsCompanion.insert(id: newId(), workoutId: workoutId, exerciseId: exerciseId, exerciseOrder: order, setOrder: s),
            );
      }
      await _touchWorkout(workoutId);
    });
  }

  /// Ajoute une série à l'exercice, en recopiant le poids et les reps de la dernière série.
  Future<void> addSet(String workoutId, int exerciseOrder) async {
    await db.transaction(() async {
      final List<WorkoutSet> block = (await _sets(workoutId)).where((WorkoutSet s) => s.exerciseOrder == exerciseOrder).toList();
      if (block.isEmpty) return;
      final WorkoutSet last = block.last;
      await db.into(db.workoutSets).insert(
            WorkoutSetsCompanion.insert(
              id: newId(),
              workoutId: workoutId,
              exerciseId: last.exerciseId,
              exerciseOrder: exerciseOrder,
              setOrder: last.setOrder + 1,
              superset: Value<int?>(last.superset),
              weightKg: Value<double?>(last.weightKg),
              reps: Value<int?>(last.reps),
            ),
          );
      await _touchWorkout(workoutId);
    });
  }

  Future<void> updateSet(
    WorkoutSet set, {
    Value<double?> weightKg = const Value<double?>.absent(),
    Value<int?> reps = const Value<int?>.absent(),
    Value<double?> rpe = const Value<double?>.absent(),
    String? kind,
    bool? done,
  }) async {
    await db.transaction(() async {
      await (db.update(db.workoutSets)..where(($WorkoutSetsTable t) => t.id.equals(set.id))).write(
            WorkoutSetsCompanion(
              weightKg: weightKg,
              reps: reps,
              rpe: rpe,
              kind: kind == null ? const Value<String>.absent() : Value<String>(kind),
              done: done == null ? const Value<bool>.absent() : Value<bool>(done),
            ),
          );
      await _touchWorkout(set.workoutId);
    });
  }

  Future<void> deleteSet(WorkoutSet set) async {
    await db.transaction(() async {
      await (db.delete(db.workoutSets)..where(($WorkoutSetsTable t) => t.id.equals(set.id))).go();
      await _writeSupersets(set.workoutId, normalize: true);
      await _touchWorkout(set.workoutId);
    });
  }

  Future<void> removeExerciseFromWorkout(String workoutId, int exerciseOrder) async {
    await db.transaction(() async {
      await (db.delete(db.workoutSets)..where(($WorkoutSetsTable t) => t.workoutId.equals(workoutId) & t.exerciseOrder.equals(exerciseOrder))).go();
      await _writeSupersets(workoutId, normalize: true);
      await _touchWorkout(workoutId);
    });
  }
  /// Échange l'exercice d'ordre [exerciseOrder] avec son voisin ([delta] = −1 : au-dessus, +1 : en dessous).
  /// Un superset traversé est délié s'il ne tient plus (normalisation).
  Future<void> moveExercise(String workoutId, int exerciseOrder, int delta) async {
    await db.transaction(() async {
      final List<int> orders = <int>[];
      for (final WorkoutSet s in await _sets(workoutId)) {
        if (orders.isEmpty || orders.last != s.exerciseOrder) orders.add(s.exerciseOrder);
      }
      final int i = orders.indexOf(exerciseOrder);
      final int j = i + delta;
      if (i < 0 || j < 0 || j >= orders.length) return;
      final int other = orders[j];
      Future<void> setOrder(int from, int to) =>
          (db.update(db.workoutSets)..where(($WorkoutSetsTable t) => t.workoutId.equals(workoutId) & t.exerciseOrder.equals(from)))
              .write(WorkoutSetsCompanion(exerciseOrder: Value<int>(to)));
      await setOrder(exerciseOrder, -1);
      await setOrder(other, exerciseOrder);
      await setOrder(-1, other);
      await _writeSupersets(workoutId, normalize: true);
      await _touchWorkout(workoutId);
    });
  }

  /// Remplace l'exercice d'ordre [exerciseOrder] par [exerciseId]. Sans série validée, les séries changent
  /// d'exercice (charges et reps vidées). Sinon les séries validées restent sur l'ancien et les autres passent
  /// sur le nouveau, inséré juste après (une série vide s'il n'en reste aucune).
  Future<void> replaceExercise(String workoutId, int exerciseOrder, String exerciseId) async {
    await db.transaction(() async {
      final List<WorkoutSet> block = (await _sets(workoutId)).where((WorkoutSet s) => s.exerciseOrder == exerciseOrder).toList();
      if (block.isEmpty || block.first.exerciseId == exerciseId) return;
      const WorkoutSetsCompanion cleared = WorkoutSetsCompanion(weightKg: Value<double?>(null), reps: Value<int?>(null), rpe: Value<double?>(null));
      if (block.every((WorkoutSet s) => !s.done)) {
        await (db.update(db.workoutSets)..where(($WorkoutSetsTable t) => t.workoutId.equals(workoutId) & t.exerciseOrder.equals(exerciseOrder)))
            .write(cleared.copyWith(exerciseId: Value<String>(exerciseId), kind: const Value<String>('normal')));
      } else {
        await db.customUpdate(
          'UPDATE workout_sets SET exercise_order = exercise_order + 1 WHERE workout_id = ?1 AND exercise_order > ?2',
          variables: <Variable<Object>>[Variable<String>(workoutId), Variable<int>(exerciseOrder)],
          updates: <TableInfo<Table, Object?>>{db.workoutSets},
        );
        final List<WorkoutSet> rest = block.where((WorkoutSet s) => !s.done).toList();
        for (final (int k, WorkoutSet s) in rest.indexed) {
          await (db.update(db.workoutSets)..where(($WorkoutSetsTable t) => t.id.equals(s.id))).write(cleared.copyWith(
                exerciseId: Value<String>(exerciseId),
                exerciseOrder: Value<int>(exerciseOrder + 1),
                setOrder: Value<int>(k),
                // Le remplaçant reprend la place dans le superset : sinon le repos repart après chaque série.
                superset: Value<int?>(block.first.superset),
                kind: const Value<String>('normal'),
              ));
        }
        if (rest.isEmpty) {
          await db.into(db.workoutSets).insert(
                WorkoutSetsCompanion.insert(
                  id: newId(),
                  workoutId: workoutId,
                  exerciseId: exerciseId,
                  exerciseOrder: exerciseOrder + 1,
                  setOrder: 0,
                  superset: Value<int?>(block.first.superset),
                ),
              );
        }
        await _writeSupersets(workoutId, normalize: true);
      }
      await _touchWorkout(workoutId);
    });
  }

  /// Lie l'exercice d'ordre [exerciseOrder] au suivant dans la séance, ou le délie.
  Future<void> toggleSuperset(String workoutId, int exerciseOrder) async {
    await db.transaction(() async {
      await _writeSupersets(workoutId, toggleOrder: exerciseOrder);
      await _touchWorkout(workoutId);
    });
  }

  Future<void> _writeSupersets(String workoutId, {int? toggleOrder, bool normalize = false}) async {
    final List<WorkoutSet> sets = await _sets(workoutId);
    final List<int> orders = <int>[];
    final List<int?> groups = <int?>[];
    for (final WorkoutSet s in sets) {
      if (orders.isEmpty || orders.last != s.exerciseOrder) {
        orders.add(s.exerciseOrder);
        groups.add(s.superset);
      }
    }
    final int idx = toggleOrder == null ? -1 : orders.indexOf(toggleOrder);
    final List<int?> next = idx >= 0 ? toggleSupersetLink(groups, idx) : normalizeSupersets(groups);
    for (int k = 0; k < orders.length; k++) {
      if (next[k] == groups[k]) continue;
      await (db.update(db.workoutSets)..where(($WorkoutSetsTable t) => t.workoutId.equals(workoutId) & t.exerciseOrder.equals(orders[k])))
          .write(WorkoutSetsCompanion(superset: Value<int?>(next[k])));
    }
  }


  /// Termine la séance : les séries non validées sont supprimées (comme une saisie abandonnée).
  /// À la première fin, les séries de montée en charge passent en échauffement ; une séance terminée qu'on
  /// modifie ensuite garde les types choisis à la main.
  Future<void> finishWorkout(String workoutId) async {
    await db.transaction(() async {
      await (db.delete(db.workoutSets)..where(($WorkoutSetsTable t) => t.workoutId.equals(workoutId) & t.done.equals(false))).go();
      await _writeSupersets(workoutId, normalize: true);
      final Workout? w = await (db.select(db.workouts)..where(($WorkoutsTable t) => t.id.equals(workoutId))).getSingleOrNull();
      if (w?.endTs == null) await db.markRampUps(workoutId);
      await (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(workoutId))).write(
            WorkoutsCompanion(
              endTs: w?.endTs == null ? Value<int?>(nowS()) : const Value<int?>.absent(),
              updatedAt: Value<int>(nowMs()),
              dirty: const Value<bool>(true),
            ),
          );
    });
  }

  /// Annule une séance en cours : jamais poussée au serveur, donc suppression physique.
  Future<void> discardActiveWorkout(String workoutId) async {
    await db.transaction(() async {
      await (db.delete(db.workoutSets)..where(($WorkoutSetsTable t) => t.workoutId.equals(workoutId))).go();
      await (db.delete(db.workouts)..where(($WorkoutsTable t) => t.id.equals(workoutId) & t.endTs.isNull())).go();
    });
  }

  /// Supprime une séance terminée (suppression logique, propagée au serveur).
  Future<void> deleteWorkout(String workoutId) async {
    await db.transaction(() async {
      await (db.delete(db.workoutSets)..where(($WorkoutSetsTable t) => t.workoutId.equals(workoutId))).go();
      await (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(workoutId))).write(
            WorkoutsCompanion(deleted: const Value<bool>(true), dirty: const Value<bool>(true), updatedAt: Value<int>(nowMs())),
          );
    });
  }

  /// Émet tout de suite, puis à chaque écriture sur les tables données.
  Stream<void> _changes() {
    final Stream<Set<TableUpdate>> trigger =
        db.tableUpdates(TableUpdateQuery.onAllTables(<ResultSetImplementation<HasResultSet, Object?>>[db.workouts, db.workoutSets, db.exercises]));
    return Stream<void>.multi((MultiStreamController<void> c) {
      c.add(null);
      c.addStream(trigger.map((Set<TableUpdate> _) {})).whenComplete(c.close);
    });
  }

  /// Recalculé à chaque changement des séries ou des exercices.
  Stream<WorkoutDetail?> watchWorkoutDetail(String workoutId) {
    return _changes().asyncMap((_) async {
      final Workout? workout = await (db.select(db.workouts)..where(($WorkoutsTable t) => t.id.equals(workoutId))).getSingleOrNull();
      return workout == null || workout.deleted ? null : _detail(workout);
    });
  }

  Future<WorkoutDetail> _detail(Workout workout) async {
    final List<WorkoutSet> sets = await _sets(workout.id);
    final Map<String, Exercise> exercises = <String, Exercise>{
      for (final Exercise e in await (db.select(db.exercises)..where(($ExercisesTable t) => t.id.isIn(sets.map((WorkoutSet s) => s.exerciseId).toSet()))).get()) e.id: e,
    };
    final List<WorkoutExerciseBlock> blocks = <WorkoutExerciseBlock>[];
    for (final WorkoutSet s in sets) {
      if (blocks.isEmpty || blocks.last.order != s.exerciseOrder) {
        blocks.add(WorkoutExerciseBlock(
          exercise: exercises[s.exerciseId] ?? Exercise(id: s.exerciseId, name: 'Exercice inconnu', muscle: 'autre', equipment: 'autre', notes: '', updatedAt: 0, deleted: false, dirty: false),
          order: s.exerciseOrder,
          sets: <WorkoutSet>[],
        ));
      }
      blocks.last.sets.add(s);
    }
    return WorkoutDetail(workout: workout, blocks: blocks);
  }

  Stream<List<WorkoutSummary>> watchHistory() => _changes().asyncMap((_) => history());

  Future<List<WorkoutSummary>> history() async {
    final List<QueryRow> rows = await db.customSelect(
      '''SELECT w.id, COUNT(s.id) AS n,
                COALESCE(SUM(CASE WHEN s.kind <> 'warmup' THEN COALESCE(s.weight_kg, 0) * COALESCE(s.reps, 0) ELSE 0 END), 0) AS vol,
                COALESCE(GROUP_CONCAT(DISTINCT e.name), '') AS names
         FROM workouts w
         LEFT JOIN workout_sets s ON s.workout_id = w.id AND s.done = 1
         LEFT JOIN exercises e ON e.id = s.exercise_id
         WHERE w.deleted = 0 AND w.end_ts IS NOT NULL
         GROUP BY w.id''',
      readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{db.workouts, db.workoutSets, db.exercises},
    ).get();
    final Map<String, QueryRow> byId = <String, QueryRow>{for (final QueryRow r in rows) r.read<String>('id'): r};
    final List<Workout> workouts = await (db.select(db.workouts)
          ..where(($WorkoutsTable t) => t.deleted.equals(false) & t.endTs.isNotNull())
          ..orderBy(<OrderClauseGenerator<$WorkoutsTable>>[($WorkoutsTable t) => OrderingTerm.desc(t.startTs)]))
        .get();
    return <WorkoutSummary>[
      for (final Workout w in workouts)
        WorkoutSummary(
          workout: w,
          sets: byId[w.id]?.read<int>('n') ?? 0,
          volumeKg: byId[w.id]?.read<double>('vol') ?? 0,
          exerciseNames: (byId[w.id]?.read<String>('names') ?? '').split(',').where((String n) => n.isNotEmpty).toList(),
        ),
    ];
  }

  Stream<List<StatRow>> watchStatRows() => _changes().asyncMap((_) => statRows());

  /// Séries validées des séances terminées, avec le muscle de l'exercice (onglet Stats).
  Future<List<StatRow>> statRows() async {
    final List<QueryRow> rows = await db.customSelect(
      '''SELECT w.id, w.start_ts, COALESCE(e.muscle, 'autre') AS muscle, s.kind, s.weight_kg, s.reps
         FROM workouts w JOIN workout_sets s ON s.workout_id = w.id LEFT JOIN exercises e ON e.id = s.exercise_id
         WHERE w.deleted = 0 AND w.end_ts IS NOT NULL AND s.done = 1''',
      readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{db.workouts, db.workoutSets, db.exercises},
    ).get();
    return <StatRow>[
      for (final QueryRow r in rows)
        StatRow(
          workoutId: r.read<String>('id'),
          startTs: r.read<int>('start_ts'),
          muscle: r.read<String>('muscle'),
          kind: r.read<String>('kind'),
          weightKg: r.readNullable<double>('weight_kg'),
          reps: r.readNullable<int>('reps'),
        ),
    ];
  }

  /// Séries validées de la dernière séance terminée (autre que [excludeWorkoutId]) contenant l'exercice.
  Future<List<WorkoutSet>> previousSets(String exerciseId, {required String excludeWorkoutId}) async {
    final QueryRow? last = await db.customSelect(
      '''SELECT w.id FROM workouts w JOIN workout_sets s ON s.workout_id = w.id
         WHERE s.exercise_id = ?1 AND s.done = 1 AND w.deleted = 0 AND w.end_ts IS NOT NULL AND w.id <> ?2
         ORDER BY w.start_ts DESC LIMIT 1''',
      variables: <Variable<Object>>[Variable<String>(exerciseId), Variable<String>(excludeWorkoutId)],
    ).getSingleOrNull();
    if (last == null) return <WorkoutSet>[];
    return (db.select(db.workoutSets)
          ..where(($WorkoutSetsTable t) => t.workoutId.equals(last.read<String>('id')) & t.exerciseId.equals(exerciseId) & t.done.equals(true))
          ..orderBy(<OrderClauseGenerator<$WorkoutSetsTable>>[($WorkoutSetsTable t) => OrderingTerm.asc(t.exerciseOrder), ($WorkoutSetsTable t) => OrderingTerm.asc(t.setOrder)]))
        .get();
  }

  /// Records de l'exercice sur les séances terminées commencées avant [beforeTs], hors [excludeWorkoutId].
  /// Le 1RM suit estimateOneRm série par série (1 à 10 reps, arrondi au 0,5 kg sauf 1 rep) : arrondir le MAX à la lecture décalerait une série de 1 rep à 61,25.
  Future<ExerciseBests> bests(String exerciseId, {required String excludeWorkoutId, required int beforeTs}) async {
    final QueryRow r = await db.customSelect(
      '''SELECT COUNT(DISTINCT w.id) AS n, COALESCE(MAX(s.weight_kg), 0.0) AS w,
                MAX(CASE WHEN s.reps BETWEEN 1 AND 10 AND s.weight_kg > 0
                         THEN (CASE WHEN s.reps = 1 THEN s.weight_kg ELSE ROUND(s.weight_kg * (1.0 + s.reps / 30.0) * 2) / 2.0 END) END) AS e
         FROM workouts w JOIN workout_sets s ON s.workout_id = w.id
         WHERE s.exercise_id = ?1 AND s.done = 1 AND s.kind <> 'warmup' AND w.deleted = 0 AND w.end_ts IS NOT NULL
           AND w.id <> ?2 AND w.start_ts < ?3''',
      variables: <Variable<Object>>[Variable<String>(exerciseId), Variable<String>(excludeWorkoutId), Variable<int>(beforeTs)],
      readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{db.workouts, db.workoutSets},
    ).getSingle();
    return ExerciseBests(sessions: r.read<int>('n'), bestWeight: r.read<double>('w'), bestOneRm: r.readNullable<double>('e'));
  }

  /// Records battus pendant la séance et volume de la dernière séance terminée du même nom.
  Future<WorkoutRecap> recap(WorkoutDetail d) async {
    final List<String> records = <String>[];
    for (final WorkoutExerciseBlock b in d.blocks) {
      final ExerciseBests prev = await bests(b.exercise.id, excludeWorkoutId: d.workout.id, beforeTs: d.workout.startTs);
      if (b.sets.any(prev.beatenBy) && !records.contains(b.exercise.name)) records.add(b.exercise.name);
    }
    final QueryRow? last = await db.customSelect(
      '''SELECT COALESCE(SUM(CASE WHEN s.done = 1 AND s.kind <> 'warmup' THEN COALESCE(s.weight_kg, 0) * COALESCE(s.reps, 0) ELSE 0 END), 0) AS vol
         FROM workouts w LEFT JOIN workout_sets s ON s.workout_id = w.id
         WHERE w.name = ?1 AND w.id <> ?2 AND w.deleted = 0 AND w.end_ts IS NOT NULL AND w.start_ts < ?3
         GROUP BY w.id ORDER BY w.start_ts DESC LIMIT 1''',
      variables: <Variable<Object>>[Variable<String>(d.workout.name), Variable<String>(d.workout.id), Variable<int>(d.workout.startTs)],
    ).getSingleOrNull();
    return WorkoutRecap(records: records, previousVolumeKg: last?.read<double>('vol'));
  }

  /// Historique d'un exercice, une ligne par séance terminée, du plus ancien au plus récent.
  Future<List<ExerciseSessionStat>> exerciseStats(String exerciseId) async {
    final List<QueryRow> rows = await db.customSelect(
      '''SELECT w.id, w.start_ts, s.weight_kg, s.reps, s.kind FROM workouts w JOIN workout_sets s ON s.workout_id = w.id
         WHERE s.exercise_id = ?1 AND s.done = 1 AND w.deleted = 0 AND w.end_ts IS NOT NULL
         ORDER BY w.start_ts, s.exercise_order, s.set_order''',
      variables: <Variable<Object>>[Variable<String>(exerciseId)],
    ).get();
    final List<ExerciseSessionStat> out = <ExerciseSessionStat>[];
    String? current;
    int start = 0;
    double bestW = 0;
    double? best1rm;
    double vol = 0;
    String bestSet = '';
    void flush() {
      if (current != null) {
        out.add(ExerciseSessionStat(workoutId: current, startTs: start, bestWeight: bestW, bestOneRm: best1rm, volumeKg: vol, bestSet: bestSet));
      }
    }

    for (final QueryRow r in rows) {
      final String id = r.read<String>('id');
      if (id != current) {
        flush();
        current = id;
        start = r.read<int>('start_ts');
        bestW = 0;
        best1rm = null;
        vol = 0;
        bestSet = '';
      }
      final double w = r.readNullable<double>('weight_kg') ?? 0;
      final int reps = r.readNullable<int>('reps') ?? 0;
      if (r.read<String>('kind') == 'warmup') continue;
      vol += w * reps;
      final double? e = estimateOneRm(w, reps);
      if (w > bestW || (w == bestW && bestSet.isEmpty)) {
        bestW = w;
        bestSet = '${formatKg(w)} kg × $reps';
      }
      if (e != null && (best1rm == null || e > best1rm)) best1rm = e;
    }
    flush();
    return out;
  }
}
