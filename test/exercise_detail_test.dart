// test/exercise_detail_test.dart
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/media/exercise_media.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/features/exercises/presentation/screens/exercise_detail_screen.dart';

WorkoutSet _s(double? kg, int reps, {String kind = 'normal', double? rpe}) => WorkoutSet(
  id: '$kg-$reps-$kind',
  workoutId: 'w',
  exerciseId: 'e',
  exerciseOrder: 0,
  setOrder: 0,
  kind: kind,
  weightKg: kg,
  reps: reps,
  rpe: rpe,
  done: true,
);

void main() {
  test('séries de la dernière séance en ligne : échauffements exclus, réserve si saisie, poids du corps sans charge', () {
    expect(formatSetsLine(<WorkoutSet>[_s(40, 10, kind: 'warmup'), _s(80, 10, rpe: 8), _s(82.5, 9), _s(null, 12)]), '80 × 10 (RIR 2) · 82,5 × 9 · 12');
    expect(formatSetsLine(<WorkoutSet>[]), '');
  });

  testWidgets('plateau : l\'action remplace l\'objectif d\'une rep de plus dans « Prochaine séance »', (WidgetTester tester) async {
    await initializeDateFormatting('fr_FR');
    // Largeur du téléphone (384 dp) : un débordement du texte du plateau ferait échouer le test.
    tester.view.physicalSize = const Size(384, 832) * 2.8125;
    tester.view.devicePixelRatio = 2.8125;
    addTearDown(tester.view.reset);
    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final MuscuRepository repo = MuscuRepository(db);
    late String ex;
    await tester.runAsync(() async {
      ex = await repo.saveExercise(name: 'Développé couché', muscle: 'pectoraux', equipment: 'barre');
      // 85 × 8 puis 4 séances à 90 × 8, tous les 2 jours : 3 séances sans progrès, pectoraux à 13,5 séries par semaine.
      for (int i = 0; i < 5; i++) {
        final String w = await repo.startWorkout();
        await repo.addExerciseToWorkout(w, ex, sets: 5);
        for (final WorkoutSet s in (await repo.watchWorkoutDetail(w).first)!.blocks.single.sets) {
          await repo.updateSet(s, weightKg: Value<double?>(i == 0 ? 85 : 90), reps: const Value<int?>(8), done: true);
        }
        await repo.finishWorkout(w);
        await (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(w))).write(
          WorkoutsCompanion(startTs: Value<int>(DateTime.now().subtract(Duration(days: 12 - 2 * i)).millisecondsSinceEpoch ~/ 1000)),
        );
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db), exerciseMediaIndexProvider.overrideWith((_) async => ExerciseMediaIndex(<String, String>{}))],
        child: MaterialApp(home: ExerciseDetailScreen(exerciseId: ex)),
      ),
    );
    for (int i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Passe en 10–12 reps vers 85,5 kg'), findsOneWidget);
    expect(find.text('Plateau : 3 séances sans dépasser 114 kg (1RM estimé)'), findsOneWidget);
    expect(find.textContaining('Objectif'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
}
