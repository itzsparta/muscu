// test/flows/reprise_flow_test.dart
// Parcours 4 : séance en cours, l'app est tuée puis relancée (nouveau ProviderContainer, même base) : rien de perdu.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/features/workout/presentation/providers/rest_timer.dart';

import 'flow_harness.dart';

String fieldText(WidgetTester tester, String setId, int i) => tester.widget<TextField>(setFields(setId).at(i)).controller!.text;

void main() {
  testWidgets('séance reprise après redémarrage : séries validées et saisies gardées, chrono et repos cohérents', (WidgetTester tester) async {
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
    final Workout w = (await activeWorkout(tester, db))!;
    final List<WorkoutSet> sets = (await detailOf(tester, db, w.id)).blocks.single.sets;
    await typeSet(tester, sets[0].id, '80', '5');
    // Série 2 tapée, pas encore validée, quand le téléphone coupe l'app.
    await typeSet(tester, sets[1].id, '82,5', '4', ok: false);
    // Séance commencée il y a 1 h 02 min 30 s.
    final int startTs = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 3750;
    await dbRun(tester, () => MuscuRepository(db).setWorkoutTimes(w.id, startTs: startTs));
    await settle(tester);
    expect(find.text('1h02'), findsOneWidget);
    final DateTime restEnd = first.read(restTimerProvider).endAt!;
    expect(await dbRun(tester, () => db.getMeta('rest.end_ms')), '${restEnd.millisecondsSinceEpoch}');

    await killApp(tester, first);
    final ProviderContainer second = await launchApp(tester, db);

    // Accueil : la séance en cours est proposée, chrono compris.
    expect(find.text('EN COURS'), findsOneWidget);
    expect(find.text('Couché'), findsWidgets);
    expect(find.text('1h02'), findsOneWidget);
    await tester.tap(find.text('EN COURS'));
    await settle(tester);

    expect((await workoutRow(tester, db, w.id)).startTs, startTs);
    expect(find.text('1h02'), findsOneWidget);
    expect((fieldText(tester, sets[0].id, 0), fieldText(tester, sets[0].id, 1)), ('80', '5'));
    expect((fieldText(tester, sets[1].id, 0), fieldText(tester, sets[1].id, 1)), ('82,5', '4'));
    final List<WorkoutSet> saved = (await detailOf(tester, db, w.id)).blocks.single.sets;
    expect(<(double?, int?, bool)>[for (final WorkoutSet s in saved) (s.weightKg, s.reps, s.done)], <(double?, int?, bool)>[(80, 5, true), (82.5, 4, false)]);
    // Le repos reprend sur la même échéance.
    final RestState rest = second.read(restTimerProvider);
    expect(rest.endAt?.millisecondsSinceEpoch, restEnd.millisecondsSinceEpoch);
    expect(rest.running, isTrue);
    expect(find.text('Passer'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byKey(ValueKey<String>(sets[1].id)), matching: find.byTooltip('Valider la série')));
    await settle(tester);
    await tester.tap(find.text('Terminer'));
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    final Workout done = await workoutRow(tester, db, w.id);
    expect(done.endTs! - done.startTs, inInclusiveRange(3750, 3780), reason: 'durée comptée depuis le vrai début');
    expect((await detailOf(tester, db, w.id)).blocks.single.sets.map((WorkoutSet s) => (s.weightKg, s.reps, s.done)), <(double?, int?, bool)>[
      (80, 5, true),
      (82.5, 4, true),
    ]);
    expect(find.text('730 kg'), findsOneWidget);

    await closeAll(tester, second, db);
  });
}
