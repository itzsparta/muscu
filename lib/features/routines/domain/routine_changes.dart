// lib/features/routines/domain/routine_changes.dart
import '../../../core/db/database.dart';
import '../../../core/db/repository.dart';
import '../../../core/utils/training_stats.dart';

/// Conseils de l'onglet Stats (carte « À changer à la prochaine séance ») restreints à une routine, à lire avant de la
/// démarrer : volume des muscles qu'elle travaille, puis plateaux de ses exercices dans l'ordre de la routine.
/// [deload] : semaine de décharge conseillée, elle remplace alors tout le reste pour la séance du jour.
/// [statRows] : séries avec muscle (statRowsProvider) ; [strengthRows] : séries avec exercice (strengthRowsProvider).
({bool deload, List<(String, String)> lines}) routineChanges(
  List<RoutineItem> items,
  Map<String, Exercise> exercises, {
  required List<StatRow> statRows,
  required List<StatRow> strengthRows,
  required DateTime now,
}) {
  // Mêmes entrées que NextChangesCard, pour donner exactement les mêmes conseils.
  final Map<String, MuscleWeek> weekly = muscleWeekly(statRows, now: now);
  final ({List<(String, Plateau)> stalled, int tracked}) p = plateaus(
    <StatRow>[
      for (final StatRow r in strengthRows)
        if (exercises.containsKey(r.exerciseId)) r,
    ],
    now: now,
    muscles: <String, ({String name, double setsPerWeek})>{
      for (final Exercise e in exercises.values) e.id: (name: e.muscle, setsPerWeek: weekly[e.muscle]?.sets ?? 0),
    },
  );
  final int tired = p.stalled.where(((String, Plateau) e) => !e.$2.raiseLoad).length;
  if (needsDeload(tired, p.tracked)) return (deload: true, lines: <(String, String)>[]);
  final Map<String, Plateau> stalled = <String, Plateau>{for (final (String id, Plateau pl) in p.stalled) id: pl};
  final List<String> ids = <String>{for (final RoutineItem i in items) i.exerciseId}.toList();
  final Set<String> muscles = <String>{
    for (final String id in ids)
      if (exercises[id] case final Exercise e) e.muscle,
  };
  return (
    deload: false,
    lines: <(String, String)>[
      // Volume d'abord : il chiffre les séries à ajouter, que le plateau d'un muscle sous la cible ne fait que redire.
      for (final (String m, String advice) in muscleGaps(weekly, now: now))
        if (muscles.contains(m)) (m, advice),
      for (final String id in ids)
        if (stalled[id] case final Plateau pl) (exercises[id]!.name, pl.advice),
    ],
  );
}
