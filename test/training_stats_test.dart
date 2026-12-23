// test/training_stats_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/utils/training_stats.dart';

int _ts(int y, int m, int d, [int h = 18]) => DateTime(y, m, d, h).millisecondsSinceEpoch ~/ 1000;

StatRow _r(String w, int ts, {String muscle = 'quadriceps', String kind = 'normal', double kg = 100, int reps = 10}) =>
    StatRow(workoutId: w, startTs: ts, muscle: muscle, kind: kind, weightKg: kg, reps: reps);

void main() {
  test('lundi de la semaine', () {
    expect(mondayOf(DateTime(2026, 11, 22, 23)), DateTime(2026, 11, 16)); // dimanche
    expect(mondayOf(DateTime(2026, 11, 16)), DateTime(2026, 11, 16));
  });

  test('par semaine : séances distinctes, échauffements hors séries et volume, semaines vides à zéro', () {
    final List<StatRow> rows = <StatRow>[
      _r('a', _ts(2026, 11, 17), kind: 'warmup', kg: 40),
      _r('a', _ts(2026, 11, 17)),
      _r('a', _ts(2026, 11, 17)),
      _r('b', _ts(2026, 11, 21), kg: 50, reps: 12),
      _r('c', _ts(2026, 11, 3)),
    ];
    final List<WeekStat> w = weeklyStats(
      rows,
      now: DateTime(2026, 11, 22),
      weeks: 4,
      gymVisits: <DateTime, int>{DateTime(2026, 11, 18): 1, DateTime(2026, 11, 20): 1},
    );
    expect(w.map((WeekStat s) => s.monday), <DateTime>[DateTime(2026, 10, 26), DateTime(2026, 11, 2), DateTime(2026, 11, 9), DateTime(2026, 11, 16)]);
    expect(w.map((WeekStat s) => s.sessions), <int>[0, 1, 0, 2]);
    expect(w.last.workSets, 3);
    expect(w.last.volumeKg, 2600);
    expect(w.last.gymVisits, 2);
    expect(w.first.gymVisits, 0);
    expect(weeklyStats(rows, now: DateTime(2026, 11, 22), weeks: 1).single.gymVisits, isNull);
  });

  test('séries par muscle depuis une date, triées', () {
    final List<StatRow> rows = <StatRow>[
      _r('a', _ts(2026, 11, 20), muscle: 'dos'),
      _r('a', _ts(2026, 11, 20), muscle: 'quadriceps'),
      _r('a', _ts(2026, 11, 20), muscle: 'quadriceps'),
      _r('a', _ts(2026, 11, 20), muscle: 'quadriceps', kind: 'warmup'),
      _r('z', _ts(2026, 11, 1), muscle: 'dos'),
    ];
    expect(setsPerMuscle(rows, from: DateTime(2026, 11, 16)), <(String, int)>[('quadriceps', 2), ('dos', 1)]);
  });

  test('tendance : moyennes 7 j comparées à 30 j d\'écart, une pesée aberrante pèse peu', () {
    final DateTime d0 = DateTime(2026, 10, 1);
    // 80 kg pendant 40 jours, sauf une pesée à 83 le dernier jour (eau).
    final List<(DateTime, double)> pts = <(DateTime, double)>[for (int i = 0; i < 40; i++) (d0.add(Duration(days: i)), i == 39 ? 83 : 80)];
    final ({double value, double delta, int days}) t = smoothedDelta(pts)!;
    expect(t.days, 30);
    expect(t.value, closeTo(80 + 3 / 7, 1e-9)); // 7 pesées dans la fenêtre, une seule à 83
    expect(t.delta, closeTo(3 / 7, 1e-9));
  });

  test('tendance : historique court, base sur le premier point ; trou avant la date cible', () {
    final DateTime d0 = DateTime(2026, 10, 1);
    final ({double value, double delta, int days}) short = smoothedDelta(<(DateTime, double)>[(d0, 70), (d0.add(const Duration(days: 10)), 71)])!;
    expect(short.days, 10);
    expect(short.delta, 1);
    // Dernière pesée avant la cible (J-30) faite à J-45 : la base est la moyenne qui finit à J-45.
    final List<(DateTime, double)> gap = <(DateTime, double)>[(d0, 60), (d0.add(const Duration(days: 3)), 62), (d0.add(const Duration(days: 48)), 63)];
    final ({double value, double delta, int days}) g = smoothedDelta(gap)!;
    expect(g.days, 45);
    expect(g.delta, 2); // 63 face à la moyenne de 60 et 62
    expect(smoothedDelta(<(DateTime, double)>[(d0, 1)]), isNull);
  });

  test('tendance de force : séances espacées, moyennes sur 14 j à 28 j d\'écart', () {
    final DateTime d0 = DateTime(2026, 10, 1);
    // 1RM de 100 puis 104 kg, une séance tous les 4 jours pendant 8 semaines.
    final List<(DateTime, double)> pts = <(DateTime, double)>[for (int i = 0; i < 15; i++) (d0.add(Duration(days: 4 * i)), i < 7 ? 100 : 104)];
    final ({double value, double delta, int days}) t = smoothedDelta(pts, days: 28, avgDays: 14)!;
    expect(t.days, 28);
    expect(t.value, 104);
    expect(t.delta, 3); // base : séances des jours 16, 20, 24 (100) et 28 (104), moyenne 101
  });

  StatRow s(String w, int day, double kg, int reps, {String ex = 'e', String kind = 'normal'}) =>
      StatRow(workoutId: w, startTs: _ts(2026, 11, day), muscle: '', kind: kind, weightKg: kg, reps: reps, exerciseId: ex);

  test('force : 1RM estimé si chaque séance a une série de 1 à 10 reps', () {
    final StrengthSeries f = strengthSeries(<StatRow>[s('a', 1, 100, 5), s('b', 8, 100, 6), s('b', 8, 60, 12)])!;
    expect(f.minReps, isNull);
    expect(f.points.map(((int, double) p) => p.$2.round()), <int>[117, 120]);
  });

  test('force sans 1RM : charge équivalente aux reps de la série lourde (au plus petit nombre récent)', () {
    final StrengthSeries f = strengthSeries(<StatRow>[
      s('a', 1, 40, 15, kind: 'warmup'),
      s('a', 1, 50, 12),
      s('a', 1, 50, 11),
      s('b', 4, 40, 15), // plus léger à plus de reps : ramené à 12 reps, 42,9 kg
      s('c', 8, 52.5, 13),
      s('c', 8, 30, 20, kind: 'drop'),
    ])!;
    expect(f.minReps, 12);
    expect(f.label, 'Charge équivalente à 12 reps');
    expect(f.points.map(((int, double) p) => p.$2), <double>[50, 42.9, 53.8]);
  });

  test('force : 1RM sur une partie des séances seulement, charge équivalente partout ; seuil d\'au moins 11 reps', () {
    final StrengthSeries f = strengthSeries(<StatRow>[s('a', 1, 80, 6), s('b', 8, 60, 12), s('c', 15, 62.5, 12)])!;
    expect(f.minReps, 11);
    expect(f.points.map(((int, double) p) => p.$2), <double>[70.2, 61.5, 64]); // 80 × 6 ramené à 11 reps
    expect(strengthSeries(<StatRow>[s('a', 1, 0, 15)]), isNull); // poids du corps
  });

  test('force : des reps gagnées à charge égale font monter l\'indicateur', () {
    final StrengthSeries f = strengthSeries(<StatRow>[s('a', 1, 10, 12), s('b', 8, 10, 15)])!;
    expect(f.minReps, 12);
    expect(f.points.map(((int, double) p) => p.$2), <double>[10, 10.7]);
    expect(equivalentLoad(10, 15, 12), 10.7);
  });

  test('tendance de force par exercice : actifs sur 28 j, 3 semaines d\'historique, du plus en hausse au plus en baisse', () {
    final List<(String, StrengthSeries, ({double value, double delta, int days}))> c = strengthChanges(<StatRow>[
      for (final (int d, double kg) in <(int, double)>[(1, 50), (5, 50), (29, 55)]) s('u$d', d, kg, 12, ex: 'up'),
      for (final (int d, double kg) in <(int, double)>[(1, 80), (5, 80), (29, 75)]) s('d$d', d, kg, 12, ex: 'down'),
      for (final (int d, double kg) in <(int, double)>[(1, 10), (5, 10), (29, 12)]) s('l$d', d, kg, 12, ex: 'light'), // +2 kg = +20 %
      for (final (int d, double kg) in <(int, double)>[(1, 140), (5, 140), (29, 142)]) s('h$d', d, kg, 12, ex: 'heavy'), // +2 kg = +1,4 %
      s('n1', 20, 50, 12, ex: 'new'), s('n2', 29, 55, 12, ex: 'new'), // historique trop court
      s('o1', 1, 50, 12, ex: 'old'), s('o2', 2, 55, 12, ex: 'old'), // pas fait depuis 28 j (now = 30/11)
    ], now: DateTime(2026, 11, 30));
    // Tri par écart en % : +2 kg sur 10 kg passe devant +5 kg sur 50 kg.
    expect(c.map(((String, StrengthSeries, ({double value, double delta, int days})) e) => e.$1), <String>['light', 'up', 'heavy', 'down']);
    expect(c[1].$3.delta, 5);
    expect(strengthPct(c[1].$3), closeTo(10, 0.01));
    expect(c.map(((String, StrengthSeries, ({double value, double delta, int days})) e) => strengthDirection(e.$3)), <int>[1, 1, 0, -1]);
  });

  test('séances sans progrès : meilleure des 6 précédentes à battre de 0,5 %, une vieille perf sort de la comparaison', () {
    List<(int, double)> p(List<double> v) => <(int, double)>[for (final (int i, double x) in v.indexed) (i, x)];
    expect(sessionsWithoutProgress(p(<double>[100, 104, 104, 103, 104])), 3);
    expect(sessionsWithoutProgress(p(<double>[100, 100.4])), 1); // +0,4 % : arrondi, pas un progrès
    expect(sessionsWithoutProgress(p(<double>[100, 101])), 0);
    // 120 il y a 7 séances, hors fenêtre : 101 bat les 6 dernières.
    expect(sessionsWithoutProgress(p(<double>[120, 100, 100, 100, 100, 100, 100, 101])), 0);
    expect(sessionsWithoutProgress(p(<double>[100])), 0);
    // Développé couché réel : 85 × 10 (113,5) puis 90 × 7 (111) et 90 × 8 (114, +0,4 %). Avec les séries lourdes, la charge
    // plus lourde puis la rep de plus à 90 kg sont des progrès ; seules les 4 séances suivantes (90 × 7, 7, 8, 8) stagnent.
    final List<(double, int)> bench = <(double, int)>[(85, 10), (90, 7), (90, 8), (90, 7), (90, 7), (90, 8), (90, 8)];
    final List<double> oneRm = <double>[113.5, 111, 114, 111, 111, 114, 114];
    expect(sessionsWithoutProgress(p(oneRm)), 6); // sur le 1RM seul, tout serait un plateau
    expect(sessionsWithoutProgress(p(oneRm), tops: <({double kg, int reps})>[for (final (double kg, int reps) in bench) (kg: kg, reps: reps)]), 4);
  });

  test('plateau : action selon le volume du muscle, la durée et la plage de la séance à battre', () {
    List<StatRow> same(double kg, int reps, int n, {double firstKg = 0}) => <StatRow>[
      if (firstKg > 0) s('w0', 1, firstKg, reps),
      for (int i = 1; i <= n; i++) s('w$i', 1 + 3 * i, kg, reps),
    ];
    // Développé couché : 85 × 8 puis 4 séances à 90 × 8 (1RM 114 kg), 3 sans progrès. Plage lourde : 10-12 reps.
    final Plateau bench = plateauFor(same(90, 8, 4, firstKg: 85), muscle: (name: 'pectoraux', setsPerWeek: 12))!;
    expect(bench.sessions, 3);
    expect(bench.best, 114);
    expect(bench.advice, 'Passe en 10–12 reps vers 85,5 kg');
    // Muscle sous la cible : le volume d'abord.
    expect(
      plateauFor(same(90, 8, 4, firstKg: 85), muscle: (name: 'ischios', setsPerWeek: 4.75))!.advice,
      'Ajoute une série : ischios à 4,8 séries par semaine, sous la cible de 10',
    );
    expect(plateauFor(same(90, 8, 4, firstKg: 85), muscle: (name: 'autre', setsPerWeek: 2))!.advice, startsWith('Passe en 10–12'));
    // 6 séances sans progrès : changer de variante.
    final Plateau long = plateauFor(same(90, 8, 7))!;
    expect(long.sessions, 6);
    expect(long.advice, startsWith('Change de variante'));
    // Milieu de plage : une séance allégée de 10 %.
    expect(plateauFor(same(60, 10, 4))!.advice, 'Une séance à 54 kg (−10 %), puis reviens à 60 kg');
    // Haut de la plage atteint sur toutes les séries : monter la charge, comme « Prochaine séance » ; pas de la fatigue.
    final Plateau ready = plateauFor(same(14, 12, 4))!;
    expect(ready.raiseLoad, isTrue);
    expect(ready.advice, 'Monte la charge : 14 kg × 12 sur toutes les séries');
    expect(
      plateauFor(<StatRow>[
        for (int i = 1; i <= 4; i++)
          StatRow(workoutId: 'r$i', startTs: _ts(2026, 11, 3 * i), muscle: '', kind: 'normal', weightKg: 60, reps: 10, exerciseId: 'e', rpe: 7),
      ])!.advice,
      'Monte la charge : 60 kg avec 3+ rép. en réserve',
    );
    expect(plateauFor(same(60, 10, 4))!.raiseLoad, isFalse);
    // Plage légère : meilleure séance à 20 × 15, dernière sous 12 reps sur une série. 8-10 reps, 20 × 15 ≈ 23,7 kg × 8.
    expect(plateauFor(<StatRow>[...same(20, 15, 3), s('w4', 13, 20, 13), s('w4', 13, 20, 11)])!.advice, 'Passe en 8–10 reps vers 23,5 kg');
    // Progresse, ou pas assez de séances : pas de plateau.
    expect(plateauFor(<StatRow>[for (int i = 0; i < 5; i++) s('c$i', 1 + 3 * i, 60 + 2.5 * i, 8)]), isNull);
    expect(plateauFor(same(90, 8, 3)), isNull);
    expect(plateauFor(<StatRow>[s('b', 1, 0, 12)]), isNull); // poids du corps
  });

  test('volume par muscle : séries et séances par semaine sur 28 j, dernière séance, historique court', () {
    StatRow m(String w, int day, String muscle, {String kind = 'normal'}) =>
        StatRow(workoutId: w, startTs: _ts(2026, 11, day), muscle: muscle, kind: kind, weightKg: 50, reps: 10);
    final List<StatRow> rows = <StatRow>[
      m('old', 1, 'mollets'), // hors fenêtre de 28 j au 30/11
      for (final String w in <String>['a', 'b']) ...<StatRow>[for (int i = 0; i < 4; i++) m(w, w == 'a' ? 10 : 24, 'quadriceps')],
      m('a', 10, 'quadriceps', kind: 'warmup'),
      m('b', 24, 'ischios'),
    ];
    final Map<String, MuscleWeek> w = muscleWeekly(rows, now: DateTime(2026, 11, 30, 9));
    expect(w['quadriceps']!.sets, 2); // 8 séries en 4 semaines
    expect(w['quadriceps']!.sessions, 0.5);
    expect(w['ischios']!.sets, 0.25);
    expect(w['mollets']!.sets, 0);
    expect(w['mollets']!.lastTs, _ts(2026, 11, 1));
    // Début il y a 7 jours : moyenne sur une semaine, pas sur quatre.
    expect(muscleWeekly(<StatRow>[m('x', 24, 'dos'), m('x', 24, 'dos')], now: DateTime(2026, 11, 30))['dos']!.sets, 2);
    expect(muscleWeekly(<StatRow>[], now: DateTime(2026, 11, 30)), isEmpty);
  });

  test('décharge : au moins 3 exercices bloqués et la moitié de ceux suivis', () {
    expect(needsDeload(3, 6), isTrue);
    expect(needsDeload(3, 7), isFalse);
    expect(needsDeload(2, 2), isFalse); // trop peu pour parler de fatigue générale
  });

  test('volume hors cible : séries à ajouter par séance ou séance de plus, à retirer au-delà de 20, gros muscles d\'abord', () {
    final DateTime now = DateTime(2026, 12, 19, 12);
    int ago(int days) => now.subtract(Duration(days: days)).millisecondsSinceEpoch ~/ 1000;
    final List<(String, String)> g = muscleGaps(<String, MuscleWeek>{
      'adducteurs': (sets: 0, sessions: 0, lastTs: ago(20)),
      'épaules': (sets: 22.4, sessions: 2, lastTs: ago(1)),
      'dos': (sets: 12, sessions: 2, lastTs: ago(1)), // dans la cible
      'fessiers': (sets: 2, sessions: 1, lastTs: ago(3)),
      'quadriceps': (sets: 6.2, sessions: 2, lastTs: ago(3)),
      'cardio': (sets: 0, sessions: 0, lastTs: ago(30)),
      'mollets': (sets: 0, sessions: 0, lastTs: ago(100)), // sorti du programme
    }, now: now);
    expect(g, <(String, String)>[
      ('quadriceps', '6,2 séries et 2 séances par semaine : +4, soit +2 à chaque séance qui le travaille'),
      ('fessiers', '2 séries et 1 séance par semaine : +8, avec une séance de plus qui le travaille'), // 2 + 8 > 8 par séance
      ('épaules', '22,4 séries par semaine : −3, au-delà de 20 la récupération ne suit plus'),
      ('adducteurs', 'Pas travaillé depuis 20 j : remets-en 10 séries par semaine'),
    ]);
  });
}
