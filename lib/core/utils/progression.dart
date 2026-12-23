// lib/core/utils/progression.dart
import '../db/database.dart';
import 'one_rm.dart';

// Double progression : on garde la charge et on ajoute des répétitions jusqu'au haut de la fourchette,
// puis on monte la charge. Les répétitions en réserve (RIR, stockées en RPE = 10 − RIR) affinent le conseil.

/// Haut de la fourchette de répétitions : atteint sur toutes les séries, on monte la charge.
const int kTopReps = 12;

/// Réserve à partir de laquelle une série est jugée trop facile.
const int kEasyRir = 3;

int? rirOf(WorkoutSet s) => s.rpe == null ? null : (10 - s.rpe!).round().clamp(0, 10);

double rpeFromRir(int rir) => (10 - rir).toDouble();

class ProgressionHint {
  const ProgressionHint({required this.increase, required this.text});

  /// Vrai : monter la charge. Faux : même charge, une répétition de plus.
  final bool increase;
  final String text;
}

/// Conseil pour la séance du jour à partir des séries de la séance précédente, ou null sans série de travail.
ProgressionHint? progressionHint(List<WorkoutSet> previous) {
  final List<WorkoutSet> work = previous
      .where((WorkoutSet s) => s.kind != 'warmup' && s.kind != 'drop' && s.weightKg != null && s.weightKg! > 0 && (s.reps ?? 0) > 0)
      .toList();
  if (work.isEmpty) return null;
  final double top = work.map((WorkoutSet s) => s.weightKg!).reduce((double a, double b) => a > b ? a : b);
  final List<WorkoutSet> atTop = work.where((WorkoutSet s) => s.weightKg == top).toList();
  final int minReps = atTop.map((WorkoutSet s) => s.reps!).reduce((int a, int b) => a < b ? a : b);
  final int bestReps = atTop.map((WorkoutSet s) => s.reps!).reduce((int a, int b) => a > b ? a : b);
  final String kg = formatKg(top);
  if (minReps >= kTopReps) {
    return ProgressionHint(increase: true, text: 'Monte la charge : $kg kg × $minReps sur toutes les séries');
  }
  final List<int> rirs = atTop.map(rirOf).whereType<int>().toList();
  // Toutes les séries doivent être notées : une série sans réserve saisie ne prouve pas qu'elle était facile.
  if (rirs.isNotEmpty && rirs.length == atTop.length && rirs.every((int r) => r >= kEasyRir)) {
    return ProgressionHint(increase: true, text: 'Monte la charge : $kg kg avec ${rirs.reduce((int a, int b) => a < b ? a : b)}+ rép. en réserve');
  }
  return ProgressionHint(increase: false, text: 'Objectif : $kg kg × ${bestReps + 1 > kTopReps ? kTopReps : bestReps + 1}');
}
