// lib/features/workout/presentation/widgets/exercise_block_card.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/media/exercise_media.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/progression.dart';
import '../../../../core/utils/superset.dart';
import '../providers/rest_timer.dart';
import '../providers/session_logic.dart';
import 'block_sheets.dart';
import 'set_row.dart';
import 'text_prompt.dart';

const String _kBarKey = 'plates.bar_kg';

class ExerciseBlockCard extends ConsumerWidget {
  const ExerciseBlockCard({
    super.key,
    required this.workout,
    required this.block,
    this.hasNext = false,
    this.hasPrevious = false,
    this.linkedToNext = false,
    this.linkedToPrevious = false,
    this.restsAfterSet = true,
  });

  final Workout workout;
  final WorkoutExerciseBlock block;
  final bool hasNext;
  final bool hasPrevious;

  /// Superset : cet exercice s'enchaîne avec le suivant (pas de repos entre les deux).
  final bool linkedToNext;
  final bool linkedToPrevious;

  /// Valider une série lance le repos (faux tant qu'un exercice suivant du superset attend sa série).
  final bool restsAfterSet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<WorkoutSet> previous = ref.watch(previousSetsProvider(block.exercise.id, workout.id)).value ?? <WorkoutSet>[];
    final TextStyle? head = Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    int normalIndex = 0;
    final bool active = workout.endTs == null;
    final ExerciseBests? bests = ref.watch(exerciseBestsProvider(block.exercise.id, workout.id)).value;
    final int? rest = ref.watch(exerciseRestProvider(block.exercise.id)).value;
    final ProgressionHint? hint = active ? progressionHint(previous) : null;
    // La réserve se saisit sur la dernière série validée, modifiable jusqu'à la suivante.
    final int lastDone = block.sets.lastIndexWhere((WorkoutSet s) => s.done && s.kind != 'warmup');
    final String note = block.exercise.notes;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    // Seul un lien réel affiche le superset (un numéro resté sur un exercice isolé est ignoré).
    final int? group = linkedToPrevious || linkedToNext ? block.superset : null;
    final Color? groupColor = group == null ? null : supersetColor(group);
    const Radius r = Radius.circular(kRadius);
    const Radius tight = Radius.circular(4);

    return Card(
      // Les exercices d'un même superset se touchent et partagent un liseré de couleur.
      margin: EdgeInsets.only(top: linkedToPrevious ? 1 : 5, bottom: linkedToNext ? 1 : 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: linkedToPrevious ? tight : r,
          topRight: linkedToPrevious ? tight : r,
          bottomLeft: linkedToNext ? tight : r,
          bottomRight: linkedToNext ? tight : r,
        ),
      ),
      child: Container(
        decoration: groupColor == null
            ? null
            : BoxDecoration(
                border: Border(left: BorderSide(color: groupColor, width: 4)),
              ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (group != null && !linkedToPrevious)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.link_rounded, size: 16, color: groupColor),
                      const SizedBox(width: 4),
                      Text('SUPERSET ${supersetLetter(group)}', style: head?.copyWith(color: groupColor)),
                    ],
                  ),
                ),
              Row(
                children: <Widget>[
                  ExerciseThumb(name: block.exercise.name, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () => context.push('/exercise/${block.exercise.id}'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text.rich(
                          TextSpan(
                            text: block.exercise.name,
                            children: <InlineSpan>[
                              if (active && rest != null)
                                TextSpan(
                                  text: '  ⏱ ${formatClock(rest)}',
                                  style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500),
                                ),
                            ],
                          ),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (String v) async {
                      if (v == 'remove' && context.mounted) await _remove(context, ref);
                      if (v == 'superset') await ref.read(repositoryProvider).toggleSuperset(workout.id, block.order);
                      if (v == 'up') await ref.read(repositoryProvider).moveExercise(workout.id, block.order, -1);
                      if (v == 'down') await ref.read(repositoryProvider).moveExercise(workout.id, block.order, 1);
                      if (v == 'note' && context.mounted) await _editNote(context, ref);
                      if (v == 'replace' && context.mounted) await _replace(context, ref);
                      if (v == 'rest' && context.mounted) await _editRest(context, ref, rest);
                      if (v == 'plates' && context.mounted) await _plates(context, ref);
                    },
                    itemBuilder: (BuildContext c) => <PopupMenuEntry<String>>[
                      if (hasPrevious) const PopupMenuItem<String>(value: 'up', child: Text('Monter')),
                      if (hasNext) const PopupMenuItem<String>(value: 'down', child: Text('Descendre')),
                      PopupMenuItem<String>(value: 'note', child: Text(note.isEmpty ? 'Ajouter une note' : 'Modifier la note')),
                      const PopupMenuItem<String>(value: 'replace', child: Text("Remplacer l'exercice")),
                      PopupMenuItem<String>(value: 'rest', child: Text('Repos : ${rest == null ? 'par défaut' : formatClock(rest)}')),
                      const PopupMenuItem<String>(value: 'plates', child: Text('Disques à charger')),
                      if (hasNext)
                        PopupMenuItem<String>(
                          value: 'superset',
                          child: Text(linkedToNext ? 'Délier de l\'exercice suivant' : 'Superset avec l\'exercice suivant'),
                        ),
                      const PopupMenuItem<String>(value: 'remove', child: Text('Retirer l\'exercice')),
                    ],
                  ),
                ],
              ),
              if (note.isNotEmpty)
                InkWell(
                  onTap: () => _editNote(context, ref),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(2, 4, 2, 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(Icons.push_pin_outlined, size: 15, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(note, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        ),
                      ],
                    ),
                  ),
                ),
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 4, 2, 0),
                  child: Row(
                    children: <Widget>[
                      Icon(hint.increase ? Icons.trending_up_rounded : Icons.flag_outlined, size: 15, color: hint.increase ? kDoneColor : scheme.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          hint.text,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: hint.increase ? kDoneColor : scheme.primary, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  SizedBox(
                    width: 48,
                    child: Text('SÉRIE', style: head, textAlign: TextAlign.center),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text('PRÉCÉDENT', style: head, textAlign: TextAlign.center),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text('KG', style: head, textAlign: TextAlign.center),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text('REPS', style: head, textAlign: TextAlign.center),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              for (int i = 0; i < block.sets.length; i++)
                SetRow(
                  key: ValueKey<String>(block.sets[i].id),
                  set: block.sets[i],
                  label: block.sets[i].kind == 'normal' ? '${++normalIndex}' : null,
                  previous: i < previous.length ? previous[i] : null,
                  active: active,
                  startsRest: restsAfterSet,
                  askRir: active && i == lastDone,
                  bests: bests,
                  restSeconds: rest,
                  hint: suggestedSet(block.sets, i, previous),
                ),
              TextButton.icon(
                onPressed: () => ref.read(repositoryProvider).addSet(workout.id, block.order),
                icon: const Icon(Icons.add),
                label: const Text('Ajouter une série'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // « Retirer » est le dernier choix du menu, sous « Superset » : un appui de travers effaçait des séries déjà faites.
  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final int done = block.sets.where((WorkoutSet s) => s.done).length;
    final bool ok =
        done == 0 ||
        (await showDialog<bool>(
              context: context,
              builder: (BuildContext c) => AlertDialog(
                title: Text('Retirer ${block.exercise.name} ?'),
                content: Text('$done série(s) validée(s) seront effacées.'),
                actions: <Widget>[
                  TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Garder')),
                  FilledButton(style: dangerFilled(Theme.of(c).colorScheme), onPressed: () => Navigator.of(c).pop(true), child: const Text('Retirer')),
                ],
              ),
            ) ??
            false);
    if (ok) await ref.read(repositoryProvider).removeExerciseFromWorkout(workout.id, block.order);
  }

  Future<void> _replace(BuildContext context, WidgetRef ref) async {
    final String? id = await context.push<String>('/pick-exercise');
    if (id != null) await ref.read(repositoryProvider).replaceExercise(workout.id, block.order, id);
  }

  Future<void> _editRest(BuildContext context, WidgetRef ref, int? current) async {
    final (bool, int?)? pick = await pickExerciseRest(context, block.exercise.name, current, ref.read(restTimerProvider).defaultSeconds);
    if (pick == null) return;
    await ref.read(repositoryProvider).setExerciseRest(block.exercise.id, pick.$2);
    ref.invalidate(exerciseRestProvider(block.exercise.id));
  }

  Future<void> _plates(BuildContext context, WidgetRef ref) async {
    final AppDatabase db = ref.read(appDatabaseProvider);
    final double bar = double.tryParse(await db.getMeta(_kBarKey) ?? '') ?? 20;
    if (!context.mounted) return;
    await showPlates(context, block.sets, bar: bar, onBar: (double b) => db.setMeta(_kBarKey, b.toString()));
  }

  Future<void> _editNote(BuildContext context, WidgetRef ref) async {
    final String? note = await promptText(context, title: 'Note — ${block.exercise.name}', initial: block.exercise.notes, multiline: true);
    if (note != null) await ref.read(repositoryProvider).setExerciseNote(block.exercise.id, note);
  }
}
