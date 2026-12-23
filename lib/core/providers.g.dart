// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(appDatabase)
final appDatabaseProvider = AppDatabaseProvider._();

final class AppDatabaseProvider
    extends $FunctionalProvider<AppDatabase, AppDatabase, AppDatabase>
    with $Provider<AppDatabase> {
  AppDatabaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appDatabaseProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appDatabaseHash();

  @$internal
  @override
  $ProviderElement<AppDatabase> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AppDatabase create(Ref ref) {
    return appDatabase(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppDatabase value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppDatabase>(value),
    );
  }
}

String _$appDatabaseHash() => r'8c7fb583737b35e44dd8ca0588453404ef77bcc3';

@ProviderFor(repository)
final repositoryProvider = RepositoryProvider._();

final class RepositoryProvider
    extends
        $FunctionalProvider<MuscuRepository, MuscuRepository, MuscuRepository>
    with $Provider<MuscuRepository> {
  RepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'repositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$repositoryHash();

  @$internal
  @override
  $ProviderElement<MuscuRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  MuscuRepository create(Ref ref) {
    return repository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MuscuRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MuscuRepository>(value),
    );
  }
}

String _$repositoryHash() => r'f98f1e2fa1c0909a35f7c6e44c4f02aef4963988';

@ProviderFor(exercises)
final exercisesProvider = ExercisesProvider._();

final class ExercisesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Exercise>>,
          List<Exercise>,
          Stream<List<Exercise>>
        >
    with $FutureModifier<List<Exercise>>, $StreamProvider<List<Exercise>> {
  ExercisesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'exercisesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$exercisesHash();

  @$internal
  @override
  $StreamProviderElement<List<Exercise>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<Exercise>> create(Ref ref) {
    return exercises(ref);
  }
}

String _$exercisesHash() => r'7e46dd5c06d3b5380be57becb38b477483309cfe';

@ProviderFor(exercise)
final exerciseProvider = ExerciseFamily._();

final class ExerciseProvider
    extends
        $FunctionalProvider<AsyncValue<Exercise?>, Exercise?, Stream<Exercise?>>
    with $FutureModifier<Exercise?>, $StreamProvider<Exercise?> {
  ExerciseProvider._({
    required ExerciseFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'exerciseProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$exerciseHash();

  @override
  String toString() {
    return r'exerciseProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<Exercise?> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<Exercise?> create(Ref ref) {
    final argument = this.argument as String;
    return exercise(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ExerciseProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$exerciseHash() => r'5c2883f36310e3ebb8fe1f8271028ec51b837072';

final class ExerciseFamily extends $Family
    with $FunctionalFamilyOverride<Stream<Exercise?>, String> {
  ExerciseFamily._()
    : super(
        retry: null,
        name: r'exerciseProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  ExerciseProvider call(String id) =>
      ExerciseProvider._(argument: id, from: this);

  @override
  String toString() => r'exerciseProvider';
}

@ProviderFor(routines)
final routinesProvider = RoutinesProvider._();

final class RoutinesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Routine>>,
          List<Routine>,
          Stream<List<Routine>>
        >
    with $FutureModifier<List<Routine>>, $StreamProvider<List<Routine>> {
  RoutinesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'routinesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$routinesHash();

  @$internal
  @override
  $StreamProviderElement<List<Routine>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<Routine>> create(Ref ref) {
    return routines(ref);
  }
}

String _$routinesHash() => r'47409a3e203e6efc6f652a65de9f54a070c57cc5';

@ProviderFor(activeWorkout)
final activeWorkoutProvider = ActiveWorkoutProvider._();

final class ActiveWorkoutProvider
    extends
        $FunctionalProvider<AsyncValue<Workout?>, Workout?, Stream<Workout?>>
    with $FutureModifier<Workout?>, $StreamProvider<Workout?> {
  ActiveWorkoutProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activeWorkoutProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activeWorkoutHash();

  @$internal
  @override
  $StreamProviderElement<Workout?> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<Workout?> create(Ref ref) {
    return activeWorkout(ref);
  }
}

String _$activeWorkoutHash() => r'a4741f912b0f60e56a7535b98487b341a8e6b842';

@ProviderFor(history)
final historyProvider = HistoryProvider._();

final class HistoryProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<WorkoutSummary>>,
          List<WorkoutSummary>,
          Stream<List<WorkoutSummary>>
        >
    with
        $FutureModifier<List<WorkoutSummary>>,
        $StreamProvider<List<WorkoutSummary>> {
  HistoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'historyProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$historyHash();

  @$internal
  @override
  $StreamProviderElement<List<WorkoutSummary>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<WorkoutSummary>> create(Ref ref) {
    return history(ref);
  }
}

String _$historyHash() => r'318ab22c84ad68b6a4b3c016bc4d9dea26a1d4ec';

@ProviderFor(bodyProfile)
final bodyProfileProvider = BodyProfileProvider._();

final class BodyProfileProvider
    extends
        $FunctionalProvider<
          AsyncValue<BodyProfile>,
          BodyProfile,
          FutureOr<BodyProfile>
        >
    with $FutureModifier<BodyProfile>, $FutureProvider<BodyProfile> {
  BodyProfileProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bodyProfileProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bodyProfileHash();

  @$internal
  @override
  $FutureProviderElement<BodyProfile> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<BodyProfile> create(Ref ref) {
    return bodyProfile(ref);
  }
}

String _$bodyProfileHash() => r'95830ee82770a7ca40a8a9e20a5e0ae8c1e66421';

@ProviderFor(statRows)
final statRowsProvider = StatRowsProvider._();

final class StatRowsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<StatRow>>,
          List<StatRow>,
          Stream<List<StatRow>>
        >
    with $FutureModifier<List<StatRow>>, $StreamProvider<List<StatRow>> {
  StatRowsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'statRowsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$statRowsHash();

  @$internal
  @override
  $StreamProviderElement<List<StatRow>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<StatRow>> create(Ref ref) {
    return statRows(ref);
  }
}

String _$statRowsHash() => r'6d0c968d44c134e715e59e7d24896e7e04585d23';

@ProviderFor(workoutDetail)
final workoutDetailProvider = WorkoutDetailFamily._();

final class WorkoutDetailProvider
    extends
        $FunctionalProvider<
          AsyncValue<WorkoutDetail?>,
          WorkoutDetail?,
          Stream<WorkoutDetail?>
        >
    with $FutureModifier<WorkoutDetail?>, $StreamProvider<WorkoutDetail?> {
  WorkoutDetailProvider._({
    required WorkoutDetailFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'workoutDetailProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$workoutDetailHash();

  @override
  String toString() {
    return r'workoutDetailProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<WorkoutDetail?> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<WorkoutDetail?> create(Ref ref) {
    final argument = this.argument as String;
    return workoutDetail(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is WorkoutDetailProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$workoutDetailHash() => r'74692a3ba60915f1d39885bf99ab419372f0efae';

final class WorkoutDetailFamily extends $Family
    with $FunctionalFamilyOverride<Stream<WorkoutDetail?>, String> {
  WorkoutDetailFamily._()
    : super(
        retry: null,
        name: r'workoutDetailProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  WorkoutDetailProvider call(String id) =>
      WorkoutDetailProvider._(argument: id, from: this);

  @override
  String toString() => r'workoutDetailProvider';
}

@ProviderFor(previousSets)
final previousSetsProvider = PreviousSetsFamily._();

final class PreviousSetsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<WorkoutSet>>,
          List<WorkoutSet>,
          FutureOr<List<WorkoutSet>>
        >
    with $FutureModifier<List<WorkoutSet>>, $FutureProvider<List<WorkoutSet>> {
  PreviousSetsProvider._({
    required PreviousSetsFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: null,
         name: r'previousSetsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$previousSetsHash();

  @override
  String toString() {
    return r'previousSetsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<WorkoutSet>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<WorkoutSet>> create(Ref ref) {
    final argument = this.argument as (String, String);
    return previousSets(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is PreviousSetsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$previousSetsHash() => r'781373579570357e1c2d97e2613e9f784199db6e';

final class PreviousSetsFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<WorkoutSet>>,
          (String, String)
        > {
  PreviousSetsFamily._()
    : super(
        retry: null,
        name: r'previousSetsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PreviousSetsProvider call(String exerciseId, String workoutId) =>
      PreviousSetsProvider._(argument: (exerciseId, workoutId), from: this);

  @override
  String toString() => r'previousSetsProvider';
}

@ProviderFor(exerciseStats)
final exerciseStatsProvider = ExerciseStatsFamily._();

final class ExerciseStatsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ExerciseSessionStat>>,
          List<ExerciseSessionStat>,
          FutureOr<List<ExerciseSessionStat>>
        >
    with
        $FutureModifier<List<ExerciseSessionStat>>,
        $FutureProvider<List<ExerciseSessionStat>> {
  ExerciseStatsProvider._({
    required ExerciseStatsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'exerciseStatsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$exerciseStatsHash();

  @override
  String toString() {
    return r'exerciseStatsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<ExerciseSessionStat>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ExerciseSessionStat>> create(Ref ref) {
    final argument = this.argument as String;
    return exerciseStats(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ExerciseStatsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$exerciseStatsHash() => r'2ae91db4249ed842ddc31d709b7c03c0b841c9ee';

final class ExerciseStatsFamily extends $Family
    with
        $FunctionalFamilyOverride<FutureOr<List<ExerciseSessionStat>>, String> {
  ExerciseStatsFamily._()
    : super(
        retry: null,
        name: r'exerciseStatsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  ExerciseStatsProvider call(String exerciseId) =>
      ExerciseStatsProvider._(argument: exerciseId, from: this);

  @override
  String toString() => r'exerciseStatsProvider';
}

/// Records à battre pour l'exercice dans la séance [workoutId] (séances terminées commencées avant elle).

@ProviderFor(exerciseBests)
final exerciseBestsProvider = ExerciseBestsFamily._();

/// Records à battre pour l'exercice dans la séance [workoutId] (séances terminées commencées avant elle).

final class ExerciseBestsProvider
    extends
        $FunctionalProvider<
          AsyncValue<ExerciseBests>,
          ExerciseBests,
          FutureOr<ExerciseBests>
        >
    with $FutureModifier<ExerciseBests>, $FutureProvider<ExerciseBests> {
  /// Records à battre pour l'exercice dans la séance [workoutId] (séances terminées commencées avant elle).
  ExerciseBestsProvider._({
    required ExerciseBestsFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: null,
         name: r'exerciseBestsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$exerciseBestsHash();

  @override
  String toString() {
    return r'exerciseBestsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<ExerciseBests> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ExerciseBests> create(Ref ref) {
    final argument = this.argument as (String, String);
    return exerciseBests(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is ExerciseBestsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$exerciseBestsHash() => r'f2ec33eb1807e9c99c6f5f6e71fd28c67f593a4b';

/// Records à battre pour l'exercice dans la séance [workoutId] (séances terminées commencées avant elle).

final class ExerciseBestsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<ExerciseBests>, (String, String)> {
  ExerciseBestsFamily._()
    : super(
        retry: null,
        name: r'exerciseBestsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Records à battre pour l'exercice dans la séance [workoutId] (séances terminées commencées avant elle).

  ExerciseBestsProvider call(String exerciseId, String workoutId) =>
      ExerciseBestsProvider._(argument: (exerciseId, workoutId), from: this);

  @override
  String toString() => r'exerciseBestsProvider';
}

/// Durée de repos propre à l'exercice (null : durée par défaut).

@ProviderFor(exerciseRest)
final exerciseRestProvider = ExerciseRestFamily._();

/// Durée de repos propre à l'exercice (null : durée par défaut).

final class ExerciseRestProvider
    extends $FunctionalProvider<AsyncValue<int?>, int?, FutureOr<int?>>
    with $FutureModifier<int?>, $FutureProvider<int?> {
  /// Durée de repos propre à l'exercice (null : durée par défaut).
  ExerciseRestProvider._({
    required ExerciseRestFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'exerciseRestProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$exerciseRestHash();

  @override
  String toString() {
    return r'exerciseRestProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<int?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<int?> create(Ref ref) {
    final argument = this.argument as String;
    return exerciseRest(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ExerciseRestProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$exerciseRestHash() => r'1d6f156f90544ea9b03e4a274d7e912365d92d6c';

/// Durée de repos propre à l'exercice (null : durée par défaut).

final class ExerciseRestFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<int?>, String> {
  ExerciseRestFamily._()
    : super(
        retry: null,
        name: r'exerciseRestProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Durée de repos propre à l'exercice (null : durée par défaut).

  ExerciseRestProvider call(String exerciseId) =>
      ExerciseRestProvider._(argument: exerciseId, from: this);

  @override
  String toString() => r'exerciseRestProvider';
}

@ProviderFor(workoutRecap)
final workoutRecapProvider = WorkoutRecapFamily._();

final class WorkoutRecapProvider
    extends
        $FunctionalProvider<
          AsyncValue<WorkoutRecap>,
          WorkoutRecap,
          FutureOr<WorkoutRecap>
        >
    with $FutureModifier<WorkoutRecap>, $FutureProvider<WorkoutRecap> {
  WorkoutRecapProvider._({
    required WorkoutRecapFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'workoutRecapProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$workoutRecapHash();

  @override
  String toString() {
    return r'workoutRecapProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<WorkoutRecap> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<WorkoutRecap> create(Ref ref) {
    final argument = this.argument as String;
    return workoutRecap(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is WorkoutRecapProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$workoutRecapHash() => r'8151967238e64a4ed784b1e4f3579afc81055ccf';

final class WorkoutRecapFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<WorkoutRecap>, String> {
  WorkoutRecapFamily._()
    : super(
        retry: null,
        name: r'workoutRecapProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  WorkoutRecapProvider call(String workoutId) =>
      WorkoutRecapProvider._(argument: workoutId, from: this);

  @override
  String toString() => r'workoutRecapProvider';
}
