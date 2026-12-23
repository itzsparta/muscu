// lib/core/utils/warmup.dart
import '../db/database.dart';

// Séries de montée en charge : en tête d'exercice, une série « normale » nettement plus facile qu'une série
// suivante est un échauffement : reps doublées à charge égale ou plus, charge ≥ +10 % avec plus de reps, ou
// charge ≥ +25 % à reps égales ou plus. Un écart de 10 à 25 % à reps égales (60 × 10 puis 70 × 10, pyramide
// 60/65/70 × 10) reste une série de travail, comme toute série refaite à l'identique (séries droites).
// On s'arrête à la première série de travail : ce qui suit (dégressives, séries de fatigue) n'est jamais touché.

/// Écart de charge qui distingue une montée d'une série de travail.
const double kRampWeightRatio = 1.1;

/// Écart de charge qui suffit seul, à reps égales, à faire d'une série une montée (ex. 50 × 10 avant 100 × 10).
const double kRampBigWeightRatio = 1.25;

/// Écart de répétitions qui distingue une série d'approche (ex. 59 × 2 avant 59 × 12).
const int kRampRepsRatio = 2;

bool _usable(WorkoutSet s) => s.weightKg != null && s.weightKg! > 0 && (s.reps ?? 0) > 0;

bool _muchEasier(WorkoutSet s, WorkoutSet t) {
  if (!_usable(t) || t.kind == 'warmup' || t.kind == 'drop') return false;
  final double w = s.weightKg!, tw = t.weightKg!;
  final int r = s.reps!, tr = t.reps!;
  if (tw < w || tr < r) return false;
  return tr >= r * kRampRepsRatio || (tw >= w * kRampWeightRatio && tr > r) || tw >= w * kRampBigWeightRatio;
}

/// Identifiants des séries de montée à passer en échauffement, pour les séries d'un même exercice dans l'ordre.
Set<String> rampUpSetIds(List<WorkoutSet> exerciseSets) {
  final Set<String> ids = <String>{};
  for (int i = 0; i < exerciseSets.length; i++) {
    final WorkoutSet s = exerciseSets[i];
    if (s.kind == 'warmup') continue;
    if (s.kind != 'normal' || !_usable(s)) break;
    final Iterable<WorkoutSet> after = exerciseSets.skip(i + 1);
    if (after.any((WorkoutSet t) => t.kind == 'normal' && t.weightKg == s.weightKg && t.reps == s.reps)) break;
    if (!after.any((WorkoutSet t) => _muchEasier(s, t))) break;
    ids.add(s.id);
  }
  return ids;
}
