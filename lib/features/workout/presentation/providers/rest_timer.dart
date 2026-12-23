// lib/features/workout/presentation/providers/rest_timer.dart
import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/db/database.dart';
import '../../../../core/notifications/rest_notifications.dart';
import '../../../../core/providers.dart';

part 'rest_timer.g.dart';

const String _kEndKey = 'rest.end_ms';
const String _kTotalKey = 'rest.total_s';
const String _kDefaultKey = 'rest.default_s';

class RestState {
  const RestState({this.endAt, this.totalSeconds = 0, this.defaultSeconds = 120});

  /// Heure de fin : seule source de vérité (l'UI calcule le reste, la notification est planifiée dessus).
  final DateTime? endAt;
  final int totalSeconds;
  final int defaultSeconds;

  bool get running => endAt != null && endAt!.isAfter(DateTime.now());

  Duration get remaining {
    if (endAt == null) return Duration.zero;
    final Duration d = endAt!.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  RestState copyWith({DateTime? endAt, bool clearEnd = false, int? totalSeconds, int? defaultSeconds}) => RestState(
    endAt: clearEnd ? null : (endAt ?? this.endAt),
    totalSeconds: totalSeconds ?? this.totalSeconds,
    defaultSeconds: defaultSeconds ?? this.defaultSeconds,
  );
}

@Riverpod(keepAlive: true)
class RestTimer extends _$RestTimer {
  AppDatabase get _db => ref.read(appDatabaseProvider);

  /// Série suivante, reprise dans les notifications.
  String? _next;

  @override
  RestState build() {
    // Séance terminée, abandonnée ou remplacée, même hors de son écran (accueil) : son repos ne doit pas sonner.
    ref.listen(activeWorkoutProvider, (AsyncValue<Workout?>? prev, AsyncValue<Workout?> next) {
      if (prev is AsyncData<Workout?> && next is AsyncData<Workout?> && prev.value?.id != next.value?.id && state.endAt != null) stop();
    });
    // « +30 s » ou « Passer » touché dans une notification pendant que l'app tourne : appliqué ici, sur la connexion
    // de l'app ; l'isolat du bouton n'écrit lui-même que si l'app ne répond pas.
    final StreamSubscription<RestButton> buttons = RestNotifications.buttons.listen((RestButton b) async {
      // Accusé de réception d'abord : l'isolat ne rejoue jamais une action que l'app a prise en charge (pas de +60 s).
      b.reply.send(true);
      try {
        await applyRestAction(_db, b.action, next: b.next);
        await _restore();
      } on Object catch (e) {
        debugPrint('Bouton de repos sans effet : $e');
      }
    });
    ref.onDispose(buttons.cancel);
    _restore();
    return const RestState();
  }

  Future<void> _restore() async {
    final int def = int.tryParse(await _db.getMeta(_kDefaultKey) ?? '') ?? 120;
    final int? end = int.tryParse(await _db.getMeta(_kEndKey) ?? '');
    final int total = int.tryParse(await _db.getMeta(_kTotalKey) ?? '') ?? 0;
    final DateTime? endAt = end == null ? null : DateTime.fromMillisecondsSinceEpoch(end);
    state = RestState(endAt: endAt != null && endAt.isAfter(DateTime.now()) ? endAt : null, totalSeconds: total, defaultSeconds: def);
  }

  Future<void> start([int? seconds]) async {
    final int s = seconds ?? state.defaultSeconds;
    final DateTime end = DateTime.now().add(Duration(seconds: s));
    state = state.copyWith(endAt: end, totalSeconds: s);
    // Notification demandée avant toute attente : un « Passer » qui suit est mis en file après elle.
    await RestNotifications.schedule(end, next: _next);
    await _db.setMeta(_kEndKey, end.millisecondsSinceEpoch.toString());
    await _db.setMeta(_kTotalKey, s.toString());
  }

  Future<void> adjust(int deltaSeconds) async {
    final DateTime? end = state.endAt;
    if (end == null) return;
    final DateTime newEnd = end.add(Duration(seconds: deltaSeconds));
    if (!newEnd.isAfter(DateTime.now())) return stop();
    state = state.copyWith(endAt: newEnd, totalSeconds: (state.totalSeconds + deltaSeconds).clamp(1, 3600));
    await RestNotifications.schedule(newEnd, next: _next);
    await _db.setMeta(_kEndKey, newEnd.millisecondsSinceEpoch.toString());
  }

  /// La barre annonce la série suivante ; si elle change pendant le repos (série validée, charge modifiée), les notifications suivent.
  Future<void> announce(String? next) async {
    if (next == _next) return;
    _next = next;
    if (state.running) await RestNotifications.schedule(state.endAt!, next: next);
  }

  Future<void> stop() async {
    state = state.copyWith(clearEnd: true);
    await RestNotifications.cancel();
    await _db.setMeta(_kEndKey, '');
  }

  Future<void> setDefault(int seconds) async {
    state = state.copyWith(defaultSeconds: seconds);
    await _db.setMeta(_kDefaultKey, seconds.toString());
  }
}

Future<void> _buttons = Future<void>.value();

/// Bouton d'une notification de repos. Le plugin le traite toujours dans un isolat à part, app ouverte, en arrière-plan
/// ou tuée : confié à l'app si elle tourne, sinon l'échéance est modifiée en base, relue au démarrage.
@pragma('vm:entry-point')
void restActionInBackground(NotificationResponse response) {
  // Deux appuis rapprochés : le second part de l'échéance écrite par le premier.
  _buttons = _buttons.then((_) => _runButton(response));
}

Future<void> _runButton(NotificationResponse response) async {
  try {
    DartPluginRegistrant.ensureInitialized();
    RestNotifications.initBackground();
    if (await RestNotifications.sendToApp(response.actionId, response.payload)) return;
    final AppDatabase db = AppDatabase();
    try {
      await applyRestAction(db, response.actionId, next: response.payload);
    } finally {
      await db.close();
    }
  } on Object catch (e) {
    debugPrint('Bouton de repos sans effet : $e');
  }
}

/// « +30 s » prolonge le repos en cours, ou en relance un de 30 s depuis « Repos terminé » ; « Passer » l'arrête.
/// [next] : série suivante portée par la notification (vide s'il n'y en a pas).
/// Base écrite d'abord : si la seconde connexion SQLite échoue, rien ne change et l'appui peut être refait.
Future<void> applyRestAction(AppDatabase db, String? action, {String? next}) async {
  if (action == kRestSkipAction) {
    await db.setMeta(_kEndKey, '');
    return RestNotifications.cancel();
  }
  if (action != kRestAddAction) return;
  final DateTime now = DateTime.now();
  final int? endMs = int.tryParse(await db.getMeta(_kEndKey) ?? '');
  final DateTime? current = endMs != null && endMs > now.millisecondsSinceEpoch ? DateTime.fromMillisecondsSinceEpoch(endMs) : null;
  final DateTime end = (current ?? now).add(const Duration(seconds: 30));
  final int total = current == null ? 30 : ((int.tryParse(await db.getMeta(_kTotalKey) ?? '') ?? 0) + 30).clamp(1, 3600);
  await db.setMeta(_kEndKey, end.millisecondsSinceEpoch.toString());
  await db.setMeta(_kTotalKey, total.toString());
  await RestNotifications.schedule(end, next: next == null || next.isEmpty ? null : next);
}
