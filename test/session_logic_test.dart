// test/session_logic_test.dart
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/utils/superset.dart';
import 'package:muscu/features/workout/presentation/providers/session_logic.dart';

void main() {
  late AppDatabase db;
  late MuscuRepository repo;
  late String w;

  setUp(() async {
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    repo = MuscuRepository(db);
    w = await repo.startWorkout();
    for (final String e in <String>['seed-0', 'seed-1', 'seed-2']) {
      await repo.addExerciseToWorkout(w, e, sets: 2);
    }
  });
  tearDown(() => db.close());

  Future<List<WorkoutExerciseBlock>> blocks() async => (await repo.watchWorkoutDetail(w).first)!.blocks;
  List<bool> links(List<WorkoutExerciseBlock> b) => supersetLinks(<int?>[for (final WorkoutExerciseBlock x in b) x.superset]);
  Future<(int, int)?> next() async {
    final List<WorkoutExerciseBlock> b = await blocks();
    return nextPendingSet(b, links(b));
  }

  Future<void> check(int block, int set) async => repo.updateSet((await blocks())[block].sets[set], done: true);

  test('sans superset : on finit un exercice avant le suivant', () async {
    expect(await next(), (0, 0));
    await check(0, 0);
    expect(await next(), (0, 1));
    await check(0, 1);
    expect(await next(), (1, 0));
  });

  test('superset : on alterne entre les deux exercices liés', () async {
    await repo.toggleSuperset(w, 0);
    await check(0, 0);
    expect(await next(), (1, 0));
    await check(1, 0);
    expect(await next(), (0, 1));
    await check(0, 1);
    await check(1, 1);
    expect(await next(), (2, 0));
    await check(2, 0);
    await check(2, 1);
    expect(await next(), isNull);
  });

  test('repos : on enchaîne dans un superset tant que l’exercice suivant attend, la série en trop repose', () async {
    await repo.toggleSuperset(w, 0);
    await repo.addSet(w, 0); // A : 3 séries, B : 2.
    Future<bool> rests(int i) async {
      final List<WorkoutExerciseBlock> b = await blocks();
      return restsAfter(b, links(b), i);
    }

    expect(await rests(0), isFalse);
    expect(await rests(1), isTrue);
    expect(await rests(2), isTrue);
    await check(1, 0);
    expect(await rests(0), isFalse);
    await check(1, 1);
    // B a fini : la 3e série de A n'enchaîne sur rien, elle lance le repos.
    expect(await rests(0), isTrue);
  });

  test('libellé : valeurs saisies, sinon séance précédente, sinon numéro de série', () async {
    final WorkoutExerciseBlock b = (await blocks()).first;
    final String name = b.exercise.name;
    expect(nextSetLabel(b, 1, <WorkoutSet>[]), 'Ensuite : $name · série 2');
    expect(
      nextSetLabel(b, 0, <WorkoutSet>[b.sets[0].copyWith(weightKg: const Value<double?>(82.5), reps: const Value<int?>(6))]),
      'Ensuite : $name · 82,5 kg × 6',
    );
    await repo.updateSet(b.sets[0], reps: const Value<int?>(12));
    final WorkoutExerciseBlock b2 = (await blocks()).first;
    expect(nextSetLabel(b2, 0, <WorkoutSet>[]), 'Ensuite : $name · 12 reps');
  });

  test('séries remplies non cochées : reps saisies seulement', () async {
    final WorkoutExerciseBlock b = (await blocks()).first;
    await repo.updateSet(b.sets[0], reps: const Value<int?>(8));
    await repo.updateSet(b.sets[1], weightKg: const Value<double?>(50));
    await repo.updateSet((await blocks())[1].sets[0], reps: const Value<int?>(5), done: true);
    expect(filledPendingSets(await blocks()).map((WorkoutSet s) => s.id), <String>[b.sets[0].id]);
  });

  group('valeurs proposées', () {
    WorkoutSet set(double? kg, int? reps, {String kind = 'normal', bool done = true}) =>
        WorkoutSet(id: 'x', workoutId: 'w', exerciseId: 'e', exerciseOrder: 0, setOrder: 0, kind: kind, weightKg: kg, reps: reps, done: done);
    final List<WorkoutSet> straight = <WorkoutSet>[set(100, 12), set(100, 11), set(100, 10)];
    final WorkoutSet todo = set(null, null, done: false);

    test('charge inchangée : la séance précédente telle quelle', () {
      expect(suggestedSet(<WorkoutSet>[set(100, 12), todo, todo], 1, straight), (kg: 100.0, reps: 11));
      expect(suggestedSet(<WorkoutSet>[todo, todo, todo], 0, straight), (kg: 100.0, reps: 12));
    });

    test('charge montée sur la série 1 : les suivantes suivent, sans reps de la dernière fois faites plus léger', () {
      final List<WorkoutSet> today = <WorkoutSet>[set(102.5, 10), todo, todo];
      expect(suggestedSet(today, 1, straight), (kg: 102.5, reps: 10));
      expect(suggestedSet(today, 2, straight), (kg: 102.5, reps: 10));
      // Charge baissée : les reps de la dernière fois restent l'objectif.
      expect(suggestedSet(<WorkoutSet>[set(95, 10), todo], 1, straight), (kg: 95.0, reps: 11));
    });

    test('pyramide décalée de l’écart du jour', () {
      final List<WorkoutSet> pyramid = <WorkoutSet>[set(100, 10), set(105, 8), set(110, 6)];
      expect(suggestedSet(<WorkoutSet>[set(100, 10), set(107.5, 8), todo], 2, pyramid), (kg: 112.5, reps: 6));
    });

    test('échauffement changé : les séries de travail ne bougent pas, un échauffement non plus', () {
      final List<WorkoutSet> prev = <WorkoutSet>[set(60, 10, kind: 'warmup'), set(80, 5, kind: 'warmup'), set(100, 8)];
      final List<WorkoutSet> today = <WorkoutSet>[set(70, 10, kind: 'warmup'), todo, todo];
      expect(suggestedSet(today, 1, prev), (kg: 80.0, reps: 5));
      expect(suggestedSet(today, 2, prev), (kg: 100.0, reps: 8));
      // Une dégressive garde sa charge même si la série de travail a monté.
      final List<WorkoutSet> withDrop = <WorkoutSet>[set(100, 8), set(70, 10, kind: 'drop')];
      expect(suggestedSet(<WorkoutSet>[set(105, 8), todo], 1, withDrop), (kg: 70.0, reps: 10));
    });

    test('série de plus que la dernière fois, ou exercice nouveau : la dernière série de travail du jour', () {
      expect(suggestedSet(<WorkoutSet>[set(100, 12), set(102.5, 9), set(102.5, 8), todo], 3, straight), (kg: 102.5, reps: 8));
      expect(suggestedSet(<WorkoutSet>[set(40, 15), todo], 1, <WorkoutSet>[]), (kg: 40.0, reps: 15));
      expect(suggestedSet(<WorkoutSet>[set(40, 15, kind: 'warmup'), todo], 1, <WorkoutSet>[]), (kg: null, reps: null));
    });

    test('une série non validée ou un écart négatif extrême ne décalent pas à tort', () {
      expect(suggestedSet(<WorkoutSet>[set(120, 5, done: false), todo, todo], 1, straight), (kg: 100.0, reps: 11));
      expect(suggestedSet(<WorkoutSet>[set(0, 12), todo], 1, <WorkoutSet>[set(20, 12), set(10, 12)]), (kg: 10.0, reps: 12));
    });

    test('libellé « Ensuite » : même charge que celle proposée dans la ligne', () async {
      final WorkoutExerciseBlock b = (await blocks()).first;
      await repo.updateSet(b.sets[0], weightKg: const Value<double?>(105), reps: const Value<int?>(9), done: true);
      final WorkoutExerciseBlock b2 = (await blocks()).first;
      final List<WorkoutSet> prev = <WorkoutSet>[set(102.5, 10), set(102.5, 9)];
      expect(nextSetLabel(b2, 1, prev), 'Ensuite : ${b2.exercise.name} · 105 kg × 9');
    });
  });
}
