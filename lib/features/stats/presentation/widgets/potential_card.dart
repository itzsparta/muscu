// lib/features/stats/presentation/widgets/potential_card.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/providers.dart';
import '../../../../core/sync/health_data.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/muscle_potential.dart';
import '../../../../core/utils/one_rm.dart';

/// Potentiel musculaire : FFMI actuel face au plafond naturel, rythme théorique selon l'ancienneté,
/// rythme réel de la masse maigre. Taille, début d'entraînement et ossature (poignet, cheville, ventres musculaires)
/// saisis ici : avec poignet et cheville, le plafond devient celui de Casey Butt.
class PotentialCard extends ConsumerWidget {
  const PotentialCard({super.key, required this.health});

  final HealthData health;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final BodyProfile? profile = ref.watch(bodyProfileProvider).value;
    final TextTheme t = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final NumberFormat one = NumberFormat('0.0', 'fr_FR');
    final MusclePotential? p = profile == null || !profile.complete
        ? null
        : musclePotential(
            heightCm: profile.heightCm!,
            trainingStart: profile.trainingStart!,
            now: DateTime.now(),
            weight: health.of('weight_kg'),
            fatPct: health.of('fat_pct'),
            wristCm: profile.wristCm,
            ankleCm: profile.ankleCm,
            bellies: profile.bellies,
          );

    final List<Widget> body;
    if (profile == null) {
      body = const <Widget>[];
    } else if (!profile.complete) {
      body = <Widget>[
        const Text('Renseigne ta taille et le début de ton entraînement pour estimer ton potentiel de prise de muscle.'),
        const SizedBox(height: 8),
        FilledButton.tonal(onPressed: () => _edit(context, ref, profile), child: const Text('Renseigner')),
      ];
    } else if (p == null) {
      body = const <Widget>[Text('Pas encore de pesée avec masse grasse.')];
    } else {
      // Échelle 15 → plafond : 15 = très mince, 19 ≈ moyenne des hommes non entraînés, plafond = 25 (Kouri) ou personnel.
      const double low = 15;
      const double average = 19;
      final double top = p.ceilingFfmi > low + 1 ? p.ceilingFfmi : low + 1;
      double at(double v) => ((v - low) / (top - low)).clamp(0, 1).toDouble();
      final double progress = at(p.ffmi);
      final String year = '${p.trainingYears.floor() + 1}${p.trainingYears < 1 ? 're' : 'e'} année';
      body = <Widget>[
        Text('Masse maigre ${one.format(p.ffmKg)} kg · FFMI ${one.format(p.ffmi)}', style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (BuildContext c, BoxConstraints box) => Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: progress, minHeight: 10, color: scheme.primary, backgroundColor: scheme.surfaceContainerHighest),
              ),
              for (final double v in <double>[average, p.realisticFfmi])
                Positioned(
                  left: box.maxWidth * at(v) - 1,
                  top: -3,
                  child: Container(width: 2, height: 16, color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (BuildContext c, BoxConstraints box) => SizedBox(
            height: 16,
            child: Stack(
              children: <Widget>[
                Positioned(left: 0, child: Text('${low.toInt()}', style: t.labelSmall)),
                Positioned(
                  left: box.maxWidth * at(average) - 40,
                  width: 80,
                  child: Text('moyenne ${average.toInt()}', style: t.labelSmall, textAlign: TextAlign.center),
                ),
                Positioned(
                  // Le repère réaliste est proche du plafond : son libellé ne doit pas chevaucher celui de droite.
                  left: (box.maxWidth * at(p.realisticFfmi) - 20).clamp(0, box.maxWidth - 80).toDouble(),
                  width: 40,
                  child: Text(one.format(p.realisticFfmi), style: t.labelSmall, textAlign: TextAlign.center),
                ),
                Positioned(right: 0, child: Text(one.format(p.ceilingFfmi), style: t.labelSmall)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        _Line(label: 'Reste avant un FFMI réaliste (${one.format(p.realisticFfmi)})', value: '+${one.format(p.realisticRemainingKg)} kg'),
        _Line(
          label: '${p.personal ? 'Reste avant ton plafond' : 'Reste avant le plafond'} (FFMI ${one.format(p.ceilingFfmi)})',
          value: '+${one.format(p.remainingKg)} kg',
        ),
        _Line(label: 'Rythme théorique ($year)', value: '${one.format(p.monthlyKg)} kg / mois'),
        _Line(label: 'Gain théorique sur 12 mois', value: '+${one.format(p.gain12Kg)} kg'),
        _Line(
          label: 'Ton rythme réel (60 j)',
          value: p.realMonthlyKg == null ? 'pas assez de pesées' : '${_signed(p.realMonthlyKg!, one)} ± ${one.format(p.realMonthlyErrKg!)} kg / mois',
          highlight: p.realMonthlyKg != null,
        ),
        if (p.fatMonthlyKg != null) _Line(label: 'Masse grasse (60 j)', value: '${_signed(p.fatMonthlyKg!, one)} kg / mois'),
        if (p.fatShare != null)
          _Line(
            label: 'Part de gras dans la ${p.realMonthlyKg! + p.fatMonthlyKg! > 0 ? 'prise' : 'perte'}',
            value: '${(p.fatShare! * 100).round()} %',
            highlight: true,
          ),
        if (p.realMonthlyKg != null && p.realMonthlyKg! > p.monthlyKg * 1.5)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Au-dessus du rythme théorique : une partie est sans doute de l’eau et du glycogène, ou du bruit de la balance.',
              style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 10),
        Text(
          'Estimation : masse maigre = poids × (1 − masse grasse), os compris comme chez Kouri, médiane des 7 dernières pesées. '
          '± = erreur standard de la pente. Plafond FFMI 25 (Kouri 1995), la plupart des naturels s’arrêtent vers 22–23, '
          'rythmes de Lyle McDonald (10, 5, 2,5 puis 1 kg par an). La balance se trompe de ±2 % de masse grasse. '
          '${p.personal ? 'Plafond personnel : masse maigre maximale de Casey Butt (taille, poignet, cheville, au taux de gras actuel), repère réaliste au même rapport que 22,5 / 25.' : 'Saisis tes tours de poignet et de cheville pour un plafond adapté à ton ossature.'}'
          '${profile.bellies == MuscleBellies.medium ? '' : ' Ventres musculaires ${profile.bellies == MuscleBellies.long ? 'longs : +3 %' : 'courts : −3 %'} sur le plafond, indicatif.'}',
          style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ];
    }

    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: Text('Potentiel musculaire', style: t.titleMedium)),
                if (profile != null && profile.complete)
                  IconButton(tooltip: 'Taille, début et ossature', icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(context, ref, profile)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: body),
            ),
          ],
        ),
      ),
    );
  }

  static String _signed(double v, NumberFormat f) => '${v.abs() < 0.05 ? '±' : (v > 0 ? '+' : '−')}${f.format(v.abs())}';

  Future<void> _edit(BuildContext context, WidgetRef ref, BodyProfile profile) async {
    final BodyProfile? r = await showDialog<BodyProfile>(
      context: context,
      builder: (_) => _ProfileDialog(profile: profile),
    );
    if (r == null) return;
    final AppDatabase db = ref.read(appDatabaseProvider);
    await db.setMeta(kHeightKey, r.heightCm!.toString());
    await db.setMeta(kTrainingStartKey, r.trainingStart!.toIso8601String().substring(0, 10));
    await db.setMeta(kWristKey, r.wristCm?.toString() ?? '');
    await db.setMeta(kAnkleKey, r.ankleCm?.toString() ?? '');
    await db.setMeta(kBelliesKey, r.bellies.name);
    ref.invalidate(bodyProfileProvider);
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, this.highlight = false});

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: t.bodyMedium)),
          Text(
            value,
            style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: highlight ? Theme.of(context).colorScheme.primary : null),
          ),
        ],
      ),
    );
  }
}

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({required this.profile});

  final BodyProfile profile;

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final TextEditingController _height = TextEditingController(text: widget.profile.heightCm?.round().toString() ?? '');
  late final TextEditingController _start = TextEditingController(
    text: widget.profile.trainingStart == null ? '' : '${widget.profile.trainingStart!.month.toString().padLeft(2, '0')}/${widget.profile.trainingStart!.year}',
  );
  late final TextEditingController _wrist = TextEditingController(text: _cm(widget.profile.wristCm));
  late final TextEditingController _ankle = TextEditingController(text: _cm(widget.profile.ankleCm));
  late MuscleBellies _bellies = widget.profile.bellies;
  String? _error;

  static String _cm(double? v) => v == null ? '' : formatKg(v);

  @override
  void dispose() {
    _height.dispose();
    _start.dispose();
    _wrist.dispose();
    _ankle.dispose();
    super.dispose();
  }

  void _submit() {
    final double? h = parseDecimal(_height.text);
    final RegExpMatch? m = RegExp(r'^\s*(\d{1,2})\s*/\s*(\d{4})\s*$').firstMatch(_start.text);
    final int? month = m == null ? null : int.parse(m.group(1)!);
    final int? year = m == null ? null : int.parse(m.group(2)!);
    final DateTime now = DateTime.now();
    if (h == null || h < 120 || h > 230) {
      setState(() => _error = 'Taille en cm, entre 120 et 230');
      return;
    }
    if (month == null || year == null || month < 1 || month > 12 || DateTime(year, month).isAfter(now) || year < 1950) {
      setState(() => _error = 'Début au format MM/AAAA, pas dans le futur');
      return;
    }
    final double? wrist = _wrist.text.trim().isEmpty ? null : parseDecimal(_wrist.text);
    final double? ankle = _ankle.text.trim().isEmpty ? null : parseDecimal(_ankle.text);
    if ((_wrist.text.trim().isNotEmpty && !validWrist(wrist)) || (_ankle.text.trim().isNotEmpty && !validAnkle(ankle))) {
      setState(() => _error = 'Poignet entre 12 et 25 cm, cheville entre 15 et 35 cm');
      return;
    }
    if ((wrist == null) != (ankle == null)) {
      setState(() => _error = 'Poignet et cheville : les deux, ou aucun');
      return;
    }
    Navigator.of(context).pop(BodyProfile(heightCm: h, trainingStart: DateTime(year, month), wristCm: wrist, ankleCm: ankle, bellies: _bellies));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Taille, début et ossature'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: _height,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Taille (cm)'),
            ),
            TextField(
              controller: _start,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(labelText: 'Début de la muscu régulière (MM/AAAA)', hintText: '09/2024'),
            ),
            TextField(
              controller: _wrist,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Tour de poignet (cm, facultatif)', helperText: 'Au plus fin, côté main de l’os du poignet'),
            ),
            TextField(
              controller: _ankle,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Tour de cheville (cm, facultatif)', helperText: 'Debout, au plus fin juste au-dessus de l’os'),
            ),
            const SizedBox(height: 16),
            Text('Ventres musculaires', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            SegmentedButton<MuscleBellies>(
              segments: const <ButtonSegment<MuscleBellies>>[
                ButtonSegment<MuscleBellies>(value: MuscleBellies.short, label: Text('Courts')),
                ButtonSegment<MuscleBellies>(value: MuscleBellies.medium, label: Text('Moyens')),
                ButtonSegment<MuscleBellies>(value: MuscleBellies.long, label: Text('Longs')),
              ],
              selected: <MuscleBellies>{_bellies},
              showSelectedIcon: false,
              onSelectionChanged: (Set<MuscleBellies> v) => setState(() => _bellies = v.first),
            ),
            const SizedBox(height: 4),
            Text(
              'Longs : biceps qui descend presque jusqu’au coude, mollet bas. ±3 % sur le plafond, indicatif.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(onPressed: _submit, child: const Text('Enregistrer')),
      ],
    );
  }
}
