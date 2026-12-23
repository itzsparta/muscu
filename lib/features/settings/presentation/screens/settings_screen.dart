// lib/features/settings/presentation/screens/settings_screen.dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/export/workouts_csv.dart';
import '../../../../core/import/strong_import.dart';
import '../../../../core/notifications/rest_notifications.dart';
import '../../../../core/providers.dart';
import '../../../../core/utils/format.dart';
import '../../../workout/presentation/providers/rest_timer.dart';
import '../providers/sync_controller.dart';

const String kDefaultServerUrl = 'https://health-mcp.example.workers.dev';

typedef SyncStatusText = ({String title, String detail, bool problem});

/// État de la synchro en clair : quand, ce qui reste à envoyer, et quoi faire en cas d'échec.
SyncStatusText syncStatusText(SyncState s, DateTime now) {
  final String pending = s.pending == 0
      ? 'Tout est envoyé au serveur'
      : '${s.pending} modification${s.pending > 1 ? 's' : ''} en attente d\'envoi';
  if (!s.configured) {
    return (
      title: 'Synchro non configurée',
      detail: 'Tes séances restent sur ce téléphone. Renseigne le serveur ci-dessous pour les sauvegarder.',
      problem: false,
    );
  }
  if (s.running) return (title: 'Synchronisation…', detail: pending, problem: false);
  if (s.error case final String e) {
    return (title: 'Échec de la synchro', detail: '$pending. Nouvel essai automatique toutes les 10 min.\n$e', problem: true);
  }
  final DateTime? last = s.lastOk;
  if (last == null) return (title: 'Jamais synchronisé', detail: pending, problem: false);
  final Duration ago = now.difference(last);
  final String when = ago.inMinutes < 1
      ? "à l'instant"
      : ago.inMinutes < 60
          ? 'il y a ${ago.inMinutes} min'
          : ago.inHours < 24
              ? 'il y a ${ago.inHours} h'
              : DateFormat("'le' d MMM 'à' HH:mm", 'fr_FR').format(last);
  return (title: 'Synchronisé $when', detail: pending, problem: false);
}

/// Rapport d'import en clair : ce qui est ajouté, ce qui existait déjà, et les lignes du fichier à vérifier.
({String title, List<String> lines}) importReportText(StrongImportReport r) {
  String n(int v, String one, String many) => '$v ${v > 1 ? many : one}';
  final List<int> bad = r.ignoredLines;
  return (
    title: r.workouts > 0 ? 'Import terminé' : 'Rien de nouveau',
    lines: <String>[
      if (r.workouts > 0) 'Ajouté : ${n(r.workouts, 'séance', 'séances')}, ${n(r.sets, 'série', 'séries')}.',
      if (r.skippedWorkouts > 0) 'Déjà là, laissé tel quel : ${n(r.skippedWorkouts, 'séance', 'séances')}.',
      if (r.workouts == 0 && r.skippedWorkouts == 0) 'Aucune séance trouvée dans ce fichier.',
      if (r.createdExercises.isNotEmpty)
        'Nouveaux exercices : ${r.createdExercises.map((Exercise e) => '${e.name} (${e.muscle})').join(', ')}. '
            'Un muscle mal deviné se corrige dans Exercices.',
      if (bad.isNotEmpty)
        'Écarté, date illisible ou exercice vide : ${bad.length > 1 ? 'lignes' : 'ligne'} '
            '${bad.take(10).join(', ')}${bad.length > 10 ? '… (${bad.length} en tout)' : ''}.',
    ],
  );
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _url = TextEditingController();
  final TextEditingController _token = TextEditingController();
  bool _busy = false;
  bool _urlFilled = false;

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _saveServer() async {
    setState(() => _busy = true);
    final String? err = await ref.read(syncControllerProvider.notifier).configure(url: _url.text, token: _token.text);
    if (!mounted) return;
    setState(() => _busy = false);
    _token.clear();
    _snack(err ?? 'Connecté au serveur');
  }

  Future<void> _import() async {
    final PlatformFile? f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: <String>['csv']);
    if (f == null) return;
    setState(() => _busy = true);
    try {
      final Uint8List bytes = await f.readAsBytes();
      final StrongImportReport r = await importStrongCsv(ref.read(appDatabaseProvider), utf8.decode(bytes, allowMalformed: true));
      if (!mounted) return;
      final ({String title, List<String> lines}) report = importReportText(r);
      // Dialogue plutôt que SnackBar : la liste des exercices créés et des lignes écartées doit rester lisible.
      await showDialog<void>(
        context: context,
        builder: (BuildContext c) => AlertDialog(
          title: Text(report.title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final String line in report.lines) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(line)),
              ],
            ),
          ),
          actions: <Widget>[TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('OK'))],
        ),
      );
    } on StrongImportException catch (e) {
      _snack(e.message);
    } on Object catch (e) {
      _snack('Import impossible : $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final WorkoutsExport e = await exportWorkoutsCsv(ref.read(appDatabaseProvider));
      final Uri? saved = await FilePicker.saveFile(
        fileName: 'muscu-seances-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv',
        bytes: utf8.encode(e.csv),
        mimeType: 'text/csv',
      );
      if (saved != null && mounted) _snack('${e.workouts} séances exportées (${e.sets} séries)');
    } on Object catch (e) {
      if (mounted) _snack('Export impossible : $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final SyncState sync = ref.watch(syncControllerProvider);
    final RestState rest = ref.watch(restTimerProvider);
    final TextTheme text = Theme.of(context).textTheme;
    final SyncStatusText status = syncStatusText(sync, DateTime.now());
    if (!_urlFilled) {
      _url.text = sync.url.isNotEmpty ? sync.url : kDefaultServerUrl;
      _urlFilled = true;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text('Synchronisation', style: text.titleMedium),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              status.problem ? Icons.cloud_off : (sync.configured ? Icons.cloud_done : Icons.cloud_outlined),
              color: status.problem ? Theme.of(context).colorScheme.error : null,
            ),
            title: Text(status.title),
            subtitle: Text(status.detail),
            trailing: IconButton(
              tooltip: 'Synchroniser maintenant',
              icon: const Icon(Icons.sync),
              onPressed: sync.configured && !sync.running ? () => ref.read(syncControllerProvider.notifier).syncNow() : null,
            ),
          ),
          // Repliée une fois connecté : l'URL et le jeton ne servent qu'à la première configuration.
          ExpansionTile(
            key: ValueKey<bool>(sync.configured),
            initiallyExpanded: !sync.configured,
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            title: const Text('Serveur health-mcp'),
            subtitle: Text(sync.configured ? Uri.tryParse(sync.url)?.host ?? sync.url : 'URL et jeton à renseigner'),
            children: <Widget>[
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'URL du Worker'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _token,
                obscureText: true,
                decoration: InputDecoration(labelText: 'Jeton APP_TOKEN', hintText: sync.hasToken ? 'Enregistré (laisser vide pour garder)' : ''),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: _busy ? null : _saveServer, child: const Text('Enregistrer et tester')),
              ),
            ],
          ),
          const Divider(height: 32),
          Text('Repos par défaut', style: text.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: <Widget>[
              for (final int s in <int>[60, 90, 120, 150, 180, 240])
                ChoiceChip(
                  label: Text(formatClock(s)),
                  selected: rest.defaultSeconds == s,
                  onSelected: (_) => ref.read(restTimerProvider.notifier).setDefault(s),
                ),
            ],
          ),
          TextButton(
            onPressed: RestNotifications.requestExact,
            child: const Text('Autoriser les alarmes exactes (alerte à la seconde)'),
          ),
          const Divider(height: 32),
          Text('Sauvegarde et import', style: text.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Exporte toutes tes séances dans un fichier CSV à garder hors du téléphone. Importer relit ce fichier, ou un export Strong '
            '(Strong › Réglages › Exporter les données). Ré-importer ne crée pas de doublons.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              OutlinedButton.icon(onPressed: _busy ? null : _export, icon: const Icon(Icons.download), label: const Text('Exporter mes séances')),
              OutlinedButton.icon(onPressed: _busy ? null : _import, icon: const Icon(Icons.upload_file), label: const Text('Importer un CSV')),
            ],
          ),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        ],
      ),
    );
  }
}
