// test/routine_changes_test.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/core/utils/training_stats.dart';
import 'package:muscu/features/routines/domain/routine_changes.dart';
import 'package:muscu/features/stats/presentation/providers/strength_rows.dart';
import 'package:muscu/features/workout/presentation/screens/session_home_screen.dart';

Exercise _ex(String id, String name, String muscle) =>
    Exercise(id: id, name: name, muscle: muscle, equipment: 'barre', notes: '', updatedAt: 0, deleted: false, dirty: false);

void main() {
  final DateTime now = DateTime.now();
  // 5 séances tous les 3 jours, [sets] séries chacune : 85 puis 90 kg (3 séances sans progrès), ou une charge qui monte.
  List<StatRow> rows(String ex, String muscle, {bool stalled = true, int sets = 1, int reps = 8}) => <StatRow>[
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

  final Map<String, Exercise> exercises = <String, Exercise>{
    for (final Exercise e in <Exercise>[
      _ex('dc', 'Développé couché', 'pectoraux'),
      _ex('di', 'Développé incliné', 'pectoraux'),
      _ex('el', 'Élévations latérales', 'épaules'),
      _ex('sq', 'Squat', 'quadriceps'),
    ])
      e.id: e,
  };
  // Couché bloqué (fatigue), incliné bloqué en haut de plage (il ne manque que la charge), latérales en progrès,
  // squat bloqué hors de la routine. 1 série par séance : pectoraux, épaules et quadriceps sous 10 séries par semaine.
  final List<StatRow> all = <StatRow>[
    ...rows('dc', 'pectoraux'),
    ...rows('di', 'pectoraux', reps: 12),
    ...rows('el', 'épaules', stalled: false),
    ...rows('sq', 'quadriceps'),
  ];
  const List<RoutineItem> push = <RoutineItem>[
    RoutineItem(exerciseId: 'el', sets: 3),
    RoutineItem(exerciseId: 'dc', sets: 3),
    RoutineItem(exerciseId: 'di', sets: 3),
  ];

  test('conseils restreints à la routine : volume de ses muscles, puis plateaux dans son ordre', () {
    final ({bool deload, List<(String, String)> lines}) c = routineChanges(push, exercises, statRows: all, strengthRows: all, now: now);
    expect(c.deload, isFalse);
    expect(c.lines.map(((String, String) l) => l.$1), <String>['pectoraux', 'épaules', 'Développé couché', 'Développé incliné']);
    expect(c.lines[1].$2, contains('séries et'));
    expect(c.lines[2].$2, startsWith('Ajoute une série : pectoraux à'));
    expect(c.lines[3].$2, startsWith('Monte la charge'));
  });

  test('décharge conseillée : elle remplace les changements exercice par exercice', () {
    final List<StatRow> tired = <StatRow>[...rows('dc', 'pectoraux'), ...rows('el', 'épaules'), ...rows('sq', 'quadriceps')];
    final ({bool deload, List<(String, String)> lines}) c = routineChanges(push, exercises, statRows: tired, strengthRows: tired, now: now);
    expect(c.deload, isTrue);
    expect(c.lines, isEmpty);
  });

  testWidgets('accueil : changements de la routine suggérée, tout le détail dans son aperçu', (WidgetTester tester) async {
    await initializeDateFormatting('fr_FR');
    tester.view.physicalSize = const Size(384, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final int lastPush = now.subtract(const Duration(days: 3)).millisecondsSinceEpoch ~/ 1000;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routinesProvider.overrideWith(
            (Ref ref) => Stream<List<Routine>>.value(<Routine>[
              Routine(id: 'p', name: 'Push', itemsJson: RoutineItem.listToJson(push), updatedAt: 0, deleted: false, dirty: false),
            ]),
          ),
          historyProvider.overrideWith(
            (Ref ref) => Stream<List<WorkoutSummary>>.value(<WorkoutSummary>[
              WorkoutSummary(
                workout: Workout(id: 'w', name: 'Push', startTs: lastPush, endTs: lastPush + 3600, notes: '', updatedAt: 0, deleted: false, dirty: false),
                sets: 0,
                volumeKg: 0,
                exerciseNames: const <String>[],
              ),
            ]),
          ),
          activeWorkoutProvider.overrideWith((Ref ref) => Stream<Workout?>.value(null)),
          exercisesProvider.overrideWith((Ref ref) => Stream<List<Exercise>>.value(exercises.values.toList())),
          statRowsProvider.overrideWith((Ref ref) => Stream<List<StatRow>>.value(all)),
          strengthRowsProvider.overrideWith((Ref ref) async => all),
        ],
        child: const MaterialApp(home: SessionHomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Démarrer Push'), findsOneWidget);
    expect(find.text('À changer dans cette séance'), findsOneWidget);
    expect(find.textContaining('pectoraux : ', findRichText: true), findsOneWidget);
    expect(find.textContaining('Développé couché : Ajoute une série', findRichText: true), findsOneWidget);
    expect(find.textContaining('Développé incliné : ', findRichText: true), findsNothing, reason: '3 lignes au plus sur l\'accueil');
    expect(find.text('Et 1 autre dans l\'aperçu de la routine'), findsOneWidget);

    await tester.tap(find.text('Push'));
    await tester.pumpAndSettle();
    expect(find.text('À changer dans cette séance'), findsNWidgets(2));
    expect(find.textContaining('Développé incliné : Monte la charge', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
