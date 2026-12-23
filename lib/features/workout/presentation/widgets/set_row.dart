// lib/features/workout/presentation/widgets/set_row.dart
import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/database.dart';
import '../../../../core/db/repository.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/one_rm.dart';
import '../../../../core/utils/progression.dart';
import '../providers/rest_timer.dart';

const List<String> _kKinds = <String>['normal', 'warmup', 'drop', 'failure'];

/// Valeurs enregistrées en cochant [set] (saisie [kg] et [reps]) : chaque champ vide reprend sa valeur grisée [hint]
/// (séance précédente, charge du jour), comme sur Strong ; une série restée « normale » reprend aussi le type structurel
/// de [previous] (échauffement, dégressive). kind null : type inchangé.
({double? kg, int? reps, String? kind}) checkedSetValues(WorkoutSet set, double? kg, int? reps, WorkoutSet? previous, ({double? kg, int? reps}) hint) {
  final String? kind = previous != null && set.kind == 'normal' && (previous.kind == 'warmup' || previous.kind == 'drop') ? previous.kind : null;
  return (kg: kg ?? hint.kg, reps: reps ?? hint.reps, kind: kind);
}

/// Une ligne de série. Chaque frappe est écrite en base tout de suite : rien n'est perdu si l'app est tuée.
class SetRow extends ConsumerStatefulWidget {
  const SetRow({
    super.key,
    required this.set,
    required this.label,
    required this.previous,
    required this.active,
    this.startsRest = true,
    this.askRir = false,
    this.bests,
    this.restSeconds,
    this.hint,
  });

  final WorkoutSet set;

  /// Numéro de série normale, ou null pour une série spéciale (lettre affichée).
  final String? label;
  final WorkoutSet? previous;
  final bool active;

  /// Faux au milieu d'un superset : on enchaîne sur l'exercice suivant sans repos.
  final bool startsRest;

  /// Affiche le choix des répétitions en réserve sous la ligne (dernière série validée).
  final bool askRir;

  /// Records passés de l'exercice : une série validée qui les bat porte un trophée.
  final ExerciseBests? bests;

  /// Repos propre à l'exercice (null : durée par défaut du chrono).
  final int? restSeconds;

  /// Valeurs grisées des champs vides, reprises en cochant (null : celles de [previous]).
  final ({double? kg, int? reps})? hint;

  @override
  ConsumerState<SetRow> createState() => _SetRowState();
}

class _SetRowState extends ConsumerState<SetRow> {
  late final TextEditingController _kg = TextEditingController(text: _kgText(widget.set.weightKg));
  late final TextEditingController _reps = TextEditingController(text: widget.set.reps?.toString() ?? '');
  final FocusNode _kgFocus = FocusNode();
  final FocusNode _repsFocus = FocusNode();

  static String _kgText(double? kg) => kg == null ? '' : formatKg(kg);

  ({double? kg, int? reps}) get _hint => widget.hint ?? (kg: widget.previous?.weightKg, reps: widget.previous?.reps);

  @override
  void didUpdateWidget(SetRow old) {
    super.didUpdateWidget(old);
    // Valeurs changées ailleurs (série recopiée, synchro) : on met à jour si le champ n'est pas en cours d'édition.
    if (!_kgFocus.hasFocus && parseDecimal(_kg.text) != widget.set.weightKg) _kg.text = _kgText(widget.set.weightKg);
    if (!_repsFocus.hasFocus && int.tryParse(_reps.text) != widget.set.reps) _reps.text = widget.set.reps?.toString() ?? '';
  }

  @override
  void dispose() {
    _kg.dispose();
    _reps.dispose();
    _kgFocus.dispose();
    _repsFocus.dispose();
    super.dispose();
  }

  Future<void> _toggleDone() async {
    final bool done = !widget.set.done;
    double? kg = parseDecimal(_kg.text);
    int? reps = int.tryParse(_reps.text.trim());
    String? kind;
    if (done) {
      final ({double? kg, int? reps, String? kind}) c = checkedSetValues(widget.set, kg, reps, widget.previous, _hint);
      if (kg == null && c.kg != null) _kg.text = _kgText(c.kg);
      if (reps == null && c.reps != null) _reps.text = c.reps.toString();
      (kg, reps, kind) = (c.kg, c.reps, c.kind);
    }
    await ref.read(repositoryProvider).updateSet(widget.set, weightKg: Value<double?>(kg), reps: Value<int?>(reps), kind: kind, done: done);
    if (done) {
      final bool record = widget.bests?.beatenBy(widget.set.copyWith(done: true, weightKg: Value<double?>(kg), reps: Value<int?>(reps), kind: kind)) ?? false;
      await (record ? HapticFeedback.heavyImpact() : HapticFeedback.lightImpact());
      if (record && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('🏆 Nouveau record !'), duration: Duration(seconds: 2)));
      }
      if (widget.active && widget.startsRest) await ref.read(restTimerProvider.notifier).start(widget.restSeconds);
    }
  }

  Future<void> _cycleKind() async {
    final String next = _kKinds[(_kKinds.indexOf(widget.set.kind) + 1) % _kKinds.length];
    await ref.read(repositoryProvider).updateSet(widget.set, kind: next);
  }

  // Un glissement accidentel en faisant défiler ne doit pas effacer une série déjà faite.
  Future<bool> _confirmDelete() async =>
      !widget.set.done ||
      (await showDialog<bool>(
            context: context,
            builder: (BuildContext c) => AlertDialog(
              title: const Text('Supprimer la série validée ?'),
              content: Text('${formatKg(widget.set.weightKg)} kg × ${widget.set.reps ?? '-'}'),
              actions: <Widget>[
                TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Garder')),
                FilledButton(style: dangerFilled(Theme.of(c).colorScheme), onPressed: () => Navigator.of(c).pop(true), child: const Text('Supprimer')),
              ],
            ),
          ) ??
          false);

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final WorkoutSet? p = widget.previous;
    final int? prevRir = p == null ? null : rirOf(p);
    final String prevText = p == null ? '—' : '${formatKg(p.weightKg)} × ${p.reps ?? '-'}${prevRir == null ? '' : ' R$prevRir'}';
    final bool done = widget.set.done;
    final Color? rowColor = done ? kDoneColor.withValues(alpha: 0.16) : null;
    final String badge = widget.label ?? (kKindLabels[widget.set.kind] ?? '?');
    final Color badgeColor = switch (widget.set.kind) {
      'warmup' => scheme.tertiary,
      'drop' => scheme.secondary,
      'failure' => scheme.error,
      _ => scheme.onSurface,
    };

    return Dismissible(
      key: ValueKey<String>('dismiss-${widget.set.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: scheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: Icon(Icons.delete, color: scheme.onErrorContainer),
      ),
      confirmDismiss: (_) => _confirmDelete(),
      onDismissed: (_) => ref.read(repositoryProvider).deleteSet(widget.set),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _row(context, scheme, p, prevText, done, rowColor, badge, badgeColor),
          if (widget.askRir) _RirPicker(set: widget.set),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, ColorScheme scheme, WorkoutSet? p, String prevText, bool done, Color? rowColor, String badge, Color badgeColor) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(color: rowColor, borderRadius: BorderRadius.circular(10)),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 48,
            child: InkWell(
              onTap: _cycleKind,
              // Autre moyen que le glissement pour supprimer la série.
              onLongPress: () async {
                if (await _confirmDelete()) await ref.read(repositoryProvider).deleteSet(widget.set);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    // Manuel : l'appui long reste à l'InkWell (suppression) ; le libellé reste lu par le lecteur d'écran.
                    Tooltip(
                      message: 'Type de série (appui long : supprimer)',
                      triggerMode: TooltipTriggerMode.manual,
                      child: Text(
                        badge,
                        style: TextStyle(fontWeight: FontWeight.bold, color: badgeColor),
                      ),
                    ),
                    if (widget.bests?.beatenBy(widget.set) ?? false) const Icon(Icons.emoji_events, size: 14, color: kRecordColor),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            // Sur une série validée, un appui de travers sur la cellule la plus large écraserait ce qui a été fait.
            child: Semantics(
              button: p != null && !done,
              label: p == null || done ? null : 'Reprendre la série précédente',
              child: InkWell(
                onTap: p == null || done
                    ? null
                    : () async {
                        _kg.text = _kgText(p.weightKg);
                        _reps.text = p.reps?.toString() ?? '';
                        await ref.read(repositoryProvider).updateSet(widget.set, weightKg: Value<double?>(p.weightKg), reps: Value<int?>(p.reps));
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    prevText,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant, fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: TextField(
                controller: _kg,
                focusNode: _kgFocus,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _repsFocus.requestFocus(),
                inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')), LengthLimitingTextInputFormatter(6)],
                decoration: InputDecoration(hintText: _kgText(_hint.kg), fillColor: done ? Colors.transparent : null),
                style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: <FontFeature>[FontFeature.tabularFigures()]),
                onChanged: (String v) {
                  final double? kg = parseDecimal(v);
                  if (kg != null && kg > 1000) return;
                  ref.read(repositoryProvider).updateSet(widget.set, weightKg: Value<double?>(kg));
                },
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: TextField(
                controller: _reps,
                focusNode: _repsFocus,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                // « OK » du clavier valide la série (et lance le repos) sans aller chercher la coche.
                onSubmitted: (_) {
                  if (!widget.set.done) _toggleDone();
                },
                inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                decoration: InputDecoration(hintText: _hint.reps?.toString() ?? '', fillColor: done ? Colors.transparent : null),
                style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: <FontFeature>[FontFeature.tabularFigures()]),
                onChanged: (String v) => ref.read(repositoryProvider).updateSet(widget.set, reps: Value<int?>(int.tryParse(v))),
              ),
            ),
          ),
          SizedBox(
            width: 48,
            child: Center(
              child: Tooltip(
                message: 'Valider la série',
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: _toggleDone,
                    // Cible de 48 dp autour du bouton visible de 38 × 34 ; coche sombre sur le vert (8:1, le blanc donnait 2,4:1).
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: Ink(
                          width: 38,
                          height: 34,
                          decoration: BoxDecoration(color: done ? kDoneColor : scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
                          child: Icon(Icons.check_rounded, size: 22, color: done ? scheme.surface : scheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Répétitions en réserve de la série : 0 = échec, 4+ = facile. Stockées en RPE (10 − RIR).
class _RirPicker extends ConsumerWidget {
  const _RirPicker({required this.set});

  final WorkoutSet set;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int? current = rirOf(set);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 4, 6),
      child: Row(
        children: <Widget>[
          Text('En réserve', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(width: 8),
          for (int r = 0; r <= 4; r++)
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: ChoiceChip(
                label: Text(r == 4 ? '4+' : '$r'),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                selected: current == r || (r == 4 && current != null && current > 4),
                onSelected: (bool on) => ref.read(repositoryProvider).updateSet(set, rpe: Value<double?>(on ? rpeFromRir(r) : null)),
              ),
            ),
        ],
      ),
    );
  }
}
