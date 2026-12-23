// lib/features/exercises/presentation/providers/exercise_filter.dart
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/db/database.dart';
import '../../../../core/providers.dart';

part 'exercise_filter.g.dart';

class ExerciseFilterState {
  const ExerciseFilterState({this.query = '', this.muscle});

  final String query;
  final String? muscle;
}

@riverpod
class ExerciseFilter extends _$ExerciseFilter {
  @override
  ExerciseFilterState build() => const ExerciseFilterState();

  void setQuery(String q) => state = ExerciseFilterState(query: q, muscle: state.muscle);

  void setMuscle(String? m) => state = ExerciseFilterState(query: state.query, muscle: m);
}

String _fold(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[àâä]'), 'a')
    .replaceAll(RegExp('[îï]'), 'i')
    .replaceAll(RegExp('[ôö]'), 'o')
    .replaceAll(RegExp('[ùûü]'), 'u')
    .replaceAll('ç', 'c');

@riverpod
List<Exercise> filteredExercises(Ref ref) {
  final List<Exercise> all = ref.watch(exercisesProvider).value ?? <Exercise>[];
  final ExerciseFilterState f = ref.watch(exerciseFilterProvider);
  final String q = _fold(f.query.trim());
  return all
      .where((Exercise e) => (f.muscle == null || e.muscle == f.muscle) && (q.isEmpty || _fold(e.name).contains(q)))
      .toList();
}
