// lib/features/routines/domain/routine_schedule.dart
import 'dart:math';

import '../../../core/db/database.dart';
import '../../../core/db/repository.dart';

String _key(String name) => name.trim().toLowerCase();

/// Début (epoch s) de la dernière séance terminée de chaque routine, par id de routine.
/// Une séance compte pour la routine de même nom (démarrée depuis elle) ; sinon (séance vide, renommée, importée) pour
/// la routine avec qui elle partage au moins deux exercices et la moitié des siens comme de ceux de la routine.
/// shortcut: lien par nom puis par noms d'exercices, pas d'id de routine en base ; à revoir si la séance garde sa routine.
Map<String, int> lastDoneByRoutine(List<Routine> routines, List<WorkoutSummary> history, Map<String, Exercise> exercises) {
  final Map<String, Routine> byName = <String, Routine>{for (final Routine r in routines) _key(r.name): r};
  final Map<String, Set<String>> names = <String, Set<String>>{
    for (final Routine r in routines)
      r.id: <String>{
        for (final RoutineItem i in RoutineItem.listFromJson(r.itemsJson))
          if (exercises[i.exerciseId] case final Exercise e) _key(e.name),
      },
  };
  final Map<String, int> last = <String, int>{};
  for (final WorkoutSummary s in history) {
    final String? id = byName[_key(s.workout.name)]?.id ?? _closest(s.exerciseNames.map(_key).toSet(), names);
    final int? prev = last[id];
    if (id != null && (prev == null || s.workout.startTs > prev)) last[id] = s.workout.startTs;
  }
  return last;
}

/// Routine la plus proche d'une séance par ses exercices, null sous deux exercices ou la moitié partagés, ou à égalité.
String? _closest(Set<String> done, Map<String, Set<String>> routines) {
  String? best;
  double bestScore = 0;
  bool tie = false;
  routines.forEach((String id, Set<String> r) {
    final int shared = done.intersection(r).length;
    // Un exercice en commun ne fait pas une séance (élévations latérales en push comme en pull).
    final double score = shared < 2 ? 0 : shared / max(done.length, r.length);
    if (score > bestScore) {
      (best, bestScore, tie) = (id, score, false);
    } else if (score == bestScore) {
      tie = true;
    }
  });
  return bestScore >= 0.5 && !tie ? best : null;
}

/// Routine à faire ensuite : celle dont la dernière séance est la plus ancienne (rotation).
/// Une routine jamais faite n'est pas proposée (souvent un modèle abandonné) ; null si aucune n'a été faite.
Routine? nextRoutine(List<Routine> routines, Map<String, int> lastDone) {
  Routine? best;
  for (final Routine r in routines) {
    final int? ts = lastDone[r.id];
    if (ts != null && (best == null || ts < lastDone[best.id]!)) best = r;
  }
  return best;
}

/// « aujourd'hui », « hier », « il y a 4 j », « il y a 3 sem. » : écart en jours de calendrier.
String formatAgo(int epochS, DateTime now) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(epochS * 1000);
  // Dates UTC : pas de décalage d'une heure au changement d'heure.
  final int days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  if (days <= 0) return "aujourd'hui";
  if (days == 1) return 'hier';
  if (days < 14) return 'il y a $days j';
  return 'il y a ${days ~/ 7} sem.';
}
