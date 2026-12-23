// lib/core/utils/training_stats.dart

// Statistiques d'entraînement pour l'onglet Stats : séances, séries de travail et volume par semaine
// (semaine du lundi, heure locale), séries de travail par muscle. Les échauffements comptent pour la
// séance mais pas dans les séries ni le volume.

import 'dart:math' show max, min;

import 'one_rm.dart';
import 'progression.dart' show kEasyRir, kTopReps;

/// Une série validée d'une séance terminée.
class StatRow {
  const StatRow({
    required this.workoutId,
    required this.startTs,
    required this.muscle,
    required this.kind,
    this.weightKg,
    this.reps,
    this.exerciseId,
    this.rpe,
  });

  final String workoutId;

  /// Renseigné seulement par les requêtes de progression de force.
  final String? exerciseId;

  /// epoch s
  final int startTs;
  final String muscle;
  final String kind;
  final double? weightKg;
  final int? reps;

  /// RPE saisi (10 − RIR), renseigné seulement par les requêtes de progression de force.
  final double? rpe;

  bool get isWork => kind != 'warmup';
}

class WeekStat {
  const WeekStat({required this.monday, required this.sessions, required this.workSets, required this.volumeKg, this.gymVisits});

  final DateTime monday;
  final int sessions;
  final int workSets;
  final double volumeKg;

  /// Visites Basic-Fit de la semaine (null : donnée indisponible).
  final int? gymVisits;
}

DateTime mondayOf(DateTime d) {
  final DateTime day = DateTime(d.year, d.month, d.day);
  return DateTime(day.year, day.month, day.day - (day.weekday - DateTime.monday));
}

DateTime _local(int ts) => DateTime.fromMillisecondsSinceEpoch(ts * 1000);

/// [weeks] semaines consécutives, la dernière contenant [now]. [gymVisits] : visites par jour (minuit local).
List<WeekStat> weeklyStats(List<StatRow> rows, {required DateTime now, int weeks = 12, Map<DateTime, int>? gymVisits}) {
  final DateTime last = mondayOf(now);
  final List<DateTime> mondays = <DateTime>[for (int i = weeks - 1; i >= 0; i--) DateTime(last.year, last.month, last.day - 7 * i)];
  final Map<DateTime, Set<String>> sessions = <DateTime, Set<String>>{};
  final Map<DateTime, int> sets = <DateTime, int>{};
  final Map<DateTime, double> volume = <DateTime, double>{};
  for (final StatRow r in rows) {
    final DateTime m = mondayOf(_local(r.startTs));
    (sessions[m] ??= <String>{}).add(r.workoutId);
    if (!r.isWork) continue;
    sets[m] = (sets[m] ?? 0) + 1;
    volume[m] = (volume[m] ?? 0) + (r.weightKg ?? 0) * (r.reps ?? 0);
  }
  final Map<DateTime, int> visits = <DateTime, int>{};
  gymVisits?.forEach((DateTime day, int n) => visits[mondayOf(day)] = (visits[mondayOf(day)] ?? 0) + n);
  return <WeekStat>[
    for (final DateTime m in mondays)
      WeekStat(
        monday: m,
        sessions: sessions[m]?.length ?? 0,
        workSets: sets[m] ?? 0,
        volumeKg: volume[m] ?? 0,
        gymVisits: gymVisits == null ? null : visits[m] ?? 0,
      ),
  ];
}

/// Séries de travail par muscle depuis [from], de la plus grande à la plus petite.
List<(String, int)> setsPerMuscle(List<StatRow> rows, {required DateTime from}) {
  final int fromTs = from.millisecondsSinceEpoch ~/ 1000;
  final Map<String, int> n = <String, int>{};
  for (final StatRow r in rows) {
    if (r.isWork && r.startTs >= fromTs) n[r.muscle] = (n[r.muscle] ?? 0) + 1;
  }
  return n.entries.map((MapEntry<String, int> e) => (e.key, e.value)).toList()..sort(((String, int) a, (String, int) b) => b.$2.compareTo(a.$2));
}

/// Tendance d'une série datée : moyenne des [avgDays] derniers jours face à la même moyenne [days] jours plus tôt.
/// Une pesée seule bouge de ±1 kg avec l'eau et le sel ; comparer deux moyennes filtre ce bruit.
/// La fenêtre de départ finit au dernier point d'au moins [days] jours plus ancien (au premier point si
/// l'historique est plus court). null avec moins de deux dates.
({double value, double delta, int days})? smoothedDelta(List<(DateTime, double)> pts, {int days = 30, int avgDays = 7}) {
  if (pts.length < 2 || !pts.last.$1.isAfter(pts.first.$1)) return null;
  double meanUntil(DateTime end) {
    final DateTime start = end.subtract(Duration(days: avgDays));
    final List<double> v = <double>[
      for (final (DateTime d, double x) in pts)
        if (d.isAfter(start) && !d.isAfter(end)) x,
    ];
    return v.reduce((double a, double b) => a + b) / v.length;
  }

  final DateTime end = pts.last.$1;
  final DateTime target = end.subtract(Duration(days: days));
  final DateTime baseEnd = pts.lastWhere(((DateTime, double) p) => !p.$1.isAfter(target), orElse: () => pts.first).$1;
  final double value = meanUntil(end);
  return (value: value, delta: value - meanUntil(baseEnd), days: end.difference(baseEnd).inDays);
}

/// Indicateur de force d'un exercice, une valeur par séance (epoch s, kg), de la plus ancienne à la plus récente.
class StrengthSeries {
  const StrengthSeries({required this.points, this.minReps});

  /// null : 1RM estimé (Epley). Sinon charge équivalente à [minReps] reps (Epley ramené à [minReps] reps).
  final int? minReps;
  final List<(int, double)> points;

  String get label => minReps == null ? '1RM estimé (Epley)' : 'Charge équivalente à $minReps reps';
}

/// Plancher des reps de l'indicateur sans 1RM : au-dessous, le 1RM estimé existe et sert d'indicateur.
const int kMinRepsWithoutOneRm = 11;

/// Charge équivalente à [reps] reps d'une série [weightKg] × [r] (Epley), arrondie à 0,1 kg. Même formule que le serveur.
double equivalentLoad(double weightKg, int r, int reps) => (weightKg * (1 + r / 30) / (1 + reps / 30) * 10).round() / 10;

/// Progression de force d'un exercice à partir de ses séries ([rows] d'un seul exercice).
/// 1RM estimé si chaque séance en a un (série de 1 à 10 reps), au moins deux séances. Même règle que le serveur.
/// Sinon (séries de 11 reps et plus, souvent à 10-15) : charge équivalente à N reps, chaque série ramenée à N reps
/// par Epley (w × (1 + r/30) / (1 + N/30)), N étant le plus petit nombre de reps de la série la plus lourde sur les
/// 6 dernières séances (au moins 11). Les gains de reps comptent (10 × 15 ≈ 10,7 kg à 12 reps) comme les gains de
/// charge, et la conversion reste courte (quelques reps), donc fiable, contrairement au 1RM.
/// null sans série chargée (poids du corps).
StrengthSeries? strengthSeries(List<StatRow> rows) {
  final List<List<StatRow>> sessions = _loadedSessions(rows);
  if (sessions.isEmpty) return null;

  double? best1rm(List<StatRow> s) {
    double? best;
    for (final StatRow r in s) {
      final double? e = estimateOneRm(r.weightKg!, r.reps!);
      if (e != null && (best == null || e > best)) best = e;
    }
    return best;
  }

  final List<(int, double)> oneRm = <(int, double)>[
    for (final List<StatRow> s in sessions)
      if (best1rm(s) case final double e) (s.first.startTs, e),
  ];
  if (oneRm.length == sessions.length && oneRm.length >= 2) return StrengthSeries(points: oneRm);

  final int recentMin = sessions
      .skip(sessions.length > 6 ? sessions.length - 6 : 0)
      .map((List<StatRow> s) => _topSet(s).reps)
      .reduce((int a, int b) => a < b ? a : b);
  final int minReps = recentMin < kMinRepsWithoutOneRm ? kMinRepsWithoutOneRm : recentMin;
  final List<(int, double)> points = <(int, double)>[
    for (final List<StatRow> s in sessions)
      (s.first.startTs, s.map((StatRow r) => equivalentLoad(r.weightKg!, r.reps!, minReps)).reduce((double a, double b) => a > b ? a : b)),
  ];
  return points.isEmpty ? null : StrengthSeries(points: points, minReps: minReps);
}

/// Séries chargées (hors échauffement et dégressive) groupées par séance, de la plus ancienne à la plus récente.
List<List<StatRow>> _loadedSessions(List<StatRow> rows) {
  final Map<String, List<StatRow>> byWorkout = <String, List<StatRow>>{};
  for (final StatRow r in rows) {
    if (r.kind == 'warmup' || r.kind == 'drop' || (r.weightKg ?? 0) <= 0 || (r.reps ?? 0) < 1) continue;
    (byWorkout[r.workoutId] ??= <StatRow>[]).add(r);
  }
  return byWorkout.values.toList()..sort((List<StatRow> a, List<StatRow> b) => a.first.startTs.compareTo(b.first.startTs));
}

/// Série la plus lourde d'une séance chargée, avec ses meilleures reps à cette charge.
({double kg, int reps}) _topSet(List<StatRow> s) {
  final double top = s.map((StatRow r) => r.weightKg!).reduce((double a, double b) => a > b ? a : b);
  return (kg: top, reps: s.where((StatRow r) => r.weightKg == top).map((StatRow r) => r.reps!).reduce((int a, int b) => a > b ? a : b));
}

/// Évolution de l'indicateur de force sur 4 semaines ; séances espacées, d'où des moyennes sur 14 jours.
({double value, double delta, int days})? strengthTrend(List<(int, double)> points) =>
    smoothedDelta(<(DateTime, double)>[for (final (int ts, double v) in points) (DateTime.fromMillisecondsSinceEpoch(ts * 1000), v)], days: 28, avgDays: 14);

/// Sous 2 % d'écart : bruit de séance, pas une tendance (relatif : 1 kg pèse plus sur 14 kg que sur 140 kg).
const double kStrengthNoisePct = 2;

/// Écart de la tendance en % de la valeur de départ.
double strengthPct(({double value, double delta, int days}) t) => t.value == t.delta ? 0 : t.delta / (t.value - t.delta) * 100;

/// +1 en hausse, −1 en baisse, 0 stable.
int strengthDirection(({double value, double delta, int days}) t) => strengthPct(t).abs() < kStrengthNoisePct ? 0 : (t.delta > 0 ? 1 : -1);

/// Tendance de force par exercice ([rows] avec exerciseId) : exercices faits dans les 28 derniers jours
/// avec au moins 3 semaines d'historique comparable, du plus en hausse au plus en baisse (en %).
List<(String, StrengthSeries, ({double value, double delta, int days}))> strengthChanges(List<StatRow> rows, {required DateTime now}) {
  final Map<String, List<StatRow>> byExercise = <String, List<StatRow>>{};
  for (final StatRow r in rows) {
    if (r.exerciseId != null) (byExercise[r.exerciseId!] ??= <StatRow>[]).add(r);
  }
  final int fromTs = now.subtract(const Duration(days: 28)).millisecondsSinceEpoch ~/ 1000;
  final List<(String, StrengthSeries, ({double value, double delta, int days}))> out = <(String, StrengthSeries, ({double value, double delta, int days}))>[];
  byExercise.forEach((String id, List<StatRow> r) {
    final StrengthSeries? s = strengthSeries(r);
    if (s == null || s.points.last.$1 < fromTs) return;
    final ({double value, double delta, int days})? t = strengthTrend(s.points);
    if (t != null && t.days >= 21) out.add((id, s, t));
  });
  return out..sort(
    ((String, StrengthSeries, ({double value, double delta, int days})) a, (String, StrengthSeries, ({double value, double delta, int days})) b) =>
        strengthPct(b.$3).compareTo(strengthPct(a.$3)),
  );
}

// ── Ce qu'il faut changer à la prochaine séance : volume par muscle, plateaux ──

/// Zone cible de séries de travail par muscle et par semaine. Sous 10, la prise de muscle ralentit nettement ; au-delà
/// de 20, le gain plafonne et la récupération décroche (repères des méta-analyses de dose-réponse).
const double kWeeklySetsLow = 10;
const double kWeeklySetsHigh = 20;

/// Muscles sans cible de volume : pas un muscle (cardio) ou non classé.
const Set<String> kUntargetedMuscles = <String>{'cardio', 'autre'};

/// Séries de travail et séances par semaine d'un muscle (moyennes sur la fenêtre), et sa dernière séance (epoch s).
typedef MuscleWeek = ({double sets, double sessions, int lastTs});

/// Volume de chaque muscle déjà travaillé, en moyenne par semaine sur les [days] derniers jours (jour en cours compris).
/// Historique plus court que la fenêtre : moyenne sur l'historique (une semaine au moins), pour ne pas sous-estimer un début.
Map<String, MuscleWeek> muscleWeekly(List<StatRow> rows, {required DateTime now, int days = 28}) {
  final DateTime today = DateTime.utc(now.year, now.month, now.day);
  final int fromTs = DateTime(now.year, now.month, now.day - (days - 1)).millisecondsSinceEpoch ~/ 1000;
  final Map<String, int> sets = <String, int>{};
  final Map<String, int> last = <String, int>{};
  final Map<String, Set<String>> sessions = <String, Set<String>>{};
  int? first;
  for (final StatRow r in rows) {
    if (!r.isWork) continue;
    first = min(first ?? r.startTs, r.startTs);
    last[r.muscle] = max(last[r.muscle] ?? 0, r.startTs);
    if (r.startTs < fromTs) continue;
    sets[r.muscle] = (sets[r.muscle] ?? 0) + 1;
    (sessions[r.muscle] ??= <String>{}).add(r.workoutId);
  }
  if (first == null) return <String, MuscleWeek>{};
  final DateTime f = _local(first);
  final int history = today.difference(DateTime.utc(f.year, f.month, f.day)).inDays + 1;
  final double weeks = history.clamp(7, days) / 7;
  return <String, MuscleWeek>{
    for (final String m in last.keys) m: (sets: (sets[m] ?? 0) / weeks, sessions: (sessions[m]?.length ?? 0) / weeks, lastTs: last[m]!),
  };
}

/// Séances d'affilée sans progrès avant de parler de plateau. Une séance ratée (sommeil, fatigue) est du bruit, deux
/// peuvent l'être ; trois de suite, soit 10 jours sans une rep de plus à 2 séances par semaine, c'est un plateau.
const int kPlateauSessions = 3;

/// Une séance progresse si elle bat la meilleure des 6 précédentes (≈ 3 semaines à 2 séances par semaine) : retrouver une
/// ancienne meilleure perf n'est pas un progrès, et une perf d'avant une longue pause finit par sortir de la comparaison.
const int kPlateauLookback = 6;

/// Sous +0,5 %, arrondi de l'estimation (0,5 kg sur ~100 kg), pas un progrès ; une rep de plus vaut déjà +2 à +3 %.
const double kPlateauMinGainPct = 0.5;

/// À 6 séances bloquées (≈ 3 semaines), changer de plage ou alléger n'a pas suffi : changer de variante.
const int kPlateauVariantSessions = 6;

/// Meilleure série à 8 reps ou moins : plage lourde, on relance en 10–12 reps (charge plus légère, plus de reps à gagner).
const int kHeavyReps = 8;

/// Séance allégée au milieu de la plage : −10 %, assez pour dissiper la fatigue, assez peu pour ne rien perdre.
const double kResetPct = 10;

/// Exercice qui ne progresse plus et ce qu'il faut changer.
class Plateau {
  const Plateau({required this.sessions, required this.best, required this.advice, this.raiseLoad = false});

  /// Séances d'affilée sans progrès.
  final int sessions;

  /// Valeur de l'indicateur de force à dépasser (meilleure des [kPlateauLookback] dernières séances).
  final double best;

  /// Action pour la prochaine séance.
  final String advice;

  /// Haut de la plage atteint à la dernière séance : il ne manque que la charge (même conseil que progressionHint).
  /// Pas un signe de fatigue, donc hors du compte de la décharge.
  final bool raiseLoad;
}

/// Séances d'affilée, jusqu'à la dernière, sans progrès face aux [kPlateauLookback] précédentes. Progrès : l'indicateur
/// bat leur meilleur de [kPlateauMinGainPct], ou avec [tops] (série la plus lourde de chaque séance), une charge plus
/// lourde que toutes, ou plus de reps à leur charge la plus lourde. Passer de 85 × 10 à 90 × 7 puis 90 × 8 est la
/// double progression, même si le 1RM estimé bouge à peine.
int sessionsWithoutProgress(List<(int, double)> points, {List<({double kg, int reps})>? tops}) {
  int k = 0;
  for (int i = 1; i < points.length; i++) {
    final int from = max(0, i - kPlateauLookback);
    final double ref = points.sublist(from, i).map(((int, double) p) => p.$2).reduce(max);
    bool progress = points[i].$2 > ref * (1 + kPlateauMinGainPct / 100);
    if (tops != null && !progress) {
      final List<({double kg, int reps})> prev = tops.sublist(from, i);
      final double kg = prev.map((({double kg, int reps}) t) => t.kg).reduce(max);
      final int reps = prev.where((({double kg, int reps}) t) => t.kg == kg).map((({double kg, int reps}) t) => t.reps).reduce(max);
      progress = tops[i].kg > kg || (tops[i].kg == kg && tops[i].reps > reps);
    }
    k = progress ? 0 : k + 1;
  }
  return k;
}

/// Plateau d'un exercice ([rows] d'un seul exercice) et l'action à la prochaine séance, ou null s'il progresse.
/// Ordre des actions : volume du muscle ([muscle], séries par semaine) sous la cible, ajouter une série, premier levier de
/// la prise de muscle ; plateau long, changer de variante ; sinon selon la plage de la séance à battre : lourde, passer en
/// 10–12 reps ; légère (au-delà de [kTopReps]), passer en 8–10 ; au milieu, une séance allégée puis remonter.
/// Tirée de la séance à battre et non de la dernière, l'action reste la même tant que le plateau dure : la suivre une
/// fois ne la change pas à la séance d'après.
Plateau? plateauFor(List<StatRow> rows, {({String name, double setsPerWeek})? muscle}) {
  final StrengthSeries? s = strengthSeries(rows);
  if (s == null) return null;
  final List<List<StatRow>> sessions = _loadedSessions(rows);
  final int k = sessionsWithoutProgress(s.points, tops: sessions.map(_topSet).toList());
  if (k < kPlateauSessions) return null;
  // Séance à battre : la meilleure des dernières, la plus récente en cas d'égalité.
  int bestIdx = s.points.length - 1;
  for (int i = s.points.length - 2; i >= max(0, s.points.length - kPlateauLookback); i--) {
    if (s.points[i].$2 > s.points[bestIdx].$2) bestIdx = i;
  }
  final double best = s.points[bestIdx].$2;
  final ({double kg, int reps}) top = _topSet(sessions[bestIdx]);
  // Charge pour [reps] reps à partir de l'indicateur (1RM, ou charge équivalente à minReps reps), au 0,5 kg inférieur.
  String loadFor(int reps) => formatKg((equivalentLoad(best, s.minReps ?? 0, reps) * 2).floor() / 2);
  // Même règle que progressionHint sur la dernière séance : toutes les séries à la charge max au haut de la plage, ou
  // toutes notées avec assez de réserve. Le conseil est alors de monter la charge, comme dans « Prochaine séance ».
  final List<StatRow> last = sessions.last;
  final double lastKg = _topSet(last).kg;
  final List<StatRow> atTop = last.where((StatRow r) => r.weightKg == lastKg).toList();
  final int lastMin = atTop.map((StatRow r) => r.reps!).reduce(min);
  final List<int> rirs = <int>[
    for (final StatRow r in atTop)
      if (r.rpe != null) (10 - r.rpe!).round().clamp(0, 10),
  ];
  if (lastMin >= kTopReps) {
    return Plateau(sessions: k, best: best, raiseLoad: true, advice: 'Monte la charge : ${formatKg(lastKg)} kg × $lastMin sur toutes les séries');
  }
  if (rirs.isNotEmpty && rirs.length == atTop.length && rirs.every((int r) => r >= kEasyRir)) {
    return Plateau(sessions: k, best: best, raiseLoad: true, advice: 'Monte la charge : ${formatKg(lastKg)} kg avec ${rirs.reduce(min)}+ rép. en réserve');
  }
  final String advice;
  if (muscle != null && !kUntargetedMuscles.contains(muscle.name) && muscle.setsPerWeek < kWeeklySetsLow) {
    advice =
        'Ajoute une série : ${muscle.name} à ${formatKg((muscle.setsPerWeek * 10).round() / 10)} séries par semaine, sous la cible de ${kWeeklySetsLow.round()}';
  } else if (k >= kPlateauVariantSessions) {
    advice = 'Change de variante : autre prise, angle ou machine';
  } else if (top.reps <= kHeavyReps) {
    advice = 'Passe en 10–12 reps vers ${loadFor(10)} kg';
  } else if (top.reps > kTopReps) {
    advice = 'Passe en 8–10 reps vers ${loadFor(8)} kg';
  } else {
    advice = 'Une séance à ${formatKg((top.kg * (1 - kResetPct / 100) * 2).floor() / 2)} kg (−${kResetPct.round()} %), puis reviens à ${formatKg(top.kg)} kg';
  }
  return Plateau(sessions: k, best: best, advice: advice);
}

/// Au moins 3 exercices et la moitié de ceux suivis bloqués en même temps : la cause est générale (sommeil, déficit,
/// fatigue accumulée), pas l'exercice. Une semaine de décharge passe alors avant les changements exercice par exercice.
const int kDeloadMinStalled = 3;
const double kDeloadShare = 0.5;

/// Plateaux des exercices faits dans les 28 derniers jours ([rows] avec exerciseId), du plus long au plus court, et le
/// nombre d'exercices suivis (assez de séances pour qu'un plateau se voie). [muscles] : muscle de chaque exercice et son
/// volume, pour l'action.
({List<(String, Plateau)> stalled, int tracked}) plateaus(
  List<StatRow> rows, {
  required DateTime now,
  Map<String, ({String name, double setsPerWeek})> muscles = const <String, ({String name, double setsPerWeek})>{},
}) {
  final Map<String, List<StatRow>> byExercise = <String, List<StatRow>>{};
  for (final StatRow r in rows) {
    if (r.exerciseId != null) (byExercise[r.exerciseId!] ??= <StatRow>[]).add(r);
  }
  final int fromTs = now.subtract(const Duration(days: 28)).millisecondsSinceEpoch ~/ 1000;
  final List<(String, Plateau)> stalled = <(String, Plateau)>[];
  int tracked = 0;
  byExercise.forEach((String id, List<StatRow> r) {
    final StrengthSeries? s = strengthSeries(r);
    if (s == null || s.points.last.$1 < fromTs || s.points.length <= kPlateauSessions) return;
    tracked++;
    if (plateauFor(r, muscle: muscles[id]) case final Plateau p) stalled.add((id, p));
  });
  return (stalled: stalled..sort(((String, Plateau) a, (String, Plateau) b) => b.$2.sessions.compareTo(a.$2.sessions)), tracked: tracked);
}

/// Semaine de décharge conseillée : trop d'exercices bloqués à la fois.
bool needsDeload(int stalled, int tracked) => stalled >= kDeloadMinStalled && stalled >= tracked * kDeloadShare;

/// Au-delà d'environ 8 séries dures pour un muscle dans une séance, les séries de plus rapportent peu (fatigue) :
/// mieux vaut les placer dans une autre séance.
const int kMaxSetsPerSession = 8;

/// Muscle pas travaillé depuis plus de 12 semaines : sorti du programme exprès, on n'en parle plus.
const int kDroppedMuscleDays = 84;

/// Ordre d'affichage, des plus gros muscles aux plus petits : plus de masse à gagner, priorité de la recompo.
const List<String> kMusclePriority = <String>[
  'quadriceps',
  'fessiers',
  'ischios',
  'dos',
  'pectoraux',
  'épaules',
  'triceps',
  'biceps',
  'mollets',
  'adducteurs',
  'abdos',
  'avant-bras',
];

/// Muscles hors de la zone [kWeeklySetsLow]–[kWeeklySetsHigh] ([weekly] de [muscleWeekly]) et ce qu'il faut changer,
/// des plus gros muscles aux plus petits. Sous la cible : les séries à ajouter, réparties sur les séances qui le
/// travaillent déjà tant qu'elles restent sous [kMaxSetsPerSession], sinon une séance de plus. Au-dessus : à retirer.
List<(String, String)> muscleGaps(Map<String, MuscleWeek> weekly, {required DateTime now}) {
  final int nowTs = now.millisecondsSinceEpoch ~/ 1000;
  String n(double x) => formatKg((x * 10).round() / 10);
  final List<(String, String)> out = <(String, String)>[];
  weekly.forEach((String m, MuscleWeek w) {
    if (kUntargetedMuscles.contains(m) || nowTs - w.lastTs > kDroppedMuscleDays * 86400) return;
    if (w.sets == 0) {
      out.add((m, 'Pas travaillé depuis ${(nowTs - w.lastTs) ~/ 86400} j : remets-en ${kWeeklySetsLow.round()} séries par semaine'));
    } else if (w.sets < kWeeklySetsLow) {
      final int add = (kWeeklySetsLow - w.sets).ceil();
      final int perSession = w.sessions < 1 ? add : (add / w.sessions).ceil();
      out.add((
        m,
        '${n(w.sets)} séries et ${n(w.sessions)} séance${w.sessions >= 2 ? 's' : ''} par semaine : +$add, '
            '${w.sessions >= 1 && w.sets / w.sessions + perSession <= kMaxSetsPerSession ? 'soit +$perSession à chaque séance qui le travaille' : 'avec une séance de plus qui le travaille'}',
      ));
    } else if (w.sets > kWeeklySetsHigh) {
      out.add((
        m,
        '${n(w.sets)} séries par semaine : −${(w.sets - kWeeklySetsHigh).ceil()}, au-delà de ${kWeeklySetsHigh.round()} la récupération ne suit plus',
      ));
    }
  });
  int rank(String m) => kMusclePriority.contains(m) ? kMusclePriority.indexOf(m) : kMusclePriority.length;
  return out..sort(((String, String) a, (String, String) b) => rank(a.$1).compareTo(rank(b.$1)));
}
