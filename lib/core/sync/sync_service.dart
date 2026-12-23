// lib/core/sync/sync_service.dart
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;

import '../db/database.dart';
import '../db/repository.dart';

/// Bornes du serveur (zod) : une seule ligne hors bornes ferait rejeter tout le lot (400), donc on borne ici.
const int _kMaxName = 100;
const int _kMaxNotes = 2000;
const int _kMaxSets = 300;
const int _kMaxRoutineItems = 40;
const int _kWorkoutsPerRequest = 150;
const int _kExercisesPerRequest = 1000;
const int _kRoutinesPerRequest = 400;
const String _kCursorKey = 'sync.cursor';
final RegExp _kIdRe = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

class SyncException implements Exception {
  const SyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SyncResult {
  const SyncResult({required this.pushed, required this.pulled});

  final int pushed;
  final int pulled;
}

String _clip(String s, int max, {String fallback = ''}) {
  final String t = s.trim();
  if (t.isEmpty) return fallback;
  return t.length <= max ? t : t.substring(0, max);
}

double? _clampNum(double? v, double min, double max) => v?.clamp(min, max).toDouble();

class SyncService {
  SyncService({required this.db, required this.client, required this.baseUrl, required this.token});

  final AppDatabase db;
  final http.Client client;
  final String baseUrl;
  final String token;

  Uri _uri(String path) => Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}$path');

  Map<String, String> get _headers => <String, String>{'Authorization': 'Bearer $token', 'Content-Type': 'application/json'};

  Future<void> ping() async {
    final http.Response r = await client.get(_uri('/api/v1/ping'), headers: _headers).timeout(const Duration(seconds: 15));
    if (r.statusCode == 401) throw const SyncException('Jeton refusé (401)');
    if (r.statusCode != 200) throw SyncException('Serveur : HTTP ${r.statusCode}');
  }

  /// Séries santé des [days] derniers jours, JSON brut (mis en cache tel quel).
  Future<String> fetchHealthRaw({int days = 182}) async {
    final http.Response r = await client.get(_uri('/api/v1/health?days=$days'), headers: _headers).timeout(const Duration(seconds: 20));
    if (r.statusCode == 401) throw const SyncException('Jeton refusé (401)');
    if (r.statusCode != 200) throw SyncException('Serveur : HTTP ${r.statusCode}');
    return utf8.decode(r.bodyBytes);
  }

  Future<int> pendingCount() async {
    final QueryRow row = await db.customSelect(
      '''SELECT (SELECT COUNT(*) FROM exercises WHERE dirty = 1)
              + (SELECT COUNT(*) FROM routines WHERE dirty = 1)
              + (SELECT COUNT(*) FROM workouts WHERE dirty = 1 AND end_ts IS NOT NULL) AS n''',
    ).getSingle();
    return row.read<int>('n');
  }

  /// Pousse tout ce qui est « dirty » par paquets, puis tire les changements du serveur. Rejouable sans risque.
  Future<SyncResult> sync() async {
    final List<Exercise> exercises = await (db.select(db.exercises)..where(($ExercisesTable t) => t.dirty.equals(true))).get();
    final List<Routine> routines = await (db.select(db.routines)..where(($RoutinesTable t) => t.dirty.equals(true))).get();
    // Séance en cours (endTs null) jamais poussée : seule la séance terminée fait foi.
    final List<Workout> workouts =
        await (db.select(db.workouts)..where(($WorkoutsTable t) => t.dirty.equals(true) & t.endTs.isNotNull())).get();

    int pushed = 0;
    int pulled = 0;
    int ei = 0;
    int ri = 0;
    int wi = 0;
    bool first = true;
    while (first || ei < exercises.length || ri < routines.length || wi < workouts.length) {
      first = false;
      final List<Exercise> ex = exercises.sublist(ei, (ei + _kExercisesPerRequest).clamp(0, exercises.length));
      final List<Routine> ro = routines.sublist(ri, (ri + _kRoutinesPerRequest).clamp(0, routines.length));
      final List<Workout> wo = workouts.sublist(wi, (wi + _kWorkoutsPerRequest).clamp(0, workouts.length));
      ei += ex.length;
      ri += ro.length;
      wi += wo.length;
      final (int p, int q) = await _round(ex, ro, wo);
      pushed += p;
      pulled += q;
    }
    return SyncResult(pushed: pushed, pulled: pulled);
  }

  Future<(int, int)> _round(List<Exercise> ex, List<Routine> ro, List<Workout> wo) async {
    final int since = int.tryParse(await db.getMeta(_kCursorKey) ?? '') ?? 0;
    final List<Map<String, Object?>> workoutsJson = <Map<String, Object?>>[];
    for (final Workout w in wo) {
      if (!_kIdRe.hasMatch(w.id)) continue;
      workoutsJson.add(await _workoutJson(w));
    }
    final Map<String, Object?> body = <String, Object?>{
      'since': since,
      'exercises': <Map<String, Object?>>[
        for (final Exercise e in ex)
          if (_kIdRe.hasMatch(e.id))
            <String, Object?>{
              'id': e.id,
              'name': _clip(e.name, _kMaxName, fallback: 'Exercice'),
              'muscle': _clip(e.muscle, 30, fallback: 'autre'),
              'equipment': _clip(e.equipment, 30, fallback: 'autre'),
              'notes': e.notes.length > 500 ? e.notes.substring(0, 500) : e.notes,
              'updated_at': e.updatedAt,
              'deleted': e.deleted,
            },
      ],
      'routines': <Map<String, Object?>>[
        for (final Routine r in ro)
          if (_kIdRe.hasMatch(r.id))
            <String, Object?>{
              'id': r.id,
              'name': _clip(r.name, _kMaxName, fallback: 'Routine'),
              'items': <Map<String, Object>>[
                for (final RoutineItem i in RoutineItem.listFromJson(r.itemsJson).where((RoutineItem i) => _kIdRe.hasMatch(i.exerciseId)).take(_kMaxRoutineItems))
                  <String, Object>{'exercise_id': i.exerciseId, 'sets': i.sets.clamp(1, 20), if (i.superset != null && i.superset! >= 0 && i.superset! <= 99) 'superset': i.superset!},
              ],
              'updated_at': r.updatedAt,
              'deleted': r.deleted,
            },
      ],
      'workouts': workoutsJson,
    };

    final http.Response res = await client
        .post(_uri('/api/v1/sync'), headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 60));
    if (res.statusCode == 401) throw const SyncException('Jeton refusé (401)');
    if (res.statusCode != 200) {
      final String extract = res.body.length > 200 ? res.body.substring(0, 200) : res.body;
      throw SyncException('Serveur : HTTP ${res.statusCode} $extract');
    }
    final Object? decoded = jsonDecode(utf8.decode(res.bodyBytes));
    if (decoded is! Map<String, Object?>) throw const SyncException('Réponse illisible');

    int pulled = 0;
    await db.transaction(() async {
      // dirty effacé seulement si la ligne n'a pas bougé pendant la requête.
      for (final Exercise e in ex) {
        await (db.update(db.exercises)..where(($ExercisesTable t) => t.id.equals(e.id) & t.updatedAt.equals(e.updatedAt)))
            .write(const ExercisesCompanion(dirty: Value<bool>(false)));
      }
      for (final Routine r in ro) {
        await (db.update(db.routines)..where(($RoutinesTable t) => t.id.equals(r.id) & t.updatedAt.equals(r.updatedAt)))
            .write(const RoutinesCompanion(dirty: Value<bool>(false)));
      }
      for (final Workout w in wo) {
        await (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(w.id) & t.updatedAt.equals(w.updatedAt)))
            .write(const WorkoutsCompanion(dirty: Value<bool>(false)));
      }
      pulled += await _applyExercises(_list(decoded['exercises']));
      pulled += await _applyRoutines(_list(decoded['routines']));
      pulled += await _applyWorkouts(_list(decoded['workouts']));
      final Object? cursor = decoded['cursor'];
      if (cursor is num) await db.setMeta(_kCursorKey, cursor.toInt().toString());
    });
    return (ex.length + ro.length + wo.length, pulled);
  }

  Future<Map<String, Object?>> _workoutJson(Workout w) async {
    final List<WorkoutSet> sets = await (db.select(db.workoutSets)
          ..where(($WorkoutSetsTable t) => t.workoutId.equals(w.id) & t.done.equals(true))
          ..orderBy(<OrderClauseGenerator<$WorkoutSetsTable>>[
            ($WorkoutSetsTable t) => OrderingTerm.asc(t.exerciseOrder),
            ($WorkoutSetsTable t) => OrderingTerm.asc(t.setOrder),
          ]))
        .get();
    final int start = w.startTs;
    final int? end = w.endTs == null ? null : (w.endTs! < start ? start : w.endTs);
    return <String, Object?>{
      'id': w.id,
      'name': _clip(w.name, _kMaxName),
      'start_ts': start,
      'end_ts': end,
      'notes': w.notes.length <= _kMaxNotes ? w.notes : w.notes.substring(0, _kMaxNotes),
      'sets': <Map<String, Object?>>[
        for (final WorkoutSet s in sets.where((WorkoutSet s) => _kIdRe.hasMatch(s.exerciseId)).take(_kMaxSets))
          <String, Object?>{
            'exercise_id': s.exerciseId,
            'kind': const <String>{'normal', 'warmup', 'drop', 'failure'}.contains(s.kind) ? s.kind : 'normal',
            'weight_kg': _clampNum(s.weightKg, 0, 1000),
            'reps': s.reps?.clamp(0, 1000),
            'rpe': (s.rpe != null && s.rpe! >= 1 && s.rpe! <= 10) ? s.rpe : null,
            'superset': (s.superset != null && s.superset! >= 0 && s.superset! <= 99) ? s.superset : null,
          },
      ],
      'updated_at': w.updatedAt,
      'deleted': w.deleted,
    };
  }

  static List<Map<String, Object?>> _list(Object? v) =>
      v is List<Object?> ? <Map<String, Object?>>[for (final Object? e in v) if (e is Map<String, Object?>) e] : <Map<String, Object?>>[];

  static int _int(Object? v) => v is num ? v.toInt() : 0;

  static double? _dbl(Object? v) => v is num ? v.toDouble() : null;

  Future<int> _applyExercises(List<Map<String, Object?>> rows) async {
    int n = 0;
    for (final Map<String, Object?> r in rows) {
      final String id = r['id'] as String? ?? '';
      if (id.isEmpty) continue;
      final Exercise? local = await (db.select(db.exercises)..where(($ExercisesTable t) => t.id.equals(id))).getSingleOrNull();
      final int ts = _int(r['updated_at']);
      if (local != null && local.updatedAt >= ts) continue;
      await db.into(db.exercises).insertOnConflictUpdate(ExercisesCompanion.insert(
            id: id,
            name: r['name'] as String? ?? 'Exercice',
            muscle: Value<String>(r['muscle'] as String? ?? 'autre'),
            equipment: Value<String>(r['equipment'] as String? ?? 'autre'),
            notes: Value<String>(r['notes'] as String? ?? ''),
            updatedAt: ts,
            deleted: Value<bool>(r['deleted'] == true),
            dirty: const Value<bool>(false),
          ));
      n++;
    }
    return n;
  }

  Future<int> _applyRoutines(List<Map<String, Object?>> rows) async {
    int n = 0;
    for (final Map<String, Object?> r in rows) {
      final String id = r['id'] as String? ?? '';
      if (id.isEmpty) continue;
      final Routine? local = await (db.select(db.routines)..where(($RoutinesTable t) => t.id.equals(id))).getSingleOrNull();
      final int ts = _int(r['updated_at']);
      if (local != null && local.updatedAt >= ts) continue;
      final List<RoutineItem> items = <RoutineItem>[
        for (final Map<String, Object?> i in _list(r['items']))
          if (i['exercise_id'] is String)
            RoutineItem(
              exerciseId: i['exercise_id']! as String,
              sets: _int(i['sets']).clamp(1, 20),
              superset: i['superset'] is num ? _int(i['superset']) : null,
            ),
      ];
      await db.into(db.routines).insertOnConflictUpdate(RoutinesCompanion.insert(
            id: id,
            name: r['name'] as String? ?? 'Routine',
            itemsJson: RoutineItem.listToJson(items),
            updatedAt: ts,
            deleted: Value<bool>(r['deleted'] == true),
            dirty: const Value<bool>(false),
          ));
      n++;
    }
    return n;
  }

  Future<int> _applyWorkouts(List<Map<String, Object?>> rows) async {
    int n = 0;
    for (final Map<String, Object?> r in rows) {
      final String id = r['id'] as String? ?? '';
      if (id.isEmpty) continue;
      final Workout? local = await (db.select(db.workouts)..where(($WorkoutsTable t) => t.id.equals(id))).getSingleOrNull();
      final int ts = _int(r['updated_at']);
      if (local != null && local.updatedAt >= ts) continue;
      final bool deleted = r['deleted'] == true;
      await db.into(db.workouts).insertOnConflictUpdate(WorkoutsCompanion.insert(
            id: id,
            name: r['name'] as String? ?? '',
            startTs: _int(r['start_ts']),
            endTs: Value<int?>(r['end_ts'] is num ? _int(r['end_ts']) : null),
            notes: Value<String>(r['notes'] as String? ?? ''),
            updatedAt: ts,
            deleted: Value<bool>(deleted),
            dirty: const Value<bool>(false),
          ));
      await (db.delete(db.workoutSets)..where(($WorkoutSetsTable t) => t.workoutId.equals(id))).go();
      if (!deleted) {
        // Le serveur stocke une liste plate : on reconstruit l'ordre des exercices depuis les suites d'exercise_id.
        int exOrder = -1;
        int setOrder = 0;
        String? prev;
        for (final Map<String, Object?> s in _list(r['sets'])) {
          final String exId = s['exercise_id'] as String? ?? '';
          if (exId != prev) {
            exOrder++;
            setOrder = 0;
            prev = exId;
          }
          await db.into(db.workoutSets).insert(WorkoutSetsCompanion.insert(
                id: newId(),
                workoutId: id,
                exerciseId: exId,
                exerciseOrder: exOrder,
                setOrder: setOrder++,
                kind: Value<String>(s['kind'] as String? ?? 'normal'),
                weightKg: Value<double?>(_dbl(s['weight_kg'])),
                reps: Value<int?>(s['reps'] is num ? _int(s['reps']) : null),
                rpe: Value<double?>(_dbl(s['rpe'])),
                superset: Value<int?>(s['superset'] is num ? _int(s['superset']) : null),
                done: const Value<bool>(true),
              ));
        }
      }
      n++;
    }
    return n;
  }
}
