// lib/features/workout/presentation/widgets/text_prompt.dart
import 'package:material_ui/material_ui.dart';

/// Boîte de saisie d'un texte. Renvoie null si annulée.
Future<String?> promptText(BuildContext context, {required String title, String initial = '', bool multiline = false}) {
  return showDialog<String>(
    context: context,
    builder: (BuildContext c) => _TextPrompt(title: title, initial: initial, multiline: multiline),
  );
}

class _TextPrompt extends StatefulWidget {
  const _TextPrompt({required this.title, required this.initial, required this.multiline});

  final String title;
  final String initial;
  final bool multiline;

  @override
  State<_TextPrompt> createState() => _TextPromptState();
}

class _TextPromptState extends State<_TextPrompt> {
  late final TextEditingController _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _c,
        autofocus: true,
        maxLines: widget.multiline ? 5 : 1,
        maxLength: widget.multiline ? 2000 : 100,
        onSubmitted: widget.multiline ? null : (String v) => Navigator.of(context).pop(v),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.of(context).pop(_c.text), child: const Text('OK')),
      ],
    );
  }
}
