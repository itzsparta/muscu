// lib/core/utils/format.dart
import 'package:intl/intl.dart';

String formatDuration(Duration d) {
  final int h = d.inHours;
  final int m = d.inMinutes.remainder(60);
  final int s = d.inSeconds.remainder(60);
  if (h > 0) return '${h}h${m.toString().padLeft(2, '0')}';
  return '$m:${s.toString().padLeft(2, '0')}';
}

String formatClock(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

String formatDay(int epochS) => DateFormat('EEE d MMM yyyy', 'fr_FR').format(DateTime.fromMillisecondsSinceEpoch(epochS * 1000));

String formatDayTime(int epochS) => DateFormat('EEE d MMM · HH:mm', 'fr_FR').format(DateTime.fromMillisecondsSinceEpoch(epochS * 1000));

String formatVolume(double kg) => kg.round() >= 1000 ? '${(kg / 1000).toStringAsFixed(1).replaceAll('.', ',')} t' : '${kg.round()} kg';

/// « 72,5 » ou « 72.5 » ; null si vide, illisible, négatif, exposant, NaN ou infini.
double? parseDecimal(String s) {
  final String t = s.trim().replaceAll(',', '.');
  return RegExp(r'^(\d+\.?\d*|\.\d+)$').hasMatch(t) ? double.tryParse(t) : null;
}

const Map<String, String> kKindLabels = <String, String>{'warmup': 'É', 'drop': 'D', 'failure': 'Ec'};

const Map<String, String> kKindNames = <String, String>{'normal': 'Normale', 'warmup': 'Échauffement', 'drop': 'Dégressive', 'failure': 'Échec'};
