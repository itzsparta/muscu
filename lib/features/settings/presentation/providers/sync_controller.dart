// lib/features/settings/presentation/providers/sync_controller.dart
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/db/database.dart';
import '../../../../core/providers.dart';
import '../../../../core/sync/health_data.dart';
import '../../../../core/sync/sync_service.dart';

part 'sync_controller.g.dart';

const String _kUrlKey = 'server.url';
const String _kTokenKey = 'app_token';
const String _kLastOkKey = 'sync.last_ok_ms';
const String _kHealthCacheKey = 'health.cache';

String _short(Object e) {
  final String s = e.toString();
  return s.length > 160 ? '${s.substring(0, 160)}…' : s;
}

class SyncState {
  const SyncState({this.url = '', this.hasToken = false, this.running = false, this.lastOk, this.error, this.pending = 0});

  final String url;
  final bool hasToken;
  final bool running;
  final DateTime? lastOk;
  final String? error;
  final int pending;

  bool get configured => url.isNotEmpty && hasToken;

  SyncState copyWith({String? url, bool? hasToken, bool? running, DateTime? lastOk, String? error, bool clearError = false, int? pending}) => SyncState(
    url: url ?? this.url,
    hasToken: hasToken ?? this.hasToken,
    running: running ?? this.running,
    lastOk: lastOk ?? this.lastOk,
    error: clearError ? null : (error ?? this.error),
    pending: pending ?? this.pending,
  );
}

/// Synchro automatique : au lancement, au retour du réseau, 5 s après une écriture à pousser, et toutes les 10 min.
@Riverpod(keepAlive: true)
class SyncController extends _$SyncController {
  static const FlutterSecureStorage _secure = FlutterSecureStorage();
  final http.Client _client = http.Client();
  bool _inFlight = false;
  Timer? _debounce;
  Timer? _periodic;
  StreamSubscription<List<ConnectivityResult>>? _net;
  StreamSubscription<Set<TableUpdate>>? _writes;

  AppDatabase get _db => ref.read(appDatabaseProvider);

  @override
  SyncState build() {
    ref.onDispose(() {
      _debounce?.cancel();
      _periodic?.cancel();
      _net?.cancel();
      _writes?.cancel();
      _client.close();
    });
    _init();
    return const SyncState();
  }

  Future<void> _init() async {
    final String url = await _db.getMeta(_kUrlKey) ?? '';
    final String? token = await _readToken();
    final int? last = int.tryParse(await _db.getMeta(_kLastOkKey) ?? '');
    state = state.copyWith(url: url, hasToken: token != null && token.isNotEmpty, lastOk: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last));
    await _refreshPending();
    _net = Connectivity().onConnectivityChanged.listen((List<ConnectivityResult> r) {
      if (r.any((ConnectivityResult c) => c != ConnectivityResult.none)) unawaited(syncNow());
    });
    _writes = _db
        .tableUpdates(TableUpdateQuery.onAllTables(<ResultSetImplementation<HasResultSet, Object?>>[_db.exercises, _db.routines, _db.workouts]))
        .listen((_) => _scheduleIfPending());
    _periodic = Timer.periodic(const Duration(minutes: 10), (_) => unawaited(syncNow()));
    unawaited(syncNow());
  }

  Future<String?> _readToken() async {
    try {
      return await _secure.read(key: _kTokenKey);
    } on Object {
      return null;
    }
  }

  Future<void> _refreshPending() async {
    final int n = await SyncService(db: _db, client: _client, baseUrl: '', token: '').pendingCount();
    state = state.copyWith(pending: n);
  }

  void _scheduleIfPending() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 5), () async {
      await _refreshPending();
      if (state.pending > 0) await syncNow();
    });
  }

  Future<SyncService?> _service() async {
    final String? token = await _readToken();
    if (state.url.isEmpty || token == null || token.isEmpty) return null;
    return SyncService(db: _db, client: _client, baseUrl: state.url, token: token);
  }

  Future<void> syncNow() async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      await _syncOnce();
    } finally {
      _inFlight = false;
    }
  }

  Future<void> _syncOnce() async {
    final SyncService? s = await _service();
    if (s == null) return;
    state = state.copyWith(running: true);
    try {
      await s.sync();
      final DateTime now = DateTime.now();
      await _db.setMeta(_kLastOkKey, now.millisecondsSinceEpoch.toString());
      state = state.copyWith(running: false, lastOk: now, clearError: true);
    } on Object catch (e) {
      state = state.copyWith(running: false, error: e is SyncException ? e.message : 'Hors ligne ou serveur injoignable : ${_short(e)}');
    }
    await _refreshPending();
  }

  /// Enregistre l'URL et le jeton, puis teste /api/v1/ping. Renvoie un message d'erreur, ou null si OK.
  Future<String?> configure({required String url, String? token}) async {
    final String clean = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (!clean.startsWith('https://') && !clean.startsWith('http://')) return 'URL attendue : https://…';
    await _db.setMeta(_kUrlKey, clean);
    // Un collage peut apporter des caractères invisibles (espace insécable, saut de ligne) : on ne garde que l'alphabet du jeton.
    final String cleanToken = (token ?? '').replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '');
    if (cleanToken.isNotEmpty) await _secure.write(key: _kTokenKey, value: cleanToken);
    final String? stored = await _readToken();
    state = state.copyWith(url: clean, hasToken: stored != null && stored.isNotEmpty);
    final SyncService? s = await _service();
    if (s == null) return 'Jeton manquant';
    try {
      await s.ping();
    } on Object catch (e) {
      return e is SyncException ? e.message : 'Serveur injoignable : ${_short(e)}';
    }
    unawaited(syncNow());
    return null;
  }

  /// Séries santé du serveur ; en cas d'échec (hors ligne, pas configuré), la dernière réponse reçue et la cause.
  Future<HealthLoad> loadHealth() async {
    final String url = await _db.getMeta(_kUrlKey) ?? '';
    final String? token = await _readToken();
    String? error;
    if (url.isEmpty || token == null || token.isEmpty) {
      error = 'Serveur non configuré (Réglages)';
    } else {
      try {
        final String raw = await SyncService(db: _db, client: _client, baseUrl: url, token: token).fetchHealthRaw();
        if (HealthData.parse(raw) == null) {
          error = 'Réponse du serveur illisible';
        } else {
          await _db.setMeta(_kHealthCacheKey, raw);
          final HealthData d = HealthData.parse(raw)!;
          debugPrint('[health] ok ${d.series.entries.map((MapEntry<String, List<(DateTime, double)>> e) => '${e.key}=${e.value.length}').join(' ')}');
        }
      } on Object catch (e) {
        error = e is SyncException ? e.message : 'Serveur injoignable : ${_short(e)}';
      }
    }
    // Visible dans logcat (tag flutter), y compris en release.
    if (error != null) debugPrint('[health] $error');
    final String? cached = await _db.getMeta(_kHealthCacheKey);
    return HealthLoad(data: cached == null ? null : HealthData.parse(cached), error: error);
  }
}

@riverpod
Future<HealthLoad> health(Ref ref) => ref.read(syncControllerProvider.notifier).loadHealth();
