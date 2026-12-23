// lib/features/history/presentation/screens/workout_detail_screen.dart
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/providers.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/superset.dart';
import '../../../../core/utils/one_rm.dart';
import '../../../workout/presentation/widgets/time_editor.dart';
import '../widgets/exercise_comparison.dart';
import '../widgets/workout_text.dart';

class WorkoutDetailScreen extends ConsumerWidget {
  const WorkoutDetailScreen({super.key, required this.workoutId});

  final String workoutId;

  Future<void> _delete(BuildContext context, WidgetRef ref, WorkoutDetail d) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Supprimer la séance ?'),
        content: Text(
          '« ${d.workout.name.isEmpty ? 'Séance' : d.workout.name} » du ${formatDay(d.workout.startTs)}, ${d.doneSets} série${d.doneSets > 1 ? 's' : ''}. '
          'Elle sera aussi supprimée du serveur à la prochaine synchro. Action irréversible.',
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Annuler')),
          FilledButton(style: dangerFilled(Theme.of(c).colorScheme), onPressed: () => Navigator.of(c).pop(true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(repositoryProvider).deleteWorkout(workoutId);
    if (context.mounted) context.go('/historique');
  }

  Future<void> _copy(BuildContext context, WorkoutDetail d) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: workoutAsText(d)));
    messenger.showSnackBar(const SnackBar(content: Text('Séance copiée dans le presse-papiers')));
  }

  Future<void> _saveAsRoutine(BuildContext context, WidgetRef ref, WorkoutDetail d) async {
    final List<RoutineItem> items = <RoutineItem>[
      for (final WorkoutExerciseBlock b in d.blocks)
        RoutineItem(exerciseId: b.exercise.id, sets: b.sets.where((WorkoutSet s) => s.kind != 'warmup').length.clamp(1, 20), superset: b.superset),
    ];
    final List<int?> groups = normalizeSupersets(<int?>[for (final RoutineItem i in items) i.superset]);
    final String id = await ref
        .read(repositoryProvider)
        .saveRoutine(
          name: d.workout.name.isEmpty ? 'Routine' : d.workout.name,
          items: <RoutineItem>[for (final (int k, RoutineItem i) in items.indexed) i.copyWith(superset: () => groups[k])].take(40).toList(),
        );
    if (context.mounted) await context.push('/routine/edit?id=$id');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final WorkoutDetail? d = ref.watch(workoutDetailProvider(workoutId)).value;
    if (d == null) return Scaffold(appBar: AppBar());
    final TextTheme text = Theme.of(context).textTheme;
    final int dur = (d.workout.endTs ?? d.workout.startTs) - d.workout.startTs;
    final List<bool> links = supersetLinks(<int?>[for (final WorkoutExerciseBlock b in d.blocks) b.superset]);

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/historique')),
        title: Text(d.workout.name.isEmpty ? 'Séance' : d.workout.name),
        actions: <Widget>[
          IconButton(tooltip: 'Modifier', icon: const Icon(Icons.edit), onPressed: () => context.push('/workout/$workoutId')),
          PopupMenuButton<String>(
            onSelected: (String v) => switch (v) {
              'routine' => _saveAsRoutine(context, ref, d),
              'times' => editWorkoutTimes(context, ref, d.workout),
              'copy' => _copy(context, d),
              'delete' => _delete(context, ref, d),
              _ => null,
            },
            itemBuilder: (BuildContext c) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(value: 'times', child: Text('Corriger les horaires')),
              const PopupMenuItem<String>(value: 'routine', child: Text('Enregistrer comme routine')),
              const PopupMenuItem<String>(value: 'copy', child: Text('Copier en texte')),
              PopupMenuItem<String>(
                value: 'delete',
                child: Text('Supprimer', style: TextStyle(color: Theme.of(c).colorScheme.error)),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(formatDayTime(d.workout.startTs), style: text.bodyMedium),
          _RecapCard(detail: d, durationS: dur),
          if (d.workout.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(d.workout.notes, style: text.bodySmall),
            ),
          const SizedBox(height: 8),
          for (final (int bi, WorkoutExerciseBlock b) in d.blocks.indexed)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    InkWell(
                      onTap: () => context.push('/exercise/${b.exercise.id}'),
                      child: Text(b.exercise.name, style: text.titleMedium?.copyWith(color: Theme.of(context).colorScheme.primary)),
                    ),
                    if (b.superset != null && ((bi > 0 && links[bi - 1]) || links[bi]))
                      Text('Superset ${supersetLetter(b.superset!)}', style: text.labelSmall?.copyWith(color: supersetColor(b.superset!))),
                    // Un exercice en deux blocs : une seule ligne, sur le premier, pour toutes ses séries.
                    if (d.blocks.indexWhere((WorkoutExerciseBlock x) => x.exercise.id == b.exercise.id) == bi)
                      ExerciseComparisonLine(
                        workout: d.workout,
                        exerciseId: b.exercise.id,
                        sets: <WorkoutSet>[
                          for (final WorkoutExerciseBlock x in d.blocks)
                            if (x.exercise.id == b.exercise.id) ...x.sets,
                        ],
                      ),
                    const SizedBox(height: 4),
                    for (final (int i, WorkoutSet s) in b.sets.indexed)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: <Widget>[
                            // Numéro parmi les séries normales, comme pendant la saisie : l'échauffement ne décale pas « 1 ».
                            SizedBox(
                              width: 28,
                              child: Text(
                                kKindLabels[s.kind] ?? '${b.sets.take(i + 1).where((WorkoutSet x) => x.kind == 'normal').length}',
                                style: text.labelMedium,
                              ),
                            ),
                            Expanded(child: Text('${formatKg(s.weightKg)} kg × ${s.reps ?? '-'}')),
                            if (s.weightKg != null && s.reps != null && estimateOneRm(s.weightKg!, s.reps!) != null)
                              Text('1RM ${formatKg(estimateOneRm(s.weightKg!, s.reps!))}', style: text.bodySmall),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bilan : durée, séries, volume (écart avec la dernière séance du même nom) et records battus.
class _RecapCard extends ConsumerWidget {
  const _RecapCard({required this.detail, required this.durationS});

  final WorkoutDetail detail;
  final int durationS;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final WorkoutRecap? recap = ref.watch(workoutRecapProvider(detail.workout.id)).value;
    final TextTheme t = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double? prev = recap?.previousVolumeKg;
    final double vol = detail.volumeKg;
    String? delta;
    Color? deltaColor;
    if (prev != null && prev > 0) {
      final double pct = (vol - prev) / prev * 100;
      delta = '${pct >= 0 ? '+' : '−'}${pct.abs().toStringAsFixed(0)} % vs dernière';
      deltaColor = pct >= 0 ? kDoneColor : scheme.error;
    }
    Widget stat(String label, String value, [String? sub, Color? subColor]) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
          Text(value, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          if (sub != null) Text(sub, style: t.labelSmall?.copyWith(color: subColor)),
        ],
      ),
    );
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                stat('Durée', formatDuration(Duration(seconds: durationS))),
                stat('Séries', '${detail.doneSets}'),
                stat('Volume', formatVolume(vol), delta, deltaColor),
              ],
            ),
            if (recap != null && recap.records.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  const Icon(Icons.emoji_events, size: 18, color: kRecordColor),
                  const SizedBox(width: 6),
                  Text(
                    recap.records.length == 1 ? '1 record battu' : '${recap.records.length} records battus',
                    style: t.titleSmall?.copyWith(color: kRecordColor, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(recap.records.join(' · '), style: t.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}
