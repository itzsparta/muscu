// test/sync_status_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:muscu/features/settings/presentation/providers/sync_controller.dart';
import 'package:muscu/features/settings/presentation/screens/settings_screen.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 12, 18);
  const SyncState ok = SyncState(url: 'https://x.dev', hasToken: true);

  setUpAll(() => initializeDateFormatting('fr_FR'));

  test('non configuré : rassure sur les données locales', () {
    final SyncStatusText s = syncStatusText(const SyncState(), now);
    expect(s.title, 'Synchro non configurée');
    expect(s.problem, isFalse);
  });

  test('dernière synchro en temps relatif, puis en date', () {
    expect(syncStatusText(ok.copyWith(lastOk: now.subtract(const Duration(seconds: 20))), now).title, "Synchronisé à l'instant");
    expect(syncStatusText(ok.copyWith(lastOk: now.subtract(const Duration(minutes: 7))), now).title, 'Synchronisé il y a 7 min');
    expect(syncStatusText(ok.copyWith(lastOk: now.subtract(const Duration(hours: 3))), now).title, 'Synchronisé il y a 3 h');
    expect(syncStatusText(ok.copyWith(lastOk: DateTime(2026, 12, 3, 14, 32)), now).title, 'Synchronisé le 3 déc. à 14:32');
    expect(syncStatusText(ok, now).title, 'Jamais synchronisé');
  });

  test('ce qui reste à envoyer, et l\'échec signalé avec sa cause', () {
    expect(syncStatusText(ok.copyWith(lastOk: now, pending: 0), now).detail, 'Tout est envoyé au serveur');
    expect(syncStatusText(ok.copyWith(lastOk: now, pending: 1), now).detail, "1 modification en attente d'envoi");
    final SyncStatusText err = syncStatusText(ok.copyWith(pending: 3, error: 'Jeton refusé'), now);
    expect(err.problem, isTrue);
    expect(err.title, 'Échec de la synchro');
    expect(err.detail, startsWith("3 modifications en attente d'envoi."));
    expect(err.detail, endsWith('Jeton refusé'));
  });
}
