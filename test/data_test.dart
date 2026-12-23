// test/data_test.dart
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/import/strong_import.dart';
import 'package:muscu/core/sync/sync_service.dart';

AppDatabase _db() => AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));

void main() {
  late AppDatabase db;
  late MuscuRepository repo;

  setUp(() {
    db = _db();
    repo = MuscuRepository(db);
  });
  tearDown(() => db.close());

  group('dépôt', () {
    test('séance : saisie, fin, séries non validées retirées, précédent', () async {
      final String w1 = await repo.startWorkout();
      await repo.addExerciseToWorkout(w1, 'seed-0', sets: 2);
      WorkoutDetail d = (await repo.watchWorkoutDetail(w1).first)!;
      expect(d.blocks.single.sets, hasLength(2));
      await repo.updateSet(d.blocks.single.sets.first, weightKg: const Value<double?>(80), reps: const Value<int?>(5), done: true);
      await repo.finishWorkout(w1);
      d = (await repo.watchWorkoutDetail(w1).first)!;
      expect(d.workout.endTs, isNotNull);
      expect(d.blocks.single.sets.single.weightKg, 80);
      expect(d.volumeKg, 400);

      final String w2 = await repo.startWorkout();
      final List<WorkoutSet> prev = await repo.previousSets('seed-0', excludeWorkoutId: w2);
      expect(prev.single.reps, 5);
      expect((await repo.history()).single.sets, 1);
      final List<ExerciseSessionStat> stats = await repo.exerciseStats('seed-0');
      expect(stats.single.bestOneRm, 93.5); // 93,33 arrondi au 0,5 kg
    });

    test('fin de séance : montées passées en échauffement, une seule fois', () async {
      final String w = await repo.startWorkout();
      await repo.addExerciseToWorkout(w, 'seed-0', sets: 3);
      final List<WorkoutSet> s = (await repo.watchWorkoutDetail(w).first)!.blocks.single.sets;
      for (final (int i, double kg, int reps) in <(int, double, int)>[(0, 59, 2), (1, 59, 12), (2, 66, 10)]) {
        await repo.updateSet(s[i], weightKg: Value<double?>(kg), reps: Value<int?>(reps), done: true);
      }
      await repo.finishWorkout(w);
      List<WorkoutSet> after = (await repo.watchWorkoutDetail(w).first)!.blocks.single.sets;
      expect(after.map((WorkoutSet x) => x.kind), <String>['warmup', 'normal', 'normal']);
      // Remise en normal à la main, puis nouvelle fin : le choix est gardé.
      await repo.updateSet(after.first, kind: 'normal');
      await repo.finishWorkout(w);
      after = (await repo.watchWorkoutDetail(w).first)!.blocks.single.sets;
      expect(after.first.kind, 'normal');
    });

    test('modifier une série remonte updatedAt de la séance', () async {
      final String w = await repo.startWorkout();
      await repo.addExerciseToWorkout(w, 'seed-1');
      await repo.finishWorkout(w);
      final Workout before = (await repo.watchWorkoutDetail(w).first)!.workout;
      await (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(w))).write(const WorkoutsCompanion(dirty: Value<bool>(false), updatedAt: Value<int>(1)));
      await repo.addExerciseToWorkout(w, 'seed-2');
      final Workout after = (await repo.watchWorkoutDetail(w).first)!.workout;
      expect(after.dirty, isTrue);
      expect(after.updatedAt, greaterThan(1));
      expect(before.id, after.id);
    });
  });

  group('synchro', () {
    test('pousse les séances terminées et séries validées seulement, puis efface dirty', () async {
      final String done = await repo.startWorkout(name: 'Push');
      await repo.addExerciseToWorkout(done, 'seed-0', sets: 2);
      final WorkoutDetail d = (await repo.watchWorkoutDetail(done).first)!;
      await repo.updateSet(d.blocks.single.sets.first, weightKg: const Value<double?>(2000), reps: const Value<int?>(5), done: true);
      await repo.finishWorkout(done);
      await repo.startWorkout(name: 'En cours');

      final List<Map<String, Object?>> bodies = <Map<String, Object?>>[];
      final MockClient client = MockClient((http.Request req) async {
        expect(req.headers['Authorization'], 'Bearer tok');
        final Map<String, Object?> body = jsonDecode(req.body) as Map<String, Object?>;
        bodies.add(body);
        return http.Response(
          jsonEncode(<String, Object?>{
            'cursor': 1000,
            'applied': <String, int>{},
            'exercises': <Object>[],
            'routines': <Object>[],
            'workouts': body['workouts'],
          }),
          200,
        );
      });
      final SyncService s = SyncService(db: db, client: client, baseUrl: 'https://x.dev/', token: 'tok');
      await s.sync();

      final List<Object?> workouts = bodies.single['workouts']! as List<Object?>;
      expect(workouts, hasLength(1));
      final Map<String, Object?> w = workouts.single! as Map<String, Object?>;
      expect(w['name'], 'Push');
      final List<Object?> sets = w['sets']! as List<Object?>;
      expect(sets, hasLength(1));
      expect((sets.single! as Map<String, Object?>)['weight_kg'], 1000);
      expect((bodies.single['exercises']! as List<Object?>).length, greaterThan(10));
      expect(await s.pendingCount(), 0);
      expect(await db.getMeta('sync.cursor'), '1000');
    });

    test('tire une séance distante et reconstruit l\'ordre des exercices', () async {
      final MockClient client = MockClient((http.Request req) async {
        return http.Response(
          jsonEncode(<String, Object?>{
            'cursor': 5,
            'exercises': <Object>[],
            'routines': <Object>[],
            'workouts': <Object>[
              <String, Object?>{
                'id': 'remote1',
                'name': 'Jambes',
                'start_ts': 100,
                'end_ts': 200,
                'notes': '',
                'updated_at': 9,
                'deleted': false,
                'sets': <Object>[
                  <String, Object?>{'exercise_id': 'seed-0', 'kind': 'normal', 'weight_kg': 60, 'reps': 8, 'rpe': null},
                  <String, Object?>{'exercise_id': 'seed-0', 'kind': 'normal', 'weight_kg': 60, 'reps': 7, 'rpe': null},
                  <String, Object?>{'exercise_id': 'seed-1', 'kind': 'warmup', 'weight_kg': 20, 'reps': 10, 'rpe': null},
                ],
              },
            ],
          }),
          200,
        );
      });
      await SyncService(db: db, client: client, baseUrl: 'https://x.dev', token: 't').sync();
      final WorkoutDetail d = (await repo.watchWorkoutDetail('remote1').first)!;
      expect(d.blocks, hasLength(2));
      expect(d.blocks.first.sets.map((WorkoutSet s) => s.reps), <int>[8, 7]);
      expect(d.blocks.last.sets.single.kind, 'warmup');
      expect(d.workout.dirty, isFalse);
    });

    test('401 remonte une erreur claire', () async {
      final MockClient client = MockClient((http.Request req) async => http.Response('unauthorized', 401));
      expect(SyncService(db: db, client: client, baseUrl: 'https://x.dev', token: 't').sync(), throwsA(isA<SyncException>()));
    });
  });

  group('import Strong', () {
    const String csv = 'Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,Notes,Workout Notes,RPE\n'
        '2024-01-15 18:30:00,"Push A",1h 5m,"Bench Press (Barbell)",W,40,10,0,0,"","",\n'
        '2024-01-15 18:30:00,"Push A",1h 5m,"Bench Press (Barbell)",1,80,5,0,0,"","",8\n'
        '2024-01-15 18:30:00,"Push A",1h 5m,"Développé couché",1,70,6,0,0,"","",\n'
        '2024-01-15 18:30:00,"Push A",1h 5m,"Lateral Raise (Dumbbell)",1,"10,5",12,0,0,"","",\n'
        '2024-01-17 18:00:00,"Pull",45m,"Pull Up",1,0,8,0,0,"","",\n';

    test('importe, devine le muscle, et reste idempotent', () async {
      final int before = nowMs();
      final StrongImportReport r = await importStrongCsv(db, csv);
      // Fichier Strong : lignes neuves, datées de l'import.
      expect(r.createdExercises.map((Exercise e) => e.updatedAt), everyElement(greaterThanOrEqualTo(before)));
      expect((await db.select(db.workouts).get()).map((Workout w) => w.updatedAt), everyElement(greaterThanOrEqualTo(before)));
      expect(r.workouts, 2);
      expect(r.sets, 5);
      expect(r.newExercises, 3); // « Développé couché » existe déjà (seed)
      final List<WorkoutSummary> h = await repo.history();
      expect(h, hasLength(2));
      final WorkoutSummary push = h.firstWhere((WorkoutSummary s) => s.workout.name == 'Push A');
      expect(push.workout.endTs! - push.workout.startTs, 65 * 60);
      final WorkoutDetail d = (await repo.watchWorkoutDetail(push.workout.id).first)!;
      expect(d.blocks, hasLength(3));
      expect(d.blocks.first.sets.first.kind, 'warmup');
      expect(d.blocks.first.exercise.muscle, 'pectoraux');
      expect(d.blocks.last.sets.single.weightKg, 10.5);

      final StrongImportReport again = await importStrongCsv(db, csv);
      expect(again.workouts, 0);
      expect(again.skippedWorkouts, 2);
    });

    test('format récent avec unités et point-virgule', () async {
      const String csv2 = 'Workout #;Date;Workout Name;Duration (sec);Exercise Name;Set Order;Weight (lbs);Reps;RPE;Distance (meters);Seconds;Notes;Workout Notes\n'
          '1;2024-02-01 10:00:00;Legs;3600;Squat (Barbell);1;225;5;;;;;\n'
          '1;2024-02-01 10:00:00;Legs;3600;Squat (Barbell);Rest Timer;;;;;90;;\n';
      final StrongImportReport r = await importStrongCsv(db, csv2);
      expect(r.sets, 1);
      expect(r.ignoredRows, 0); // minuteur de repos : écarté sans être signalé
      final WorkoutSummary w = (await repo.history()).single;
      expect(w.workout.endTs! - w.workout.startTs, 3600);
      final WorkoutDetail d = (await repo.watchWorkoutDetail(w.workout.id).first)!;
      expect(d.blocks.single.sets.single.weightKg, closeTo(102.1, 0.05));
    });

    test('poids du corps, unité par ligne, RPE hors bornes, lignes invalides', () async {
      const String csv3 = 'Date,Workout Name,Exercise Name,Set Order,Weight,Weight Unit,Reps,RPE\n'
          '2024-03-01 09:00:00,Mix,Pull Up,1,0,kg,8,11\n'
          '2024-03-01 09:00:00,Mix,Deadlift (Barbell),1,100,lbs,3,9\n'
          '2024-03-01 09:00:00,Mix,Plank,1,0,kg,0,\n'
          'pas une date,Mix,Pull Up,1,0,kg,8,\n'
          '2024-03-01 09:00:00,Mix,,1,0,kg,8,\n';
      final StrongImportReport r = await importStrongCsv(db, csv3);
      expect(r.workouts, 1);
      expect(r.sets, 3);
      expect(r.ignoredLines, <int>[5, 6]);
      final WorkoutSummary w = (await repo.history()).single;
      expect(w.workout.endTs! - w.workout.startTs, 3600); // pas de colonne durée : 1 h par défaut
      final WorkoutDetail d = (await repo.watchWorkoutDetail(w.workout.id).first)!;
      final WorkoutSet pullUp = d.blocks[0].sets.single;
      expect(pullUp.weightKg, 0);
      expect(pullUp.reps, 8);
      expect(pullUp.rpe, isNull);
      final WorkoutSet dl = d.blocks[1].sets.single;
      expect(dl.weightKg, closeTo(45.4, 1e-9));
      expect(dl.rpe, 9);
      final WorkoutSet plank = d.blocks[2].sets.single;
      expect(plank.weightKg, isNull);
      expect(plank.reps, isNull);
    });

    test('fichier vide ou sans en-têtes Strong : erreur claire', () async {
      expect(importStrongCsv(db, ''), throwsA(isA<StrongImportException>()));
      expect(importStrongCsv(db, 'foo,bar\n1,2\n'), throwsA(isA<StrongImportException>()));
    });

    test('durées', () {
      expect(parseStrongDuration('1h 5m'), 3900);
      expect(parseStrongDuration('45m'), 2700);
      expect(parseStrongDuration('3600', seconds: true), 3600);
      expect(parseStrongDuration('01:30:00'), 5400);
    });
  });
}
