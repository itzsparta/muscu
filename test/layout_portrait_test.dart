// test/layout_portrait_test.dart
import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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
import 'package:muscu/core/sync/health_data.dart';
import 'package:muscu/core/theme/app_theme.dart';
import 'package:muscu/features/settings/presentation/providers/sync_controller.dart';

// Chaque écran à la taille du téléphone (Galaxy S25 : 1080 × 2340 px à 450 dpi = 384 × 832 dp), avec la vraie
// police Roboto : un débordement (bandes jaunes et noires) fait échouer le test.

const Size kPhone = Size(384, 832);

Future<void> _loadFonts() async {
  final String dir = '${Platform.environment['FLUTTER_ROOT'] ?? r'C:\src\flutter'}/bin/cache/artifacts/material_fonts';
  // Nom insensible à la casse : le SDK Linux livre « Roboto-Bold.ttf », Windows ne fait pas la différence.
  final List<File> files = Directory(dir).listSync().whereType<File>().toList();
  Future<ByteData> f(String n) async =>
      ByteData.sublistView(await files.firstWhere((File x) => x.uri.pathSegments.last.toLowerCase() == n.toLowerCase()).readAsBytes());
  await (FontLoader('Roboto')
        ..addFont(f('Roboto-Regular.ttf'))
        ..addFont(f('Roboto-Medium.ttf'))
        ..addFont(f('Roboto-Bold.ttf')))
      .load();
  await (FontLoader('MaterialIcons')..addFont(f('MaterialIcons-Regular.otf'))).load();
}

/// 90 jours de pesées et de passages en salle (un jour sur deux).
HealthData _health() {
  final DateTime today = DateTime.now();
  final List<DateTime> days = <DateTime>[for (int i = 89; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
  return HealthData(<String, List<(DateTime, double)>>{
    'weight_kg': <(DateTime, double)>[for (final (int i, DateTime d) in days.indexed) (d, 80 - i * 0.02 + (i % 5) * 0.1)],
    'muscle_mass_kg': <(DateTime, double)>[for (final (int i, DateTime d) in days.indexed) (d, 61 + i * 0.01)],
    'fat_pct': <(DateTime, double)>[for (final (int i, DateTime d) in days.indexed) (d, 18 - i * 0.02)],
    'gym_visits': <(DateTime, double)>[for (final (int i, DateTime d) in days.indexed) (d, i.isEven ? 1 : 0)],
  });
}

void main() {
  testWidgets('tous les écrans tiennent en portrait sans débordement', (WidgetTester tester) async {
    await initializeDateFormatting('fr_FR');
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = kPhone * 2.8125;
    tester.view.devicePixelRatio = 2.8125;
    addTearDown(tester.view.reset);

    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final MuscuRepository repo = MuscuRepository(db);
    late String finished, active, routine, longEx;
    await tester.runAsync(() async {
      longEx = await repo.saveExercise(name: 'Développé incliné haltères prise neutre unilatéral', muscle: 'pectoraux', equipment: 'haltères');
      await repo.setExerciseNote(longEx, 'Banc cran 3, pieds hauts et écartés, descendre lentement jusqu’en bas');
      Future<String> session({required bool finish}) async {
        final String w = await repo.startWorkout(name: 'Jambes lourdes et dos épais du samedi');
        for (final String e in <String>[longEx, 'seed-0', 'seed-1']) {
          await repo.addExerciseToWorkout(w, e, sets: 4);
        }
        await repo.toggleSuperset(w, 1);
        final WorkoutDetail d = (await repo.watchWorkoutDetail(w).first)!;
        for (final WorkoutExerciseBlock b in d.blocks) {
          for (final WorkoutSet s in b.sets.take(finish ? 4 : 2)) {
            await repo.updateSet(s, weightKg: const Value<double?>(102.5), reps: const Value<int?>(12), rpe: const Value<double?>(8), done: true);
          }
        }
        if (finish) await repo.finishWorkout(w);
        return w;
      }

      finished = await session(finish: true);
      // Historique sur 10 semaines pour l'onglet Stats.
      for (int i = 1; i <= 24; i++) {
        final String w = await session(finish: true);
        await (db.update(db.workouts)..where(($WorkoutsTable t) => t.id.equals(w))).write(
          WorkoutsCompanion(startTs: Value<int>(DateTime.now().subtract(Duration(days: i * 3)).millisecondsSinceEpoch ~/ 1000)),
        );
      }
      active = await session(finish: false);
      await db.setMeta(kHeightKey, '175');
      await db.setMeta(kTrainingStartKey, '2025-09-01');
      // Ossature saisie : plafond personnel et ventres longs, le cas le plus chargé de la carte Potentiel.
      await db.setMeta(kWristKey, '17.5');
      await db.setMeta(kAnkleKey, '22.5');
      await db.setMeta(kBelliesKey, 'long');
      routine = await repo.saveRoutine(
        name: 'Push Pull Legs – haut du corps lourd',
        items: <RoutineItem>[
          RoutineItem(exerciseId: longEx, sets: 4, superset: 0),
          const RoutineItem(exerciseId: 'seed-0', sets: 3, superset: 0),
        ],
      );
    });

    final ProviderContainer container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        exerciseMediaIndexProvider.overrideWith((_) async => ExerciseMediaIndex(<String, String>{})),
        healthProvider.overrideWith((_) async => HealthLoad(data: _health())),
      ],
    );
    final List<String> errors = <String>[];
    String route = '';
    final FlutterExceptionHandler? previous = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails d) {
      if (d.exception is MissingPluginException) return; // connectivité : pas de plugin en test
      final String where = d.toString().split('\n').firstWhere((String l) => l.contains('lib/'), orElse: () => '');
      errors.add('$route : ${d.exceptionAsString().split('\n').first} ${where.trim()}');
    };

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (BuildContext context, WidgetRef ref, Widget? _) =>
              MaterialApp.router(theme: buildTheme(Brightness.dark), routerConfig: ref.watch(appRouterProvider)),
        ),
      ),
    );
    Future<void> settle() async {
      for (int i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final GoRouter router = container.read(appRouterProvider);
    for (final String r in <String>[
      '/seance',
      '/historique',
      '/exercices',
      '/reglages',
      '/stats',
      '/workout/$active',
      '/history/$finished',
      '/exercise/$longEx',
      '/exercise/seed-0',
      '/pick-exercise',
      '/routine/edit?id=$routine',
      '/routine/edit',
    ]) {
      route = r;
      router.go(r);
      await settle();
      if (r == '/stats') {
        // Fenêtre de saisie de la carte Potentiel : 4 champs et le choix des ventres musculaires.
        final Finder edit = find.byTooltip('Taille, début et ossature');
        await tester.scrollUntilVisible(edit, 300, scrollable: find.byType(Scrollable).last);
        await tester.tap(edit);
        await settle();
        route = '/stats (ossature)';
        expect(find.text('Ventres musculaires'), findsOneWidget);
        await tester.tap(find.text('Annuler'));
        await settle();
        await tester.drag(find.byType(Scrollable).last, const Offset(0, 5000));
        await settle();
        route = r;
      }
      if (Platform.environment['SHOTS'] != null) {
        final String name = r.replaceAll(RegExp(r'[^a-z]+'), '_');
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
        if (r == '/stats') {
          for (int k = 1; k <= 4; k++) {
            await tester.drag(find.byType(ListView).last, const Offset(0, -700));
            await settle();
            await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${name}_$k.png'));
          }
        }
      }
    }
    FlutterError.onError = previous;

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.runAsync(db.close);
    expect(errors.toSet().toList(), isEmpty);
  });
}
