// test/flows/abandon_repos_flow_test.dart
// Parcours : repos lancé, app tuée, relancée sur l'accueil, séance abandonnée pour une autre : l'ancien repos ne sonne plus.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/features/workout/presentation/providers/rest_timer.dart';

import 'flow_harness.dart';

void main() {
  testWidgets('abandon depuis l\'accueil après redémarrage : repos coupé', (WidgetTester tester) async {
    tallPhone(tester);
    final AppDatabase db = openDb();
    await dbRun(
      tester,
      () => MuscuRepository(db).saveRoutine(
        name: 'Couché',
        items: const <RoutineItem>[RoutineItem(exerciseId: kBench, sets: 2)],
      ),
    );
    final ProviderContainer first = await launchApp(tester, db);
    await tester.tap(find.byTooltip('Démarrer'));
    await settle(tester);
    final Workout old = (await activeWorkout(tester, db))!;
    await typeSet(tester, (await detailOf(tester, db, old.id)).blocks.single.sets.first.id, '80', '5');
    expect(first.read(restTimerProvider).running, isTrue);

    await killApp(tester, first);
    final ProviderContainer second = await launchApp(tester, db);
    expect(find.text('EN COURS'), findsOneWidget);
    await tester.tap(find.byTooltip('Démarrer'));
    await settle(tester);
    await tester.tap(find.text('Abandonner'));
    await settle(tester);

    final Workout fresh = (await activeWorkout(tester, db))!;
    expect(fresh.id, isNot(old.id));
    expect(second.read(restTimerProvider).running, isFalse);
    expect(await dbRun(tester, () => db.getMeta('rest.end_ms')), '', reason: 'pas de repos restauré au prochain lancement');
    expect(find.text('Passer'), findsNothing);

    await closeAll(tester, second, db);
  });
}
