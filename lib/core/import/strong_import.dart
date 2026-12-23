// lib/core/import/strong_import.dart
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../db/database.dart';
import '../db/muscles.dart';
import '../db/repository.dart';
import '../utils/csv.dart';

class StrongImportReport {
  const StrongImportReport({
    required this.workouts,
    required this.skippedWorkouts,
    required this.sets,
    required this.createdExercises,
    required this.ignoredLines,
  });

  final int workouts;
  final int skippedWorkouts;
  final int sets;
  final List<Exercise> createdExercises;

  /// Lignes écartées (date illisible ou exercice vide), numérotées comme dans un tableur : l'en-tête est la ligne 1.
  final List<int> ignoredLines;

  int get newExercises => createdExercises.length;
  int get ignoredRows => ignoredLines.length;
}

class StrongImportException implements Exception {
  const StrongImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Colonnes reconnues, par nom d'en-tête normalisé (minuscules, sans unité entre parenthèses).
class _Columns {
  _Columns(List<String> header) {
    for (int i = 0; i < header.length; i++) {
      final String raw = header[i].trim().toLowerCase();
      final String name = raw.replaceAll(RegExp(r'\s*\(.*\)\s*$'), '').trim();
      switch (name) {
        case 'date':
          date = i;
        case 'workout name':
          workoutName = i;
        case 'duration':
          duration = i;
          durationInSeconds = raw.contains('sec');
        case 'exercise name':
          exercise = i;
        case 'set order':
          setOrder = i;
        case 'weight':
          weight = i;
          weightInLbs = raw.contains('lb');
        case 'reps':
          reps = i;
        case 'rpe':
          rpe = i;
        case 'workout notes':
          workoutNotes = i;
        case 'weight unit':
          weightUnit = i;
        // Colonnes ajoutées par l'export Muscu (absentes chez Strong).
        case 'workout id':
          workoutId = i;
        case 'exercise id':
          exerciseId = i;
        case 'muscle':
          muscle = i;
        case 'equipment':
          equipment = i;
        case 'superset':
          superset = i;
      }
    }
  }

  int? date;
  int? workoutName;
  int? duration;
  bool durationInSeconds = false;
  int? exercise;
  int? setOrder;
  int? weight;
  bool weightInLbs = false;
  int? weightUnit;
  int? reps;
  int? rpe;
  int? workoutNotes;
  int? workoutId;
  int? exerciseId;
  int? muscle;
  int? equipment;
  int? superset;
}

String _cell(List<String> row, int? i) => (i == null || i >= row.length) ? '' : row[i].trim();

double? _num(String s) {
  if (s.isEmpty) return null;
  return double.tryParse(s.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.\-]'), ''));
}

/// « 1h 5m », « 45m », « 1h », « 3600 » (secondes) ou « 01:05:00 ».
int? parseStrongDuration(String s, {bool seconds = false}) {
  final String t = s.trim().toLowerCase();
  if (t.isEmpty) return null;
  final int? plain = int.tryParse(t);
  if (plain != null) return seconds ? plain : plain * 60;
  final RegExpMatch? hms = RegExp(r'^(\d+):(\d{1,2})(?::(\d{1,2}))?$').firstMatch(t);
  if (hms != null) {
    final int a = int.parse(hms.group(1)!);
    final int b = int.parse(hms.group(2)!);
    final String? c = hms.group(3);
    return c == null ? a * 3600 + b * 60 : a * 3600 + b * 60 + int.parse(c);
  }
  int total = 0;
  bool any = false;
  for (final RegExpMatch m in RegExp(r'(\d+)\s*(h|min|m|s)').allMatches(t)) {
    any = true;
    final int v = int.parse(m.group(1)!);
    total += switch (m.group(2)) { 'h' => v * 3600, 's' => v, _ => v * 60 };
  }
  return any ? total : null;
}

/// « 2024-01-15 18:30:00 » (heure locale) ou ISO 8601.
DateTime? parseStrongDate(String s) => DateTime.tryParse(s.trim().replaceFirst(' ', 'T'));

String _hash(String s, int len) => sha1.convert(utf8.encode(s)).toString().substring(0, len);

/// Identifiant repris d'un export Muscu, au format accepté par la synchro ; sinon null.
String? _id(String s) => RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(s) ? s : null;

/// Importe un export CSV de Strong ou de Muscu. Idempotent : une séance déjà présente (même identifiant, ou même date + nom pour Strong)
/// est ignorée.
Future<StrongImportReport> importStrongCsv(AppDatabase db, String content) async {
  final String delimiter = guessDelimiter(content);
  final List<List<String>> rows = parseCsv(content, delimiter: delimiter);
  if (rows.isEmpty) throw const StrongImportException('Fichier vide');
  final _Columns c = _Columns(rows.first);
  if (c.date == null || c.exercise == null) {
    throw const StrongImportException('En-têtes « Date » et « Exercise Name » introuvables : est-ce bien un export Strong ?');
  }

  final List<Exercise> known = await db.select(db.exercises).get();
  // Par identifiant, exercices supprimés compris (l'historique y renvoie) ; par nom, seulement les exercices visibles.
  final Map<String, Exercise> byId = <String, Exercise>{for (final Exercise e in known) e.id: e};
  final Map<String, Exercise> byName = <String, Exercise>{for (final Exercise e in known) if (!e.deleted) e.name.toLowerCase(): e};

  // Regroupe les lignes par séance (identifiant exporté, sinon date + nom), en gardant l'ordre du fichier.
  final Map<String, List<List<String>>> groups = <String, List<List<String>>>{};
  final List<int> ignored = <int>[];
  for (int i = 1; i < rows.length; i++) {
    final List<String> row = rows[i];
    final String exName = _cell(row, c.exercise);
    // Les minuteurs de repos de Strong ne sont pas des séries : écartés sans être signalés.
    if (_cell(row, c.setOrder).toLowerCase().contains('rest')) continue;
    if (exName.isEmpty || parseStrongDate(_cell(row, c.date)) == null) {
      ignored.add(i + 1);
      continue;
    }
    final String wid = _id(_cell(row, c.workoutId)) ?? 'strong-${_hash('${_cell(row, c.date)}|${_cell(row, c.workoutName)}', 24)}';
    groups.putIfAbsent(wid, () => <List<String>>[]).add(row);
  }

  int workouts = 0;
  int skipped = 0;
  int sets = 0;
  final List<Exercise> created = <Exercise>[];
  final int stamp = nowMs();

  await db.transaction(() async {
    for (final MapEntry<String, List<List<String>>> g in groups.entries) {
      final String wid = g.key;
      final Workout? existing = await (db.select(db.workouts)..where(($WorkoutsTable t) => t.id.equals(wid))).getSingleOrNull();
      if (existing != null) {
        skipped++;
        continue;
      }
      final List<String> first = g.value.first;
      final DateTime start = parseStrongDate(_cell(first, c.date))!;
      final int startTs = start.millisecondsSinceEpoch ~/ 1000;
      final int? dur = parseStrongDuration(_cell(first, c.duration), seconds: c.durationInSeconds);
      final int endTs = startTs + (dur ?? 3600);
      // Restaurée d'un export Muscu : datée de sa fin, pour que toute version plus récente du serveur l'emporte (la synchro
      // garde la dernière écriture) ; reste à pousser si le serveur ne l'a pas.
      final bool restored = _id(_cell(first, c.workoutId)) != null;
      await db.into(db.workouts).insert(WorkoutsCompanion.insert(
            id: wid,
            name: _cell(first, c.workoutName).isEmpty ? 'Séance' : _cell(first, c.workoutName),
            startTs: startTs,
            endTs: Value<int?>(endTs),
            notes: Value<String>(_cell(first, c.workoutNotes)),
            updatedAt: restored ? endTs * 1000 : stamp,
          ));
      workouts++;

      int exOrder = -1;
      int setOrder = 0;
      String? prev;
      for (final List<String> row in g.value) {
        final String exName = _cell(row, c.exercise);
        final String? exId = _id(_cell(row, c.exerciseId));
        final String newExId = exId ?? 'strong-ex-${_hash(exName.toLowerCase(), 20)}';
        // Exercice déjà importé puis renommé (ou supprimé) : retrouvé par son identifiant, gardé tel quel.
        Exercise? ex = byId[exId] ?? byName[exName.toLowerCase()] ?? byId[newExId];
        if (ex == null) {
          final String muscle = _cell(row, c.muscle);
          final String equipment = _cell(row, c.equipment);
          ex = Exercise(
            id: newExId,
            name: exName.length > 100 ? exName.substring(0, 100) : exName,
            muscle: kMuscles.contains(muscle) ? muscle : guessMuscle(exName),
            equipment: kEquipments.contains(equipment) ? equipment : guessEquipment(exName),
            notes: '',
            // Restauré d'un export Muscu (sans les notes) : daté comme les exercices de base, la version du serveur l'emporte.
            updatedAt: exId == null ? stamp : 1,
            deleted: false,
            dirty: true,
          );
          await db.into(db.exercises).insertOnConflictUpdate(ex);
          byName[exName.toLowerCase()] = ex;
          byId[ex.id] = ex;
          created.add(ex);
        }
        if (ex.id != prev) {
          exOrder++;
          setOrder = 0;
          prev = ex.id;
        }
        final String order = _cell(row, c.setOrder).toUpperCase();
        final String kind = switch (order) { 'W' => 'warmup', 'D' => 'drop', 'F' => 'failure', _ => 'normal' };
        final bool lbs = c.weightInLbs || _cell(row, c.weightUnit).toLowerCase().startsWith('lb');
        final double? rawW = _num(_cell(row, c.weight));
        final double? weight = rawW == null ? null : (lbs ? (rawW * 0.45359237 * 10).roundToDouble() / 10 : rawW);
        final int? reps = _num(_cell(row, c.reps))?.round();
        final double? rpe = _num(_cell(row, c.rpe));
        await db.into(db.workoutSets).insert(WorkoutSetsCompanion.insert(
              id: newId(),
              workoutId: wid,
              exerciseId: ex.id,
              exerciseOrder: exOrder,
              setOrder: setOrder++,
              kind: Value<String>(kind),
              weightKg: Value<double?>(weight == 0 && (reps ?? 0) == 0 ? null : weight),
              reps: Value<int?>(reps == 0 && (weight ?? 0) == 0 ? null : reps),
              rpe: Value<double?>(rpe != null && rpe >= 1 && rpe <= 10 ? rpe : null),
              superset: Value<int?>(int.tryParse(_cell(row, c.superset))),
              done: const Value<bool>(true),
            ));
        sets++;
      }
    }
  });
  return StrongImportReport(workouts: workouts, skippedWorkouts: skipped, sets: sets, createdExercises: created, ignoredLines: ignored);
}
