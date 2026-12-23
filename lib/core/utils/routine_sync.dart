// lib/core/utils/routine_sync.dart
import '../db/database.dart';
import '../db/repository.dart';
import 'superset.dart';

/// Structure de routine tirée d'une séance : exercices dans l'ordre, nombre de séries validées
/// (échauffements compris, comme au démarrage depuis une routine), supersets normalisés.
List<RoutineItem> routineFromWorkout(List<WorkoutExerciseBlock> blocks) {
  final List<WorkoutExerciseBlock> kept = blocks.where((WorkoutExerciseBlock b) => b.sets.any((WorkoutSet s) => s.done)).toList();
  final List<int?> groups = normalizeSupersets(<int?>[for (final WorkoutExerciseBlock b in kept) b.superset]);
  return <RoutineItem>[
    for (final (int i, WorkoutExerciseBlock b) in kept.indexed)
      RoutineItem(exerciseId: b.exercise.id, sets: b.sets.where((WorkoutSet s) => s.done).length.clamp(1, 20), superset: groups[i]),
  ];
}

/// Vrai si les deux structures diffèrent (exercice, ordre, séries ou liens de superset).
bool routineChanged(List<RoutineItem> before, List<RoutineItem> after) {
  if (before.length != after.length) return true;
  final List<bool> a = supersetLinks(<int?>[for (final RoutineItem i in before) i.superset]);
  final List<bool> b = supersetLinks(<int?>[for (final RoutineItem i in after) i.superset]);
  for (int k = 0; k < before.length; k++) {
    if (before[k].exerciseId != after[k].exerciseId || before[k].sets != after[k].sets || a[k] != b[k]) return true;
  }
  return false;
}
