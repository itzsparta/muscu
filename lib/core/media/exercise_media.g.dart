// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'exercise_media.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(exerciseMediaIndex)
final exerciseMediaIndexProvider = ExerciseMediaIndexProvider._();

final class ExerciseMediaIndexProvider
    extends
        $FunctionalProvider<
          AsyncValue<ExerciseMediaIndex>,
          ExerciseMediaIndex,
          FutureOr<ExerciseMediaIndex>
        >
    with
        $FutureModifier<ExerciseMediaIndex>,
        $FutureProvider<ExerciseMediaIndex> {
  ExerciseMediaIndexProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'exerciseMediaIndexProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$exerciseMediaIndexHash();

  @$internal
  @override
  $FutureProviderElement<ExerciseMediaIndex> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ExerciseMediaIndex> create(Ref ref) {
    return exerciseMediaIndex(ref);
  }
}

String _$exerciseMediaIndexHash() =>
    r'795fac110e558ca54521a4eb9a1160599151871c';
