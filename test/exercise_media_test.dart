// test/exercise_media_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/seed_exercises.dart';
import 'package:muscu/core/media/exercise_media.dart';

void main() {
  final Map<String, Object?> raw = jsonDecode(File('assets/exercise_media.json').readAsStringSync()) as Map<String, Object?>;
  final ExerciseMediaIndex index = ExerciseMediaIndex(raw.map((String k, Object? v) => MapEntry<String, String>(k, v! as String)));

  test('les exercices de départ ont une animation (sauf le rameur)', () {
    final List<String> missing = <String>[for (final (String n, _, _) in kSeedExercises) if (index.stemFor(n) == null) n];
    expect(missing, <String>['Rameur']);
  });

  test('noms Strong « Nom (Matériel) »', () {
    expect(index.stemFor('Bench Press (Barbell)'), index.stemFor('barbell bench press'));
    expect(index.stemFor('Lateral Raise (Dumbbell)'), index.stemFor('dumbbell lateral raise'));
    expect(index.stemFor('Pull Up'), isNotNull);
    expect(index.stemFor('Exercice inventé'), isNull);
  });
}
