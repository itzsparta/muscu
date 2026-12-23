// lib/core/notifications/rest_notifications.dart
import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Boutons des notifications de repos, traités sans ouvrir l'app.
const String kRestAddAction = 'rest_add_30';
const String kRestSkipAction = 'rest_skip';

/// Bouton de notification reçu par l'app : action, série suivante, port de réponse de l'isolat du bouton.
typedef RestButton = ({String? action, String? next, SendPort reply});

/// Notifications du minuteur de repos : un compte à rebours affiché pendant le repos, une alerte planifiée à la fin.
class RestNotifications {
  RestNotifications._();

  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const int _endId = 1;
  static const int _countdownId = 2;
  static const String _portName = 'muscu.rest_changed';
  static final StreamController<RestButton> _buttons = StreamController<RestButton>.broadcast();

  // Android fige la vibration d'un canal à sa création : nouvel id, l'ancien canal est supprimé à l'init.
  static const String _oldEndChannel = 'rest_end';
  static final AndroidNotificationDetails _endDetails = AndroidNotificationDetails(
    'rest_end_v2',
    'Fin du repos',
    channelDescription: 'Alerte quand le temps de repos est écoulé',
    importance: Importance.max,
    priority: Priority.high,
    category: AndroidNotificationCategory.alarm,
    // Contenu et boutons visibles sur l'écran verrouillé, même avec « masquer le contenu sensible ».
    visibility: NotificationVisibility.public,
    // Trois longues impulsions : la vibration courte par défaut passe inaperçue téléphone en poche.
    vibrationPattern: Int64List.fromList(<int>[0, 700, 300, 700, 300, 700]),
    // L'alerte disparaît aussitôt, remplacée par un nouveau compte à rebours de 30 s.
    actions: const <AndroidNotificationAction>[AndroidNotificationAction(kRestAddAction, '+30 s')],
  );

  /// [onAction] : point d'entrée des boutons (fonction de premier niveau, `@pragma('vm:entry-point')`).
  static Future<void> init({DidReceiveBackgroundNotificationResponseCallback? onAction}) async {
    if (_ready || kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    tz_data.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      onDidReceiveBackgroundNotificationResponse: onAction,
    );
    final AndroidFlutterLocalNotificationsPlugin? android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    _ready = true;
    // Le plugin traite les boutons dans un isolat à part, même app ouverte : il confie l'action à l'app par ce port.
    // Port d'une instance précédente de l'app (même processus) remplacé.
    final ReceivePort port = ReceivePort()
      ..listen((Object? m) {
        if (m case <Object?>[final String? action, final String? next, final SendPort reply]) {
          _buttons.add((action: action, next: next, reply: reply));
        }
      });
    IsolateNameServer.removePortNameMapping(_portName);
    IsolateNameServer.registerPortWithName(port.sendPort, _portName);
    await android?.deleteNotificationChannel(channelId: _oldEndChannel);
  }

  /// Isolat d'un bouton de notification : l'app a déjà initialisé le plugin et obtenu les autorisations.
  static void initBackground() {
    if (_ready) return;
    tz_data.initializeTimeZones();
    _ready = true;
  }

  /// Bouton de notification confié à l'app : répondre `true` sur [RestButton.reply] dès réception, puis l'appliquer.
  static Stream<RestButton> get buttons => _buttons.stream;

  /// Depuis l'isolat d'un bouton : confie l'action à l'app si elle tourne, qui l'applique avec sa propre connexion.
  /// Deux connexions SQLite qui écrivent en même temps peuvent faire échouer l'une d'elles (« database is locked »).
  /// false si l'app ne répond pas (pas lancée, ou port d'une instance disparue) : l'isolat écrit alors lui-même.
  static Future<bool> sendToApp(String? action, String? next, {Duration wait = const Duration(seconds: 2)}) async {
    final SendPort? app = IsolateNameServer.lookupPortByName(_portName);
    if (app == null) return false;
    final ReceivePort reply = ReceivePort();
    app.send(<Object?>[action, next, reply.sendPort]);
    try {
      return await reply.first.timeout(wait, onTimeout: () => false) == true;
    } finally {
      reply.close();
    }
  }

  // Une planification fait plusieurs appels au système : une annulation lancée pendant ce temps
  // passerait avant et la fin de planification réarmerait l'alerte. Les opérations passent donc à la file.
  static Future<void> _queue = Future<void>.value();
  static Future<void> _serial(Future<void> Function() op) => _queue = _queue.then((_) => op());

  /// [next] : série suivante (« Ensuite : Squat · 100 kg × 5 »), lisible sur l'écran verrouillé.
  /// Mise en file dès l'appel : les opérations s'exécutent dans l'ordre où elles sont demandées.
  static Future<void> schedule(DateTime endAt, {String? next}) async {
    if (!_ready) return;
    return _serial(() async {
      try {
        await _schedule(endAt, next);
      } on Object catch (e) {
        debugPrint('Planification du repos impossible : $e');
      }
    });
  }

  static Future<void> _schedule(DateTime endAt, String? next) async {
    await _cancelNow();
    final AndroidFlutterLocalNotificationsPlugin? android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final bool exact = await android?.canScheduleExactNotifications() ?? false;
    await _plugin.zonedSchedule(
      id: _endId,
      scheduledDate: tz.TZDateTime.from(endAt.toUtc(), tz.UTC),
      notificationDetails: NotificationDetails(android: _endDetails),
      androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      title: 'Repos terminé',
      body: next ?? 'Série suivante',
      // Relu par l'isolat d'un bouton pour réafficher la série suivante.
      payload: next,
    );
    await _plugin.show(
      id: _countdownId,
      title: 'Repos',
      body: next ?? 'Fin à ${endAt.hour.toString().padLeft(2, '0')}:${endAt.minute.toString().padLeft(2, '0')}:${endAt.second.toString().padLeft(2, '0')}',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'rest_countdown',
          'Repos en cours',
          channelDescription: 'Compte à rebours du repos',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          visibility: NotificationVisibility.public,
          onlyAlertOnce: true,
          showWhen: true,
          usesChronometer: true,
          chronometerCountDown: true,
          when: endAt.millisecondsSinceEpoch,
          timeoutAfter: endAt.difference(DateTime.now()).inMilliseconds.clamp(1000, 3600000),
          // « +30 s » garde la notification jusqu'à sa mise à jour ; « Passer » la retire tout de suite.
          actions: const <AndroidNotificationAction>[
            AndroidNotificationAction(kRestAddAction, '+30 s', cancelNotification: false),
            AndroidNotificationAction(kRestSkipAction, 'Passer'),
          ],
        ),
      ),
      payload: next,
    );
  }

  static Future<void> cancel() async {
    if (!_ready) return;
    return _serial(_cancelNow);
  }

  static Future<void> _cancelNow() async {
    try {
      await _plugin.cancel(id: _endId);
      await _plugin.cancel(id: _countdownId);
    } on Object catch (e) {
      debugPrint('Annulation du repos impossible : $e');
    }
  }

  /// Demande l'autorisation des alarmes exactes (réglages Android), pour une alerte à la seconde près.
  static Future<void> requestExact() async {
    await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestExactAlarmsPermission();
  }
}
