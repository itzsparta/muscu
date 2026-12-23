// lib/features/stats/presentation/providers/strength_rows.dart
import 'package:drift/drift.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/db/database.dart';
import '../../../../core/providers.dart';
import '../../../../core/utils/training_stats.dart';

part 'strength_rows.g.dart';

/// Séries validées des séances terminées avec leur exercice, pour la progression de force
/// (détail d'exercice, carte Force de l'onglet Stats). Échauffements et séries dégressives écartés plus loin.
@riverpod
Future<List<StatRow>> strengthRows(Ref ref) async {
  // Recalcule quand l'historique change.
  await ref.watch(historyProvider.future);
  final AppDatabase db = ref.watch(appDatabaseProvider);
  final List<QueryRow> rows = await db.customSelect(
    '''SELECT w.id, w.start_ts, s.exercise_id, s.kind, s.weight_kg, s.reps, s.rpe
       FROM workouts w JOIN workout_sets s ON s.workout_id = w.id
       WHERE w.deleted = 0 AND w.end_ts IS NOT NULL AND s.done = 1
       ORDER BY w.start_ts''',
  ).get();
  return <StatRow>[
    for (final QueryRow r in rows)
      StatRow(
        workoutId: r.read<String>('id'),
        startTs: r.read<int>('start_ts'),
        muscle: '',
        kind: r.read<String>('kind'),
        weightKg: r.readNullable<double>('weight_kg'),
        reps: r.readNullable<int>('reps'),
        exerciseId: r.read<String>('exercise_id'),
        rpe: r.readNullable<double>('rpe'),
      ),
  ];
}
