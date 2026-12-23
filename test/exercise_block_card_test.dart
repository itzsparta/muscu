// test/exercise_block_card_test.dart
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/media/exercise_media.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/features/workout/presentation/widgets/exercise_block_card.dart';

void main() {
  Future<void> removeWith(WidgetTester tester, {required bool doneSet, required bool confirm, required int expectedSets}) async {
    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final MuscuRepository repo = MuscuRepository(db);
    late WorkoutDetail d;
    await tester.runAsync(() async {
      final String w = await repo.startWorkout(name: 'Test');
      await repo.addExerciseToWorkout(w, 'seed-0', sets: 2);
      final WorkoutSet first = (await repo.watchWorkoutDetail(w).first)!.blocks.first.sets.first;
      if (doneSet) await repo.updateSet(first, weightKg: const Value<double?>(80), reps: const Value<int?>(8), done: true);
      d = (await repo.watchWorkoutDetail(w).first)!;
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db), exerciseMediaIndexProvider.overrideWith((_) async => ExerciseMediaIndex(<String, String>{}))],
        child: MaterialApp(
          home: Scaffold(
            body: ListView(
              children: <Widget>[ExerciseBlockCard(workout: d.workout, block: d.blocks.first)],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Retirer l'exercice"));
    await tester.pumpAndSettle();
    if (doneSet) {
      expect(find.text('1 série(s) validée(s) seront effacées.'), findsOneWidget);
      await tester.tap(find.text(confirm ? 'Retirer' : 'Garder'));
      await tester.pumpAndSettle();
    } else {
      expect(find.byType(AlertDialog), findsNothing);
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    final List<WorkoutSet> left = (await tester.runAsync(() => db.select(db.workoutSets).get()))!;
    expect(left.length, expectedSets);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  }

  testWidgets('retirer un exercice avec une série validée demande confirmation : Garder ne touche à rien', (WidgetTester tester) async {
    await removeWith(tester, doneSet: true, confirm: false, expectedSets: 2);
  });

  testWidgets('retirer un exercice avec une série validée, confirmé', (WidgetTester tester) async {
    await removeWith(tester, doneSet: true, confirm: true, expectedSets: 0);
  });

  testWidgets('retirer un exercice sans série validée : aucune question', (WidgetTester tester) async {
    await removeWith(tester, doneSet: false, confirm: true, expectedSets: 0);
  });
}
