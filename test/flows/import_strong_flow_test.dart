// test/flows/import_strong_flow_test.dart
// Parcours 3 : import CSV Strong depuis Réglages (sélecteur de fichier simulé), puis réimport sans doublon.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/router/app_router.dart';

import 'flow_harness.dart';

const String kHeader = 'Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,Notes,Workout Notes,RPE\n';
const String kOldRows =
    '2024-01-15 18:30:00,"Push A",1h 5m,"Bench Press (Barbell)",W,40,10,0,0,"","",\n'
    '2024-01-15 18:30:00,"Push A",1h 5m,"Bench Press (Barbell)",1,80,5,0,0,"","",8\n'
    '2024-01-15 18:30:00,"Push A",1h 5m,"Bench Press (Barbell)",2,"82,5",5,0,0,"","",\n'
    '2024-01-15 18:30:00,"Push A",1h 5m,"Lateral Raise (Dumbbell)",1,"10,5",12,0,0,"","",\n'
    '2024-01-17 18:00:00,"Pull",45m,"Pull Up",1,0,8,0,0,"","",\n';

/// Export plus récent : les mêmes séances et une nouvelle.
const String kNewRows = '2024-01-19 18:00:00,"Push A",1h,"Bench Press (Barbell)",1,85,5,0,0,"","",\n';

final class _CsvFile extends PlatformFile {
  _CsvFile(this.content);

  final String content;

  @override
  String get name => 'strong_workouts.csv';

  @override
  Uri get uri => Uri.parse('file:///strong_workouts.csv');

  @override
  get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => utf8.encode(content).length;

  @override
  Future<int?> length() async => lengthSync();

  @override
  Future<Uint8List> readAsBytes() async => Uint8List.fromList(utf8.encode(content));

  @override
  Stream<Uint8List> readAsByteStream() => Stream<Uint8List>.fromFuture(readAsBytes());
}

/// Sélecteur système remplacé : renvoie le CSV préparé par le test.
class _FakePicker extends FilePickerPlatform {
  String? next;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => next == null ? null : _CsvFile(next!);
}

Future<int> count(WidgetTester tester, AppDatabase db, String table) async =>
    (await dbRun(tester, () => db.customSelect('SELECT COUNT(*) AS n FROM $table').getSingle())).read<int>('n');

int epochS(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

String strongId(String date, String name) => 'strong-${sha1.convert(utf8.encode('$date|$name')).toString().substring(0, 24)}';

void main() {
  late _FakePicker picker;
  late FilePickerPlatform original;

  setUp(() {
    original = FilePickerPlatform.instance;
    picker = _FakePicker();
    FilePickerPlatform.instance = picker;
  });
  tearDown(() => FilePickerPlatform.instance = original);

  /// Réglages écoute la connectivité : pas de plugin en test. Renvoie de quoi rétablir le gestionnaire d'erreurs.
  void Function() ignoreMissingPlugins() {
    final FlutterExceptionHandler? previous = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails d) {
      if (d.exception is! MissingPluginException) previous?.call(d);
    };
    return () => FlutterError.onError = previous;
  }

  /// Réglages › « Importer un CSV » avec [csv] ; renvoie le rapport affiché (titre | lignes), puis ferme le dialogue.
  Future<String> importFromSettings(WidgetTester tester, String csv) async {
    picker.next = csv;
    await tester.tap(find.text('Importer un CSV'));
    await settle(tester);
    final String report = <String>[
      for (final Text t in tester.widgetList<Text>(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Text))))
        if (t.data != 'OK') t.data!,
    ].join(' | ');
    await tester.tap(find.text('OK'));
    await settle(tester);
    return report;
  }

  testWidgets('Réglages : import Strong, réimport sans doublon, export plus récent ajouté, charges et dates justes', (WidgetTester tester) async {
    tallPhone(tester);
    final AppDatabase db = openDb();
    final void Function() restoreErrors = ignoreMissingPlugins();
    final ProviderContainer app = await launchApp(tester, db);
    final int seeds = await count(tester, db, 'exercises');
    await tester.tap(find.text('Réglages'));
    await settle(tester);

    expect(await importFromSettings(tester, kHeader + kOldRows), startsWith('Import terminé | Ajouté : 2 séances, 5 séries. | Nouveaux exercices : '));
    expect(await count(tester, db, 'workouts'), 2);
    expect(await count(tester, db, 'workout_sets'), 5);
    expect(await count(tester, db, 'exercises'), seeds + 3);

    final String push = strongId('2024-01-15 18:30:00', 'Push A');
    final Workout pushRow = await workoutRow(tester, db, push);
    expect(pushRow.startTs, epochS(DateTime(2024, 1, 15, 18, 30)), reason: 'heure locale du fichier');
    expect(pushRow.endTs! - pushRow.startTs, 65 * 60);
    final WorkoutDetail d = await detailOf(tester, db, push);
    expect(<String>[for (final WorkoutExerciseBlock b in d.blocks) b.exercise.name], <String>['Bench Press (Barbell)', 'Lateral Raise (Dumbbell)']);
    expect(
      <(String, double?, int?, double?)>[for (final WorkoutSet s in d.blocks[0].sets) (s.kind, s.weightKg, s.reps, s.rpe)],
      <(String, double?, int?, double?)>[('warmup', 40, 10, null), ('normal', 80, 5, 8), ('normal', 82.5, 5, null)],
    );
    expect(d.blocks[1].sets.single.weightKg, 10.5);
    final WorkoutDetail pull = await detailOf(tester, db, strongId('2024-01-17 18:00:00', 'Pull'));
    expect((pull.blocks.single.sets.single.weightKg, pull.blocks.single.sets.single.reps), (0, 8));
    expect(pull.workout.startTs, epochS(DateTime(2024, 1, 17, 18)));

    // Même fichier une seconde fois : rien ne change.
    expect(await importFromSettings(tester, kHeader + kOldRows), 'Rien de nouveau | Déjà là, laissé tel quel : 2 séances.');
    expect(await count(tester, db, 'workouts'), 2);
    expect(await count(tester, db, 'workout_sets'), 5);
    expect(await count(tester, db, 'exercises'), seeds + 3);

    // Export plus récent : seule la nouvelle séance entre, sur l'exercice déjà importé.
    expect(await importFromSettings(tester, kHeader + kOldRows + kNewRows), 'Import terminé | Ajouté : 1 séance, 1 série. | Déjà là, laissé tel quel : 2 séances.');
    expect(await count(tester, db, 'workouts'), 3);
    expect(await count(tester, db, 'workout_sets'), 6);
    final WorkoutDetail latest = await detailOf(tester, db, strongId('2024-01-19 18:00:00', 'Push A'));
    expect(latest.blocks.single.exercise.id, d.blocks[0].exercise.id);
    expect(latest.blocks.single.sets.single.weightKg, 85);

    // Le détail de la séance importée.
    app.read(appRouterProvider).push('/history/$push');
    await settle(tester);
    expect(find.text('lun. 15 janv. · 18:30'), findsOneWidget);
    expect(find.text('1h05'), findsOneWidget);
    expect(find.text('939 kg'), findsOneWidget, reason: '80 × 5 + 82,5 × 5 + 10,5 × 12, échauffement exclu');
    expect(find.text('40 kg × 10'), findsOneWidget);
    expect(find.text('82,5 kg × 5'), findsOneWidget);
    expect(find.text('10,5 kg × 12'), findsOneWidget);

    restoreErrors();
    await closeAll(tester, app, db);
  });

  group('exercice renommé', () {
    testWidgets('réimport après avoir renommé un exercice importé : nom et note gardés', (WidgetTester tester) async {
      tallPhone(tester);
      final AppDatabase db = openDb();
      final void Function() restoreErrors = ignoreMissingPlugins();
      final ProviderContainer app = await launchApp(tester, db);
      await tester.tap(find.text('Réglages'));
      await settle(tester);
      await importFromSettings(tester, kHeader + kOldRows);
      final String benchId = (await detailOf(tester, db, strongId('2024-01-15 18:30:00', 'Push A'))).blocks[0].exercise.id;
      // L'utilisateur francise le nom et note son réglage.
      await dbRun(tester, () async {
        final MuscuRepository repo = MuscuRepository(db);
        await repo.saveExercise(id: benchId, name: 'Développé couché barre', muscle: 'pectoraux', equipment: 'barre');
        await repo.setExerciseNote(benchId, 'Banc cran 2');
      });

      final String message = await importFromSettings(tester, kHeader + kOldRows + kNewRows);
      final Exercise bench = (await dbRun(tester, () => MuscuRepository(db).exercise(benchId)))!;
      expect((bench.name, bench.notes), ('Développé couché barre', 'Banc cran 2'));
      expect(message, 'Import terminé | Ajouté : 1 séance, 1 série. | Déjà là, laissé tel quel : 2 séances.');

      restoreErrors();
      await closeAll(tester, app, db);
    });
  });
}
