// lib/core/utils/superset.dart

// Supersets : chaque exercice porte un numéro de groupe (null = seul). Deux exercices voisins de même numéro sont liés.
// On manipule les liens « lié au suivant », puis on renumérote les groupes dans l'ordre (0, 1, 2…), sans groupe d'un seul exercice.

List<bool> supersetLinks(List<int?> groups) => <bool>[
  for (int i = 0; i < groups.length; i++) i + 1 < groups.length && groups[i] != null && groups[i] == groups[i + 1],
];

List<int?> supersetGroups(List<bool> linkNext) {
  final List<int?> out = List<int?>.filled(linkNext.length, null);
  int next = 0;
  int i = 0;
  while (i < linkNext.length) {
    int j = i;
    while (j + 1 < linkNext.length && linkNext[j]) {
      j++;
    }
    if (j > i) {
      for (int k = i; k <= j; k++) {
        out[k] = next;
      }
      next++;
    }
    i = j + 1;
  }
  return out;
}

/// Lie l'exercice [i] au suivant, ou le délie s'il l'était déjà.
List<int?> toggleSupersetLink(List<int?> groups, int i) {
  final List<bool> links = supersetLinks(groups);
  if (i < 0 || i + 1 >= groups.length) return supersetGroups(links);
  links[i] = !links[i];
  return supersetGroups(links);
}

/// Renumérote après une suppression ou un réordonnancement.
List<int?> normalizeSupersets(List<int?> groups) => supersetGroups(supersetLinks(groups));

/// « A », « B »… pour l'affichage.
String supersetLetter(int group) => String.fromCharCode(0x41 + group % 26);
