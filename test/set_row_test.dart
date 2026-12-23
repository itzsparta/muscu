// test/set_row_test.dart
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/features/workout/presentation/widgets/set_row.dart';

/// Base en mémoire avec une séance d'une série vierge de l'exercice seed-0.
Future<(AppDatabase, WorkoutSet)> _oneSet(WidgetTester tester) async {
  final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
  final MuscuRepository repo = MuscuRepository(db);
  late WorkoutSet current;
  await tester.runAsync(() async {
    final String w = await repo.startWorkout(name: 'Test');
    await repo.addExerciseToWorkout(w, 'seed-0', sets: 1);
    current = (await repo.watchWorkoutDetail(w).first)!.blocks.first.sets.first;
  });
  return (db, current);
}

Widget _app(AppDatabase db, Widget child) => ProviderScope(
  overrides: [appDatabaseProvider.overrideWithValue(db)],
  child: MaterialApp(home: Scaffold(body: child)),
);

Future<WorkoutSet> _saved(WidgetTester tester, AppDatabase db, String id) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pump();
  return await tester.runAsync(() => (db.select(db.workoutSets)..where(($WorkoutSetsTable t) => t.id.equals(id))).getSingle()) as WorkoutSet;
}

void main() {
  testWidgets('cocher une série normale reprend le type échauffement de la précédente', (WidgetTester tester) async {
    final (AppDatabase db, WorkoutSet current) = await _oneSet(tester);
    final WorkoutSet previous = current.copyWith(id: 'prev', kind: 'warmup', weightKg: const Value<double?>(40), reps: const Value<int?>(10), done: true);
    await tester.pumpWidget(_app(db, SetRow(set: current, label: '1', previous: previous, active: false, startsRest: false)));
    await tester.tap(find.byTooltip('Valider la série'));
    final WorkoutSet saved = await _saved(tester, db, current.id);
    expect(saved.kind, 'warmup');
    expect(saved.done, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  testWidgets('une série précédente en échec ne rend pas la série en échec', (WidgetTester tester) async {
    final (AppDatabase db, WorkoutSet current) = await _oneSet(tester);
    final WorkoutSet failure = current.copyWith(id: 'prev', kind: 'failure', reps: const Value<int?>(6), done: true);
    await tester.pumpWidget(_app(db, SetRow(set: current, label: '1', previous: failure, active: false, startsRest: false)));
    await tester.tap(find.byTooltip('Valider la série'));
    expect((await _saved(tester, db, current.id)).kind, 'normal');

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  testWidgets('clavier : Suivant passe aux reps, OK valide la série', (WidgetTester tester) async {
    final (AppDatabase db, WorkoutSet current) = await _oneSet(tester);
    await tester.pumpWidget(_app(db, SetRow(set: current, label: '1', previous: null, active: false, startsRest: false)));
    await tester.enterText(find.byType(TextField).first, '60');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    final EditableText reps = tester.widget<EditableText>(find.byType(EditableText).last);
    expect(reps.focusNode.hasFocus, isTrue);
    await tester.enterText(find.byType(TextField).last, '10');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    final WorkoutSet saved = await _saved(tester, db, current.id);
    expect(saved.weightKg, 60);
    expect(saved.reps, 10);
    expect(saved.done, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  testWidgets('glisser une série validée demande confirmation avant de la supprimer', (WidgetTester tester) async {
    final (AppDatabase db, WorkoutSet current) = await _oneSet(tester);
    final WorkoutSet done = current.copyWith(done: true, weightKg: const Value<double?>(80), reps: const Value<int?>(8));
    await tester.runAsync(() => (db.update(db.workoutSets)..where(($WorkoutSetsTable t) => t.id.equals(done.id))).write(done));
    await tester.pumpWidget(_app(db, SetRow(set: done, label: '1', previous: null, active: false, startsRest: false)));

    await tester.drag(find.text('1'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer la série validée ?'), findsOneWidget);
    await tester.tap(find.text('Garder'));
    await tester.pumpAndSettle();
    expect(find.byType(SetRow), findsOneWidget);
    expect((await _saved(tester, db, done.id)).done, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  testWidgets('cocher reprend la valeur grisée de chaque champ laissé vide', (WidgetTester tester) async {
    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final MuscuRepository repo = MuscuRepository(db);
    late WorkoutSet current, previous;
    await tester.runAsync(() async {
      final String w = await repo.startWorkout(name: 'Test');
      await repo.addExerciseToWorkout(w, 'seed-0', sets: 1);
      current = (await repo.watchWorkoutDetail(w).first)!.blocks.first.sets.first;
    });
    previous = current.copyWith(id: 'prev', weightKg: const Value<double?>(80), reps: const Value<int?>(8), done: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(
            body: SetRow(set: current, label: '1', previous: previous, active: false, startsRest: false),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, '85');
    await tester.tap(find.byTooltip('Valider la série'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    final WorkoutSet saved =
        await tester.runAsync(() => (db.select(db.workoutSets)..where(($WorkoutSetsTable t) => t.id.equals(current.id))).getSingle()) as WorkoutSet;
    expect(saved.weightKg, 85);
    expect(saved.reps, 8);
    expect(saved.done, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  testWidgets('la valeur proposée (charge du jour) remplace celle de la séance précédente, colonne PRÉCÉDENT inchangée', (WidgetTester tester) async {
    final (AppDatabase db, WorkoutSet current) = await _oneSet(tester);
    final WorkoutSet previous = current.copyWith(id: 'prev', weightKg: const Value<double?>(102.5), reps: const Value<int?>(10), done: true);
    await tester.pumpWidget(_app(db, SetRow(set: current, label: '2', previous: previous, active: false, startsRest: false, hint: (kg: 105, reps: 10))));
    expect(find.text('102,5 × 10'), findsOneWidget);
    expect(find.text('105'), findsOneWidget);
    await tester.tap(find.byTooltip('Valider la série'));
    final WorkoutSet saved = await _saved(tester, db, current.id);
    expect(saved.weightKg, 105);
    expect(saved.reps, 10);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  testWidgets('un appui sur PRÉCÉDENT n’écrase pas une série déjà validée', (WidgetTester tester) async {
    final (AppDatabase db, WorkoutSet current) = await _oneSet(tester);
    final WorkoutSet done = current.copyWith(done: true, weightKg: const Value<double?>(80), reps: const Value<int?>(8));
    await tester.runAsync(() => (db.update(db.workoutSets)..where(($WorkoutSetsTable t) => t.id.equals(done.id))).write(done));
    final WorkoutSet previous = current.copyWith(id: 'prev', weightKg: const Value<double?>(70), reps: const Value<int?>(10), done: true);
    await tester.pumpWidget(_app(db, SetRow(set: done, label: '1', previous: previous, active: false, startsRest: false)));
    await tester.tap(find.text('70 × 10'));
    final WorkoutSet saved = await _saved(tester, db, done.id);
    expect(saved.weightKg, 80);
    expect(saved.reps, 8);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
}
