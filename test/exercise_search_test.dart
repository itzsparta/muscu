// test/exercise_search_test.dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/media/exercise_media.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/features/exercises/presentation/screens/exercises_screen.dart';

Exercise _e(String name, {String muscle = 'dos', String equipment = 'poulie'}) => Exercise(
  id: name,
  name: name,
  muscle: muscle,
  equipment: equipment,
  notes: '',
  updatedAt: 0,
  deleted: false,
  dirty: false,
);

List<String> _names(List<Exercise> l) => <String>[for (final Exercise e in l) e.name];

void main() {
  final List<Exercise> all = <Exercise>[
    _e('Développé couché', muscle: 'pectoraux', equipment: 'barre'),
    _e('Rowing coudes ouverts', equipment: 'barre'),
    _e('Tirage unilatéral poulie'),
    _e('turage unilatérale a la poulie'),
    _e('Curl marteau', muscle: 'biceps', equipment: 'haltères'),
  ];

  test('mots normalisés : accents, casse, pluriel, féminin et mots vides', () {
    expect(exerciseWords('Rowing COUDES ouverts'), exerciseWords('rowing coude ouvert'));
    expect(exerciseWords('Tirage unilatérale à la poulie'), exerciseWords('tirage unilateral poulie'));
  });

  test('recherche : accents et casse ignorés, mots dans n\'importe quel ordre', () {
    expect(_names(searchExercises(all, 'developpe')), <String>['Développé couché']);
    expect(_names(searchExercises(all, 'COUCHÉ dév')), <String>['Développé couché']);
    expect(_names(searchExercises(all, 'coude ouvert')), <String>['Rowing coudes ouverts']);
  });

  test('recherche : une faute de frappe tolérée, correspondances exactes en premier', () {
    expect(_names(searchExercises(all, 'tirage')), <String>[
      'Tirage unilatéral poulie',
      'turage unilatérale a la poulie',
    ]);
    expect(_names(searchExercises(all, 'turage')), <String>[
      'turage unilatérale a la poulie',
      'Tirage unilatéral poulie',
    ]);
    expect(_names(searchExercises(all, 'marteu')), <String>['Curl marteau']);
  });

  test('recherche : muscle et matériel trouvés, mots courts sans tolérance', () {
    expect(_names(searchExercises(all, 'biceps')), <String>['Curl marteau']);
    expect(_names(searchExercises(all, 'haltere')), <String>['Curl marteau']);
    expect(searchExercises(all, 'cur'), hasLength(1));
    expect(searchExercises(all, 'squat'), isEmpty);
    expect(searchExercises(all, '  '), hasLength(all.length));
  });

  test('doublons probables : pluriel, casse, mot vide et une faute de frappe', () {
    final Map<String, Exercise> d = probableDuplicates(<Exercise>[
      ...all,
      _e('rowing coude ouvert'),
      _e('Développé incliné haltères', muscle: 'pectoraux'),
      _e('Développé décliné haltères', muscle: 'pectoraux'),
      _e('Curl barre', muscle: 'biceps'),
      _e('Curl barre EZ', muscle: 'biceps'),
    ]);
    expect(d['Rowing coudes ouverts']?.name, 'rowing coude ouvert');
    expect(d['rowing coude ouvert']?.name, 'Rowing coudes ouverts');
    expect(d['turage unilatérale a la poulie']?.name, 'Tirage unilatéral poulie');
    expect(d.keys, isNot(contains('Développé incliné haltères')));
    expect(d.keys, isNot(contains('Curl barre')));
    expect(d.keys, isNot(contains('Curl marteau')));
    expect(d, hasLength(4));
  });

  testWidgets('liste : doublon signalé, puce Doublons qui isole les paires', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          exercisesProvider.overrideWith((_) => Stream<List<Exercise>>.value(all)),
          exerciseMediaIndexProvider.overrideWith((_) async => ExerciseMediaIndex(<String, String>{})),
        ],
        child: const MaterialApp(home: ExercisesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Doublon probable de « Tirage unilatéral poulie »', findRichText: true), findsOneWidget);
    expect(find.text('Curl marteau'), findsOneWidget);
    expect(find.text('Tous (5)'), findsOneWidget);
    expect(find.text('dos (3)'), findsOneWidget);
    expect(find.textContaining('quadriceps'), findsNothing);
    await tester.enterText(find.byType(TextField), 'marteau');
    await tester.pumpAndSettle();
    expect(find.text('Tous (1)'), findsOneWidget);
    expect(find.text('biceps (1)'), findsOneWidget);
    expect(find.textContaining('dos'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Doublons (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Curl marteau'), findsNothing);
    expect(find.text('Tirage unilatéral poulie'), findsOneWidget);
    expect(find.text('turage unilatérale a la poulie'), findsOneWidget);
  });
}
