// lib/features/exercises/presentation/screens/exercises_screen.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/muscles.dart';
import '../../../../core/media/exercise_media.dart';
import '../../../../core/providers.dart';
import '../providers/exercise_filter.dart';
import '../widgets/exercise_edit_dialog.dart';

/// Bibliothèque d'exercices. En mode [pick], un appui renvoie l'identifiant choisi.
class ExercisesScreen extends ConsumerStatefulWidget {
  const ExercisesScreen({super.key, this.pick = false});

  final bool pick;

  @override
  ConsumerState<ExercisesScreen> createState() => _ExercisesScreenState();
}

class _ExercisesScreenState extends ConsumerState<ExercisesScreen> {
  bool _onlyDuplicates = false;

  bool get pick => widget.pick;

  @override
  Widget build(BuildContext context) {
    final ExerciseFilterState filter = ref.watch(exerciseFilterProvider);
    final List<Exercise> all = ref.watch(exercisesProvider).value ?? <Exercise>[];
    final Map<String, Exercise> dups = _cachedDuplicates(all);
    final List<Exercise> found = searchExercises(all, filter.query);
    final Map<String, int> perMuscle = <String, int>{};
    for (final Exercise e in found) {
      perMuscle[e.muscle] = (perMuscle[e.muscle] ?? 0) + 1;
    }
    List<Exercise> list = found.where((Exercise e) => filter.muscle == null || e.muscle == filter.muscle).toList();
    final bool onlyDups = _onlyDuplicates && dups.isNotEmpty;
    if (onlyDups) {
      // Groupé par paire : chaque doublon juste à côté de son jumeau.
      list = list.where((Exercise e) => dups.containsKey(e.id)).toList()
        ..sort((Exercise a, Exercise b) => duplicateKey(a.name).compareTo(duplicateKey(b.name)));
    }

    return Scaffold(
      appBar: AppBar(title: Text(pick ? 'Choisir un exercice' : 'Exercices')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final String? id = await showExerciseEditDialog(context, ref);
          if (id != null && pick && context.mounted) context.pop(id);
        },
        icon: const Icon(Icons.add),
        label: const Text('Nouvel exercice'),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              autofocus: pick,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Rechercher'),
              onChanged: ref.read(exerciseFilterProvider.notifier).setQuery,
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: <Widget>[
                if (!pick && dups.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                      avatar: const Icon(Icons.content_copy, size: 18),
                      label: Text('Doublons (${dups.length})'),
                      selected: onlyDups,
                      onSelected: (bool s) => setState(() => _onlyDuplicates = s),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text('Tous (${found.length})'),
                    selected: filter.muscle == null,
                    onSelected: (_) => ref.read(exerciseFilterProvider.notifier).setMuscle(null),
                  ),
                ),
                // Seuls les muscles qui ont un résultat, avec leur nombre : la recherche se lit d'un coup d'œil.
                for (final String m in kMuscles)
                  if ((perMuscle[m] ?? 0) > 0 || filter.muscle == m)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text('$m (${perMuscle[m] ?? 0})'),
                        selected: filter.muscle == m,
                        onSelected: (bool s) => ref.read(exerciseFilterProvider.notifier).setMuscle(s ? m : null),
                      ),
                    ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: list.length,
              itemBuilder: (BuildContext context, int i) {
                final Exercise e = list[i];
                final Exercise? twin = dups[e.id];
                return ListTile(
                  leading: ExerciseThumb(name: e.name),
                  title: Text(e.name),
                  subtitle: Text.rich(
                    TextSpan(
                      text: '${e.muscle} · ${e.equipment}',
                      children: <InlineSpan>[
                        if (twin != null)
                          TextSpan(
                            text: '\nDoublon probable de « ${twin.name} »',
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                      ],
                    ),
                  ),
                  onTap: () => pick ? context.pop(e.id) : context.push('/exercise/${e.id}'),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

const String _kAccented = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿ';
const String _kPlain = 'aaaaaaceeeeiiiinooooouuuuyy';

/// Mots vides ignorés : « tirage à la poulie » et « tirage poulie » se valent.
const Set<String> _kStopWords = <String>{
  'a',
  'au',
  'aux',
  'la',
  'le',
  'les',
  'l',
  'de',
  'du',
  'des',
  'd',
  'en',
  'et',
  'avec',
  'sur',
};

/// Mots normalisés : minuscules, sans accents ni ponctuation, sans mots vides ; « s », « x » puis « e » finaux
/// retirés pour que pluriel et féminin rejoignent la forme de base (« coudes ouverts » = « coude ouvert »).
@visibleForTesting
List<String> exerciseWords(String s) {
  final String folded = s.toLowerCase().split('').map((String c) => _fold(c)).join();
  return <String>[
    for (final String w in folded.split(RegExp(r'[^a-z0-9]+')))
      if (w.isNotEmpty && !_kStopWords.contains(w)) _stem(w),
  ];
}

String _fold(String c) {
  if (c == 'œ') return 'oe';
  if (c == 'æ') return 'ae';
  final int i = _kAccented.indexOf(c);
  return i < 0 ? c : _kPlain[i];
}

String _stem(String w) {
  String r = w;
  if (r.length > 3 && (r.endsWith('s') || r.endsWith('x'))) r = r.substring(0, r.length - 1);
  if (r.length > 3 && r.endsWith('e')) r = r.substring(0, r.length - 1);
  return r;
}

/// Distance d'édition (Levenshtein), arrêtée dès qu'elle dépasse [max].
int _distance(String a, String b, int max) {
  if ((a.length - b.length).abs() > max) return max + 1;
  List<int> prev = List<int>.generate(b.length + 1, (int j) => j);
  for (int i = 1; i <= a.length; i++) {
    final List<int> cur = <int>[i, ...List<int>.filled(b.length, 0)];
    int best = i;
    for (int j = 1; j <= b.length; j++) {
      final int sub = prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      final int v = sub < prev[j] + 1 ? sub : prev[j] + 1;
      cur[j] = v < cur[j - 1] + 1 ? v : cur[j - 1] + 1;
      if (cur[j] < best) best = cur[j];
    }
    if (best > max) return max + 1;
    prev = cur;
  }
  return prev[b.length];
}

/// 0 : le mot cible commence par le mot cherché ; 1 : une faute de frappe près ; null : pas de correspondance.
int? _wordMatch(String q, String t) {
  if (t.startsWith(q)) return 0;
  if (q.length < 4 || t.length < 4) return null;
  if (_distance(q, t, 1) <= 1 || (t.length > q.length && _distance(q, t.substring(0, q.length), 1) <= 1)) return 1;
  return null;
}

/// Recherche tolérante sur le nom, le muscle et le matériel : chaque mot tapé doit se retrouver, dans n'importe
/// quel ordre, au début d'un mot ou à une faute près. Les correspondances exactes passent avant les approchées.
List<Exercise> searchExercises(List<Exercise> all, String query) {
  final List<String> qs = exerciseWords(query);
  if (qs.isEmpty) return all;
  final List<(int, int)> hits = <(int, int)>[];
  for (int i = 0; i < all.length; i++) {
    final Exercise e = all[i];
    final List<String> ts = exerciseWords('${e.name} ${e.muscle} ${e.equipment}');
    int typos = 0;
    bool ok = true;
    for (final String q in qs) {
      int? best;
      for (final String t in ts) {
        final int? m = _wordMatch(q, t);
        if (m != null && (best == null || m < best)) best = m;
        if (best == 0) break;
      }
      if (best == null) {
        ok = false;
        break;
      }
      typos += best;
    }
    if (ok) hits.add((typos, i));
  }
  // Tri stable : à fautes égales, l'ordre alphabétique d'origine est gardé.
  hits.sort(((int, int) a, (int, int) b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return <Exercise>[for (final (int _, int i) in hits) all[i]];
}

/// Clé de doublon : mots normalisés triés (« Coudes ouverts rowing » = « rowing coude ouvert »).
@visibleForTesting
String duplicateKey(String name) => (exerciseWords(name)..sort()).join(' ');

/// Doublons probables : même clé, ou une seule lettre d'écart sur une clé d'au moins 8 caractères
/// (« turage » / « tirage »). Renvoie, pour chaque exercice concerné, le premier jumeau trouvé.
Map<String, Exercise> probableDuplicates(List<Exercise> all) {
  final List<String> keys = <String>[for (final Exercise e in all) duplicateKey(e.name)];
  final Map<String, Exercise> out = <String, Exercise>{};
  for (int i = 0; i < all.length; i++) {
    for (int j = i + 1; j < all.length; j++) {
      final String a = keys[i], b = keys[j];
      if (a == b || (a.length >= 8 && b.length >= 8 && _distance(a, b, 1) <= 1)) {
        out.putIfAbsent(all[i].id, () => all[j]);
        out.putIfAbsent(all[j].id, () => all[i]);
      }
    }
  }
  return out;
}

// Comparaison en O(n²) : recalculée seulement quand la liste d'exercices change, pas à chaque frappe.
List<Exercise>? _dupSource;
Map<String, Exercise> _dupCache = <String, Exercise>{};
Map<String, Exercise> _cachedDuplicates(List<Exercise> all) {
  if (!identical(all, _dupSource)) {
    _dupSource = all;
    _dupCache = probableDuplicates(all);
  }
  return _dupCache;
}
