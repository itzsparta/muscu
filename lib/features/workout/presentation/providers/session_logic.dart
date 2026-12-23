// lib/features/workout/presentation/providers/session_logic.dart
import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/utils/one_rm.dart';

/// Séries non cochées mais remplies (reps saisies) : sans doute faites, coche oubliée.
List<WorkoutSet> filledPendingSets(List<WorkoutExerciseBlock> blocks) => <WorkoutSet>[
  for (final WorkoutExerciseBlock b in blocks)
    for (final WorkoutSet s in b.sets)
      if (!s.done && (s.reps ?? 0) > 0) s,
];

/// Prochaine série à faire : (index du bloc, index de la série), ou null si tout est coché.
/// Dans un superset, on alterne : l'exercice du groupe qui a le moins de séries cochées passe d'abord.
(int, int)? nextPendingSet(List<WorkoutExerciseBlock> blocks, List<bool> linkedToNext) {
  final int first = blocks.indexWhere((WorkoutExerciseBlock b) => b.sets.any((WorkoutSet s) => !s.done));
  if (first < 0) return null;
  int start = first;
  while (start > 0 && linkedToNext[start - 1]) {
    start--;
  }
  int end = first;
  while (end < linkedToNext.length && linkedToNext[end]) {
    end++;
  }
  int? best;
  int bestDone = 0;
  for (int i = start; i <= end; i++) {
    if (!blocks[i].sets.any((WorkoutSet s) => !s.done)) continue;
    final int done = blocks[i].sets.where((WorkoutSet s) => s.done).length;
    if (best == null || done < bestDone) {
      best = i;
      bestDone = done;
    }
  }
  return (best!, blocks[best].sets.indexWhere((WorkoutSet s) => !s.done));
}

bool _isWork(WorkoutSet s) => s.kind != 'warmup' && s.kind != 'drop';

/// Valeurs proposées (grisées, reprises en cochant) pour la série [i] de [sets] : celles de la séance précédente, la charge
/// décalée de l'écart pris aujourd'hui sur la dernière série de travail validée au-dessus (série 1 montée de 2,5 kg : les
/// suivantes aussi, une pyramide est décalée d'autant). Sans série précédente à ce rang : la dernière série de travail du jour.
({double? kg, int? reps}) suggestedSet(List<WorkoutSet> sets, int i, List<WorkoutSet> previous) {
  final WorkoutSet? p = i < previous.length ? previous[i] : null;
  final int j = i == 0 ? -1 : sets.lastIndexWhere((WorkoutSet s) => s.done && _isWork(s) && s.weightKg != null, i - 1);
  if (j < 0) return (kg: p?.weightKg, reps: p?.reps);
  final WorkoutSet t = sets[j];
  if (p == null) return (kg: t.weightKg, reps: t.reps);
  // Échauffements et dégressives gardent leur charge : la montée du jour ne vaut que pour les séries de travail.
  if (!_isWork(p) || !_isWork(sets[i])) return (kg: p.weightKg, reps: p.reps);
  if (p.weightKg == null) return (kg: t.weightKg, reps: p.reps);
  final WorkoutSet? base = j < previous.length ? previous[j] : null;
  if (base == null || !_isWork(base) || base.weightKg == null) return (kg: p.weightKg, reps: p.reps);
  final double kg = ((p.weightKg! + t.weightKg! - base.weightKg!) * 100).round() / 100;
  if (kg <= 0) return (kg: p.weightKg, reps: p.reps);
  // Charge montée : les reps de la dernière fois, faites plus léger, gonfleraient une série cochée sans saisie.
  final int? reps = kg > p.weightKg! && p.reps != null && t.reps != null && t.reps! < p.reps! ? t.reps : p.reps;
  return (kg: kg, reps: reps);
}

/// Vrai si valider une série de l'exercice [i] lance le repos : faux seulement si un exercice suivant du même superset a
/// encore une série à faire (on enchaîne). Superset inégal (4 séries contre 3) : la série en trop repose comme une série seule.
bool restsAfter(List<WorkoutExerciseBlock> blocks, List<bool> linkedToNext, int i) {
  for (int j = i; j < linkedToNext.length && linkedToNext[j]; j++) {
    if (blocks[j + 1].sets.any((WorkoutSet s) => !s.done)) return false;
  }
  return true;
}

/// « Ensuite : Squat · 100 kg × 5 » : valeurs saisies, sinon celles proposées (séance précédente, charge du jour).
String nextSetLabel(WorkoutExerciseBlock block, int setIndex, List<WorkoutSet> previous) {
  final WorkoutSet s = block.sets[setIndex];
  final ({double? kg, int? reps}) h = suggestedSet(block.sets, setIndex, previous);
  final double? kg = s.weightKg ?? h.kg;
  final int? reps = s.reps ?? h.reps;
  final String load = switch ((kg, reps)) {
    (null, null) => 'série ${setIndex + 1}',
    (final double k, null) => '${formatKg(k)} kg',
    (null, final int r) => '$r reps',
    (final double k, final int r) => '${formatKg(k)} kg × $r',
  };
  return 'Ensuite : ${block.exercise.name} · $load';
}
