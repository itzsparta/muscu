// test/routine_edit_test.dart
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/features/routines/presentation/screens/routine_edit_screen.dart';

void main() {
  late AppDatabase db;
  late MuscuRepository repo;
  late String id;

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Accueil factice, puis ouverture de l'éditeur sur la routine « Push ».
  Future<void> open(WidgetTester tester) async {
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    repo = MuscuRepository(db);
    await tester.runAsync(() async {
      id = await repo.saveRoutine(
        name: 'Push',
        items: const <RoutineItem>[RoutineItem(exerciseId: 'seed-0', sets: 3)],
      );
    });
    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext c, GoRouterState s) => const Scaffold(body: Text('accueil')),
        ),
        GoRoute(
          path: '/routine/edit',
          builder: (BuildContext c, GoRouterState s) => RoutineEditScreen(routineId: s.uri.queryParameters['id']),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    router.push('/routine/edit?id=$id');
    await settle(tester);
    expect(find.text('Push'), findsOneWidget);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  }

  Future<String?> savedName(WidgetTester tester) async => (await tester.runAsync(() => repo.routine(id)))?.name;

  testWidgets('retour sans modification : quitte directement', (WidgetTester tester) async {
    await open(tester);
    await tester.pageBack();
    await settle(tester);
    expect(find.text('accueil'), findsOneWidget);
    await close(tester);
  });

  testWidgets('retour avec modification : quitter sans enregistrer garde l\'ancien nom', (WidgetTester tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'Push lourd');
    await tester.pageBack();
    await settle(tester);
    expect(find.text('Modifications non enregistrées'), findsOneWidget);
    await tester.tap(find.text('Quitter sans enregistrer'));
    await settle(tester);
    expect(find.text('accueil'), findsOneWidget);
    expect(await savedName(tester), 'Push');
    await close(tester);
  });

  testWidgets('retour avec modification : enregistrer', (WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Une série de plus'));
    await tester.enterText(find.byType(TextField), 'Push lourd');
    await tester.pageBack();
    await settle(tester);
    await tester.tap(find.text('Enregistrer').last);
    await settle(tester);
    expect(find.text('accueil'), findsOneWidget);
    final Routine? r = await tester.runAsync<Routine?>(() => repo.routine(id));
    expect(r?.name, 'Push lourd');
    expect(RoutineItem.listFromJson(r!.itemsJson).single.sets, 4);
    await close(tester);
  });

  testWidgets('supprimer demande confirmation', (WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Supprimer'));
    await settle(tester);
    await tester.tap(find.text('Annuler'));
    await settle(tester);
    expect((await tester.runAsync(() => repo.routine(id)))?.deleted, isFalse);
    await tester.tap(find.byTooltip('Supprimer'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await settle(tester);
    expect(find.text('accueil'), findsOneWidget);
    expect((await tester.runAsync(() => repo.routine(id)))?.deleted, isTrue);
    await close(tester);
  });
}
