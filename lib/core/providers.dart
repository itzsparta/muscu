// lib/core/providers.dart
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'db/database.dart';
import 'db/repository.dart';
import 'utils/muscle_potential.dart';
import 'utils/training_stats.dart';

part 'providers.g.dart';

@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  final AppDatabase db = AppDatabase();
  ref.onDispose(db.close);
  return db;
}

@Riverpod(keepAlive: true)
MuscuRepository repository(Ref ref) => MuscuRepository(ref.watch(appDatabaseProvider));

@riverpod
Stream<List<Exercise>> exercises(Ref ref) => ref.watch(repositoryProvider).watchExercises();

@riverpod
Stream<Exercise?> exercise(Ref ref, String id) => ref.watch(repositoryProvider).watchExercise(id);

@riverpod
Stream<List<Routine>> routines(Ref ref) => ref.watch(repositoryProvider).watchRoutines();

@riverpod
Stream<Workout?> activeWorkout(Ref ref) => ref.watch(repositoryProvider).watchActiveWorkout();

@riverpod
Stream<List<WorkoutSummary>> history(Ref ref) => ref.watch(repositoryProvider).watchHistory();

/// Taille, début de l'entraînement et ossature, saisis dans Stats (taille et début partent au serveur pour le widget).
class BodyProfile {
  const BodyProfile({this.heightCm, this.trainingStart, this.wristCm, this.ankleCm, this.bellies = MuscleBellies.medium});

  final double? heightCm;
  final DateTime? trainingStart;

  /// Tours de poignet et de cheville (cm) : plafond personnel de Casey Butt quand les deux sont saisis.
  final double? wristCm;
  final double? ankleCm;
  final MuscleBellies bellies;

  bool get complete => heightCm != null && trainingStart != null;
}

const String kHeightKey = 'profile.height_cm';
const String kTrainingStartKey = 'profile.training_start';
const String kWristKey = 'profile.wrist_cm';
const String kAnkleKey = 'profile.ankle_cm';
const String kBelliesKey = 'profile.muscle_bellies';

/// Bornes des tours (cm), mêmes que la synchro et le serveur : hors bornes, la valeur est ignorée.
bool validWrist(double? v) => v != null && v >= 12 && v <= 25;
bool validAnkle(double? v) => v != null && v >= 15 && v <= 35;

@riverpod
Future<BodyProfile> bodyProfile(Ref ref) async {
  final AppDatabase db = ref.watch(appDatabaseProvider);
  final double? wrist = double.tryParse(await db.getMeta(kWristKey) ?? '');
  final double? ankle = double.tryParse(await db.getMeta(kAnkleKey) ?? '');
  return BodyProfile(
    heightCm: double.tryParse(await db.getMeta(kHeightKey) ?? ''),
    trainingStart: DateTime.tryParse(await db.getMeta(kTrainingStartKey) ?? ''),
    wristCm: validWrist(wrist) ? wrist : null,
    ankleCm: validAnkle(ankle) ? ankle : null,
    bellies: MuscleBellies.values.asNameMap()[await db.getMeta(kBelliesKey)] ?? MuscleBellies.medium,
  );
}

@riverpod
Stream<List<StatRow>> statRows(Ref ref) => ref.watch(repositoryProvider).watchStatRows();

@riverpod
Stream<WorkoutDetail?> workoutDetail(Ref ref, String id) => ref.watch(repositoryProvider).watchWorkoutDetail(id);

@riverpod
Future<List<WorkoutSet>> previousSets(Ref ref, String exerciseId, String workoutId) =>
    ref.watch(repositoryProvider).previousSets(exerciseId, excludeWorkoutId: workoutId);

@riverpod
Future<List<ExerciseSessionStat>> exerciseStats(Ref ref, String exerciseId) async {
  // Recalcule quand l'historique change.
  await ref.watch(historyProvider.future);
  return ref.watch(repositoryProvider).exerciseStats(exerciseId);
}

/// Records à battre pour l'exercice dans la séance [workoutId] (séances terminées commencées avant elle).
@riverpod
Future<ExerciseBests> exerciseBests(Ref ref, String exerciseId, String workoutId) async {
  await ref.watch(historyProvider.future);
  final MuscuRepository repo = ref.watch(repositoryProvider);
  final AppDatabase db = repo.db;
  final Workout? w = await (db.select(db.workouts)..where(($WorkoutsTable t) => t.id.equals(workoutId))).getSingleOrNull();
  return repo.bests(exerciseId, excludeWorkoutId: workoutId, beforeTs: w?.startTs ?? 1 << 40);
}

/// Durée de repos propre à l'exercice (null : durée par défaut).
@riverpod
Future<int?> exerciseRest(Ref ref, String exerciseId) => ref.watch(repositoryProvider).exerciseRest(exerciseId);

@riverpod
Future<WorkoutRecap> workoutRecap(Ref ref, String workoutId) async {
  final WorkoutDetail? d = await ref.watch(workoutDetailProvider(workoutId).future);
  if (d == null) return const WorkoutRecap(records: <String>[]);
  return ref.watch(repositoryProvider).recap(d);
}
