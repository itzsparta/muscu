// lib/features/routines/presentation/screens/routine_edit_screen.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/routine_sync.dart';
import '../../../../core/utils/superset.dart';

/// Création ou modification d'une routine. Brouillon local, écrit en base à « Enregistrer ».
/// Avec [copyFromId] : nouvelle routine pré-remplie depuis celle-ci (duplication).
class RoutineEditScreen extends ConsumerStatefulWidget {
  const RoutineEditScreen({super.key, this.routineId, this.copyFromId});

  final String? routineId;
  final String? copyFromId;

  @override
  ConsumerState<RoutineEditScreen> createState() => _RoutineEditScreenState();
}

class _RoutineEditScreenState extends ConsumerState<RoutineEditScreen> {
  final TextEditingController _name = TextEditingController();
  List<RoutineItem> _items = <RoutineItem>[];
  String _savedName = '';
  List<RoutineItem> _savedItems = <RoutineItem>[];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final String? id = widget.routineId ?? widget.copyFromId;
    if (id != null) {
      final Routine? r = await ref.read(repositoryProvider).routine(id);
      if (r != null) {
        _items = RoutineItem.listFromJson(r.itemsJson);
        if (widget.routineId != null) {
          _name.text = r.name;
          _savedName = r.name;
          _savedItems = _items;
        } else {
          // Copie jamais enregistrée : brouillon « modifié », le retour demande confirmation. Reste sous 100 caractères.
          _name.text = '${r.name.length > 92 ? r.name.substring(0, 92) : r.name} (copie)';
        }
      }
    }
    if (mounted) setState(() => _loaded = true);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final String? id = await context.push<String>('/pick-exercise');
    if (id == null || _items.length >= 40) return;
    setState(() => _items = <RoutineItem>[..._items, RoutineItem(exerciseId: id, sets: 3)]);
  }

  void _setSets(int i, int sets) {
    setState(() => _items = <RoutineItem>[for (final (int j, RoutineItem it) in _items.indexed) j == i ? it.copyWith(sets: sets.clamp(1, 20)) : it]);
  }

  static List<RoutineItem> _withGroups(List<RoutineItem> items, List<int?> groups) => <RoutineItem>[
    for (final (int k, RoutineItem it) in items.indexed) it.copyWith(superset: () => groups[k]),
  ];

  static List<RoutineItem> _renumber(List<RoutineItem> items) =>
      _withGroups(items, normalizeSupersets(<int?>[for (final RoutineItem it in items) it.superset]));

  void _toggleLink(int i) {
    setState(() => _items = _withGroups(_items, toggleSupersetLink(<int?>[for (final RoutineItem it in _items) it.superset], i)));
  }

  bool get _dirty => _name.text.trim() != _savedName.trim() || routineChanged(_savedItems, _items);

  /// Retour avec des modifications : enregistrer, quitter sans enregistrer, ou rester (fermeture du dialogue).
  Future<void> _confirmLeave() async {
    final bool? save = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Modifications non enregistrées'),
        content: const Text('Enregistrer la routine avant de quitter ?'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Quitter sans enregistrer')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (save == null || !mounted) return;
    if (save) return _save();
    context.pop();
  }

  Future<void> _delete() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Supprimer la routine ?'),
        content: Text('« ${_name.text.trim()} » sera supprimée. Les séances déjà faites restent dans l\'historique.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Annuler')),
          FilledButton(style: dangerFilled(Theme.of(c).colorScheme), onPressed: () => Navigator.of(c).pop(true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(repositoryProvider).deleteRoutine(widget.routineId!);
    if (mounted) context.pop();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Donne un nom à la routine')));
      return;
    }
    await ref.read(repositoryProvider).saveRoutine(id: widget.routineId, name: _name.text, items: _items);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, Exercise> byId = <String, Exercise>{for (final Exercise e in ref.watch(exercisesProvider).value ?? <Exercise>[]) e.id: e};
    return PopScope(
      canPop: false,
      // Les pop explicites (enregistrer, supprimer) passent ici avec didPop vrai.
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (didPop) return;
        if (_dirty) {
          _confirmLeave();
        } else {
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.routineId == null ? 'Nouvelle routine' : 'Routine'),
          actions: <Widget>[
            if (widget.routineId != null) IconButton(tooltip: 'Supprimer', icon: const Icon(Icons.delete_outline), onPressed: _delete),
            TextButton(onPressed: _save, child: const Text('Enregistrer')),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add), label: const Text('Exercice')),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: TextField(
                      controller: _name,
                      maxLength: 100,
                      decoration: const InputDecoration(labelText: 'Nom'),
                    ),
                  ),
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.only(bottom: 88),
                      itemCount: _items.length,
                      onReorderItem: (int from, int to) => setState(() {
                        final List<RoutineItem> l = <RoutineItem>[..._items];
                        final RoutineItem it = l.removeAt(from);
                        l.insert(to, it);
                        _items = _renumber(l);
                      }),
                      itemBuilder: (BuildContext context, int i) {
                        final List<bool> links = supersetLinks(<int?>[for (final RoutineItem x in _items) x.superset]);
                        final RoutineItem it = _items[i];
                        final bool linked = links[i];
                        final TextTheme tt = Theme.of(context).textTheme;
                        // Deux lignes : le nom garde toute la largeur en portrait, les réglages passent dessous.
                        return Padding(
                          key: ValueKey<String>('$i-${it.exerciseId}'),
                          padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  if (it.superset != null) ...<Widget>[
                                    CircleAvatar(
                                      radius: 14,
                                      backgroundColor: supersetColor(it.superset!),
                                      child: Text(
                                        supersetLetter(it.superset!),
                                        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                  ],
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(byId[it.exerciseId]?.name ?? 'Exercice inconnu', style: tt.titleMedium),
                                        Text(byId[it.exerciseId]?.muscle ?? '', style: tt.bodySmall),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Retirer',
                                    icon: const Icon(Icons.close),
                                    onPressed: () => setState(() => _items = _renumber(<RoutineItem>[..._items]..removeAt(i))),
                                  ),
                                ],
                              ),
                              Row(
                                children: <Widget>[
                                  IconButton(tooltip: 'Une série de moins', icon: const Icon(Icons.remove), onPressed: () => _setSets(i, it.sets - 1)),
                                  Text('${it.sets} séries'),
                                  IconButton(tooltip: 'Une série de plus', icon: const Icon(Icons.add), onPressed: () => _setSets(i, it.sets + 1)),
                                  const Spacer(),
                                  TextButton.icon(
                                    icon: Icon(linked ? Icons.link_rounded : Icons.link_off_rounded),
                                    label: Text(linked ? 'Superset' : 'Lier au suivant'),
                                    style: linked ? TextButton.styleFrom(foregroundColor: supersetColor(it.superset ?? 0)) : null,
                                    onPressed: i + 1 < _items.length ? () => _toggleLink(i) : null,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
