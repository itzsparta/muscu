// lib/features/workout/presentation/widgets/time_editor.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/providers.dart';
import '../../../../core/utils/format.dart';

Future<DateTime?> _pickDateTime(BuildContext context, DateTime initial) async {
  final DateTime? day = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2015),
    lastDate: DateTime.now().add(const Duration(days: 1)),
  );
  if (day == null || !context.mounted) return null;
  final TimeOfDay? time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
  if (time == null) return null;
  return DateTime(day.year, day.month, day.day, time.hour, time.minute);
}

/// Corrige le début (et la fin d'une séance terminée) : séance lancée ou terminée en retard.
Future<void> editWorkoutTimes(BuildContext context, WidgetRef ref, Workout w) async {
  DateTime start = DateTime.fromMillisecondsSinceEpoch(w.startTs * 1000);
  DateTime? end = w.endTs == null ? null : DateTime.fromMillisecondsSinceEpoch(w.endTs! * 1000);
  final bool? ok = await showDialog<bool>(
    context: context,
    builder: (BuildContext c) => StatefulBuilder(
      builder: (BuildContext c, StateSetter set) {
        final bool valid = end == null ? !start.isAfter(DateTime.now()) : end!.isAfter(start);
        return AlertDialog(
          title: const Text('Horaires de la séance'),
          contentPadding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.play_arrow_rounded),
                title: const Text('Début'),
                subtitle: Text(formatDayTime(start.millisecondsSinceEpoch ~/ 1000)),
                onTap: () async {
                  final DateTime? d = await _pickDateTime(c, start);
                  if (d != null) set(() => start = d);
                },
              ),
              if (end != null)
                ListTile(
                  leading: const Icon(Icons.stop_rounded),
                  title: const Text('Fin'),
                  subtitle: Text(formatDayTime(end!.millisecondsSinceEpoch ~/ 1000)),
                  onTap: () async {
                    final DateTime? d = await _pickDateTime(c, end!);
                    if (d != null) set(() => end = d);
                  },
                ),
              if (!valid)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    end == null ? 'Le début ne peut pas être dans le futur.' : 'La fin doit être après le début.',
                    style: TextStyle(color: Theme.of(c).colorScheme.error),
                  ),
                ),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Annuler')),
            FilledButton(onPressed: valid ? () => Navigator.of(c).pop(true) : null, child: const Text('Enregistrer')),
          ],
        );
      },
    ),
  );
  if (ok != true) return;
  await ref
      .read(repositoryProvider)
      .setWorkoutTimes(w.id, startTs: start.millisecondsSinceEpoch ~/ 1000, endTs: end == null ? null : end!.millisecondsSinceEpoch ~/ 1000);
}
