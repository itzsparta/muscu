// lib/features/workout/presentation/screens/workout_screen.dart
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/providers.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/routine_sync.dart';
import '../../../../core/utils/superset.dart';
import '../providers/rest_timer.dart';
import '../providers/session_logic.dart';
import '../widgets/elapsed_text.dart';
import '../widgets/exercise_block_card.dart';
import '../widgets/rest_timer_bar.dart';
import '../widgets/set_row.dart';
import '../widgets/text_prompt.dart';
import '../widgets/time_editor.dart';

/// Saisie d'une séance : en cours (minuteur, « Terminer ») ou déjà terminée (correction).
class WorkoutScreen extends ConsumerWidget {
  const WorkoutScreen({super.key, required this.workoutId});

  final String workoutId;

  Future<void> _finish(BuildContext context, WidgetRef ref, WorkoutDetail d) async {
    if (d.doneSets == 0) {
      final bool? discard = await showDialog<bool>(
        context: context,
        builder: (BuildContext c) => AlertDialog(
          title: const Text('Aucune série validée'),
          content: const Text('Abandonner cette séance ?'),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Continuer')),
            FilledButton(style: dangerFilled(Theme.of(c).colorScheme), onPressed: () => Navigator.of(c).pop(true), child: const Text('Abandonner')),
          ],
        ),
      );
      if (discard != true) return;
      await ref.read(repositoryProvider).discardActiveWorkout(workoutId);
      await ref.read(restTimerProvider.notifier).stop();
      if (context.mounted) context.pop();
      return;
    }
    if (!await _settlePending(context, ref, d) || !context.mounted) return;
    // Relue après « Les valider » : les séries qui viennent d'être cochées comptent dans la structure comparée à la routine.
    final WorkoutDetail settled = await ref.read(repositoryProvider).watchWorkoutDetail(workoutId).first ?? d;
    if (!context.mounted || !await _offerRoutineUpdate(context, ref, settled) || !context.mounted) return;
    await ref.read(repositoryProvider).finishWorkout(workoutId);
    await ref.read(restTimerProvider.notifier).stop();
    if (!context.mounted) return;
    context.go('/historique');
    await context.push('/history/$workoutId');
  }

  /// finishWorkout efface les séries non cochées. Une série remplie mais pas cochée (souvent la dernière, ou une série
  /// ajoutée en correction) serait perdue : on propose de la valider. Renvoie faux si l'utilisateur annule.
  Future<bool> _settlePending(BuildContext context, WidgetRef ref, WorkoutDetail d) async {
    final int total = d.blocks.fold(0, (int a, WorkoutExerciseBlock b) => a + b.sets.length);
    final int done = d.doneSets;
    if (done < total) {
      final List<WorkoutSet> filled = filledPendingSets(d.blocks);
      final int empty = total - done - filled.length;
      final bool active = d.workout.endTs == null;
      final bool? validate = await showDialog<bool>(
        context: context,
        builder: (BuildContext c) => AlertDialog(
          title: Text(active ? 'Terminer la séance ?' : 'Enregistrer la correction ?'),
          content: Text(
            filled.isEmpty
                ? '${total - done} série(s) non cochée(s) seront retirées.'
                : '${filled.length} série(s) remplie(s) mais non cochée(s).'
                      '${empty > 0 ? ' $empty série(s) vide(s) seront retirées.' : ''}',
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('Annuler')),
            if (filled.isEmpty)
              FilledButton(onPressed: () => Navigator.of(c).pop(false), child: Text(active ? 'Terminer' : 'Enregistrer'))
            else ...<Widget>[
              TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Les retirer')),
              FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Les valider')),
            ],
          ],
        ),
      );
      if (validate == null) return false;
      if (validate) await _validateFilled(ref, d, filled);
    }
    return true;
  }

  /// Coche [filled] comme « OK » série après série : champs vides repris des valeurs proposées, la proposition d'une série
  /// tenant compte de celles validées juste au-dessus.
  Future<void> _validateFilled(WidgetRef ref, WorkoutDetail d, List<WorkoutSet> filled) async {
    final MuscuRepository repo = ref.read(repositoryProvider);
    final Set<String> ids = <String>{for (final WorkoutSet s in filled) s.id};
    for (final WorkoutExerciseBlock b in d.blocks) {
      if (!b.sets.any((WorkoutSet s) => ids.contains(s.id))) continue;
      final List<WorkoutSet> previous = await repo.previousSets(b.exercise.id, excludeWorkoutId: workoutId);
      final List<WorkoutSet> sets = <WorkoutSet>[...b.sets];
      for (int i = 0; i < sets.length; i++) {
        final WorkoutSet s = sets[i];
        if (!ids.contains(s.id)) continue;
        final ({double? kg, int? reps, String? kind}) c = checkedSetValues(
          s,
          s.weightKg,
          s.reps,
          i < previous.length ? previous[i] : null,
          suggestedSet(sets, i, previous),
        );
        await repo.updateSet(s, weightKg: Value<double?>(c.kg), reps: Value<int?>(c.reps), kind: c.kind, done: true);
        sets[i] = s.copyWith(weightKg: Value<double?>(c.kg), reps: Value<int?>(c.reps), kind: c.kind ?? s.kind, done: true);
      }
    }
  }

  /// Séance lancée depuis une routine et modifiée : propose d'enregistrer la nouvelle structure.
  /// Renvoie faux si l'utilisateur annule la fin de séance.
  Future<bool> _offerRoutineUpdate(BuildContext context, WidgetRef ref, WorkoutDetail d) async {
    final MuscuRepository repo = ref.read(repositoryProvider);
    final String? rid = await repo.routineIdOf(workoutId);
    final Routine? routine = rid == null ? null : await repo.routine(rid);
    if (routine == null || routine.deleted || !context.mounted) return true;
    final List<RoutineItem> next = routineFromWorkout(d.blocks);
    if (next.isEmpty || !routineChanged(RoutineItem.listFromJson(routine.itemsJson), next)) return true;
    final bool? update = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Mettre à jour la routine ?'),
        content: Text('La séance ne suit plus « ${routine.name} » (exercices, ordre ou séries). Enregistrer ces changements dans la routine ?'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Garder la routine')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Mettre à jour')),
        ],
      ),
    );
    if (update == null) return false;
    if (update) await repo.saveRoutine(id: routine.id, name: routine.name, items: next);
    return true;
  }

  Future<void> _addExercise(BuildContext context, WidgetRef ref) async {
    final String? exerciseId = await context.push<String>('/pick-exercise');
    if (exerciseId == null) return;
    await ref.read(repositoryProvider).addExerciseToWorkout(workoutId, exerciseId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<WorkoutDetail?> detail = ref.watch(workoutDetailProvider(workoutId));
    final WorkoutDetail? d = detail.value;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: detail.isLoading ? const CircularProgressIndicator() : const Text('Séance introuvable')),
      );
    }
    final bool active = d.workout.endTs == null;
    final List<bool> links = supersetLinks(<int?>[for (final WorkoutExerciseBlock b in d.blocks) b.superset]);
    final (int, int)? next = active ? nextPendingSet(d.blocks, links) : null;
    final WorkoutExerciseBlock? nextBlock = next == null ? null : d.blocks[next.$1];
    final List<WorkoutSet> nextPrevious = nextBlock == null
        ? <WorkoutSet>[]
        : ref.watch(previousSetsProvider(nextBlock.exercise.id, workoutId)).value ?? <WorkoutSet>[];

    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          onTap: () async {
            final String? name = await promptText(context, title: 'Nom de la séance', initial: d.workout.name);
            if (name != null && name.trim().isNotEmpty) await ref.read(repositoryProvider).renameWorkout(workoutId, name: name);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(d.workout.name, overflow: TextOverflow.ellipsis),
              if (active)
                ElapsedText(startTs: d.workout.startTs, style: Theme.of(context).textTheme.bodySmall)
              else
                Text('Correction · ${formatDay(d.workout.startTs)}', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        actions: <Widget>[
          IconButton(tooltip: 'Horaires', icon: const Icon(Icons.schedule), onPressed: () => editWorkoutTimes(context, ref, d.workout)),
          IconButton(
            tooltip: 'Notes',
            icon: Icon(d.workout.notes.isEmpty ? Icons.note_add_outlined : Icons.sticky_note_2),
            onPressed: () async {
              final String? notes = await promptText(context, title: 'Notes', initial: d.workout.notes, multiline: true);
              if (notes != null) await ref.read(repositoryProvider).renameWorkout(workoutId, notes: notes);
            },
          ),
          if (active)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 18)),
                onPressed: () => _finish(context, ref, d),
                child: const Text('Terminer'),
              ),
            )
          else
            TextButton(
              onPressed: () async {
                if (!await _settlePending(context, ref, d) || !context.mounted) return;
                await ref.read(repositoryProvider).finishWorkout(workoutId);
                if (context.mounted) context.pop();
              },
              child: const Text('OK'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
        children: <Widget>[
          for (final (int i, WorkoutExerciseBlock b) in d.blocks.indexed)
            ExerciseBlockCard(
              workout: d.workout,
              block: b,
              hasNext: i + 1 < d.blocks.length,
              hasPrevious: i > 0,
              linkedToNext: links[i],
              linkedToPrevious: i > 0 && links[i - 1],
              restsAfterSet: restsAfter(d.blocks, links, i),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: () => _addExercise(context, ref), icon: const Icon(Icons.add), label: const Text('Ajouter un exercice')),
          if (active) ...<Widget>[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () async {
                final bool? ok = await showDialog<bool>(
                  context: context,
                  builder: (BuildContext c) => AlertDialog(
                    title: const Text('Abandonner la séance ?'),
                    content: const Text('Rien ne sera enregistré.'),
                    actions: <Widget>[
                      TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Non')),
                      FilledButton(style: dangerFilled(Theme.of(c).colorScheme), onPressed: () => Navigator.of(c).pop(true), child: const Text('Abandonner')),
                    ],
                  ),
                );
                if (ok != true) return;
                await ref.read(repositoryProvider).discardActiveWorkout(workoutId);
                await ref.read(restTimerProvider.notifier).stop();
                if (context.mounted) context.pop();
              },
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              child: const Text('Abandonner la séance'),
            ),
          ],
        ],
      ),
      bottomNavigationBar: active ? RestTimerBar(next: nextBlock == null ? null : nextSetLabel(nextBlock, next!.$2, nextPrevious)) : null,
    );
  }
}
