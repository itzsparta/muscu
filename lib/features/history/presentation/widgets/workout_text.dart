// lib/features/history/presentation/widgets/workout_text.dart
import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/one_rm.dart';
import '../../../../core/utils/progression.dart';

/// Séance en texte brut pour le presse-papiers (message, notes). Séries validées seulement, comme l'en-tête.
String workoutAsText(WorkoutDetail d) {
  final Workout w = d.workout;
  final StringBuffer out = StringBuffer()
    ..writeln('${w.name.isEmpty ? 'Séance' : w.name} · ${formatDayTime(w.startTs)}')
    ..writeln(
      '${formatDuration(Duration(seconds: (w.endTs ?? w.startTs) - w.startTs))} · ${d.doneSets} série${d.doneSets > 1 ? 's' : ''} · ${formatVolume(d.volumeKg)}',
    );
  for (final WorkoutExerciseBlock b in d.blocks) {
    final List<WorkoutSet> sets = b.sets.where((WorkoutSet s) => s.done).toList();
    if (sets.isEmpty) continue;
    out
      ..writeln()
      ..writeln(b.exercise.name);
    int n = 0;
    for (final WorkoutSet s in sets) {
      final String label = s.kind == 'normal' ? '${++n}.' : (kKindNames[s.kind] ?? s.kind);
      final String load = (s.weightKg ?? 0) > 0 ? '${formatKg(s.weightKg)} kg × ${s.reps ?? '-'}' : '${s.reps ?? '-'} reps';
      final int? rir = rirOf(s);
      out.writeln('$label $load${rir == null ? '' : ' · RIR $rir'}');
    }
  }
  if (w.notes.isNotEmpty) {
    out
      ..writeln()
      ..writeln(w.notes);
  }
  return out.toString().trimRight();
}
