// test/flows/seance_outils_flow_test.dart
// Parcours 2 : en séance, superset, remplacement d'exercice, suppression d'une série validée, ajout d'exercice.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/utils/superset.dart';
import 'package:muscu/features/workout/presentation/providers/rest_timer.dart';

import 'flow_harness.dart';

/// Routine enregistrée puis démarrée depuis l'écran Séance (bouton ▶ de la carte) : (app, séance, routine).
Future<(ProviderContainer, Workout, String)> startRoutine(WidgetTester tester, AppDatabase db, String name, List<RoutineItem> items) async {
  final String routineId = await dbRun(tester, () => MuscuRepository(db).saveRoutine(name: name, items: items));
  final ProviderContainer app = await launchApp(tester, db);
  await tester.tap(find.byTooltip('Démarrer'));
  await settle(tester);
  return (app, (await activeWorkout(tester, db))!, routineId);
}

Future<List<RoutineItem>> routineItems(WidgetTester tester, AppDatabase db, String id) async =>
    RoutineItem.listFromJson((await dbRun(tester, () => MuscuRepository(db).routine(id)))!.itemsJson);

List<int?> groupsOf(WorkoutDetail d) => <int?>[for (final WorkoutExerciseBlock b in d.blocks) b.superset];

/// Badge (numéro) de la série [setId], pas la puce « En réserve » de même chiffre.
Finder badgeOf(String setId, String label) => find.descendant(
  of: find.descendant(of: find.byKey(ValueKey<String>(setId)), matching: find.byTooltip('Type de série (appui long : supprimer)')),
  matching: find.text(label),
);

void main() {
  testWidgets('superset par le menu : pas de repos entre les deux, alternance, lien gardé dans la séance et la routine', (WidgetTester tester) async {
    tallPhone(tester);
    final AppDatabase db = openDb();
    final (ProviderContainer app, Workout w, String routineId) = await startRoutine(tester, db, 'Haut', const <RoutineItem>[
      RoutineItem(exerciseId: kBench, sets: 2),
      RoutineItem(exerciseId: kDbRow, sets: 2),
    ]);

    await blockMenu(tester, 0, "Superset avec l'exercice suivant");
    final WorkoutDetail linked = await detailOf(tester, db, w.id);
    expect(groupsOf(linked), <int?>[0, 0]);
    expect(find.text('SUPERSET A'), findsOneWidget);
    final List<WorkoutSet> bench = linked.blocks[0].sets;
    final List<WorkoutSet> row = linked.blocks[1].sets;

    await typeSet(tester, bench[0].id, '60', '10');
    expect(app.read(restTimerProvider).running, isFalse, reason: 'on enchaîne sur le rowing sans repos');
    await typeSet(tester, row[0].id, '30', '10');
    expect(app.read(restTimerProvider).running, isTrue, reason: 'repos après le dernier exercice du superset');
    // Sans historique, « Ensuite » propose la charge du jour (série 1).
    expect(find.text('Ensuite : Développé couché · 60 kg × 10'), findsOneWidget);
    await typeSet(tester, bench[1].id, '60', '10');
    await typeSet(tester, row[1].id, '30', '10');

    await tester.tap(find.text('Terminer'));
    await settle(tester);
    expect(find.text('Mettre à jour la routine ?'), findsOneWidget);
    await tester.tap(find.text('Mettre à jour'));
    await settle(tester);

    final WorkoutDetail d = await detailOf(tester, db, w.id);
    expect((await workoutRow(tester, db, w.id)).endTs, isNotNull);
    expect(groupsOf(d), <int?>[0, 0]);
    expect(d.volumeKg, 2 * 60 * 10 + 2 * 30 * 10);
    final List<RoutineItem> items = await routineItems(tester, db, routineId);
    expect(<(String, int, int?)>[for (final RoutineItem i in items) (i.exerciseId, i.sets, i.superset)], <(String, int, int?)>[(kBench, 2, 0), (kDbRow, 2, 0)]);
    expect(find.text('Superset A'), findsNWidgets(2));

    await closeAll(tester, app, db);
  });

  testWidgets('remplacer un exercice sans série validée : remplacé sur place, superset gardé', (WidgetTester tester) async {
    tallPhone(tester);
    final AppDatabase db = openDb();
    final (ProviderContainer app, Workout w, _) = await startRoutine(tester, db, 'Haut', const <RoutineItem>[
      RoutineItem(exerciseId: kBench, sets: 2, superset: 0),
      RoutineItem(exerciseId: kDbRow, sets: 2, superset: 0),
    ]);
    final WorkoutSet typed = (await detailOf(tester, db, w.id)).blocks[0].sets.first;
    await typeSet(tester, typed.id, '60', '10', ok: false);

    await blockMenu(tester, 0, "Remplacer l'exercice");
    await pickExercise(tester, 'couché haltères', 'Développé couché haltères');

    final WorkoutDetail d = await detailOf(tester, db, w.id);
    expect(<String>[for (final WorkoutExerciseBlock b in d.blocks) b.exercise.id], <String>[kBenchDb, kDbRow]);
    expect(d.blocks[0].sets, hasLength(2));
    expect(d.blocks[0].sets.map((WorkoutSet s) => (s.weightKg, s.reps)), everyElement((null, null)), reason: 'charges de l\'ancien exercice vidées');
    expect(groupsOf(d), <int?>[0, 0]);
    expect(find.text('Développé couché haltères'), findsOneWidget);
    expect(find.text('SUPERSET A'), findsOneWidget);

    await closeAll(tester, app, db);
  });

  testWidgets('ajouter un exercice en cours de séance, terminer en gardant la routine', (WidgetTester tester) async {
    tallPhone(tester);
    final AppDatabase db = openDb();
    final (ProviderContainer app, Workout w, String routineId) = await startRoutine(tester, db, 'Couché', const <RoutineItem>[
      RoutineItem(exerciseId: kBench, sets: 1),
    ]);
    await typeSet(tester, (await detailOf(tester, db, w.id)).blocks.single.sets.single.id, '80', '5');

    await tester.tap(find.text('Ajouter un exercice'));
    await settle(tester);
    await pickExercise(tester, 'marteau', 'Curl marteau');
    final WorkoutDetail added = await detailOf(tester, db, w.id);
    expect(<String>[for (final WorkoutExerciseBlock b in added.blocks) b.exercise.name], <String>['Développé couché', 'Curl marteau']);
    expect(added.blocks[1].sets, hasLength(1));
    await typeSet(tester, added.blocks[1].sets.single.id, '14', '10');

    await tester.tap(find.text('Terminer'));
    await settle(tester);
    expect(find.text('Mettre à jour la routine ?'), findsOneWidget);
    await tester.tap(find.text('Garder la routine'));
    await settle(tester);

    final WorkoutDetail d = await detailOf(tester, db, w.id);
    expect((await workoutRow(tester, db, w.id)).endTs, isNotNull);
    expect(d.blocks.map((WorkoutExerciseBlock b) => b.sets.single.weightKg), <double>[80, 14]);
    expect((await routineItems(tester, db, routineId)).map((RoutineItem i) => i.exerciseId), <String>[kBench]);
    expect(find.text('14 kg × 10'), findsOneWidget);

    await closeAll(tester, app, db);
  });

  testWidgets('supprimer une série validée en la glissant : confirmée, retirée de la base et du volume', (WidgetTester tester) async {
    tallPhone(tester);
    final AppDatabase db = openDb();
    final (ProviderContainer app, Workout w, String routineId) = await startRoutine(tester, db, 'Couché', const <RoutineItem>[
      RoutineItem(exerciseId: kBench, sets: 3),
    ]);
    final List<WorkoutSet> sets = (await detailOf(tester, db, w.id)).blocks.single.sets;
    await typeSet(tester, sets[0].id, '80', '5');
    await typeSet(tester, sets[1].id, '85', '5');
    await typeSet(tester, sets[2].id, '80', '5');

    // La série 2 (85 kg) était une erreur de saisie.
    await tester.drag(badgeOf(sets[1].id, '2'), const Offset(-600, 0));
    await settle(tester);
    expect(find.text('Supprimer la série validée ?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await settle(tester);

    final WorkoutDetail d = await detailOf(tester, db, w.id);
    expect(d.blocks.single.sets.map((WorkoutSet s) => s.id), <String>[sets[0].id, sets[2].id]);
    expect(find.byKey(ValueKey<String>(sets[1].id)), findsNothing);
    expect(badgeOf(sets[2].id, '2'), findsOneWidget, reason: 'numérotation recalculée');
    expect(d.volumeKg, 2 * 80 * 5);

    await tester.tap(find.text('Terminer'));
    await settle(tester);
    await tester.tap(find.text('Garder la routine'));
    await settle(tester);
    expect(find.text('800 kg'), findsOneWidget);
    expect(find.text('85 kg × 5'), findsNothing);
    expect((await routineItems(tester, db, routineId)).single.sets, 3);

    await closeAll(tester, app, db);
  });

  group('remplacement en superset', () {
    testWidgets('remplacer un exercice d\'un superset après une série validée : le remplaçant reste lié au partenaire', (WidgetTester tester) async {
      tallPhone(tester);
      final AppDatabase db = openDb();
      final (ProviderContainer app, Workout w, _) = await startRoutine(tester, db, 'Haut', const <RoutineItem>[
        RoutineItem(exerciseId: kBench, sets: 2, superset: 0),
        RoutineItem(exerciseId: kDbRow, sets: 2, superset: 0),
      ]);
      final WorkoutDetail start = await detailOf(tester, db, w.id);
      await typeSet(tester, start.blocks[0].sets[0].id, '60', '10');
      await typeSet(tester, start.blocks[1].sets[0].id, '30', '10');

      // Banc pris après la première série : on passe aux haltères pour la suite du superset.
      await blockMenu(tester, 0, "Remplacer l'exercice");
      await pickExercise(tester, 'couché haltères', 'Développé couché haltères');

      final WorkoutDetail d = await detailOf(tester, db, w.id);
      expect(<String>[for (final WorkoutExerciseBlock b in d.blocks) b.exercise.id], <String>[kBench, kBenchDb, kDbRow]);
      expect(d.blocks[0].sets.single.done, isTrue, reason: 'la série faite reste sur le couché barre');
      expect(supersetLinks(groupsOf(d))[1], isTrue, reason: 'haltères puis rowing toujours enchaînés');
      expect(find.text('SUPERSET A'), findsOneWidget);

      await closeAll(tester, app, db);
    });
  });

  group('appui long', () {
    testWidgets('appui long sur le numéro d\'une série validée : propose la suppression', (WidgetTester tester) async {
      tallPhone(tester);
      final AppDatabase db = openDb();
      final (ProviderContainer app, Workout w, _) = await startRoutine(tester, db, 'Couché', const <RoutineItem>[RoutineItem(exerciseId: kBench, sets: 1)]);
      final WorkoutSet s = (await detailOf(tester, db, w.id)).blocks.single.sets.single;
      await typeSet(tester, s.id, '80', '5');

      await tester.longPress(badgeOf(s.id, '1'));
      await settle(tester);
      expect(find.text('Supprimer la série validée ?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await settle(tester);
      expect((await detailOf(tester, db, w.id)).blocks, isEmpty);

      await closeAll(tester, app, db);
    });
  });
}
