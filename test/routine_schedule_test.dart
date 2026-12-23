// test/routine_schedule_test.dart
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/features/routines/domain/routine_schedule.dart';
import 'package:muscu/features/workout/presentation/screens/session_home_screen.dart';

Routine _r(String id, String name, [List<String> exerciseIds = const <String>[]]) => Routine(
  id: id,
  name: name,
  itemsJson: RoutineItem.listToJson(<RoutineItem>[for (final String e in exerciseIds) RoutineItem(exerciseId: e, sets: 3)]),
  updatedAt: 0,
  deleted: false,
  dirty: false,
);

Exercise _ex(String id) => Exercise(id: id, name: id, muscle: 'autre', equipment: '', notes: '', updatedAt: 0, deleted: false, dirty: false);

WorkoutSummary _w(String name, int startTs, [List<String> exerciseNames = const <String>[]]) => WorkoutSummary(
  workout: Workout(id: '$name-$startTs', name: name, startTs: startTs, endTs: startTs + 3600, notes: '', updatedAt: 0, deleted: false, dirty: false),
  sets: 0,
  volumeKg: 0,
  exerciseNames: exerciseNames,
);

void main() {
  final List<Routine> routines = <Routine>[_r('a', 'Push'), _r('b', 'Pull'), _r('c', 'Legs')];

  test('dernière séance par routine, nom sans casse ni espaces', () {
    final Map<String, int> last = lastDoneByRoutine(routines, <WorkoutSummary>[
      _w('push ', 100),
      _w('Push', 300),
      _w('Pull', 200),
      _w('Autre', 999),
    ], <String, Exercise>{});
    expect(last, <String, int>{'a': 300, 'b': 200});
  });

  test('séance sans nom de routine : comptée pour la routine dont elle partage la moitié des exercices', () {
    final Map<String, Exercise> ex = <String, Exercise>{
      for (final String id in <String>['Couché', 'Dips', 'Latérales', 'Tirage', 'Presse', 'Leg curl', 'Leg ext', 'Mollets']) id: _ex(id),
    };
    final List<Routine> ppl = <Routine>[
      _r('a', 'Push', <String>['Couché', 'Dips', 'Latérales']),
      _r('b', 'Pull', <String>['Tirage', 'Latérales']),
      _r('c', 'Legs', <String>['Presse', 'Leg curl', 'Leg ext', 'Mollets']),
    ];
    final Map<String, int> last = lastDoneByRoutine(ppl, <WorkoutSummary>[
      _w('Push', 100, <String>['Couché', 'Dips', 'Latérales']),
      // Jambes démarrées en séance vide, une machine changée : 3 exercices sur 4 en commun.
      _w('Séance', 400, <String>['presse', 'Leg curl', 'Leg ext', 'Fentes']),
      // Une seule machine en commun sur 4 : pas la séance « Push ».
      _w('Séance', 500, <String>['Couché', 'Curl', 'Abdos', 'Gainage']),
      // Latérales seules : la moitié de Pull, mais un exercice ne fait pas une séance.
      _w('Séance', 600, <String>['Latérales']),
    ], ex);
    expect(last, <String, int>{'a': 100, 'c': 400});
    expect(nextRoutine(ppl, last)?.id, 'a', reason: 'Legs faite à 400 : plus suggérée avant Push');
    // Deux routines aussi proches l'une que l'autre : on ne devine pas.
    final List<Routine> twins = <Routine>[
      _r('x', 'Haut A', <String>['Couché', 'Dips']),
      _r('y', 'Haut B', <String>['Couché', 'Dips']),
    ];
    expect(
      lastDoneByRoutine(twins, <WorkoutSummary>[
        _w('Séance', 700, <String>['Couché', 'Dips']),
      ], ex),
      isEmpty,
    );
  });

  test('suggère la routine faite il y a le plus longtemps, jamais une routine jamais faite', () {
    expect(nextRoutine(routines, <String, int>{'a': 300, 'b': 200})?.id, 'b');
    expect(nextRoutine(routines, <String, int>{}), isNull);
  });

  test('écart en jours de calendrier', () {
    final DateTime now = DateTime(2026, 3, 30, 8);
    int ts(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
    expect(formatAgo(ts(DateTime(2026, 3, 30, 7)), now), "aujourd'hui");
    // Veille au soir, malgré moins de 24 h et le passage à l'heure d'été du 29 mars.
    expect(formatAgo(ts(DateTime(2026, 3, 29, 23)), now), 'hier');
    expect(formatAgo(ts(DateTime(2026, 3, 26, 20)), now), 'il y a 4 j');
    expect(formatAgo(ts(DateTime(2026, 3, 9)), now), 'il y a 3 sem.');
  });

  testWidgets('écran Séance : bouton de la routine suggérée et date de dernière séance', (WidgetTester tester) async {
    await initializeDateFormatting('fr_FR');
    tester.view.physicalSize = const Size(384, 832);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final MuscuRepository repo = MuscuRepository(db);
    const String longName = 'Push Pull Legs – haut du corps lourd et épaules';
    await tester.runAsync(() async {
      final Routine r = (await repo.routine(
        await repo.saveRoutine(
          name: longName,
          items: const <RoutineItem>[RoutineItem(exerciseId: 'seed-0', sets: 3)],
        ),
      ))!;
      await repo.saveRoutine(name: 'Jambes', items: const <RoutineItem>[]);
      await repo.finishWorkout(await repo.startWorkout(routine: r));
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: SessionHomeScreen()),
      ),
    );
    for (int i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Démarrer $longName'), findsOneWidget);
    expect(find.text("Faite aujourd'hui"), findsOneWidget);
    expect(find.text('Jamais faite'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
}
