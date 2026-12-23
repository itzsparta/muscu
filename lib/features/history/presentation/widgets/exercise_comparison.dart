// lib/features/history/presentation/widgets/exercise_comparison.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/one_rm.dart';

typedef TopSet = ({double kg, int reps});

/// Écart avec la séance précédente : meilleure série d'avant, texte et signe de l'écart de meilleure série, volume en %.
typedef ExerciseDelta = ({TopSet before, String top, int topSign, int? volumePct});

/// Meilleure série de travail validée : la plus lourde, puis le plus de reps à cette charge (double progression,
/// comme progressionHint). Poids du corps : charge 0, donc le plus de reps. null sans série de travail.
TopSet? topSet(Iterable<WorkoutSet> sets) {
  TopSet? best;
  for (final WorkoutSet s in sets) {
    if (!s.done || s.kind == 'warmup' || s.kind == 'drop' || (s.reps ?? 0) < 1) continue;
    final double kg = s.weightKg ?? 0;
    if (best == null || kg > best.kg || (kg == best.kg && s.reps! > best.reps)) best = (kg: kg, reps: s.reps!);
  }
  return best;
}

String formatTopSet(TopSet t) => t.kg > 0 ? '${formatKg(t.kg)} kg × ${t.reps}' : '${t.reps} reps';

/// Volume des séries validées hors échauffement, comme WorkoutDetail.volumeKg.
double workVolume(Iterable<WorkoutSet> sets) =>
    sets.where((WorkoutSet s) => s.done && s.kind != 'warmup').fold(0.0, (double v, WorkoutSet s) => v + (s.weightKg ?? 0) * (s.reps ?? 0));

/// Écart avec la séance précédente : meilleure série (« +2,5 kg » si la charge change, sinon « +1 rep ») et volume en %.
/// Les signes (+1, 0, −1) donnent la couleur. null si l'une des deux séances n'a pas de série de travail.
ExerciseDelta? compareExercise(Iterable<WorkoutSet> now, Iterable<WorkoutSet> before) {
  final TopSet? a = topSet(now);
  final TopSet? b = topSet(before);
  if (a == null || b == null) return null;
  final String top;
  final int sign;
  if (a.kg != b.kg) {
    sign = a.kg > b.kg ? 1 : -1;
    top = '${sign > 0 ? '+' : '−'}${formatKg((a.kg - b.kg).abs())} kg';
  } else {
    final int r = a.reps - b.reps;
    sign = r.sign;
    top = r == 0 ? 'égalé' : '${r > 0 ? '+' : '−'}${r.abs()} rep${r.abs() > 1 ? 's' : ''}';
  }
  final double vb = workVolume(before);
  return (before: b, top: top, topSign: sign, volumePct: vb > 0 ? ((workVolume(now) - vb) / vb * 100).round() : null);
}

/// « Dernière fois (12 déc.) : 100 kg × 12 · +1 rep · volume +8 % » : écart avec la dernière séance terminée
/// avant celle-ci où l'exercice a été fait (même séance de référence que la colonne « précédente » de la saisie).
class ExerciseComparisonLine extends ConsumerWidget {
  const ExerciseComparisonLine({super.key, required this.workout, required this.exerciseId, required this.sets});

  final Workout workout;
  final String exerciseId;

  /// Séries de l'exercice dans [workout], tous blocs confondus.
  final List<WorkoutSet> sets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<ExerciseSessionStat> stats = ref.watch(exerciseStatsProvider(exerciseId)).value ?? <ExerciseSessionStat>[];
    final ExerciseSessionStat? prev = stats.where((ExerciseSessionStat s) => s.startTs < workout.startTs && s.workoutId != workout.id).lastOrNull;
    final WorkoutDetail? pd = prev == null ? null : ref.watch(workoutDetailProvider(prev.workoutId)).value;
    if (prev == null || pd == null) return const SizedBox.shrink();
    final ExerciseDelta? c = compareExercise(sets, <WorkoutSet>[
      for (final WorkoutExerciseBlock b in pd.blocks)
        if (b.exercise.id == exerciseId) ...b.sets,
    ]);
    if (c == null) return const SizedBox.shrink();
    final ColorScheme scheme = Theme.of(context).colorScheme;
    Color tone(int sign) => sign > 0 ? kDoneColor : (sign < 0 ? scheme.error : scheme.onSurfaceVariant);
    final int? v = c.volumePct;
    // Espaces insécables : « 102,5 kg × 12 » ou « +0 % » ne se coupent pas en fin de ligne.
    String nb(String s) => s.replaceAll(' ', '\u00a0');
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text.rich(
        TextSpan(
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          children: <InlineSpan>[
            TextSpan(
              text:
                  'Dernière fois (${nb(DateFormat('d MMM', 'fr_FR').format(DateTime.fromMillisecondsSinceEpoch(prev.startTs * 1000)))})\u00a0: ${nb(formatTopSet(c.before))} · ',
            ),
            TextSpan(
              text: nb(c.top),
              style: TextStyle(color: tone(c.topSign), fontWeight: FontWeight.w600),
            ),
            if (v != null) ...<InlineSpan>[
              const TextSpan(text: ' · volume\u00a0'),
              TextSpan(
                text: '${v >= 0 ? '+' : '−'}${v.abs()}\u00a0%',
                style: TextStyle(color: tone(v.sign), fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
