// lib/features/workout/presentation/widgets/rest_timer_bar.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/format.dart';
import '../providers/rest_timer.dart';

const List<int> _kPresets = <int>[30, 60, 90, 120, 150, 180, 240, 300];

/// Choix d'une durée de repos : lance le chrono et peut la garder comme durée par défaut.
Future<void> _pickDuration(BuildContext context, RestTimer timer, int current) async {
  final ({int seconds, bool asDefault})? pick = await showModalBottomSheet<({int seconds, bool asDefault})>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext c) {
      bool asDefault = false;
      return StatefulBuilder(
        builder: (BuildContext c, StateSetter set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('Durée du repos', style: Theme.of(c).textTheme.titleMedium),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final int s in _kPresets)
                      ChoiceChip(
                        label: Text(formatClock(s)),
                        selected: s == current,
                        onSelected: (_) => Navigator.of(c).pop((seconds: s, asDefault: asDefault)),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: asDefault,
                  onChanged: (bool? v) => set(() => asDefault = v ?? false),
                  title: const Text('Garder comme durée par défaut'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  if (pick == null) return;
  if (pick.asDefault) await timer.setDefault(pick.seconds);
  await timer.start(pick.seconds);
}

class RestTimerBar extends ConsumerWidget {
  const RestTimerBar({super.key, this.next});

  /// Série qui suit, affichée pendant le repos pour préparer la charge sans faire défiler.
  final String? next;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final RestState rest = ref.watch(restTimerProvider);
    final RestTimer timer = ref.read(restTimerProvider.notifier);
    // Sans effet si la série suivante n'a pas changé ; sinon la notification de repos est mise à jour.
    timer.announce(next);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Material(
        color: scheme.surfaceContainerLow,
        child: SizedBox(
          height: 64,
          child: StreamBuilder<int>(
            stream: Stream<int>.periodic(const Duration(milliseconds: 250), (int i) => i),
            builder: (BuildContext context, AsyncSnapshot<int> _) {
              if (!rest.running) {
                // Au repos : − / + règlent la durée par défaut, un appui lance le chrono, un appui long ouvre le choix.
                return Row(
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Repos par défaut −15 s',
                      onPressed: rest.defaultSeconds > 15 ? () => timer.setDefault(rest.defaultSeconds - 15) : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Expanded(
                      child: TextButton.icon(
                        onPressed: () => timer.start(),
                        onLongPress: () => _pickDuration(context, timer, rest.defaultSeconds),
                        icon: const Icon(Icons.timer_outlined),
                        label: Text('Repos ${formatClock(rest.defaultSeconds)}'),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Repos par défaut +15 s',
                      onPressed: rest.defaultSeconds < 900 ? () => timer.setDefault(rest.defaultSeconds + 15) : null,
                      icon: const Icon(Icons.add),
                    ),
                    IconButton(tooltip: 'Choisir la durée', onPressed: () => _pickDuration(context, timer, rest.defaultSeconds), icon: const Icon(Icons.tune)),
                  ],
                );
              }
              final int left = (rest.remaining.inMilliseconds / 1000).ceil();
              final double progress = rest.totalSeconds == 0 ? 0 : left / rest.totalSeconds;
              return Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: progress.clamp(0, 1),
                      child: ColoredBox(color: scheme.primary.withValues(alpha: 0.28)),
                    ),
                  ),
                  Row(
                    children: <Widget>[
                      IconButton(tooltip: '−15 s', onPressed: () => timer.adjust(-15), icon: const Icon(Icons.remove)),
                      Expanded(
                        child: InkWell(
                          // Appui sur le temps : relancer avec une autre durée.
                          onTap: () => _pickDuration(context, timer, rest.totalSeconds),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(
                                formatClock(left),
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w800, fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]),
                              ),
                              if (next != null)
                                Text(
                                  next!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                                ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(tooltip: '+15 s', onPressed: () => timer.adjust(15), icon: const Icon(Icons.add)),
                      TextButton(onPressed: () => timer.stop(), child: const Text('Passer')),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
