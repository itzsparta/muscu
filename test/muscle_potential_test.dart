// test/muscle_potential_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/utils/muscle_potential.dart';

void main() {
  test('FFMI normalisé et plafond naturel', () {
    expect(normalizedFfmi(57.3, 1.75), closeTo(19.0, 0.05));
    expect(normalizedFfmi(ceilingFfm(1.75), 1.75), closeTo(25, 1e-9));
    expect(ceilingFfm(1.80), closeTo(81.0, 1e-9));
    expect(ceilingFfm(1.80, kRealisticFfmi), closeTo(72.9, 1e-9));
    expect(median(<double>[3, 1, 2]), 2);
    expect(median(<double>[4, 1, 3, 2]), 2.5);
  });

  test('rythme selon l\'ancienneté, borné par le plafond', () {
    expect(yearlyGainAt(0.5), 10);
    expect(yearlyGainAt(1.2), 5);
    expect(yearlyGainAt(7), 1);
    expect(projectedGain(0, 12, 50), closeTo(10, 1e-9));
    expect(projectedGain(0.5, 12, 50), closeTo(7.5, 1e-9)); // 6 mois à 10 kg/an puis 6 mois à 5 kg/an
    expect(projectedGain(0, 12, 3), 3);
    expect(projectedGain(0, 12, -1), 0);
  });

  test('pente réelle de la masse maigre', () {
    final DateTime d0 = DateTime(2026, 9, 1);
    final List<(DateTime, double)> pts = <(DateTime, double)>[for (int i = 0; i < 30; i++) (d0.add(Duration(days: 2 * i)), 55 + i * 2 / 30)];
    expect(slopePerMonth(pts)!.slope, closeTo(1.0, 1e-9)); // +1 kg / 30 j
    expect(slopePerMonth(pts)!.err, closeTo(0, 1e-9)); // droite parfaite
    final List<(DateTime, double)> noisy = <(DateTime, double)>[
      for (final (int i, (DateTime, double) p) in pts.indexed) (p.$1, p.$2 + (i.isEven ? 0.5 : -0.5)),
    ];
    expect(slopePerMonth(noisy)!.err, greaterThan(0.05));
    expect(slopePerMonth(pts.take(5).toList()), isNull);
  });

  test('bout à bout : pesées appariées, moyenne des 7 dernières', () {
    final DateTime d0 = DateTime(2026, 9, 1);
    final List<(DateTime, double)> weight = <(DateTime, double)>[for (int i = 0; i < 60; i++) (d0.add(Duration(days: i)), 65)];
    final List<(DateTime, double)> fat = <(DateTime, double)>[
      for (int i = 0; i < 60; i++)
        if (i != 59) (d0.add(Duration(days: i)), 12),
    ];
    final MusclePotential p = musclePotential(heightCm: 175, trainingStart: DateTime(2025, 9, 1), now: DateTime(2026, 10, 30), weight: weight, fatPct: fat)!;
    expect(p.ffmKg, closeTo(57.2, 1e-9));
    expect(p.trainingYears, closeTo(1.16, 0.01));
    expect(p.monthlyKg, closeTo(5 / 12, 1e-9));
    expect(p.realMonthlyKg, closeTo(0, 1e-9));
    expect(p.fatMonthlyKg, closeTo(0, 1e-9));
    expect(p.fatShare, isNull); // poids stable
    expect(p.remainingKg, closeTo(ceilingFfm(1.75) - 57.2, 1e-9));
    expect(p.realisticRemainingKg, closeTo(ceilingFfm(1.75, kRealisticFfmi) - 57.2, 1e-9));
    expect(musclePotential(heightCm: 175, trainingStart: d0, now: d0, weight: weight, fatPct: <(DateTime, double)>[]), isNull);
  });

  test('médiane des 7 dernières : une pesée aberrante ne bouge pas la masse maigre', () {
    final DateTime d0 = DateTime(2026, 9, 1);
    final List<(DateTime, double)> weight = <(DateTime, double)>[for (int i = 0; i < 7; i++) (d0.add(Duration(days: i)), i == 6 ? 68 : 65)];
    final List<(DateTime, double)> fat = <(DateTime, double)>[for (final (DateTime d, double _) in weight) (d, 12)];
    expect(musclePotential(heightCm: 175, trainingStart: d0, now: d0, weight: weight, fatPct: fat)!.ffmKg, closeTo(57.2, 1e-9));
  });

  test('part du gras dans la prise de poids', () {
    final DateTime d0 = DateTime(2026, 9, 1);
    // +1 kg/mois de poids à 20 % de gras marginal : masse maigre +0,8, gras +0,2.
    final List<(DateTime, double)> weight = <(DateTime, double)>[for (int i = 0; i < 60; i++) (d0.add(Duration(days: i)), 60 + i / 30)];
    final List<(DateTime, double)> fat = <(DateTime, double)>[for (final (DateTime d, double w) in weight) (d, (6 + 0.2 * (w - 60)) / w * 100)];
    final MusclePotential p = musclePotential(heightCm: 175, trainingStart: d0, now: DateTime(2026, 10, 30), weight: weight, fatPct: fat)!;
    expect(p.realMonthlyKg, closeTo(0.8, 1e-6));
    expect(p.fatMonthlyKg, closeTo(0.2, 1e-6));
    expect(p.fatShare, closeTo(0.2, 1e-6));
    expect(
      const MusclePotential(
        ffmKg: 0,
        ffmi: 0,
        ceilingKg: 0,
        realisticKg: 0,
        trainingYears: 0,
        monthlyKg: 0,
        gain12Kg: 0,
        realMonthlyKg: 0.5,
        fatMonthlyKg: -0.5,
      ).fatShare,
      isNull,
    );
  });

  test('Casey Butt : masse maigre maximale d\'après taille, poignet et cheville (exemples publiés)', () {
    // 71 in, poignet 7,5 in, cheville 9,8 in, 10 % de gras : 190,51 lb publiés.
    expect(buttMaxFfm(heightCm: 71 * 2.54, wristCm: 7.5 * 2.54, ankleCm: 9.8 * 2.54, fatPct: 10) / 0.45359237, closeTo(190.51, 0.05));
    // 178 cm, 17,5 et 22,5 cm, 10 % : 80,8 kg publiés ; ossature moyenne, plafond proche du FFMI 25 de Kouri.
    final double m = buttMaxFfm(heightCm: 178, wristCm: 17.5, ankleCm: 22.5, fatPct: 10);
    expect(m, closeTo(80.8, 0.05));
    expect(normalizedFfmi(m, 1.78), closeTo(25.6, 0.1));
    expect(bellyFactor(MuscleBellies.medium), 1);
    expect(bellyFactor(MuscleBellies.long), closeTo(1.03, 1e-9));
    expect(bellyFactor(MuscleBellies.short), closeTo(0.97, 1e-9));
  });

  test('plafond personnel : poignet et cheville au taux de gras actuel, ventres musculaires ±3 %', () {
    final DateTime d0 = DateTime(2026, 9, 1);
    final List<(DateTime, double)> weight = <(DateTime, double)>[for (int i = 0; i < 7; i++) (d0.add(Duration(days: i)), 80)];
    final List<(DateTime, double)> fat = <(DateTime, double)>[for (final (DateTime d, double _) in weight) (d, 15)];
    MusclePotential? at({double? wrist, double? ankle, MuscleBellies bellies = MuscleBellies.medium}) =>
        musclePotential(heightCm: 178, trainingStart: d0, now: d0, weight: weight, fatPct: fat, wristCm: wrist, ankleCm: ankle, bellies: bellies);
    final double butt = buttMaxFfm(heightCm: 178, wristCm: 16.5, ankleCm: 21.5, fatPct: 15);
    final MusclePotential p = at(wrist: 16.5, ankle: 21.5)!;
    expect(p.personal, isTrue);
    expect(p.ceilingKg, closeTo(butt, 1e-9));
    expect(p.realisticKg, closeTo(butt * ceilingFfm(1.78, kRealisticFfmi) / ceilingFfm(1.78), 1e-9));
    expect(p.ceilingFfmi, closeTo(normalizedFfmi(butt, 1.78), 1e-9));
    expect(at(wrist: 16.5, ankle: 21.5, bellies: MuscleBellies.long)!.ceilingKg, closeTo(butt * 1.03, 1e-9));
    // Sans les deux mesures : plafond FFMI 25 de Kouri, inchangé ; les ventres musculaires s'appliquent quand même.
    final MusclePotential k = at(wrist: 16.5)!;
    expect(k.personal, isFalse);
    expect(k.ceilingKg, closeTo(ceilingFfm(1.78), 1e-9));
    expect(k.ceilingFfmi, closeTo(25, 1e-9));
    expect(k.realisticFfmi, closeTo(kRealisticFfmi, 1e-9));
    expect(at(bellies: MuscleBellies.short)!.ceilingKg, closeTo(ceilingFfm(1.78) * 0.97, 1e-9));
  });
}
