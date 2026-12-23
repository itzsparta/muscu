// test/flows/flow_harness.dart
// Montage commun des parcours de bout en bout : vraie app (routeur, écrans, providers) sur une base Drift en mémoire.
import 'package:drift/drift.dart' hide isNull, isNotNull;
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

const String kBench = 'seed-0'; // Développé couché
const String kBenchDb = 'seed-2'; // Développé couché haltères
const String kDbRow = 'seed-10'; // Rowing haltère
const String kLateral = 'seed-17'; // Élévations latérales

AppDatabase openDb() => AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));

/// Écran haut : les listes paresseuses construisent toutes les lignes ; un tap qui rate sa cible fait échouer le test.
void tallPhone(WidgetTester tester) {
  WidgetController.hitTestWarningShouldBeFatal = true;
  tester.view.physicalSize = const Size(800, 2400); // police de test plus large que Roboto : pas de faux débordement
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Laisse la base (vraie asynchronie) et l'UI avancer. Jamais pumpAndSettle : chrono et repos tournent en continu.
Future<void> settle(WidgetTester tester, [int rounds = 8]) async {
  for (int i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lance l'app sur [db], comme à l'ouverture du téléphone (onglet Séance).
Future<ProviderContainer> launchApp(WidgetTester tester, AppDatabase db) async {
  await initializeDateFormatting('fr_FR');
  final ProviderContainer container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      // Pas de réseau ni de cache disque en test : aucune animation d'exercice.
      exerciseMediaIndexProvider.overrideWith((_) async => ExerciseMediaIndex(<String, String>{})),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: Consumer(builder: (BuildContext context, WidgetRef ref, Widget? _) => MaterialApp.router(routerConfig: ref.watch(appRouterProvider))),
    ),
  );
  await settle(tester);
  return container;
}

/// Ferme l'app (arbre démonté, providers détruits) sans fermer la base.
Future<void> killApp(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(const SizedBox());
  container.dispose();
}

Future<void> closeAll(WidgetTester tester, ProviderContainer container, AppDatabase db) async {
  await killApp(tester, container);
  await tester.runAsync(db.close);
}

Future<T> dbRun<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync<T>(f)) as T;

Future<Workout?> activeWorkout(WidgetTester tester, AppDatabase db) => dbRun(tester, () => MuscuRepository(db).activeWorkout());

Future<WorkoutDetail> detailOf(WidgetTester tester, AppDatabase db, String workoutId) async =>
    (await dbRun<WorkoutDetail?>(tester, () => MuscuRepository(db).watchWorkoutDetail(workoutId).first))!;

Future<Workout> workoutRow(WidgetTester tester, AppDatabase db, String id) =>
    dbRun(tester, () => (db.select(db.workouts)..where(($WorkoutsTable t) => t.id.equals(id))).getSingle());

/// Séance terminée [daysAgo] jours plus tôt, séries validées (kg, reps) sur un exercice.
Future<String> seedFinished(
  WidgetTester tester,
  AppDatabase db, {
  required String name,
  required String exerciseId,
  required List<(double, int)> sets,
  int daysAgo = 3,
}) => dbRun(tester, () async {
  final MuscuRepository repo = MuscuRepository(db);
  final String w = await repo.startWorkout(name: name);
  await repo.addExerciseToWorkout(w, exerciseId, sets: sets.length);
  final WorkoutDetail d = (await repo.watchWorkoutDetail(w).first)!;
  for (final (int i, WorkoutSet s) in d.blocks.single.sets.indexed) {
    await repo.updateSet(s, weightKg: Value<double?>(sets[i].$1), reps: Value<int?>(sets[i].$2), done: true);
  }
  await repo.finishWorkout(w);
  final int start = DateTime.now().subtract(Duration(days: daysAgo)).millisecondsSinceEpoch ~/ 1000;
  await repo.setWorkoutTimes(w, startTs: start, endTs: start + 3600);
  return w;
});

/// Champs kg et reps de la série [setId].
Finder setFields(String setId) => find.descendant(of: find.byKey(ValueKey<String>(setId)), matching: find.byType(TextField));

/// Saisie au clavier comme sur le téléphone : kg, « Suivant », reps, puis « OK » qui valide la série (si [ok]).
Future<void> typeSet(WidgetTester tester, String setId, String kg, String reps, {bool ok = true}) async {
  await tester.enterText(setFields(setId).at(0), kg);
  await tester.testTextInput.receiveAction(TextInputAction.next);
  await tester.pump();
  expect(tester.widget<TextField>(setFields(setId).at(1)).focusNode!.hasFocus, isTrue, reason: '« Suivant » passe aux reps');
  await tester.enterText(setFields(setId).at(1), reps);
  if (ok) await tester.testTextInput.receiveAction(TextInputAction.done);
  await settle(tester);
}

/// Ouvre le menu ⋮ du [index]-ième exercice de la séance et choisit [item].
Future<void> blockMenu(WidgetTester tester, int index, String item) async {
  await tester.tap(find.byType(PopupMenuButton<String>).at(index));
  await settle(tester);
  await tester.tap(find.text(item));
  await settle(tester);
}

/// Sélecteur d'exercice : recherche puis choix.
Future<void> pickExercise(WidgetTester tester, String query, String name) async {
  expect(find.text('Choisir un exercice'), findsOneWidget);
  await tester.enterText(find.byType(TextField).first, query);
  await settle(tester);
  await tester.tap(find.text(name).first);
  await settle(tester);
}
