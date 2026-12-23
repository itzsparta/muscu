// lib/features/workout/presentation/widgets/block_sheets.dart
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/one_rm.dart';
import '../../../../core/utils/plates.dart';

const List<int> kRestPresets = <int>[30, 60, 90, 120, 150, 180, 240, 300];

/// Choix du repos d'un exercice. Renvoie (true, s) pour une durée, (true, null) pour « par défaut », null si annulé.
Future<(bool, int?)?> pickExerciseRest(BuildContext context, String exerciseName, int? current, int defaultSeconds) {
  return showModalBottomSheet<(bool, int?)>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('Repos — $exerciseName', style: Theme.of(c).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Lancé quand tu coches une série de cet exercice.', style: Theme.of(c).textTheme.bodySmall),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: Text('Par défaut (${formatClock(defaultSeconds)})'),
                  selected: current == null,
                  onSelected: (_) => Navigator.of(c).pop((true, null)),
                ),
                for (final int s in kRestPresets)
                  ChoiceChip(label: Text(formatClock(s)), selected: s == current, onSelected: (_) => Navigator.of(c).pop((true, s))),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

const List<double> _kBars = <double>[20, 15, 10, 0];

/// Disques par côté pour chaque charge différente de l'exercice.
Future<void> showPlates(BuildContext context, List<WorkoutSet> sets, {required double bar, required ValueChanged<double> onBar}) {
  final List<double> weights = <double>{
    for (final WorkoutSet s in sets)
      if (s.weightKg != null && s.weightKg! > 0) s.weightKg!,
  }.toList()..sort();
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext c) {
      double b = bar;
      return StatefulBuilder(
        builder: (BuildContext c, StateSetter set) {
          final TextTheme t = Theme.of(c).textTheme;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text('Disques par côté', style: t.titleMedium),
                  const SizedBox(height: 12),
                  SegmentedButton<double>(
                    showSelectedIcon: false,
                    segments: <ButtonSegment<double>>[
                      for (final double v in _kBars) ButtonSegment<double>(value: v, label: Text(v == 0 ? 'Sans barre' : 'Barre ${formatKg(v)}')),
                    ],
                    selected: <double>{b},
                    onSelectionChanged: (Set<double> s) {
                      set(() => b = s.first);
                      onBar(s.first);
                    },
                  ),
                  const SizedBox(height: 12),
                  if (weights.isEmpty) const Text('Saisis une charge pour voir les disques.'),
                  for (final double w in weights)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SizedBox(width: 72, child: Text('${formatKg(w)} kg', style: t.titleSmall)),
                          Expanded(child: Text(_platesText(w, b), style: t.bodyMedium)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

String _platesText(double total, double bar) {
  final List<double>? p = platesPerSide(total, bar);
  if (p == null) return total < bar ? 'Sous le poids de la barre' : 'Impossible avec les disques standard';
  if (p.isEmpty) return 'Barre seule';
  return p.map(formatKg).join(' + ');
}
