// test/export_test.dart
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/export/workouts_csv.dart';
import 'package:muscu/core/import/strong_import.dart';
import 'package:muscu/core/sync/sync_service.dart';
import 'package:muscu/core/utils/csv.dart';

AppDatabase _db() => AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));

Future<void> _workout(AppDatabase db, String id, {required int start, int? end, String name = 'Push', String notes = '', bool deleted = false}) => db
    .into(db.workouts)
    .insert(
      WorkoutsCompanion.insert(
        id: id,
        name: name,
        startTs: start,
        endTs: Value<int?>(end),
        notes: Value<String>(notes),
        updatedAt: 1,
        deleted: Value<bool>(deleted),
      ),
    );

int _n = 0;

Future<void> _set(
  AppDatabase db,
  String workoutId,
  String exerciseId,
  int exOrder,
  int setOrder, {
  String kind = 'normal',
  double? w,
  int? reps,
  double? rpe,
  int? superset,
  bool done = true,
}) => db
    .into(db.workoutSets)
    .insert(
      WorkoutSetsCompanion.insert(
        id: 'set-${_n++}',
        workoutId: workoutId,
        exerciseId: exerciseId,
        exerciseOrder: exOrder,
        setOrder: setOrder,
        kind: Value<String>(kind),
        weightKg: Value<double?>(w),
        reps: Value<int?>(reps),
        rpe: Value<double?>(rpe),
        superset: Value<int?>(superset),
        done: Value<bool>(done),
      ),
    );

/// Contenu comparable d'une séance (les identifiants de série changent à l'import).
Future<List<Object?>> _snapshot(AppDatabase db) async {
  final List<Workout> ws =
      await (db.select(db.workouts)
            ..where(($WorkoutsTable t) => t.deleted.equals(false) & t.endTs.isNotNull())
            ..orderBy(<OrderClauseGenerator<$WorkoutsTable>>[($WorkoutsTable t) => OrderingTerm.asc(t.startTs)]))
          .get();
  final List<Object?> out = <Object?>[];
  for (final Workout w in ws) {
    final List<WorkoutSet> sets =
        await (db.select(db.workoutSets)
              ..where(($WorkoutSetsTable t) => t.workoutId.equals(w.id) & t.done.equals(true))
              ..orderBy(<OrderClauseGenerator<$WorkoutSetsTable>>[
                ($WorkoutSetsTable t) => OrderingTerm.asc(t.exerciseOrder),
                ($WorkoutSetsTable t) => OrderingTerm.asc(t.setOrder),
              ]))
            .get();
    out.add(<Object?>[
      w.id,
      w.name,
      w.startTs,
      w.endTs,
      w.notes,
      for (final WorkoutSet s in sets) <Object?>[s.exerciseId, s.exerciseOrder, s.setOrder, s.kind, s.weightKg, s.reps, s.rpe, s.superset],
    ]);
  }
  return out;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase a;
  late AppDatabase b;

  setUp(() {
    a = _db();
    b = _db();
  });
  tearDown(() async {
    await a.close();
    await b.close();
  });

  test('toCsv : relu à l\'identique par parseCsv (virgules, guillemets, retours à la ligne)', () {
    final List<List<String>> rows = <List<String>>[
      <String>['a', 'b,c', 'dit "non"', 'ligne 1\nligne 2', 'x\r\ny', ''],
      <String>['82.5', '', 'é', ' ', '"', ','],
    ];
    expect(parseCsv(toCsv(rows)), rows);
  });

  test('export puis import dans une base vide : mêmes séances, séries, exercices ; ré-import sans doublon', () async {
    await a
        .into(a.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'custom-1',
            name: 'Curl "marteau", prise neutre',
            muscle: const Value<String>('biceps'),
            equipment: const Value<String>('haltères'),
            updatedAt: 1,
          ),
        );
    // Hiver puis été : le décalage horaire change entre les deux dates.
    const int jan = 1705339800; // 2024-01-15 17:30:00 UTC
    const int jul = 1720022400; // 2024-07-03 16:00:00 UTC
    await _workout(a, 'w-hiver', start: jan, end: jan + 3725, notes: 'Bonne séance, "lourd"\nGenou OK');
    await _set(a, 'w-hiver', 'seed-0', 0, 0, kind: 'warmup', w: 40, reps: 10);
    await _set(a, 'w-hiver', 'seed-0', 0, 1, w: 82.5, reps: 5, rpe: 8.5);
    await _set(a, 'w-hiver', 'seed-0', 0, 2, kind: 'drop', w: 60, reps: 8);
    await _set(a, 'w-hiver', 'seed-0', 0, 3, w: 90, reps: 1, done: false); // non validée : ni exportée ni restaurée
    await _set(a, 'w-hiver', 'custom-1', 1, 0, w: 12.25, reps: 12, superset: 0);
    await _set(a, 'w-hiver', 'seed-1', 2, 0, kind: 'failure', w: 0, reps: 8, superset: 0);
    await _workout(a, 'w-ete', start: jul, end: jul + 2700, name: 'Jambes');
    await _set(a, 'w-ete', 'seed-1', 0, 0, w: 100, reps: 5);
    await _set(a, 'w-ete', 'custom-1', 1, 0, reps: 15);
    await _workout(a, 'w-supprimee', start: jan - 86400, end: jan - 80000, deleted: true);
    await _set(a, 'w-supprimee', 'seed-0', 0, 0, w: 50, reps: 5);
    await _workout(a, 'w-en-cours', start: jul + 86400);
    await _set(a, 'w-en-cours', 'seed-0', 0, 0, w: 50, reps: 5);

    final WorkoutsExport exported = await exportWorkoutsCsv(a);
    expect(exported.workouts, 2);
    expect(exported.sets, 7);
    expect(exported.csv, isNot(contains('w-supprimee')));
    expect(exported.csv, isNot(contains('w-en-cours')));

    final StrongImportReport r = await importStrongCsv(b, exported.csv);
    expect(r.workouts, 2);
    expect(r.sets, 7);
    expect(r.newExercises, 1);
    expect(await _snapshot(b), await _snapshot(a));
    final Exercise custom = await (b.select(b.exercises)..where(($ExercisesTable t) => t.id.equals('custom-1'))).getSingle();
    expect((custom.name, custom.muscle, custom.equipment), ('Curl "marteau", prise neutre', 'biceps', 'haltères'));
    expect((await exportWorkoutsCsv(b)).csv, exported.csv);

    // Ré-import dans la base restaurée, puis dans la base d'origine : rien de neuf.
    for (final AppDatabase db in <AppDatabase>[b, a]) {
      final StrongImportReport again = await importStrongCsv(db, exported.csv);
      expect((again.workouts, again.skippedWorkouts, again.newExercises), (0, 2, 0));
    }
    expect(await a.select(a.workouts).get(), hasLength(4));
  });

  test('téléphone réinstallé : import de l\'export puis première synchro, les versions plus récentes du serveur gagnent', () async {
    await a.into(a.exercises).insert(ExercisesCompanion.insert(id: 'custom-1', name: 'Curl marteau', muscle: const Value<String>('biceps'), updatedAt: 1));
    const int jan = 1705339800;
    await _workout(a, 'w-hiver', start: jan, end: jan + 3600);
    await _set(a, 'w-hiver', 'custom-1', 0, 0, w: 12, reps: 12);
    await _workout(a, 'w-ete', start: jan + 86400, end: jan + 90000, name: 'Jambes');
    await _set(a, 'w-ete', 'seed-1', 0, 0, w: 100, reps: 5);
    final String csv = (await exportWorkoutsCsv(a)).csv;

    // Après l'export, depuis l'ancien téléphone : séance d'hiver corrigée, exercice perso supprimé. La séance d'été n'a
    // jamais atteint le serveur.
    final int after = DateTime.now().millisecondsSinceEpoch - 1000;
    final Map<String, Map<String, Object?>> server = <String, Map<String, Object?>>{
      'custom-1': <String, Object?>{
        'id': 'custom-1',
        'name': 'Curl marteau',
        'muscle': 'biceps',
        'equipment': 'haltères',
        'notes': '',
        'updated_at': after,
        'deleted': true,
      },
      'w-hiver': <String, Object?>{
        'id': 'w-hiver',
        'name': 'Push corrigée',
        'start_ts': jan,
        'end_ts': jan + 3600,
        'notes': '',
        'sets': <Object>[
          <String, Object?>{'exercise_id': 'custom-1', 'kind': 'normal', 'weight_kg': 14, 'reps': 10, 'rpe': null, 'superset': null},
        ],
        'updated_at': after,
        'deleted': false,
      },
    };
    // Le serveur : dernière écriture gagne sur updated_at, puis renvoie tout (curseur 0).
    final MockClient client = MockClient((http.Request req) async {
      final Map<String, Object?> body = jsonDecode(req.body) as Map<String, Object?>;
      for (final String key in <String>['exercises', 'workouts']) {
        for (final Object? row in body[key]! as List<Object?>) {
          final Map<String, Object?> r = row! as Map<String, Object?>;
          final String id = r['id']! as String;
          if (((server[id]?['updated_at'] as int?) ?? -1) < (r['updated_at']! as int)) server[id] = r;
        }
      }
      Iterable<Map<String, Object?>> of(bool workouts) => server.values.where((Map<String, Object?> r) => r.containsKey('start_ts') == workouts);
      return http.Response.bytes(
        utf8.encode(jsonEncode(<String, Object?>{'cursor': 1, 'exercises': of(false).toList(), 'routines': <Object>[], 'workouts': of(true).toList()})),
        200,
      );
    });

    await importStrongCsv(b, csv);
    await SyncService(db: b, client: client, baseUrl: 'https://x.dev', token: 't').sync();

    expect(server['w-hiver']!['name'], 'Push corrigée');
    expect(server['custom-1']!['deleted'], isTrue);
    expect(server['w-ete']?['name'], 'Jambes', reason: 'séance restaurée absente du serveur : envoyée');
    final Workout hiver = await (b.select(b.workouts)..where(($WorkoutsTable t) => t.id.equals('w-hiver'))).getSingle();
    expect(hiver.name, 'Push corrigée');
    final Exercise custom = await (b.select(b.exercises)..where(($ExercisesTable t) => t.id.equals('custom-1'))).getSingle();
    expect(custom.deleted, isTrue);
  });

  test('exportDate : relu par l\'import au même instant', () {
    // Les deux derniers : 02:30 heure de Paris, avant puis après le passage à l'heure d'hiver (heure locale ambiguë).
    for (final int ts in <int>[0, 1705339800, 1720022400, 1729989000, 1729992600]) {
      expect(parseStrongDate(exportDate(ts))!.millisecondsSinceEpoch ~/ 1000, ts);
    }
  });
}
