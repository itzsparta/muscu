// lib/features/stats/presentation/widgets/week_bars.dart
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

/// Histogramme hebdomadaire : une barre pleine par semaine, et en option une barre contour (ex. visites en salle).
class WeekBars extends StatelessWidget {
  const WeekBars({super.key, required this.mondays, required this.values, this.secondary, this.format});

  final List<DateTime> mondays;
  final List<double> values;
  final List<double>? secondary;

  /// Libellé des valeurs (axe et dernière barre) ; entier par défaut.
  final String Function(double)? format;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      size: Size.infinite,
      painter: _BarsPainter(
        mondays: mondays,
        values: values,
        secondary: secondary,
        format: format ?? (double v) => v.round().toString(),
        bar: scheme.primary,
        secondaryColor: scheme.tertiary,
        grid: scheme.outlineVariant,
        label: (Theme.of(context).textTheme.labelSmall ?? const TextStyle()).copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.mondays,
    required this.values,
    required this.secondary,
    required this.format,
    required this.bar,
    required this.secondaryColor,
    required this.grid,
    required this.label,
  });

  final List<DateTime> mondays;
  final List<double> values;
  final List<double>? secondary;
  final String Function(double) format;
  final Color bar;
  final Color secondaryColor;
  final Color grid;
  final TextStyle label;

  TextPainter _text(String s, {double size = 11, FontWeight? weight, Color? color}) => TextPainter(
    text: TextSpan(
      text: s,
      style: label.copyWith(color: color, fontSize: size, fontWeight: weight),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const double top = 18;
    const double bottom = 22; // dates en 12 sp
    final double h = size.height - top - bottom;
    double vMax = <double>[...values, ...?secondary].fold(0, (double a, double b) => a > b ? a : b);
    if (vMax <= 0) vMax = 1;
    final double slot = size.width / values.length;
    final double bw = slot * 0.62;
    final Paint g = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, top + h), Offset(size.width, top + h), g);
    canvas.drawLine(Offset(0, top), Offset(size.width, top), g..color = grid.withValues(alpha: 0.5));
    // Graduation du max, sauf si la semaine en cours l'atteint presque : son étiquette suffit.
    if (values.last < vMax * 0.8) {
      final TextPainter maxLabel = _text(format(vMax));
      maxLabel.paint(canvas, Offset(0, top - maxLabel.height - 2));
    }

    final DateFormat day = DateFormat('d/M', 'fr_FR');
    for (int i = 0; i < values.length; i++) {
      final double x = i * slot + (slot - bw) / 2;
      final double? s = secondary?[i];
      if (s != null && s > 0) {
        final double sh = s / vMax * h;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x - 2, top + h - sh, bw + 4, sh), const Radius.circular(5)),
          Paint()
            ..color = secondaryColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
      final double vh = values[i] / vMax * h;
      if (vh > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, top + h - vh, bw, vh), const Radius.circular(4)),
          Paint()..color = i == values.length - 1 ? bar : bar.withValues(alpha: 0.55),
        );
      }
      // Une date sur trois, en partant de la semaine en cours.
      if ((values.length - 1 - i) % 3 == 0) {
        final TextPainter t = _text(day.format(mondays[i]), size: 12);
        t.paint(canvas, Offset((x + bw / 2 - t.width / 2).clamp(0, size.width - t.width), top + h + 4));
      }
    }
    final double lastX = (values.length - 1) * slot + slot / 2;
    final TextPainter last = _text(format(values.last), weight: FontWeight.w700, color: bar);
    final double lastY = top + h - values.last / vMax * h - last.height - 2;
    if (values.last > 0) last.paint(canvas, Offset((lastX - last.width / 2).clamp(0, size.width - last.width), lastY.clamp(0, top + h)));
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.values != values || old.secondary != secondary || old.bar != bar;
}
