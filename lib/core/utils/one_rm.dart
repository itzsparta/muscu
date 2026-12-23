// lib/core/utils/one_rm.dart

/// 1RM estimé (Epley), de 1 à 10 reps seulement : au-delà la formule surestime (102,5 × 12 donnerait 143,5). Même règle que le serveur.
/// Arrondi au 0,5 kg : une estimation au centième serait une fausse précision. 1 rep garde la charge exacte.
double? estimateOneRm(double weightKg, int reps) {
  if (reps < 1 || reps > 10 || weightKg <= 0) return null;
  // Même arrondi que le SQL de ExerciseBests.bests (repository.dart) : ROUND et round() arrondissent tous deux .5 vers le haut.
  return reps == 1 ? weightKg : (weightKg * (1 + reps / 30) * 2).round() / 2;
}

/// Charge pour l'affichage : jusqu'à 2 décimales utiles (61,25, 62,5, 100), virgule française.
/// Pas pour le CSV ni le serveur, qui gardent le point.
String formatKg(double? kg) {
  if (kg == null) return '-';
  final String s = ((kg * 100).round() / 100).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return (s == '-0' ? '0' : s).replaceAll('.', ',');
}
