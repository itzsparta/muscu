// lib/features/history/presentation/screens/history_screen.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/repository.dart';
import '../../../../core/providers.dart';
import '../../../../core/utils/format.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<WorkoutSummary>> history = ref.watch(historyProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Historique')),
      body: switch (history) {
        AsyncData<List<WorkoutSummary>>(value: final List<WorkoutSummary> list) when list.isEmpty => const Center(
          child: Text('Aucune séance terminée.\nImporte ton historique Strong dans Réglages.', textAlign: TextAlign.center),
        ),
        AsyncData<List<WorkoutSummary>>(value: final List<WorkoutSummary> list) => ListView.builder(
          itemCount: list.length,
          itemBuilder: (BuildContext context, int i) {
            final WorkoutSummary s = list[i];
            final int dur = (s.workout.endTs ?? s.workout.startTs) - s.workout.startTs;
            final TextTheme text = Theme.of(context).textTheme;
            final ColorScheme scheme = Theme.of(context).colorScheme;
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: InkWell(
                onTap: () => context.push('/history/${s.workout.id}'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(s.workout.name.isEmpty ? 'Séance' : s.workout.name, style: text.titleMedium),
                      Text(formatDayTime(s.workout.startTs), style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 16,
                        runSpacing: 4,
                        children: <Widget>[
                          _Stat(
                            icon: Icons.schedule_rounded,
                            label: formatDuration(Duration(seconds: dur)),
                          ),
                          _Stat(icon: Icons.repeat_rounded, label: '${s.sets} séries'),
                          _Stat(icon: Icons.fitness_center_rounded, label: formatVolume(s.volumeKg)),
                        ],
                      ),
                      if (s.exerciseNames.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          s.exerciseNames.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        AsyncError<List<WorkoutSummary>>(:final Object error) => Center(child: Text('Erreur : $error')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelLarge),
      ],
    );
  }
}
