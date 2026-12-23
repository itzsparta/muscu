// lib/features/exercises/presentation/screens/exercise_detail_screen.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/media/exercise_media.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/one_rm.dart';
import '../../../../core/utils/progression.dart';
import '../../../../core/utils/training_stats.dart';
import '../../../stats/presentation/providers/strength_rows.dart';
import '../widgets/exercise_edit_dialog.dart';
import '../widgets/trend_chart.dart';

class ExerciseDetailScreen extends ConsumerWidget {
  const ExerciseDetailScreen({super.key, required this.exerciseId});

  final String exerciseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Exercise? ex = ref.watch(exerciseProvider(exerciseId)).value;
    final List<ExerciseSessionStat> stats = ref.watch(exerciseStatsProvider(exerciseId)).value ?? <ExerciseSessionStat>[];
    // Sans séance à exclure : séries de la dernière séance terminée.
    final List<WorkoutSet> last = ref.watch(previousSetsProvider(exerciseId, '')).value ?? <WorkoutSet>[];
    final ProgressionHint? hint = progressionHint(last);
    final List<StatRow> rows = ref.watch(strengthRowsProvider).value ?? <StatRow>[];
    final List<StatRow> exRows = <StatRow>[
      for (final StatRow r in rows)
        if (r.exerciseId == exerciseId) r,
    ];
    final StrengthSeries? strength = strengthSeries(exRows);
    final double? muscleSets = ex == null ? null : muscleWeekly(ref.watch(statRowsProvider).value ?? <StatRow>[], now: DateTime.now())[ex.muscle]?.sets;
    final Plateau? plateau = plateauFor(exRows, muscle: muscleSets == null ? null : (name: ex!.muscle, setsPerWeek: muscleSets));
    final TextTheme text = Theme.of(context).textTheme;

    final ExerciseSessionStat? bestWeight = stats.isEmpty
        ? null
        : stats.reduce((ExerciseSessionStat a, ExerciseSessionStat b) => b.bestWeight > a.bestWeight ? b : a);
    final List<ExerciseSessionStat> with1rm = stats.where((ExerciseSessionStat s) => s.bestOneRm != null).toList();
    final ExerciseSessionStat? best1rm = with1rm.isEmpty
        ? null
        : with1rm.reduce((ExerciseSessionStat a, ExerciseSessionStat b) => b.bestOneRm! > a.bestOneRm! ? b : a);
    final double? repRecord = strength?.minReps == null ? null : strength!.points.map(((int, double) p) => p.$2).reduce((double a, double b) => a > b ? a : b);
    final ExerciseSessionStat? bestVol = stats.isEmpty ? null : stats.reduce((ExerciseSessionStat a, ExerciseSessionStat b) => b.volumeKg > a.volumeKg ? b : a);

    return Scaffold(
      appBar: AppBar(
        title: Text(ex?.name ?? ''),
        actions: <Widget>[
          if (ex != null)
            IconButton(
              tooltip: 'Modifier',
              icon: const Icon(Icons.edit),
              onPressed: () => showExerciseEditDialog(context, ref, exercise: ex),
            ),
          if (ex != null)
            IconButton(
              tooltip: 'Supprimer',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final bool? ok = await showDialog<bool>(
                  context: context,
                  builder: (BuildContext c) => AlertDialog(
                    title: Text('Supprimer « ${ex.name} » ?'),
                    content: const Text('L\'exercice disparaît de la bibliothèque. Les séances passées gardent leurs séries.'),
                    actions: <Widget>[
                      TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Annuler')),
                      FilledButton(style: dangerFilled(Theme.of(c).colorScheme), onPressed: () => Navigator.of(c).pop(true), child: const Text('Supprimer')),
                    ],
                  ),
                );
                if (ok != true) return;
                await ref.read(repositoryProvider).deleteExercise(ex.id);
                if (context.mounted) context.pop();
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (ex != null) ...<Widget>[ExerciseAnimation(name: ex.name), const SizedBox(height: 12)],
          if (ex != null) Text('${ex.muscle} · ${ex.equipment}', style: text.bodyMedium),
          const SizedBox(height: 16),
          // Deux colonnes égales sur toute la largeur (quatre sur grand écran).
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              final int cols = c.maxWidth >= 600 ? 4 : 2;
              final double w = ((c.maxWidth - 8 * (cols - 1)) / cols).floorToDouble();
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  // Sans 1RM sur toutes les séances : record de charge équivalente aux reps de l'indicateur.
                  if (repRecord != null)
                    _Record(width: w, label: 'Record équiv. ${strength!.minReps} reps', value: '${formatKg(repRecord)} kg')
                  else
                    _Record(width: w, label: '1RM estimé', value: best1rm == null ? '—' : '${formatKg(best1rm.bestOneRm)} kg'),
                  _Record(width: w, label: 'Charge max', value: bestWeight == null ? '—' : bestWeight.bestSet),
                  _Record(width: w, label: 'Volume max / séance', value: bestVol == null ? '—' : formatVolume(bestVol.volumeKg)),
                  _Record(width: w, label: 'Séances', value: '${stats.length}'),
                ],
              );
            },
          ),
          if (hint != null && stats.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            _NextSession(
              hint: hint,
              plateau: plateau,
              unit: strength?.minReps == null ? '1RM estimé' : 'équivalent ${strength!.minReps} reps',
              lastSets: last,
              lastTs: stats.last.startTs,
            ),
          ],
          const SizedBox(height: 24),
          if (strength != null && strength.points.length >= 2) ...<Widget>[
            Text(strength.label, style: text.titleSmall),
            if (strengthTrend(strength.points) case final ({double value, double delta, int days}) t)
              Text(
                '${_signedKg(t.delta)} (${_signedPct(t)}) en ${t.days} j (moyennes sur 2 semaines)',
                style: text.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: strengthDirection(t) == 0 ? Theme.of(context).colorScheme.primary : (t.delta > 0 ? kDoneColor : Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(height: 180, child: TrendChart(points: strength.points, avgDays: 28)),
            const SizedBox(height: 24),
          ],
          Text('Historique', style: text.titleSmall),
          for (final ExerciseSessionStat s in stats.reversed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.bestSet.isEmpty ? '—' : s.bestSet),
              subtitle: Text(formatDay(s.startTs)),
              trailing: Text(s.bestOneRm == null ? '' : '1RM ${formatKg(s.bestOneRm)}'),
              onTap: () => context.push('/history/${s.workoutId}'),
            ),
          if (stats.isEmpty) const Text('Pas encore de série validée.'),
        ],
      ),
    );
  }
}

String _signedPct(({double value, double delta, int days}) t) {
  final int p = strengthPct(t).round();
  return '${p > 0 ? '+' : (p < 0 ? '−' : '±')}${p.abs()} %';
}

String _signedKg(double d) => '${d > 0 ? '+' : (d < 0 ? '−' : '±')}${NumberFormat('0.#', 'fr_FR').format(d.abs())} kg';

/// Séries de travail en ligne, échauffements exclus : « 82,5 × 10 · 80 × 9 (RIR 1) · 12 ».
String formatSetsLine(List<WorkoutSet> sets) => <String>[
  for (final WorkoutSet s in sets)
    if (s.kind != 'warmup') '${(s.weightKg ?? 0) > 0 ? '${formatKg(s.weightKg)} × ' : ''}${s.reps ?? 0}${rirOf(s) == null ? '' : ' (RIR ${rirOf(s)})'}',
].join(' · ');

/// Ce qu'il faut faire à la prochaine séance, à partir de la dernière. Un plateau remplace l'objectif d'une rep de plus
/// (qui n'a pas marché), pas le conseil de monter la charge ; sa durée s'affiche dans les deux cas.
class _NextSession extends StatelessWidget {
  const _NextSession({required this.hint, required this.plateau, required this.unit, required this.lastSets, required this.lastTs});

  final ProgressionHint hint;
  final Plateau? plateau;

  /// Indicateur de force du plateau : « 1RM estimé » ou « équivalent 12 reps ».
  final String unit;
  final List<WorkoutSet> lastSets;
  final int lastTs;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color color = hint.increase ? kDoneColor : scheme.primary;
    final Plateau? stalled = plateau;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Prochaine séance', style: t.labelSmall),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                Icon(hint.increase ? Icons.trending_up_rounded : (stalled != null ? Icons.swap_horiz_rounded : Icons.flag_outlined), size: 18, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hint.increase ? hint.text : (stalled?.advice ?? hint.text),
                    style: t.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            if (stalled != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                'Plateau : ${stalled.sessions} séances sans dépasser ${formatKg(stalled.best)} kg ($unit)',
                style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 6),
            Text('Dernière fois, ${formatDay(lastTs)} : ${formatSetsLine(lastSets)}', style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

class _Record extends StatelessWidget {
  const _Record({required this.width, required this.label, required this.value});

  final double width;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(label, style: Theme.of(context).textTheme.labelSmall),
              const SizedBox(height: 4),
              Text(value, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ),
      ),
    );
  }
}
