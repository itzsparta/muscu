// test/import_report_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/import/strong_import.dart';
import 'package:muscu/features/settings/presentation/screens/settings_screen.dart';

StrongImportReport _r({int workouts = 0, int skipped = 0, int sets = 0, List<Exercise> created = const <Exercise>[], List<int> ignored = const <int>[]}) =>
    StrongImportReport(workouts: workouts, skippedWorkouts: skipped, sets: sets, createdExercises: created, ignoredLines: ignored);

void main() {
  test('rapport d\'import : ajouts, déjà là, exercices créés avec leur muscle, lignes écartées', () {
    const Exercise curl = Exercise(id: 'x', name: 'Hammer Curl', muscle: 'biceps', equipment: 'haltères', notes: '', updatedAt: 0, deleted: false, dirty: true);
    final ({String title, List<String> lines}) t = importReportText(_r(workouts: 2, sets: 9, skipped: 1, created: <Exercise>[curl], ignored: <int>[5, 6]));
    expect(t.title, 'Import terminé');
    expect(t.lines, <String>[
      'Ajouté : 2 séances, 9 séries.',
      'Déjà là, laissé tel quel : 1 séance.',
      'Nouveaux exercices : Hammer Curl (biceps). Un muscle mal deviné se corrige dans Exercices.',
      'Écarté, date illisible ou exercice vide : lignes 5, 6.',
    ]);
  });

  test('rapport d\'import : ré-import, fichier sans séance, liste de lignes tronquée', () {
    final ({String title, List<String> lines}) again = importReportText(_r(skipped: 3));
    expect(again.title, 'Rien de nouveau');
    expect(again.lines, <String>['Déjà là, laissé tel quel : 3 séances.']);
    expect(importReportText(_r()).lines, <String>['Aucune séance trouvée dans ce fichier.']);
    expect(
      importReportText(_r(ignored: List<int>.generate(12, (int i) => i + 2))).lines.last,
      'Écarté, date illisible ou exercice vide : lignes 2, 3, 4, 5, 6, 7, 8, 9, 10, 11… (12 en tout).',
    );
  });
}
