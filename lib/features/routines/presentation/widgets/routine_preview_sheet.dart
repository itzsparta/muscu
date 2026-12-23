// lib/features/routines/presentation/widgets/routine_preview_sheet.dart
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/superset.dart';
import 'routine_changes_card.dart';

enum RoutineAction { start, edit, duplicate }

/// Aperçu d'une routine avant de la démarrer : tous ses exercices, sans risque de la modifier par erreur.
Future<RoutineAction?> showRoutinePreview(BuildContext context, {required Routine routine, required Map<String, Exercise> exercises, String? lastDoneLabel}) =>
    showModalBottomSheet<RoutineAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext c) => RoutinePreviewSheet(routine: routine, exercises: exercises, lastDoneLabel: lastDoneLabel),
    );

class RoutinePreviewSheet extends StatelessWidget {
  const RoutinePreviewSheet({super.key, required this.routine, required this.exercises, this.lastDoneLabel});

  final Routine routine;
  final Map<String, Exercise> exercises;
  final String? lastDoneLabel;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final List<RoutineItem> items = RoutineItem.listFromJson(routine.itemsJson);
    final int totalSets = items.fold(0, (int n, RoutineItem i) => n + i.sets);
    void pick(RoutineAction a) => Navigator.of(context).pop(a);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(routine.name, style: text.titleLarge),
                Text(
                  <String>['${items.length} exercice${items.length > 1 ? 's' : ''} · $totalSets série${totalSets > 1 ? 's' : ''}', ?lastDoneLabel].join(' · '),
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
          Flexible(
            child: items.isEmpty
                ? const Padding(padding: EdgeInsets.all(20), child: Text('Routine vide : ajoute des exercices avec « Modifier ».'))
                : ListView(
                    shrinkWrap: true,
                    children: <Widget>[
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: RoutineChangesCard(items: items)),
                      for (final RoutineItem it in items)
                        ListTile(
                          dense: true,
                          leading: it.superset == null
                              ? const SizedBox(width: 28)
                              : CircleAvatar(
                                  radius: 14,
                                  backgroundColor: supersetColor(it.superset!),
                                  child: Text(
                                    supersetLetter(it.superset!),
                                    style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w700),
                                  ),
                                ),
                          title: Text(exercises[it.exerciseId]?.name ?? 'Exercice inconnu'),
                          subtitle: Text(exercises[it.exerciseId]?.muscle ?? ''),
                          trailing: Text('${it.sets} série${it.sets > 1 ? 's' : ''}', style: text.titleSmall),
                        ),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              children: <Widget>[
                IconButton(tooltip: 'Dupliquer', icon: const Icon(Icons.copy_rounded), onPressed: () => pick(RoutineAction.duplicate)),
                const SizedBox(width: 4),
                OutlinedButton.icon(onPressed: () => pick(RoutineAction.edit), icon: const Icon(Icons.edit_outlined), label: const Text('Modifier')),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => pick(RoutineAction.start),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Démarrer'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
