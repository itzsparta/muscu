// lib/features/routines/presentation/widgets/routine_changes_card.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/providers.dart';
import '../../../../core/utils/training_stats.dart';
import '../../../stats/presentation/providers/strength_rows.dart';
import '../../domain/routine_changes.dart';

/// Ce qu'il faut changer dans une routine avant de la démarrer : à la salle, l'onglet Stats n'est pas ouvert.
/// Rien à changer : la carte disparaît. [limit] : lignes affichées au plus, le reste est compté.
class RoutineChangesCard extends ConsumerWidget {
  const RoutineChangesCard({super.key, required this.items, this.limit});

  final List<RoutineItem> items;
  final int? limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ({bool deload, List<(String, String)> lines}) c = routineChanges(
      items,
      <String, Exercise>{for (final Exercise e in ref.watch(exercisesProvider).value ?? <Exercise>[]) e.id: e},
      statRows: ref.watch(statRowsProvider).value ?? <StatRow>[],
      strengthRows: ref.watch(strengthRowsProvider).value ?? <StatRow>[],
      now: DateTime.now(),
    );
    if (!c.deload && c.lines.isEmpty) return const SizedBox.shrink();
    final TextTheme t = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int hidden = c.lines.length - (limit ?? c.lines.length);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('À changer dans cette séance', style: t.titleSmall),
            if (c.deload)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(Icons.battery_charging_full_rounded, size: 18, color: scheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Semaine de décharge : moitié des séries, mêmes charges. Trop d\'exercices bloqués à la fois.',
                        style: t.bodyMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            for (final (String what, String advice) in c.lines.take(limit ?? c.lines.length))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: '$what : ',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(
                        text: advice,
                        style: TextStyle(color: scheme.primary),
                      ),
                    ],
                  ),
                  style: t.bodyMedium,
                ),
              ),
            if (hidden > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Et $hidden autre${hidden > 1 ? 's' : ''} dans l\'aperçu de la routine', style: t.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}
