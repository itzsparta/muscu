// test/workout_detail_test.dart
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/media/exercise_media.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/core/router/app_router.dart';
import 'package:muscu/features/history/presentation/widgets/exercise_comparison.dart';
import 'package:muscu/features/history/presentation/widgets/workout_text.dart';

WorkoutSet _s(double? kg, int reps, {String kind = 'normal', bool done = true, double? rpe}) => WorkoutSet(
  id: '$kg-$reps-$kind',
  workoutId: 'w',
  exerciseId: 'e',
  exerciseOrder: 0,
  setOrder: 0,
  kind: kind,
  weightKg: kg,
  reps: reps,
  rpe: rpe,
  done: done,
);

Exercise _e(String name) => Exercise(id: name, name: name, muscle: 'autre', equipment: 'autre', notes: '', updatedAt: 0, deleted: false, dirty: false);

void main() {
  group('comparaison avec la fois précédente', () {
    test('meilleure série : la plus lourde, puis le plus de reps ; échauffement, dégressive et non validée ignorées', () {
      expect(topSet(<WorkoutSet>[_s(120, 3, kind: 'warmup'), _s(100, 8), _s(100, 10), _s(110, 2, kind: 'drop'), _s(130, 5, done: false)]), (
        kg: 100.0,
        reps: 10,
      ));
      expect(topSet(<WorkoutSet>[_s(null, 12), _s(null, 15)]), (kg: 0.0, reps: 15));
      expect(topSet(<WorkoutSet>[_s(60, 10, kind: 'warmup')]), isNull);
    });

    test('charge en hausse ou en baisse : écart en kg', () {
      final ExerciseDelta up = compareExercise(<WorkoutSet>[_s(102.5, 8)], <WorkoutSet>[_s(100, 12)])!;
      expect((up.top, up.topSign), ('+2,5 kg', 1));
      expect(formatTopSet(up.before), '100 kg × 12');
      final ExerciseDelta down = compareExercise(<WorkoutSet>[_s(95, 12)], <WorkoutSet>[_s(100, 12)])!;
      expect((down.top, down.topSign), ('−5 kg', -1));
    });

    test('même charge : écart en reps, égalé sinon', () {
      expect(compareExercise(<WorkoutSet>[_s(100, 13)], <WorkoutSet>[_s(100, 12)])!.top, '+1 rep');
      expect(compareExercise(<WorkoutSet>[_s(100, 9)], <WorkoutSet>[_s(100, 12)])!.top, '−3 reps');
      final ExerciseDelta same = compareExercise(<WorkoutSet>[_s(100, 12)], <WorkoutSet>[_s(100, 12)])!;
      expect((same.top, same.topSign, same.volumePct), ('égalé', 0, 0));
      expect(formatTopSet(compareExercise(<WorkoutSet>[_s(null, 12)], <WorkoutSet>[_s(null, 10)])!.before), '10 reps');
    });

    test('volume en % hors échauffement, absent sans volume précédent', () {
      final ExerciseDelta d = compareExercise(
        <WorkoutSet>[_s(40, 10, kind: 'warmup'), _s(100, 10), _s(100, 10), _s(100, 7)],
        <WorkoutSet>[_s(100, 10), _s(100, 10), _s(100, 10)],
      )!;
      expect(d.volumePct, -10);
      expect(compareExercise(<WorkoutSet>[_s(null, 12)], <WorkoutSet>[_s(null, 10)])!.volumePct, isNull);
    });

    test('sans série de travail d’un côté : pas de comparaison', () {
      expect(compareExercise(<WorkoutSet>[_s(100, 10)], <WorkoutSet>[]), isNull);
      expect(compareExercise(<WorkoutSet>[_s(40, 10, kind: 'warmup')], <WorkoutSet>[_s(100, 10)]), isNull);
    });
  });

  test('copie en texte : séries validées, types en clair, réserve, poids du corps et notes', () async {
    await initializeDateFormatting('fr_FR');
    final int start = DateTime(2026, 12, 19, 18).millisecondsSinceEpoch ~/ 1000;
    final WorkoutDetail d = WorkoutDetail(
      workout: Workout(id: 'w', name: 'Push', startTs: start, endTs: start + 3900, notes: 'Bonne séance', updatedAt: 0, deleted: false, dirty: false),
      blocks: <WorkoutExerciseBlock>[
        WorkoutExerciseBlock(
          exercise: _e('Développé couché'),
          order: 0,
          sets: <WorkoutSet>[
            _s(40, 10, kind: 'warmup'),
            _s(100, 12, rpe: 8),
            _s(100, 11),
            _s(80, 8, kind: 'drop'),
            _s(100, 5, done: false),
          ],
        ),
        WorkoutExerciseBlock(exercise: _e('Tractions'), order: 1, sets: <WorkoutSet>[_s(null, 15)]),
        WorkoutExerciseBlock(exercise: _e('Oublié'), order: 2, sets: <WorkoutSet>[_s(50, 10, done: false)]),
      ],
    );
    expect(
      workoutAsText(d),
      'Push · sam. 19 déc. · 18:00\n'
      '1h05 · 5 séries · 2,9 t\n'
      '\n'
      'Développé couché\n'
      'Échauffement 40 kg × 10\n'
      '1. 100 kg × 12 · RIR 2\n'
      '2. 100 kg × 11\n'
      'Dégressive 80 kg × 8\n'
      '\n'
      'Tractions\n'
      '1. 15 reps\n'
      '\n'
      'Bonne séance',
    );
  });

  testWidgets('détail : chaque exercice se compare à la dernière séance terminée avant celle-ci', (WidgetTester tester) async {
    await initializeDateFormatting('fr_FR');
    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final MuscuRepository repo = MuscuRepository(db);
    // Séances du 1er, 8 et 15 décembre : la plus récente ne doit pas servir de référence à celle du 8.
    final List<String> ids = <String>[];
    await tester.runAsync(() async {
      for (final (int day, double kg) in <(int, double)>[(1, 100), (8, 102.5), (15, 90)]) {
        final String w = await repo.startWorkout(name: 'Push');
        await repo.addExerciseToWorkout(w, 'seed-0', sets: 3);
        final WorkoutDetail d = (await repo.watchWorkoutDetail(w).first)!;
        // Un échauffement puis deux séries de travail : hors volume et hors meilleure série.
        for (final (int i, WorkoutSet s) in d.blocks.single.sets.indexed) {
          await repo.updateSet(s, weightKg: Value<double?>(i == 0 ? 40 : kg), reps: const Value<int?>(10), kind: i == 0 ? 'warmup' : null, done: true);
        }
        await repo.finishWorkout(w);
        await repo.setWorkoutTimes(w, startTs: DateTime(2026, 12, day, 18).millisecondsSinceEpoch ~/ 1000);
        ids.add(w);
      }
    });
    final ProviderContainer container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db), exerciseMediaIndexProvider.overrideWith((_) async => ExerciseMediaIndex(<String, String>{}))],
    );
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

    final GoRouter router = container.read(appRouterProvider);
    router.go('/history/${ids[1]}');
    await settle();
    expect(find.textContaining(RegExp(r'Dernière fois \(1\sdéc\.\)\s:\s100\skg\s×\s10 · \+2,5\skg · volume\s\+3\s%')), findsOneWidget);
    // Séries numérotées 1, 2 après « É » ; le seul « 3 » est le nombre de séries de l'en-tête.
    expect(find.text('É'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    router.go('/history/${ids[0]}');
    await settle();
    expect(find.textContaining('Dernière fois'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.runAsync(db.close);
  });
}
