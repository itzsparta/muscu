// test/workout_flow_test.dart
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/media/exercise_media.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/core/router/app_router.dart';

void main() {
  testWidgets('séance vide : ajouter un exercice, saisir et valider une série, terminer', (WidgetTester tester) async {
    await initializeDateFormatting('fr_FR');
    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final ProviderContainer container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      // Pas de réseau ni de cache disque en test : aucune animation.
      exerciseMediaIndexProvider.overrideWith((_) async => ExerciseMediaIndex(<String, String>{})),
    ]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(builder: (BuildContext context, WidgetRef ref, Widget? _) => MaterialApp.router(routerConfig: ref.watch(appRouterProvider))),
      ),
    );
    Future<void> settle() async {
      for (int i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();

    await tester.tap(find.text('Démarrer une séance vide'));
    await settle();
    expect(find.text('Ajouter un exercice'), findsOneWidget);

    await tester.tap(find.text('Ajouter un exercice'));
    await settle();
    await tester.enterText(find.byType(TextField).first, 'couché');
    await settle();
    await tester.tap(find.text('Développé couché').first);
    await settle();
    expect(find.text('PRÉCÉDENT'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), '80');
    await tester.enterText(find.byType(TextField).at(1), '5');
    await tester.tap(find.byTooltip('Valider la série'));
    await settle();

    final Workout w = (await tester.runAsync<Workout?>(() => MuscuRepository(db).activeWorkout()))!;
    final WorkoutDetail d = (await tester.runAsync<WorkoutDetail?>(() => MuscuRepository(db).watchWorkoutDetail(w.id).first))!;
    expect(d.blocks.single.sets.single.weightKg, 80);
    expect(d.blocks.single.sets.single.reps, 5);
    expect(d.blocks.single.sets.single.done, isTrue);

    await tester.tap(find.text('Terminer'));
    await settle();
    final List<WorkoutSummary> h = (await tester.runAsync<List<WorkoutSummary>>(() => MuscuRepository(db).history()))!;
    expect(h.single.sets, 1);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.runAsync(db.close);
  });

  testWidgets('terminer : une série remplie mais non cochée peut être validée plutôt que perdue', (WidgetTester tester) async {
    await initializeDateFormatting('fr_FR');
    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final ProviderContainer container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      // Pas de réseau ni de cache disque en test : aucune animation.
      exerciseMediaIndexProvider.overrideWith((_) async => ExerciseMediaIndex(<String, String>{})),
    ]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(builder: (BuildContext context, WidgetRef ref, Widget? _) => MaterialApp.router(routerConfig: ref.watch(appRouterProvider))),
      ),
    );
    Future<void> settle() async {
      for (int i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    await tester.tap(find.text('Démarrer une séance vide'));
    await settle();
    await tester.tap(find.text('Ajouter un exercice'));
    await settle();
    await tester.enterText(find.byType(TextField).first, 'couché');
    await settle();
    await tester.tap(find.text('Développé couché').first);
    await settle();
    await tester.tap(find.text('Ajouter une série'));
    await settle();
    await tester.tap(find.text('Ajouter une série'));
    await settle();

    // Série 1 cochée, série 2 remplie sans coche (oubli), série 3 vide.
    await tester.enterText(find.byType(TextField).at(0), '80');
    await tester.enterText(find.byType(TextField).at(1), '5');
    await tester.tap(find.byTooltip('Valider la série').first);
    await settle();
    // Le repos lancé annonce la série suivante, à la charge que l'on vient de faire (exercice sans historique).
    expect(find.text('Ensuite : Développé couché · 80 kg × 5'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(2), '80');
    await tester.enterText(find.byType(TextField).at(3), '4');
    await settle();
    await tester.enterText(find.byType(TextField).at(4), '');
    await tester.enterText(find.byType(TextField).at(5), '');
    await settle();

    await tester.tap(find.text('Terminer'));
    await settle();
    expect(find.text('1 série(s) remplie(s) mais non cochée(s). 1 série(s) vide(s) seront retirées.'), findsOneWidget);
    await tester.tap(find.text('Les valider'));
    await settle();

    final List<WorkoutSummary> h = (await tester.runAsync<List<WorkoutSummary>>(() => MuscuRepository(db).history()))!;
    expect(h.single.sets, 2);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.runAsync(db.close);
  });

  testWidgets('correction d’une séance terminée : une série ajoutée non cochée n’est pas perdue en silence sur OK', (WidgetTester tester) async {
    await initializeDateFormatting('fr_FR');
    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final MuscuRepository repo = MuscuRepository(db);
    late String w;
    await tester.runAsync(() async {
      w = await repo.startWorkout(name: 'Passée');
      await repo.addExerciseToWorkout(w, 'seed-0', sets: 1);
      final WorkoutSet s = (await repo.watchWorkoutDetail(w).first)!.blocks.single.sets.single;
      await repo.updateSet(s, weightKg: const Value<double?>(80), reps: const Value<int?>(5), done: true);
      await repo.finishWorkout(w);
    });
    final ProviderContainer container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      exerciseMediaIndexProvider.overrideWith((_) async => ExerciseMediaIndex(<String, String>{})),
    ]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(builder: (BuildContext context, WidgetRef ref, Widget? _) => MaterialApp.router(routerConfig: ref.watch(appRouterProvider))),
      ),
    );
    Future<void> settle() async {
      for (int i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    container.read(appRouterProvider).go('/historique');
    await settle();
    container.read(appRouterProvider).push('/workout/$w');
    await settle();
    // Série oubliée ajoutée en correction : recopiée de la précédente (80 × 5), jamais cochée.
    await tester.tap(find.text('Ajouter une série'));
    await settle();
    await tester.tap(find.text('OK'));
    await settle();
    expect(find.text('1 série(s) remplie(s) mais non cochée(s).'), findsOneWidget);
    await tester.tap(find.text('Les valider'));
    await settle();

    final WorkoutDetail d = (await tester.runAsync<WorkoutDetail?>(() => repo.watchWorkoutDetail(w).first))!;
    expect(d.blocks.single.sets.where((WorkoutSet s) => s.done).length, 2);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.runAsync(db.close);
  });
}
