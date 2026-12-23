// lib/core/utils/plates.dart

/// Disques courants en salle, du plus lourd au plus léger (kg).
const List<double> kPlates = <double>[25, 20, 15, 10, 5, 2.5, 1.25];

/// Disques à mettre de chaque côté pour [totalKg] avec une barre de [barKg], du plus lourd au plus léger.
/// Renvoie null si la charge est sous la barre ou n'est pas réalisable avec [plates].
List<double>? platesPerSide(double totalKg, double barKg, {List<double> plates = kPlates}) {
  if (totalKg < barKg) return null;
  // Calcul en centièmes de kg : pas d'erreur d'arrondi sur 1,25.
  int left = ((totalKg - barKg) * 100 / 2).round();
  if (((totalKg - barKg) * 100).round().isOdd) return null;
  final List<double> out = <double>[];
  for (final double p in plates) {
    final int c = (p * 100).round();
    while (left >= c) {
      out.add(p);
      left -= c;
    }
  }
  return left == 0 ? out : null;
}
