// test/rest_timer_test.dart
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/db/database.dart';
import 'package:muscu/core/db/repository.dart';
import 'package:muscu/core/notifications/rest_notifications.dart';
import 'package:muscu/core/providers.dart';
import 'package:muscu/features/workout/presentation/providers/rest_timer.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late MuscuRepository repo;
  // Appels au plugin de notifications Android, simulé : ce que l'app demande au système.
  final List<MethodCall> calls = <MethodCall>[];
  List<Map<Object?, Object?>> args(String method) => <Map<Object?, Object?>>[
    for (final MethodCall c in calls)
      if (c.method == method) c.arguments as Map<Object?, Object?>,
  ];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (MethodCall call) async {
        calls.add(call);
        return const <String>{'initialize', 'requestNotificationsPermission', 'canScheduleExactNotifications'}.contains(call.method) ? true : null;
      },
    );
    await RestNotifications.init();
  });

  setUp(() {
    calls.clear();
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    container = ProviderContainer(overrides: [appDatabaseProvider.overrideWithValue(db)]);
    repo = container.read(repositoryProvider);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));

  test('abandonner la séance depuis l\'accueil pour en démarrer une autre arrête son repos', () async {
    final String first = await repo.startWorkout();
    // La barre de repos de l'écran de séance écoute le minuteur.
    final ProviderSubscription<RestState> bar = container.listen(restTimerProvider, (_, _) {});
    await settle();
    await container.read(restTimerProvider.notifier).start(90);
    expect(container.read(restTimerProvider).running, isTrue);

    // Retour à l'accueil (la barre disparaît), « Abandonner » puis nouvelle séance.
    bar.close();
    await repo.discardActiveWorkout(first);
    await repo.startWorkout();
    container.listen(restTimerProvider, (_, _) {});
    await settle();

    expect(container.read(restTimerProvider).running, isFalse);
    expect(await db.getMeta('rest.end_ms'), '');
    expect(args('cancel').map((Map<Object?, Object?> a) => a['id']), containsAll(<int>[1, 2]));
  });

  test('« Passer » annule l\'alerte de fin et le compte à rebours', () async {
    final RestTimer timer = container.read(restTimerProvider.notifier);
    await settle();
    await timer.start(90);
    expect(args('zonedSchedule'), hasLength(1));

    calls.clear();
    await timer.stop();
    expect(args('cancel').map((Map<Object?, Object?> a) => a['id']), containsAll(<int>[1, 2]));
    expect(args('zonedSchedule'), isEmpty);
  });

  test('les notifications annoncent la série suivante, mise à jour si elle change pendant le repos', () async {
    final RestTimer timer = container.read(restTimerProvider.notifier);
    await settle();
    await timer.announce('Ensuite : Squat · 100 kg × 5');
    expect(calls, isEmpty, reason: 'sans repos en cours, rien à planifier');

    await timer.start(90);
    expect(args('zonedSchedule').single['body'], 'Ensuite : Squat · 100 kg × 5');
    expect(args('show').single['body'], 'Ensuite : Squat · 100 kg × 5');
    final Object? end = args('zonedSchedule').single['scheduledDateTime'];

    calls.clear();
    await timer.announce('Ensuite : Squat · 100 kg × 5');
    expect(calls, isEmpty, reason: 'même série : pas de replanification');

    // La série validée lance le repos avant que l'écran recalcule la suivante : la notification suit.
    await timer.announce('Ensuite : Squat · 100 kg × 4');
    expect(args('zonedSchedule').single['body'], 'Ensuite : Squat · 100 kg × 4');
    expect(args('zonedSchedule').single['scheduledDateTime'], end);
  });

  test('arrêter le repos pendant une replanification ne laisse pas d\'alerte armée', () async {
    final RestTimer timer = container.read(restTimerProvider.notifier);
    await settle();
    await timer.start(90);
    // Ex. « Terminer » → « Les valider » change l'annonce, puis la séance se termine aussitôt.
    final Future<void> relabel = timer.announce('Ensuite : autre');
    await timer.stop();
    await relabel;
    await settle();
    expect(calls.last.method, 'cancel');

    // Série validée puis « Passer » aussitôt.
    final Future<void> started = timer.start(60);
    await timer.stop();
    await started;
    await settle();
    expect(calls.last.method, 'cancel');
    expect(await db.getMeta('rest.end_ms'), '');
  });

  test('±15 s en cours de repos replanifient l\'alerte ; en deçà de maintenant, le repos s\'arrête', () async {
    final RestTimer timer = container.read(restTimerProvider.notifier);
    await settle();
    await timer.start(30);
    final DateTime before = container.read(restTimerProvider).endAt!;

    calls.clear();
    await timer.adjust(15);
    expect(container.read(restTimerProvider).endAt, before.add(const Duration(seconds: 15)));
    expect(args('zonedSchedule'), hasLength(1));

    calls.clear();
    await timer.adjust(-60);
    expect(container.read(restTimerProvider).running, isFalse);
    expect(calls.last.method, 'cancel');
  });

  test('un repos en cours reprend au redémarrage de l\'app, sur la même séance', () async {
    await repo.startWorkout();
    await db.setMeta('rest.end_ms', DateTime.now().add(const Duration(seconds: 60)).millisecondsSinceEpoch.toString());
    container.listen(restTimerProvider, (_, _) {});
    await settle();

    expect(container.read(restTimerProvider).running, isTrue);
  });

  int ms(DateTime d) => d.millisecondsSinceEpoch;
  Future<int?> endInDb() async => int.tryParse(await db.getMeta('rest.end_ms') ?? '');

  test('les notifications de repos portent « +30 s » et « Passer », et la série suivante pour les réafficher', () async {
    final RestTimer timer = container.read(restTimerProvider.notifier);
    await settle();
    await timer.announce('Ensuite : Squat · 100 kg × 5');
    await timer.start(90);
    List<Object?> actionIds(Map<Object?, Object?> a) => <Object?>[
      for (final Object? action in (a['platformSpecifics']! as Map<Object?, Object?>)['actions']! as List<Object?>) (action! as Map<Object?, Object?>)['id'],
    ];
    expect(actionIds(args('show').single), <String>[kRestAddAction, kRestSkipAction]);
    expect(actionIds(args('zonedSchedule').single), <String>[kRestAddAction]);
    expect(args('show').single['payload'], 'Ensuite : Squat · 100 kg × 5');
    expect(args('zonedSchedule').single['payload'], 'Ensuite : Squat · 100 kg × 5');
  });

  test('« +30 s » dans la notification, app fermée : échéance repoussée en base, retrouvée à la réouverture', () async {
    final DateTime end = DateTime.now().add(const Duration(seconds: 40));
    await db.setMeta('rest.end_ms', '${ms(end)}');
    await db.setMeta('rest.total_s', '90');

    await applyRestAction(db, kRestAddAction, next: 'Ensuite : Squat · 100 kg × 5');
    expect(await endInDb(), ms(end) + 30000);
    expect(await db.getMeta('rest.total_s'), '120');
    expect(args('zonedSchedule').single['body'], 'Ensuite : Squat · 100 kg × 5');
    expect(args('show').single['body'], 'Ensuite : Squat · 100 kg × 5');

    // Second appui : part de l'échéance déjà repoussée.
    calls.clear();
    await applyRestAction(db, kRestAddAction, next: 'Ensuite : Squat · 100 kg × 5');
    expect(await endInDb(), ms(end) + 60000);

    // Réouverture de l'app : le minuteur relit l'échéance.
    container.listen(restTimerProvider, (_, _) {});
    await settle();
    expect(ms(container.read(restTimerProvider).endAt!), ms(end) + 60000);
    expect(container.read(restTimerProvider).totalSeconds, 150);
  });

  test('« +30 s » sur « Repos terminé » relance 30 s de repos à partir de maintenant', () async {
    await db.setMeta('rest.end_ms', '${ms(DateTime.now().subtract(const Duration(seconds: 5)))}');
    await db.setMeta('rest.total_s', '90');

    // Sans série suivante, le plugin renvoie une charge utile vide.
    await applyRestAction(db, kRestAddAction, next: '');
    expect((await endInDb())! - ms(DateTime.now()), inInclusiveRange(29000, 30000));
    expect(await db.getMeta('rest.total_s'), '30');
    expect(args('zonedSchedule').single['body'], 'Série suivante');

    container.listen(restTimerProvider, (_, _) {});
    await settle();
    expect(container.read(restTimerProvider).running, isTrue);
  });

  test('« Passer » dans la notification, app fermée : alerte annulée, pas de repos à la réouverture', () async {
    await db.setMeta('rest.end_ms', '${ms(DateTime.now().add(const Duration(seconds: 60)))}');

    await applyRestAction(db, kRestSkipAction);
    expect(args('cancel').map((Map<Object?, Object?> a) => a['id']), containsAll(<int>[1, 2]));
    expect(args('zonedSchedule'), isEmpty);
    expect(await db.getMeta('rest.end_ms'), '');

    container.listen(restTimerProvider, (_, _) {});
    await settle();
    expect(container.read(restTimerProvider).running, isFalse);
  });

  test('un appui sur le corps de la notification (sans bouton) ne change rien', () async {
    final String end = '${ms(DateTime.now().add(const Duration(seconds: 60)))}';
    await db.setMeta('rest.end_ms', end);
    await applyRestAction(db, null);
    expect(calls, isEmpty);
    expect(await db.getMeta('rest.end_ms'), end);
  });

  test("app ouverte : le bouton est confié à l'app, qui l'applique avec sa connexion et le minuteur suit", () async {
    final RestTimer timer = container.read(restTimerProvider.notifier);
    await settle();
    await timer.start(90);
    final DateTime end = container.read(restTimerProvider).endAt!;

    expect(await RestNotifications.sendToApp(kRestAddAction, null), isTrue);
    await settle();
    expect(ms(container.read(restTimerProvider).endAt!), ms(end) + 30000);
    expect(await db.getMeta('rest.end_ms'), '${ms(end) + 30000}');

    expect(await RestNotifications.sendToApp(kRestSkipAction, null), isTrue);
    await settle();
    expect(container.read(restTimerProvider).running, isFalse);
  });

  test("app sans minuteur à l'écoute : pas de réponse, l'isolat du bouton écrira lui-même", () async {
    expect(await RestNotifications.sendToApp(kRestAddAction, null, wait: const Duration(milliseconds: 100)), isFalse);
  });
}
