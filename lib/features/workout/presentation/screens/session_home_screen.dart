// lib/features/workout/presentation/screens/session_home_screen.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/providers.dart';
import '../../../../core/utils/format.dart';
import '../../../routines/domain/routine_schedule.dart';
import '../../../routines/presentation/widgets/routine_changes_card.dart';
import '../../../routines/presentation/widgets/routine_preview_sheet.dart';
import '../providers/rest_timer.dart';
import '../widgets/elapsed_text.dart';

class SessionHomeScreen extends ConsumerWidget {
  const SessionHomeScreen({super.key});

  Future<void> _start(BuildContext context, WidgetRef ref, {Routine? routine}) async {
    final MuscuRepository repo = ref.read(repositoryProvider);
    final Workout? active = await repo.activeWorkout();
    if (active != null) {
      if (!context.mounted) return;
      final bool? replace = await showDialog<bool>(
        context: context,
        builder: (BuildContext c) => AlertDialog(
          title: const Text('Séance déjà en cours'),
          content: Text('« ${active.name} » est en cours. La reprendre, ou l\'abandonner pour en démarrer une nouvelle ?'),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Abandonner')),
            FilledButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Reprendre')),
          ],
        ),
      );
      if (replace == null) return;
      if (!replace) {
        if (context.mounted) await context.push('/workout/${active.id}');
        return;
      }
      await repo.discardActiveWorkout(active.id);
      // App relancée sur l'accueil : le chrono de repos n'est pas encore construit, son écoute de la séance active non plus.
      await ref.read(restTimerProvider.notifier).stop();
    }
    final String id = await repo.startWorkout(routine: routine);
    if (context.mounted) await context.push('/workout/$id');
  }

  /// Tap sur une routine : aperçu d'abord, pour ne pas ouvrir l'éditeur par erreur.
  Future<void> _preview(BuildContext context, WidgetRef ref, Routine r, Map<String, Exercise> exercises, String lastDoneLabel) async {
    final RoutineAction? action = await showRoutinePreview(context, routine: r, exercises: exercises, lastDoneLabel: lastDoneLabel);
    if (!context.mounted) return;
    switch (action) {
      case RoutineAction.start:
        await _start(context, ref, routine: r);
      case RoutineAction.edit:
        await context.push('/routine/edit?id=${r.id}');
      case RoutineAction.duplicate:
        await context.push('/routine/edit?copy=${r.id}');
      case null:
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Workout?> active = ref.watch(activeWorkoutProvider);
    final AsyncValue<List<Routine>> routines = ref.watch(routinesProvider);
    final Map<String, Exercise> byId = <String, Exercise>{for (final Exercise e in ref.watch(exercisesProvider).value ?? <Exercise>[]) e.id: e};
    final TextTheme text = Theme.of(context).textTheme;
    final List<Routine> routineList = routines.value ?? <Routine>[];
    final Map<String, int> lastDone = lastDoneByRoutine(routineList, ref.watch(historyProvider).value ?? <WorkoutSummary>[], byId);
    final DateTime now = DateTime.now();
    // Une séance en cours prime : pas de second gros bouton qui inviterait à l'abandonner.
    final Routine? next = active.value == null ? nextRoutine(routineList, lastDone) : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Séance')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (active.value case final Workout w) ...<Widget>[_ActiveWorkoutCard(workout: w), const SizedBox(height: 12)],
          if (next != null) ...<Widget>[
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              onPressed: () => _start(context, ref, routine: next),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('Démarrer ${next.name}', overflow: TextOverflow.ellipsis),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Text('Suggérée : faite ${formatAgo(lastDone[next.id]!, now)}, la plus ancienne de tes routines.', style: text.bodySmall),
            ),
            RoutineChangesCard(items: RoutineItem.listFromJson(next.itemsJson), limit: 3),
            OutlinedButton.icon(
              onPressed: () => _start(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Démarrer une séance vide'),
            ),
          ] else
            FilledButton.icon(
              onPressed: () => _start(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Démarrer une séance vide'),
            ),
          const SizedBox(height: 24),
          Row(
            children: <Widget>[
              Expanded(child: Text('Routines', style: text.titleLarge)),
              TextButton.icon(onPressed: () => context.push('/routine/edit'), icon: const Icon(Icons.add), label: const Text('Nouvelle')),
            ],
          ),
          ...switch (routines) {
            AsyncData<List<Routine>>(value: final List<Routine> list) when list.isEmpty => <Widget>[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Aucune routine. Crée-en une, ou enregistre une séance passée comme routine.'),
              ),
            ],
            AsyncData<List<Routine>>(value: final List<Routine> list) => <Widget>[
              for (final Routine r in list)
                Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
                    title: Text(r.name),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          switch (lastDone[r.id]) {
                            final int ts => 'Faite ${formatAgo(ts, now)}',
                            null => 'Jamais faite',
                          },
                          style: text.labelMedium?.copyWith(color: Theme.of(context).colorScheme.primary),
                        ),
                        Text(
                          RoutineItem.listFromJson(r.itemsJson).map((RoutineItem i) => '${i.sets} × ${byId[i.exerciseId]?.name ?? '?'}').join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                    onTap: () => _preview(context, ref, r, byId, switch (lastDone[r.id]) {
                      final int ts => 'faite ${formatAgo(ts, now)}',
                      null => 'jamais faite',
                    }),
                    trailing: IconButton.filled(
                      tooltip: 'Démarrer',
                      icon: const Icon(Icons.play_arrow_rounded),
                      onPressed: () => _start(context, ref, routine: r),
                    ),
                  ),
                ),
            ],
            AsyncError<List<Routine>>(:final Object error) => <Widget>[Text('Erreur : $error')],
            _ => <Widget>[const Center(child: CircularProgressIndicator())],
          },
          const SizedBox(height: 16),
          Text('Astuce : coche une série pour lancer le repos (${formatClock(120)} par défaut, réglable).', style: text.bodySmall),
        ],
      ),
    );
  }
}

/// Séance en cours : carte en dégradé bleu, la plus visible de l'écran.
class _ActiveWorkoutCard extends StatelessWidget {
  const _ActiveWorkoutCard({required this.workout});

  final Workout workout;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    return Material(
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[scheme.primary, Color.lerp(scheme.primary, const Color(0xFF0A2A66), 0.55)!],
          ),
        ),
        child: InkWell(
          onTap: () => context.push('/workout/${workout.id}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('EN COURS', style: text.labelSmall?.copyWith(color: scheme.onPrimary)),
                      const SizedBox(height: 4),
                      Text(
                        workout.name,
                        style: text.titleLarge?.copyWith(color: scheme.onPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      ElapsedText(
                        startTs: workout.startTs,
                        style: text.headlineSmall?.copyWith(color: scheme.onPrimary, fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_rounded, color: scheme.onPrimary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
