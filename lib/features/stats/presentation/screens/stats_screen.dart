// lib/features/stats/presentation/screens/stats_screen.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers.dart';
import '../../../../core/sync/health_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/training_stats.dart';
import '../../../exercises/presentation/widgets/trend_chart.dart';
import '../../../settings/presentation/providers/sync_controller.dart';
import '../widgets/next_changes_card.dart';
import '../widgets/potential_card.dart';
import '../widgets/strength_card.dart';
import '../widgets/week_bars.dart';

const int _kWeeks = 12;

/// Onglet Stats : régularité, séries et volume par semaine, séries par muscle (base locale),
/// puis poids et composition corporelle (serveur, Withings).
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  int _muscleDays = 7;

  @override
  Widget build(BuildContext context) {
    final List<StatRow> rows = ref.watch(statRowsProvider).value ?? <StatRow>[];
    final AsyncValue<HealthLoad> load = ref.watch(healthProvider);
    final HealthData? health = load.value?.data;
    final String? healthError = load.value?.error ?? (load.hasError ? load.error.toString() : null);
    final DateTime now = DateTime.now();
    final Map<DateTime, int>? visits = health == null || health.of('gym_visits').isEmpty ? null : health.gymVisits;
    final List<WeekStat> weeks = weeklyStats(rows, now: now, weeks: _kWeeks, gymVisits: visits);
    final List<DateTime> mondays = <DateTime>[for (final WeekStat w in weeks) w.monday];
    final List<WeekStat> last4 = weeks.sublist(weeks.length - 5, weeks.length - 1);
    final double avg4 = last4.fold<double>(0, (double a, WeekStat w) => a + w.sessions) / last4.length;
    final DateTime today = DateTime(now.year, now.month, now.day);
    final List<(String, int)> muscles = setsPerMuscle(rows, from: today.subtract(Duration(days: _muscleDays - 1)));

    return Scaffold(
      appBar: AppBar(title: const Text('Stats')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(healthProvider.future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: _Tile(
                    label: 'Cette semaine',
                    value: '${weeks.last.sessions} séance${weeks.last.sessions > 1 ? 's' : ''}',
                    sub: '${weeks.last.workSets} séries',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Tile(label: '4 semaines précédentes', value: '${NumberFormat('0.#', 'fr_FR').format(avg4)} / sem.', sub: 'séances en moyenne'),
                ),
              ],
            ),
            const NextChangesCard(),
            _ChartCard(
              title: 'Séances par semaine',
              legend: visits == null ? null : 'Barre pleine : séances notées · contour : passages Basic-Fit',
              child: WeekBars(
                mondays: mondays,
                values: <double>[for (final WeekStat w in weeks) w.sessions.toDouble()],
                secondary: visits == null ? null : <double>[for (final WeekStat w in weeks) (w.gymVisits ?? 0).toDouble()],
              ),
            ),
            _ChartCard(
              title: 'Séries de travail par semaine',
              child: WeekBars(mondays: mondays, values: <double>[for (final WeekStat w in weeks) w.workSets.toDouble()]),
            ),
            _ChartCard(
              title: 'Volume par semaine',
              child: WeekBars(mondays: mondays, values: <double>[for (final WeekStat w in weeks) w.volumeKg], format: formatVolume),
            ),
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(child: Text('Séries par muscle', style: Theme.of(context).textTheme.titleMedium)),
                        SegmentedButton<int>(
                          showSelectedIcon: false,
                          segments: const <ButtonSegment<int>>[
                            ButtonSegment<int>(value: 7, label: Text('7 j')),
                            ButtonSegment<int>(value: 28, label: Text('28 j')),
                          ],
                          selected: <int>{_muscleDays},
                          onSelectionChanged: (Set<int> s) => setState(() => _muscleDays = s.first),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text('Par semaine · zone cible 10 à 20 séries', style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 8),
                    if (muscles.isEmpty) const Text('Aucune série de travail sur la période.'),
                    for (final (String m, int n) in muscles) _MuscleBar(muscle: m, perWeek: n * 7 / _muscleDays, max: muscles.first.$2 * 7 / _muscleDays),
                  ],
                ),
              ),
            ),
            const StrengthCard(),
            if (healthError != null)
              Card(
                margin: const EdgeInsets.only(top: 12),
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'Poids et composition non récupérés : $healthError${health == null ? '' : ' (dernières données en cache)'}. Tire vers le bas pour réessayer.',
                    style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                  ),
                ),
              ),
            if (load.isLoading && health == null)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (!load.isLoading || health != null) ..._bodySection(context, health),
          ],
        ),
      ),
    );
  }

  List<Widget> _bodySection(BuildContext context, HealthData? health) {
    if (health == null) {
      return <Widget>[
        const Card(
          margin: EdgeInsets.only(top: 12),
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text('Poids et composition corporelle : connecte le serveur dans Réglages, puis tire vers le bas pour actualiser.'),
          ),
        ),
      ];
    }
    final NumberFormat one = NumberFormat('0.0', 'fr_FR');
    return <Widget>[
      // Sens souhaité pour la recomposition : +1 monter, −1 baisser, 0 neutre (le poids seul ne dit rien).
      for (final (String metric, String title, String unit, int goal) in <(String, String, String, int)>[
        ('weight_kg', 'Poids', 'kg', 0),
        ('muscle_mass_kg', 'Masse musculaire', 'kg', 1),
        ('fat_pct', 'Masse grasse', '%', -1),
      ])
        if (smoothedDelta(health.of(metric)) case final ({double value, double delta, int days}) t)
          _ChartCard(
            title: title,
            trailing: _delta(t, one, unit),
            trailingColor: t.delta.abs() < 0.1 || goal == 0 ? null : (t.delta.sign == goal ? kDoneColor : Theme.of(context).colorScheme.error),
            legend: metric != 'weight_kg' ? null : 'Chiffres : moyenne 7 j, comparée à celle d\'il y a ${t.days} j (une pesée seule varie avec l\'eau)',
            child: TrendChart(points: <(int, double)>[for (final (DateTime d, double v) in health.of(metric)) (d.millisecondsSinceEpoch ~/ 1000, v)]),
          ),
      PotentialCard(health: health),
    ];
  }

  /// Moyenne 7 j et son écart avec celle d'il y a ~30 jours.
  static String _delta(({double value, double delta, int days}) t, NumberFormat f, String unit) {
    final String sign = t.delta > 0 ? '+' : (t.delta < 0 ? '−' : '±');
    return '${f.format(t.value)} $unit  ($sign${f.format(t.delta.abs())} en ${t.days} j)';
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, required this.sub});

  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label, style: t.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text(value, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(sub, style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child, this.legend, this.trailing, this.trailingColor});

  final String title;
  final Widget child;
  final String? legend;
  final String? trailing;

  /// Couleur de [trailing] (primaire par défaut).
  final Color? trailingColor;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: t.titleMedium),
            if (trailing != null)
              Text(
                trailing!,
                style: t.bodyMedium?.copyWith(color: trailingColor ?? scheme.primary, fontWeight: FontWeight.w600),
              ),
            const SizedBox(height: 10),
            SizedBox(height: 150, child: child),
            if (legend != null) ...<Widget>[const SizedBox(height: 6), Text(legend!, style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant))],
          ],
        ),
      ),
    );
  }
}

/// Séries de travail par semaine d'un muscle, sur une échelle qui montre la zone cible 10–20.
class _MuscleBar extends StatelessWidget {
  const _MuscleBar({required this.muscle, required this.perWeek, required this.max});

  final String muscle;
  final double perWeek;
  final double max;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme t = Theme.of(context).textTheme;
    final double scale = max < 24 ? 24 : max;
    // Sous l'objectif : gris neutre, pour ne pas ressembler au rouge « régresse » des tendances.
    final Color color = perWeek < kWeeklySetsLow ? scheme.onSurfaceVariant : (perWeek <= kWeeklySetsHigh ? kDoneColor : scheme.primary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 96,
            child: Text(muscle, style: t.bodyMedium, overflow: TextOverflow.ellipsis),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) => ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 12,
                  child: Stack(
                    children: <Widget>[
                      Positioned.fill(child: ColoredBox(color: scheme.surfaceContainerHighest)),
                      Positioned(
                        left: c.maxWidth * kWeeklySetsLow / scale,
                        width: c.maxWidth * (kWeeklySetsHigh - kWeeklySetsLow) / scale,
                        top: 0,
                        bottom: 0,
                        child: ColoredBox(color: kDoneColor.withValues(alpha: 0.18)),
                      ),
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: c.maxWidth * (perWeek / scale).clamp(0, 1),
                        child: ColoredBox(color: color),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              NumberFormat('0.#', 'fr_FR').format(perWeek),
              textAlign: TextAlign.end,
              style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
