// lib/features/stats/presentation/widgets/next_changes_card.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/training_stats.dart';
import '../providers/strength_rows.dart';

/// Plateaux et muscles affichés au plus : au-delà, la liste noie l'essentiel.
const int _kMaxStalled = 5;
const int _kMaxGaps = 3;

/// Ce qu'il faut changer à la prochaine séance : exercices bloqués et leur action, semaine de décharge si la majorité
/// bloque, muscles hors de la zone de volume. Rien à changer : la carte disparaît.
class NextChangesCard extends ConsumerWidget {
  const NextChangesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime now = DateTime.now();
    final List<Exercise> exercises = ref.watch(exercisesProvider).value ?? <Exercise>[];
    final Map<String, MuscleWeek> weekly = muscleWeekly(ref.watch(statRowsProvider).value ?? <StatRow>[], now: now);
    final Map<String, String> names = <String, String>{for (final Exercise e in exercises) e.id: e.name};
    final ({List<(String, Plateau)> stalled, int tracked}) p = plateaus(
      <StatRow>[
        for (final StatRow r in ref.watch(strengthRowsProvider).value ?? <StatRow>[])
          if (names.containsKey(r.exerciseId)) r,
      ],
      now: now,
      muscles: <String, ({String name, double setsPerWeek})>{
        for (final Exercise e in exercises) e.id: (name: e.muscle, setsPerWeek: weekly[e.muscle]?.sets ?? 0),
      },
    );
    final List<(String, String)> gaps = muscleGaps(weekly, now: now);
    if (p.stalled.isEmpty && gaps.isEmpty) return const SizedBox.shrink();
    final TextTheme t = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int n = p.stalled.length;
    // Décharge : seuls comptent les plateaux de fatigue, pas ceux où il ne manque que la charge.
    final int tired = p.stalled.where(((String, Plateau) e) => !e.$2.raiseLoad).length;
    final bool deload = needsDeload(tired, p.tracked);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('À changer à la prochaine séance', style: t.titleMedium),
            if (deload) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.battery_charging_full_rounded, size: 18, color: scheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Semaine de décharge : $tired exercices sur ${p.tracked} bloqués à la fois, la fatigue est générale. Moitié des séries, mêmes charges.',
                      style: t.bodyMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
            if (n > 0) const SizedBox(height: 4),
            if (deload) Text('Ensuite, exercice par exercice :', style: t.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
            for (final (String id, Plateau pl) in p.stalled.take(_kMaxStalled))
              InkWell(
                onTap: () => context.push('/exercise/$id'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              names[id]!,
                              style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text('depuis ${pl.sessions} séances', style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        ],
                      ),
                      Text(pl.advice, style: t.bodyMedium?.copyWith(color: pl.raiseLoad ? kDoneColor : scheme.primary)),
                    ],
                  ),
                ),
              ),
            if (n > _kMaxStalled)
              Text(
                'Et ${n - _kMaxStalled} autre${n - _kMaxStalled > 1 ? 's' : ''} exercice${n - _kMaxStalled > 1 ? 's' : ''} bloqué${n - _kMaxStalled > 1 ? 's' : ''}',
                style: t.bodySmall,
              ),
            if (n > 0) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                'Plateau : $kPlateauSessions séances sans battre la meilleure des $kPlateauLookback précédentes. En déficit, tenir ses charges est déjà bien.',
                style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
            // Pendant la décharge, pas de séries à ajouter : le volume se corrige à la reprise.
            if (gaps.isNotEmpty && !deload) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                'Volume sur 28 j · cible ${kWeeklySetsLow.round()} à ${kWeeklySetsHigh.round()} séries par semaine',
                style: t.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              for (final (String muscle, String advice) in gaps.take(_kMaxGaps))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(muscle, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                      Text(advice, style: t.bodyMedium?.copyWith(color: scheme.primary)),
                    ],
                  ),
                ),
              if (gaps.length > _kMaxGaps)
                Text(
                  'Et ${gaps.length - _kMaxGaps} autre${gaps.length - _kMaxGaps > 1 ? 's' : ''} hors cible, détail dans « Séries par muscle »',
                  style: t.bodySmall,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
