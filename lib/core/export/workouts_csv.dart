// lib/core/export/workouts_csv.dart
import 'package:drift/drift.dart';
import 'package:intl/intl.dart';

import '../db/database.dart';
import '../utils/csv.dart';

typedef WorkoutsExport = ({String csv, int workouts, int sets});

/// En-têtes au format Strong, relus par l'import. Les colonnes d'identifiants, muscle, équipement et superset rendent la restauration
/// fidèle et sans doublon, même dans la base d'origine ou après une synchro.
const List<String> kExportHeader = <String>[
  'Date',
  'Workout Name',
  'Duration (sec)',
  'Exercise Name',
  'Set Order',
  'Weight (kg)',
  'Reps',
  'RPE',
  'Workout Notes',
  'Workout Id',
  'Exercise Id',
  'Muscle',
  'Equipment',
  'Superset',
];

/// Heure locale lisible avec son décalage (« 2024-01-15 18:30:00+01:00 ») : instant exact, même changé de fuseau ou à l'heure d'hiver.
String exportDate(int startTs) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(startTs * 1000);
  final int m = d.timeZoneOffset.inMinutes;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${DateFormat('yyyy-MM-dd HH:mm:ss').format(d)}${m < 0 ? '-' : '+'}${two(m.abs() ~/ 60)}:${two(m.abs() % 60)}';
}

/// Toutes les séances terminées et leurs séries validées, comme la synchro les envoie. Lecture seule.
Future<WorkoutsExport> exportWorkoutsCsv(AppDatabase db) async {
  final List<Workout> workouts =
      await (db.select(db.workouts)
            ..where(($WorkoutsTable t) => t.deleted.equals(false) & t.endTs.isNotNull())
            ..orderBy(<OrderClauseGenerator<$WorkoutsTable>>[($WorkoutsTable t) => OrderingTerm.asc(t.startTs)]))
          .get();
  // Exercices supprimés compris : leurs séries passées gardent leur nom.
  final Map<String, Exercise> exercises = <String, Exercise>{for (final Exercise e in await db.select(db.exercises).get()) e.id: e};
  final Map<String, List<WorkoutSet>> setsByWorkout = <String, List<WorkoutSet>>{};
  final List<WorkoutSet> allSets =
      await (db.select(db.workoutSets)
            ..where(($WorkoutSetsTable t) => t.done.equals(true))
            ..orderBy(<OrderClauseGenerator<$WorkoutSetsTable>>[
              ($WorkoutSetsTable t) => OrderingTerm.asc(t.exerciseOrder),
              ($WorkoutSetsTable t) => OrderingTerm.asc(t.setOrder),
            ]))
          .get();
  for (final WorkoutSet s in allSets) {
    setsByWorkout.putIfAbsent(s.workoutId, () => <WorkoutSet>[]).add(s);
  }

  final List<List<String>> rows = <List<String>>[kExportHeader];
  int count = 0;
  for (final Workout w in workouts) {
    // shortcut: une séance sans série validée n'a pas de ligne, donc n'est pas exportée ; à revoir si une séance vide doit survivre.
    final List<WorkoutSet> sets = setsByWorkout[w.id] ?? const <WorkoutSet>[];
    if (sets.isEmpty) continue;
    count++;
    final String date = exportDate(w.startTs);
    final String duration = ((w.endTs ?? w.startTs) - w.startTs).clamp(0, 1 << 31).toString();
    for (final WorkoutSet s in sets) {
      final Exercise? ex = exercises[s.exerciseId];
      final String name = ex == null || ex.name.trim().isEmpty ? 'Exercice' : ex.name;
      rows.add(<String>[
        date,
        w.name,
        duration,
        name,
        switch (s.kind) {
          'warmup' => 'W',
          'drop' => 'D',
          'failure' => 'F',
          _ => '${s.setOrder + 1}',
        },
        s.weightKg?.toString() ?? '',
        s.reps?.toString() ?? '',
        s.rpe?.toString() ?? '',
        w.notes,
        w.id,
        s.exerciseId,
        ex?.muscle ?? '',
        ex?.equipment ?? '',
        s.superset?.toString() ?? '',
      ]);
    }
  }
  // BOM : Excel et Sheets lisent alors les accents en UTF-8 ; parseCsv l'ignore.
  return (csv: '\uFEFF${toCsv(rows)}', workouts: count, sets: rows.length - 1);
}
