// lib/features/exercises/presentation/widgets/exercise_edit_dialog.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/muscles.dart';
import '../../../../core/providers.dart';

/// Crée ou modifie un exercice. Renvoie son identifiant, ou null si annulé.
Future<String?> showExerciseEditDialog(BuildContext context, WidgetRef ref, {Exercise? exercise}) async {
  final (String, String, String)? r = await showDialog<(String, String, String)>(
    context: context,
    builder: (BuildContext c) => _ExerciseEditDialog(exercise: exercise),
  );
  if (r == null) return null;
  return ref.read(repositoryProvider).saveExercise(id: exercise?.id, name: r.$1, muscle: r.$2, equipment: r.$3);
}

class _ExerciseEditDialog extends StatefulWidget {
  const _ExerciseEditDialog({this.exercise});

  final Exercise? exercise;

  @override
  State<_ExerciseEditDialog> createState() => _ExerciseEditDialogState();
}

class _ExerciseEditDialogState extends State<_ExerciseEditDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.exercise?.name ?? '');
  late String _muscle = kMuscles.contains(widget.exercise?.muscle) ? widget.exercise!.muscle : 'autre';
  late String _equipment = kEquipments.contains(widget.exercise?.equipment) ? widget.exercise!.equipment : 'autre';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.exercise == null ? 'Nouvel exercice' : 'Modifier l\'exercice'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(controller: _name, autofocus: true, maxLength: 100, decoration: const InputDecoration(labelText: 'Nom')),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _muscle,
            decoration: const InputDecoration(labelText: 'Muscle'),
            items: <DropdownMenuItem<String>>[for (final String m in kMuscles) DropdownMenuItem<String>(value: m, child: Text(m))],
            onChanged: (String? v) => setState(() => _muscle = v ?? 'autre'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _equipment,
            decoration: const InputDecoration(labelText: 'Matériel'),
            items: <DropdownMenuItem<String>>[for (final String m in kEquipments) DropdownMenuItem<String>(value: m, child: Text(m))],
            onChanged: (String? v) => setState(() => _equipment = v ?? 'autre'),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(
          onPressed: () {
            if (_name.text.trim().isEmpty) return;
            Navigator.of(context).pop((_name.text.trim(), _muscle, _equipment));
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
