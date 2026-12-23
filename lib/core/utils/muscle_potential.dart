// lib/core/utils/muscle_potential.dart
import 'dart:math' as math;

// Gain musculaire théorique à partir du poids et de la masse grasse (balance) :
// - masse maigre (FFM) = poids × (1 − masse grasse %), médiane des 7 dernières pesées complètes (une pesée faussée par l'eau pèse peu) ;
// - FFMI normalisé = FFM / taille² + 6,1 × (1,8 − taille) ; plafond naturel FFMI 25 (Kouri et al., 1995),
//   repère réaliste 22,5 : la plupart des naturels entraînés plafonnent vers 22–23, 25 est le haut de la distribution ;
// - rythme de prise de muscle selon l'ancienneté d'entraînement (Lyle McDonald) : 10, 5, 2,5 puis 1 kg par an,
//   borné par ce qu'il reste avant le plafond ;
// - rythme réel : pente de la masse maigre (moindres carrés) sur les 60 derniers jours, avec son erreur standard ;
// - pente de la masse grasse (kg) sur la même fenêtre, pour savoir quelle part de la prise de poids est du gras ;
// - plafond personnel si poignet et cheville sont saisis : masse maigre maximale de Casey Butt (« Your Muscular
//   Potential », ~300 champions naturels), au taux de gras actuel, repère réaliste au même rapport que 22,5/25 ; ventres musculaires ±3 %.

const double kNaturalFfmiCeiling = 25;
const double kRealisticFfmi = 22.5;

/// Gain annuel de muscle selon l'année d'entraînement en cours (0 = première année).
const List<double> kYearlyGainKg = <double>[10, 5, 2.5, 1];

/// Longueur des ventres musculaires par rapport aux tendons (long : biceps qui descend presque jusqu'au coude).
enum MuscleBellies { short, medium, long }

// shortcut: ±3 % repris d'un calculateur qui cite Casey Butt (ventres très longs : « up to approximately 3% »), pas lu
// dans son livre ; à revoir si une source primaire chiffre l'effet des insertions.
const double kBellyEffect = 0.03;

double bellyFactor(MuscleBellies b) => switch (b) {
  MuscleBellies.short => 1 - kBellyEffect,
  MuscleBellies.medium => 1,
  MuscleBellies.long => 1 + kBellyEffect,
};

/// Masse maigre maximale de Casey Butt en kg, au taux de gras [fatPct] (%) :
/// H^1,5 × (√poignet / 22,667 + √cheville / 17,0104) × (gras / 224 + 1), en pouces et livres.
/// Poignet au plus fin côté main de l'os, cheville au plus fin juste au-dessus des malléoles.
double buttMaxFfm({required double heightCm, required double wristCm, required double ankleCm, required double fatPct}) {
  const double inch = 2.54, lb = 0.45359237;
  final double h = heightCm / inch;
  return math.pow(h, 1.5) * (math.sqrt(wristCm / inch) / 22.667 + math.sqrt(ankleCm / inch) / 17.0104) * (fatPct / 224 + 1) * lb;
}

double normalizedFfmi(double ffmKg, double heightM) => ffmKg / (heightM * heightM) + 6.1 * (1.8 - heightM);

/// Masse maigre au FFMI [ffmi] (par défaut le plafond naturel) pour cette taille.
double ceilingFfm(double heightM, [double ffmi = kNaturalFfmiCeiling]) => (ffmi - 6.1 * (1.8 - heightM)) * heightM * heightM;

double median(List<double> v) {
  final List<double> s = <double>[...v]..sort();
  final int n = s.length;
  return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

double yearlyGainAt(double trainingYears) => kYearlyGainKg[trainingYears.floor().clamp(0, kYearlyGainKg.length - 1)];

/// Gain cumulé sur [months] mois à partir de [trainingYears] d'ancienneté, sans dépasser [remainingKg].
double projectedGain(double trainingYears, int months, double remainingKg) {
  double gain = 0;
  for (int m = 0; m < months; m++) {
    gain += yearlyGainAt(trainingYears + m / 12) / 12;
  }
  return gain.clamp(0, remainingKg < 0 ? 0 : remainingKg).toDouble();
}

class MusclePotential {
  const MusclePotential({
    required this.ffmKg,
    required this.ffmi,
    required this.ceilingKg,
    required this.realisticKg,
    required this.trainingYears,
    required this.monthlyKg,
    required this.gain12Kg,
    this.realMonthlyKg,
    this.realMonthlyErrKg,
    this.fatMonthlyKg,
    this.ceilingFfmi = kNaturalFfmiCeiling,
    this.realisticFfmi = kRealisticFfmi,
    this.personal = false,
  });

  /// FFMI normalisé du plafond et du repère réaliste (25 et 22,5 sans plafond personnel).
  final double ceilingFfmi;
  final double realisticFfmi;

  /// Vrai si le plafond vient de Casey Butt (poignet et cheville saisis), faux pour le FFMI 25 de Kouri.
  final bool personal;

  final double ffmKg;
  final double ffmi;
  final double ceilingKg;

  /// Masse maigre au FFMI réaliste ([kRealisticFfmi]).
  final double realisticKg;
  final double trainingYears;

  /// Rythme théorique actuel, kg de muscle par mois.
  final double monthlyKg;

  /// Gain théorique sur les 12 prochains mois.
  final double gain12Kg;

  /// Évolution réelle de la masse maigre, kg par mois (null : trop peu de pesées).
  final double? realMonthlyKg;

  /// Erreur standard de [realMonthlyKg], kg par mois.
  final double? realMonthlyErrKg;

  /// Évolution de la masse grasse (kg) sur les mêmes pesées, kg par mois.
  final double? fatMonthlyKg;

  /// Part du gras dans la variation de poids (0,65 = 65 %), ou null si le poids bouge de moins de 0,25 kg/mois
  /// ou si gras et masse maigre vont en sens opposés (recomposition ou fonte musculaire).
  double? get fatShare {
    final double? m = realMonthlyKg, f = fatMonthlyKg;
    if (m == null || f == null || (m + f).abs() < 0.25 || m * f < 0) return null;
    return f / (m + f);
  }

  double get remainingKg => (ceilingKg - ffmKg).clamp(0, double.infinity).toDouble();

  double get realisticRemainingKg => (realisticKg - ffmKg).clamp(0, double.infinity).toDouble();
}

/// Masse maigre (ou, avec [fat], masse grasse) en kg par jour, pour les jours qui ont à la fois un poids et une masse grasse.
List<(DateTime, double)> dailyFfm(List<(DateTime, double)> weight, List<(DateTime, double)> fatPct, {bool fat = false}) {
  final Map<DateTime, double> pct = <DateTime, double>{for (final (DateTime d, double v) in fatPct) d: v};
  return <(DateTime, double)>[
    for (final (DateTime d, double w) in weight)
      if (pct[d] != null && pct[d]! > 0 && pct[d]! < 60) (d, w * (fat ? pct[d]! / 100 : 1 - pct[d]! / 100)),
  ];
}

/// Pente en kg par 30 jours (moindres carrés) et son erreur standard, ou null sans 10 points couvrant 3 semaines.
({double slope, double err})? slopePerMonth(List<(DateTime, double)> pts) {
  if (pts.length < 10 || pts.last.$1.difference(pts.first.$1).inDays < 21) return null;
  final DateTime t0 = pts.first.$1;
  final List<double> x = <double>[for (final (DateTime d, double _) in pts) d.difference(t0).inHours / 24];
  final List<double> y = <double>[for (final (DateTime _, double v) in pts) v];
  final double mx = x.reduce((double a, double b) => a + b) / x.length;
  final double my = y.reduce((double a, double b) => a + b) / y.length;
  double num = 0, den = 0;
  for (int i = 0; i < x.length; i++) {
    num += (x[i] - mx) * (y[i] - my);
    den += (x[i] - mx) * (x[i] - mx);
  }
  if (den == 0) return null;
  final double b = num / den;
  double ssr = 0;
  for (int i = 0; i < x.length; i++) {
    final double r = y[i] - my - b * (x[i] - mx);
    ssr += r * r;
  }
  return (slope: b * 30, err: math.sqrt(ssr / (x.length - 2) / den) * 30);
}

/// null sans pesée complète. Plafond de Casey Butt si [wristCm] et [ankleCm] sont donnés, sinon FFMI 25 (Kouri).
MusclePotential? musclePotential({
  required double heightCm,
  required DateTime trainingStart,
  required DateTime now,
  required List<(DateTime, double)> weight,
  required List<(DateTime, double)> fatPct,
  double? wristCm,
  double? ankleCm,
  MuscleBellies bellies = MuscleBellies.medium,
}) {
  final List<(DateTime, double)> ffm = dailyFfm(weight, fatPct);
  if (ffm.isEmpty || heightCm < 120 || heightCm > 230) return null;
  final double h = heightCm / 100;
  final List<(DateTime, double)> recent = ffm.sublist(ffm.length > 7 ? ffm.length - 7 : 0);
  final double current = median(<double>[for (final (DateTime, double) p in recent) p.$2]);
  final bool personal = wristCm != null && ankleCm != null;
  // Taux de gras des mêmes pesées, borné à 5–25 % : Butt a calé son terme de gras vers 8–12 %.
  final Map<DateTime, double> pct = <DateTime, double>{for (final (DateTime d, double v) in fatPct) d: v};
  final double fatNow = median(<double>[for (final (DateTime d, double _) in recent) pct[d]!]).clamp(5, 25).toDouble();
  final double belly = bellyFactor(bellies);
  final double ceiling = (personal ? buttMaxFfm(heightCm: heightCm, wristCm: wristCm, ankleCm: ankleCm, fatPct: fatNow) : ceilingFfm(h)) * belly;
  // Repère réaliste au même rapport du plafond que 22,5 / 25 : saisir son ossature ne le fait pas sauter.
  final double realistic = ceiling * ceilingFfm(h, kRealisticFfmi) / ceilingFfm(h);
  final double remaining = ceiling - current;
  final double years = (now.difference(trainingStart).inDays / 365.25).clamp(0, 100).toDouble();
  final DateTime from = now.subtract(const Duration(days: 60));
  List<(DateTime, double)> window(List<(DateTime, double)> pts) => <(DateTime, double)>[
    for (final (DateTime, double) p in pts)
      if (!p.$1.isBefore(from)) p,
  ];
  final ({double slope, double err})? real = slopePerMonth(window(ffm));
  return MusclePotential(
    ffmKg: current,
    ffmi: normalizedFfmi(current, h),
    ceilingKg: ceiling,
    realisticKg: realistic,
    ceilingFfmi: normalizedFfmi(ceiling, h),
    realisticFfmi: normalizedFfmi(realistic, h),
    personal: personal,
    trainingYears: years,
    monthlyKg: remaining <= 0 ? 0 : yearlyGainAt(years) / 12,
    gain12Kg: projectedGain(years, 12, remaining),
    realMonthlyKg: real?.slope,
    realMonthlyErrKg: real?.err,
    fatMonthlyKg: slopePerMonth(window(dailyFfm(weight, fatPct, fat: true)))?.slope,
  );
}
