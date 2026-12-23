// test/strength_card_test.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/core/utils/training_stats.dart';
import 'package:muscu/features/stats/presentation/providers/strength_rows.dart';
import 'package:muscu/features/stats/presentation/widgets/strength_card.dart';

Exercise _ex(String id, String name) =>
    Exercise(id: id, name: name, muscle: 'pecs', equipment: 'barre', notes: '', updatedAt: 0, deleted: false, dirty: false);

void main() {
  testWidgets('carte Force : bilan hausse / stable / baisse et écart par exercice', (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    StatRow s(String ex, int daysAgo, double kg) => StatRow(
          workoutId: '$ex$daysAgo',
          startTs: now.subtract(Duration(days: daysAgo)).millisecondsSinceEpoch ~/ 1000,
          muscle: '',
          kind: 'normal',
          weightKg: kg,
          reps: 12,
          exerciseId: ex,
        );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          strengthRowsProvider.overrideWith((Ref ref) async => <StatRow>[
                s('dc', 30, 60), s('dc', 2, 65), // hausse
                s('sq', 30, 100), s('sq', 2, 101), // +1 % : stable
                s('del', 30, 50), s('del', 2, 50), // exercice supprimé : absent
              ]),
          exercisesProvider.overrideWith((Ref ref) => Stream<List<Exercise>>.value(<Exercise>[_ex('dc', 'Développé couché'), _ex('sq', 'Squat')])),
        ],
        child: const MaterialApp(home: Scaffold(body: StrengthCard())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 en hausse · 1 stable · 0 en baisse'), findsOneWidget);
    expect(find.text('Développé couché'), findsOneWidget);
    expect(find.text('+5 kg (+8 %)'), findsOneWidget);
    expect(find.text('+1 kg (+1 %)'), findsOneWidget);
    expect(find.textContaining('éq. 12 reps'), findsNWidgets(2));
  });
}
