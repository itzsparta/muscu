// lib/features/stats/presentation/widgets/strength_card.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/training_stats.dart';
import '../providers/strength_rows.dart';

/// Force sur 4 semaines, exercice par exercice : le signal à croiser avec la masse musculaire pour juger la recomposition.
class StrengthCard extends ConsumerWidget {
  const StrengthCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<StatRow> rows = ref.watch(strengthRowsProvider).value ?? <StatRow>[];
    final Map<String, String> names = <String, String>{for (final Exercise e in ref.watch(exercisesProvider).value ?? <Exercise>[]) e.id: e.name};
    final List<(String, StrengthSeries, ({double value, double delta, int days}))> changes = <(String, StrengthSeries, ({double value, double delta, int days}))>[
      for (final (String, StrengthSeries, ({double value, double delta, int days})) c in strengthChanges(rows, now: DateTime.now()))
        if (names.containsKey(c.$1)) c,
    ];
    if (changes.isEmpty) return const SizedBox.shrink();
    final TextTheme t = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final NumberFormat f = NumberFormat('0.#', 'fr_FR');
    final int nUp = changes.where((c) => strengthDirection(c.$3) > 0).length;
    final int nDown = changes.where((c) => strengthDirection(c.$3) < 0).length;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Force sur 4 semaines', style: t.titleMedium),
            Text(
              '$nUp en hausse · ${changes.length - nUp - nDown} stable${changes.length - nUp - nDown > 1 ? 's' : ''} · $nDown en baisse',
              style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: nDown > nUp ? scheme.error : (nUp > 0 ? kDoneColor : scheme.primary)),
            ),
            const SizedBox(height: 6),
            for (final (String id, StrengthSeries s, ({double value, double delta, int days}) tr) in changes)
              InkWell(
                onTap: () => context.push('/exercise/$id'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: <Widget>[
                      Expanded(child: Text(names[id]!, style: t.bodyMedium, overflow: TextOverflow.ellipsis)),
                      Text(s.minReps == null ? '1RM ' : 'éq. ${s.minReps} reps ', style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                      SizedBox(
                        width: 120,
                        child: Text(
                          '${_sign(tr.delta)}${f.format(tr.delta.abs())} kg (${_sign(strengthPct(tr).round().toDouble())}${strengthPct(tr).round().abs()} %)',
                          textAlign: TextAlign.end,
                          style: t.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: switch (strengthDirection(tr)) {
                              1 => kDoneColor,
                              -1 => scheme.error,
                              _ => scheme.primary,
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Text(
              'Moyennes sur 2 semaines, comparées à 4 semaines d\'écart. Des charges qui tiennent ou montent pendant que le gras baisse : le muscle est gardé. À croiser avec la masse musculaire plus bas.',
              style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

String _sign(double d) => d > 0 ? '+' : (d < 0 ? '−' : '±');
