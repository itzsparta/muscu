// test/next_changes_card_test.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/core/utils/training_stats.dart';
import 'package:muscu/features/stats/presentation/providers/strength_rows.dart';
import 'package:muscu/features/stats/presentation/widgets/next_changes_card.dart';

Exercise _ex(String id, String name, String muscle) =>
    Exercise(id: id, name: name, muscle: muscle, equipment: 'barre', notes: '', updatedAt: 0, deleted: false, dirty: false);

void main() {
  final DateTime now = DateTime.now();
  // 5 séances tous les 3 jours, 5 séries chacune : 85 × 8 puis 90 × 8 (3 séances sans progrès), ou une charge qui monte.
  List<StatRow> rows(String ex, String muscle, {bool stalled = true, int sets = 5, int reps = 8}) => <StatRow>[
    for (int i = 0; i < 5; i++)
      for (int k = 0; k < sets; k++)
        StatRow(
          workoutId: '$ex$i',
          startTs: now.subtract(Duration(days: 12 - 3 * i)).millisecondsSinceEpoch ~/ 1000,
          muscle: muscle,
          kind: 'normal',
          weightKg: stalled ? (i == 0 ? 85 : 90) : 20 + 2.5 * i,
          reps: reps,
          exerciseId: ex,
        ),
  ];

  Future<void> pump(WidgetTester tester, List<StatRow> all, List<Exercise> exercises) async {
    await tester.pumpWidget(const SizedBox()); // nouvelle ProviderScope : les overrides ne changent pas sur place
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          strengthRowsProvider.overrideWith((Ref ref) async => all),
          statRowsProvider.overrideWith((Ref ref) => Stream<List<StatRow>>.value(all)),
          exercisesProvider.overrideWith((Ref ref) => Stream<List<Exercise>>.value(exercises)),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: NextChangesCard())),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('À changer : exercices bloqués avec leur action, décharge quand la majorité bloque', (WidgetTester tester) async {
    await pump(
      tester,
      <StatRow>[...rows('dc', 'pectoraux'), ...rows('sq', 'quadriceps'), ...rows('rw', 'dos'), ...rows('cu', 'biceps', stalled: false)],
      <Exercise>[_ex('dc', 'Développé couché', 'pectoraux'), _ex('sq', 'Squat', 'quadriceps'), _ex('rw', 'Rowing', 'dos'), _ex('cu', 'Curl', 'biceps')],
    );
    expect(find.textContaining('Semaine de décharge : 3 exercices sur 4 bloqués'), findsOneWidget);
    expect(find.text('Développé couché'), findsOneWidget);
    expect(find.text('Curl'), findsNothing); // progresse
    expect(find.text('depuis 3 séances'), findsNWidgets(3));
    expect(find.text('Passe en 10–12 reps vers 85,5 kg'), findsNWidgets(3));
  });

  testWidgets('À changer : un seul exercice bloqué, pas de décharge ; tout progresse, pas de carte', (WidgetTester tester) async {
    final List<Exercise> ex = <Exercise>[_ex('dc', 'Développé couché', 'pectoraux'), _ex('cu', 'Curl', 'biceps')];
    await pump(tester, <StatRow>[...rows('dc', 'pectoraux'), ...rows('cu', 'biceps', stalled: false)], ex);
    expect(find.text('Développé couché'), findsOneWidget);
    expect(find.textContaining('décharge'), findsNothing);
    await pump(tester, rows('cu', 'biceps', stalled: false), ex);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('À changer : muscle sous la cible, séries à ajouter à chaque séance', (WidgetTester tester) async {
    // Quadriceps : 1 série par séance, 5 séances en 13 jours, soit 2,7 séries et 2,7 séances par semaine.
    await pump(tester, rows('sq', 'quadriceps', stalled: false, sets: 1), <Exercise>[_ex('sq', 'Squat', 'quadriceps')]);
    expect(find.text('quadriceps'), findsOneWidget);
    expect(find.text('2,7 séries et 2,7 séances par semaine : +8, soit +3 à chaque séance qui le travaille'), findsOneWidget);
    expect(find.textContaining('Plateau'), findsNothing);
  });

  testWidgets('À changer : haut de plage atteint, « Monte la charge » comme le détail, hors du compte de la décharge', (WidgetTester tester) async {
    await pump(
      tester,
      <StatRow>[
        for (final String e in <String>['a', 'b', 'c']) ...rows(e, 'épaules', reps: 12),
      ],
      <Exercise>[
        for (final String e in <String>['a', 'b', 'c']) _ex(e, 'Exercice $e', 'épaules'),
      ],
    );
    expect(find.text('Monte la charge : 90 kg × 12 sur toutes les séries'), findsNWidgets(3));
    expect(find.textContaining('décharge'), findsNothing);
  });
}
