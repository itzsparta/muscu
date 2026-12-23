// test/flows/seance_routine_flow_test.dart
// Parcours 1 : démarrer une routine, saisir au clavier, valider avec « OK », terminer, relire la séance.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/features/workout/presentation/providers/rest_timer.dart';

import 'flow_harness.dart';

void main() {
  testWidgets('routine : clavier et « OK », terminer, séance en base avec volume et record, détail affiché', (WidgetTester tester) async {
    tallPhone(tester);
    final AppDatabase db = openDb();
    // Dernière séance « Push » il y a 3 jours : 2 × 70 × 5 au couché (700 kg).
    await seedFinished(tester, db, name: 'Push', exerciseId: kBench, sets: <(double, int)>[(70, 5), (70, 5)]);
    final String routineId = await dbRun(
      tester,
      () => MuscuRepository(db).saveRoutine(
        name: 'Push',
        items: const <RoutineItem>[
          RoutineItem(exerciseId: kBench, sets: 2),
          RoutineItem(exerciseId: kLateral, sets: 1),
        ],
      ),
    );
    final ProviderContainer app = await launchApp(tester, db);

    await tester.tap(find.byTooltip('Démarrer'));
    await settle(tester);
    final Workout w = (await activeWorkout(tester, db))!;
    expect(w.name, 'Push');
    final WorkoutDetail started = await detailOf(tester, db, w.id);
    expect(<String>[for (final WorkoutExerciseBlock b in started.blocks) b.exercise.id], <String>[kBench, kLateral]);
    final List<WorkoutSet> bench = started.blocks[0].sets;
    expect(bench, hasLength(2));
    // La séance précédente s'affiche en grisé.
    expect(find.text('70 × 5'), findsNWidgets(2));

    await typeSet(tester, bench[0].id, '80', '5');
    expect(find.text('🏆 Nouveau record !'), findsOneWidget);
    expect(app.read(restTimerProvider).running, isTrue, reason: '« OK » lance le repos');
    await typeSet(tester, bench[1].id, '82,5', '4');
    await typeSet(tester, started.blocks[1].sets.single.id, '10', '12');

    await tester.tap(find.text('Terminer'));
    await settle(tester);
    // Toutes les séries cochées et routine suivie : aucune question.
    expect(find.byType(AlertDialog), findsNothing);

    final Workout done = await workoutRow(tester, db, w.id);
    expect(done.endTs, isNotNull);
    expect(done.dirty, isTrue, reason: 'à pousser au serveur');
    final WorkoutDetail d = await detailOf(tester, db, w.id);
    expect(
      <List<(double?, int?, String, bool)>>[
        for (final WorkoutExerciseBlock b in d.blocks) <(double?, int?, String, bool)>[for (final WorkoutSet s in b.sets) (s.weightKg, s.reps, s.kind, s.done)],
      ],
      <List<(double?, int?, String, bool)>>[
        <(double?, int?, String, bool)>[(80, 5, 'normal', true), (82.5, 4, 'normal', true)],
        <(double?, int?, String, bool)>[(10, 12, 'normal', true)],
      ],
    );
    expect(d.volumeKg, 80 * 5 + 82.5 * 4 + 10 * 12);
    final WorkoutRecap recap = await dbRun(tester, () => MuscuRepository(db).recap(d));
    expect(recap.records, <String>['Développé couché']);
    expect(recap.previousVolumeKg, 700);
    final Routine routine = (await dbRun(tester, () => MuscuRepository(db).routine(routineId)))!;
    expect(RoutineItem.listFromJson(routine.itemsJson).map((RoutineItem i) => i.sets), <int>[2, 1]);
    expect(app.read(restTimerProvider).running, isFalse, reason: 'terminer coupe le repos');

    // « Terminer » ouvre le détail de la séance.
    expect(find.text('Push'), findsOneWidget);
    expect(find.text('850 kg'), findsOneWidget);
    expect(find.text('+21 % vs dernière'), findsOneWidget);
    expect(find.text('1 record battu'), findsOneWidget);
    expect(find.text('80 kg × 5'), findsOneWidget);
    expect(find.text('82,5 kg × 4'), findsOneWidget);
    expect(find.text('10 kg × 12'), findsOneWidget);

    await closeAll(tester, app, db);
  });

  group('routine', () {
    testWidgets('terminer en validant une série remplie non cochée : routine suivie, pas de mise à jour proposée', (WidgetTester tester) async {
      tallPhone(tester);
      final AppDatabase db = openDb();
      final String routineId = await dbRun(
        tester,
        () => MuscuRepository(db).saveRoutine(
          name: 'Couché',
          items: const <RoutineItem>[RoutineItem(exerciseId: kBench, sets: 2)],
        ),
      );
      final ProviderContainer app = await launchApp(tester, db);

      await tester.tap(find.byTooltip('Démarrer'));
      await settle(tester);
      final Workout w = (await activeWorkout(tester, db))!;
      final List<WorkoutSet> sets = (await detailOf(tester, db, w.id)).blocks.single.sets;
      await typeSet(tester, sets[0].id, '80', '5');
      // Dernière série faite, mais « OK » oublié.
      await typeSet(tester, sets[1].id, '80', '5', ok: false);

      await tester.tap(find.text('Terminer'));
      await settle(tester);
      expect(find.text('1 série(s) remplie(s) mais non cochée(s).'), findsOneWidget);
      await tester.tap(find.text('Les valider'));
      await settle(tester);

      // La séance validée suit la routine (2 séries) : rien à mettre à jour.
      expect(find.text('Mettre à jour la routine ?'), findsNothing);
      expect((await workoutRow(tester, db, w.id)).endTs, isNotNull);
      expect((await detailOf(tester, db, w.id)).blocks.single.sets.where((WorkoutSet s) => s.done), hasLength(2));
      final Routine routine = (await dbRun(tester, () => MuscuRepository(db).routine(routineId)))!;
      expect(RoutineItem.listFromJson(routine.itemsJson).single.sets, 2);

      await closeAll(tester, app, db);
    });

    testWidgets('« Les valider » reprend la charge proposée d\'une série où seules les reps sont saisies, comme « OK »', (WidgetTester tester) async {
      tallPhone(tester);
      final AppDatabase db = openDb();
      await seedFinished(tester, db, name: 'Couché', exerciseId: kBench, sets: <(double, int)>[(80, 5), (80, 5), (80, 5)]);
      await dbRun(
        tester,
        () => MuscuRepository(db).saveRoutine(
          name: 'Couché',
          items: const <RoutineItem>[RoutineItem(exerciseId: kBench, sets: 3)],
        ),
      );
      final ProviderContainer app = await launchApp(tester, db);
      await tester.tap(find.byTooltip('Démarrer'));
      await settle(tester);
      final Workout w = (await activeWorkout(tester, db))!;
      final List<WorkoutSet> sets = (await detailOf(tester, db, w.id)).blocks.single.sets;
      await typeSet(tester, sets[0].id, '82,5', '5');
      // Séries 2 et 3 faites, « OK » oublié : la 2 montée à 85 kg, la 3 avec les reps seules (charge en grisé).
      await typeSet(tester, sets[1].id, '85', '5', ok: false);
      await typeSet(tester, sets[2].id, '', '4', ok: false);

      await tester.tap(find.text('Terminer'));
      await settle(tester);
      expect(find.text('2 série(s) remplie(s) mais non cochée(s).'), findsOneWidget);
      await tester.tap(find.text('Les valider'));
      await settle(tester);

      expect((await workoutRow(tester, db, w.id)).endTs, isNotNull);
      final List<WorkoutSet> done = (await detailOf(tester, db, w.id)).blocks.single.sets;
      expect(
        <(double?, int?, bool)>[for (final WorkoutSet s in done) (s.weightKg, s.reps, s.done)],
        <(double?, int?, bool)>[(82.5, 5, true), (85, 5, true), (85, 4, true)],
        reason: 'la série 3 suit la montée de la série 2, comme si « OK » avait été tapé dans l\'ordre',
      );

      await closeAll(tester, app, db);
    });
  });
}
