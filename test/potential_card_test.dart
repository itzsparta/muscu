// test/potential_card_test.dart
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/core/sync/health_data.dart';
import 'package:muscu/core/utils/muscle_potential.dart';
import 'package:muscu/features/stats/presentation/widgets/potential_card.dart';

void main() {
  testWidgets('ossature : poignet seul refusé, puis poignet, cheville et ventres longs enregistrés', (WidgetTester tester) async {
    final AppDatabase db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    addTearDown(db.close);
    await db.setMeta(kHeightKey, '178');
    await db.setMeta(kTrainingStartKey, '2025-01-01');
    final DateTime d0 = DateTime(2026, 12, 1);
    final HealthData health = HealthData(<String, List<(DateTime, double)>>{
      'weight_kg': <(DateTime, double)>[for (int i = 0; i < 7; i++) (d0.add(Duration(days: i)), 80)],
      'fat_pct': <(DateTime, double)>[for (int i = 0; i < 7; i++) (d0.add(Duration(days: i)), 15)],
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: PotentialCard(health: health)))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Reste avant le plafond (FFMI 25,0)'), findsOneWidget);

    await tester.tap(find.byTooltip('Taille, début et ossature'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Tour de poignet (cm, facultatif)'), '16,5');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Poignet et cheville : les deux, ou aucun'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Tour de cheville (cm, facultatif)'), '21,5');
    await tester.tap(find.text('Longs'));
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(await db.getMeta(kWristKey), '16.5');
    expect(await db.getMeta(kAnkleKey), '21.5');
    expect(await db.getMeta(kBelliesKey), MuscleBellies.long.name);
    expect(find.textContaining('Reste avant ton plafond'), findsOneWidget);
    expect(find.textContaining('Ventres musculaires longs : +3 %'), findsOneWidget);
  });
}
