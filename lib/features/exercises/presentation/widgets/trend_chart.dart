// lib/features/exercises/presentation/widgets/trend_chart.dart
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/one_rm.dart';

/// Moyenne des points des [days] derniers jours (fenêtre glissante qui finit à chaque point), en epoch s.
List<(int, double)> movingAverage(List<(int, double)> points, int days) {
  final int span = days * 86400;
  final List<(int, double)> out = <(int, double)>[];
  double sum = 0;
  int start = 0;
  for (int i = 0; i < points.length; i++) {
    sum += points[i].$2;
    while (points[i].$1 - points[start].$1 >= span) {
      sum -= points[start].$2;
      start++;
    }
    out.add((points[i].$1, sum / (i - start + 1)));
  }
  return out;
}

/// Courbe (date epoch s, valeur) estompée, moyenne mobile sur [avgDays] jours en trait plein,
/// min et max à gauche, première et dernière date en bas.
class TrendChart extends StatelessWidget {
  const TrendChart({super.key, required this.points, this.avgDays = 7});

  final List<(int, double)> points;
  final int avgDays;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: _TrendPainter(
        points: points,
        average: movingAverage(points, avgDays),
        line: scheme.primary,
        grid: scheme.outlineVariant,
        label: (Theme.of(context).textTheme.labelSmall ?? const TextStyle()).copyWith(color: scheme.onSurfaceVariant, fontSize: 12),
      ),
      size: Size.infinite,
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({required this.points, required this.average, required this.line, required this.grid, required this.label});

  final List<(int, double)> points;
  final List<(int, double)> average;
  final Color line;
  final Color grid;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    const double left = 40;
    const double pad = 8;
    final double w = size.width - left - pad;
    const double bottom = 20; // dates en 12 sp
    final double h = size.height - 2 * pad - bottom;
    final int t0 = points.first.$1;
    final int t1 = points.last.$1 == t0 ? t0 + 1 : points.last.$1;
    double vMin = points.map(((int, double) p) => p.$2).reduce((double a, double b) => a < b ? a : b);
    double vMax = points.map(((int, double) p) => p.$2).reduce((double a, double b) => a > b ? a : b);
    if (vMax - vMin < 1) {
      vMax += 1;
      vMin -= 1;
    }
    Offset at((int, double) p) => Offset(left + (p.$1 - t0) / (t1 - t0) * w, pad + (1 - (p.$2 - vMin) / (vMax - vMin)) * h);

    final Paint g = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas.drawLine(Offset(left, pad), Offset(left + w, pad), g);
    canvas.drawLine(Offset(left, pad + h), Offset(left + w, pad + h), g);
    for (final (double v, double y) in <(double, double)>[(vMax, pad), (vMin, pad + h)]) {
      final TextPainter tp = TextPainter(
        text: TextSpan(text: formatKg(v), style: label),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }
    String day(int ts) {
      final DateTime d = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
    }

    for (final (int ts, bool end) in <(int, bool)>[(points.first.$1, false), (points.last.$1, true)]) {
      final TextPainter tp = TextPainter(
        text: TextSpan(text: day(ts), style: label),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(end ? left + w - tp.width : left, pad + h + 4));
    }

    Path curve(List<(int, double)> pts) {
      final Path path = Path()..moveTo(at(pts.first).dx, at(pts.first).dy);
      for (final (int, double) p in pts.skip(1)) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      return path;
    }

    canvas.drawPath(
      curve(points),
      Paint()
        ..color = line.withValues(alpha: 0.35)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke,
    );
    canvas.drawPath(
      curve(average),
      Paint()
        ..color = line
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );
    // Points seulement sur une courbe peu dense (séances) ; une série quotidienne reste une ligne lisible.
    final Paint dot = Paint()..color = line.withValues(alpha: 0.5);
    for (final (int, double) p in points.length <= 40 ? points : <(int, double)>[points.last]) {
      canvas.drawCircle(at(p), 3, dot);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.points != points || old.line != line || old.average.length != average.length;
}
