// test/routine_preview_test.dart
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/features/routines/presentation/screens/routine_edit_screen.dart';
import 'package:muscu/features/workout/presentation/screens/session_home_screen.dart';

void main() {
  late AppDatabase db;
  late MuscuRepository repo;
  late String seedName;

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Accueil avec la routine « Push » (2 exercices), puis ouverture de son aperçu.
  Future<void> openPreview(WidgetTester tester) async {
    await initializeDateFormatting('fr_FR');
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    repo = MuscuRepository(db);
    await tester.runAsync(() async {
      final List<Exercise> ex = await repo.watchExercises().first;
      seedName = ex.firstWhere((Exercise e) => e.id == 'seed-0').name;
      await repo.saveRoutine(
        name: 'Push',
        items: const <RoutineItem>[
          RoutineItem(exerciseId: 'seed-0', sets: 3),
          RoutineItem(exerciseId: 'seed-1', sets: 2),
        ],
      );
    });
    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(path: '/', builder: (BuildContext c, GoRouterState s) => const SessionHomeScreen()),
        GoRoute(
          path: '/routine/edit',
          builder: (BuildContext c, GoRouterState s) => RoutineEditScreen(routineId: s.uri.queryParameters['id'], copyFromId: s.uri.queryParameters['copy']),
        ),
        GoRoute(
          path: '/workout/:id',
          builder: (BuildContext c, GoRouterState s) => const Scaffold(body: Text('séance ouverte')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await settle(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Push'));
    await settle(tester);
    expect(find.text('2 exercices · 5 séries · jamais faite'), findsOneWidget);
    expect(find.text(seedName), findsWidgets);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  }

  testWidgets('aperçu : Démarrer lance la séance de la routine', (WidgetTester tester) async {
    await openPreview(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Démarrer'));
    await settle(tester);
    expect(find.text('séance ouverte'), findsOneWidget);
    expect((await tester.runAsync(repo.activeWorkout))?.name, 'Push');
    await close(tester);
  });

  testWidgets('aperçu : Dupliquer crée une copie sans toucher l\'original', (WidgetTester tester) async {
    await openPreview(tester);
    await tester.tap(find.byTooltip('Dupliquer'));
    await settle(tester);
    expect(find.text('Nouvelle routine'), findsOneWidget);
    expect(find.text('Push (copie)'), findsOneWidget);
    await tester.tap(find.text('Enregistrer'));
    await settle(tester);
    final List<Routine> all = (await tester.runAsync(() => repo.watchRoutines().first))!;
    expect(all.map((Routine r) => r.name), <String>['Push', 'Push (copie)']);
    expect(all[1].itemsJson, all[0].itemsJson);
    await close(tester);
  });
}
