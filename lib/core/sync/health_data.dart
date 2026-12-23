// lib/core/sync/health_data.dart
import 'dart:convert';

/// Résultat d'un chargement : données (fraîches, ou dernières en cache) et cause de l'échec éventuel.
class HealthLoad {
  const HealthLoad({this.data, this.error});

  final HealthData? data;
  final String? error;
}

/// Séries santé du serveur (GET /api/v1/health) : poids, masse musculaire, masse grasse (Withings), visites
/// Basic-Fit. Jour au format YYYY-MM-DD (Europe/Paris), converti en minuit local.
class HealthData {
  const HealthData(this.series);

  final Map<String, List<(DateTime, double)>> series;

  List<(DateTime, double)> of(String metric) => series[metric] ?? const <(DateTime, double)>[];

  /// Visites en salle par jour (seuls les jours couverts par la source sont présents).
  Map<DateTime, int> get gymVisits => <DateTime, int>{for (final (DateTime d, double v) in of('gym_visits')) d: v.round()};

  /// null si le JSON n'a pas la forme attendue.
  static HealthData? parse(String raw) {
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?> || json['series'] is! Map<String, Object?>) return null;
    final Map<String, List<(DateTime, double)>> out = <String, List<(DateTime, double)>>{};
    (json['series']! as Map<String, Object?>).forEach((String metric, Object? points) {
      if (points is! List<Object?>) return;
      out[metric] = <(DateTime, double)>[
        for (final Object? p in points)
          if (p is Map<String, Object?> && p['day'] is String && p['value'] is num && DateTime.tryParse(p['day']! as String) != null)
            (DateTime.parse(p['day']! as String), (p['value']! as num).toDouble()),
      ];
    });
    return HealthData(out);
  }
}
