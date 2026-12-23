// lib/core/media/exercise_media.dart
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'exercise_media.g.dart';

/// Animations du jeu de données hasaneyldrm/exercises-dataset, chargées à la demande puis gardées en cache disque.
/// Les médias restent la propriété de Gym visual : ils ne sont pas copiés dans le dépôt, et la mention est affichée.
const String kMediaBase = 'https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/main';
const String kMediaAttribution = '© Gym visual — https://gymvisual.com/';

/// Strong écrit « Bench Press (Barbell) » ; le jeu de données écrit « barbell bench press ».
const Map<String, String> _kStrongEquipment = <String, String>{
  'barbell': 'barbell',
  'dumbbell': 'dumbbell',
  'cable': 'cable',
  'machine': 'lever',
  'smith machine': 'smith',
  'kettlebell': 'kettlebell',
  'band': 'band',
  'ez bar': 'ez barbell',
  'bodyweight': '',
  'assisted': 'assisted',
  'weighted': 'weighted',
};

/// Clé de comparaison : minuscules, lettres et chiffres seulement (« Pull Up » et « pull-up » se rejoignent).
String _key(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

class ExerciseMediaIndex {
  /// [byName] : nom -> radical « 0025-EIeI8Vf » (`images/<radical>.jpg`, `videos/<radical>.gif`).
  ExerciseMediaIndex(Map<String, String> byName) {
    for (final MapEntry<String, String> e in byName.entries) {
      _byKey.putIfAbsent(_key(e.key), () => e.value);
    }
  }

  final Map<String, String> _byKey = <String, String>{};

  String? stemFor(String name) {
    final String n = name.trim().toLowerCase();
    final String? direct = _byKey[_key(n)];
    if (direct != null) return direct;
    final RegExpMatch? m = RegExp(r'^(.+?)\s*\(([^)]+)\)$').firstMatch(n);
    if (m == null) return null;
    final String base = m.group(1)!;
    final String? equip = _kStrongEquipment[m.group(2)!];
    if (equip == null) return _byKey[_key(base)];
    return _byKey[_key('$equip $base')] ?? _byKey[_key(base)];
  }
}

@Riverpod(keepAlive: true)
Future<ExerciseMediaIndex> exerciseMediaIndex(Ref ref) async {
  final Map<String, Object?> raw = jsonDecode(await rootBundle.loadString('assets/exercise_media.json')) as Map<String, Object?>;
  return ExerciseMediaIndex(<String, String>{for (final MapEntry<String, Object?> e in raw.entries) e.key: e.value! as String});
}

String? _stem(WidgetRef ref, String name) => ref.watch(exerciseMediaIndexProvider).value?.stemFor(name);

/// Vignette 180×180 (JPG léger) pour les listes ; icône neutre si l'exercice n'a pas d'animation.
class ExerciseThumb extends ConsumerWidget {
  const ExerciseThumb({super.key, required this.name, this.size = 44});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? stem = _stem(ref, name);
    final Widget fallback = Icon(Icons.fitness_center, size: size * 0.5, color: Theme.of(context).colorScheme.outline);
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: size,
        height: size,
        color: stem == null ? Theme.of(context).colorScheme.surfaceContainerHighest : Colors.white,
        alignment: Alignment.center,
        child: stem == null
            ? fallback
            : CachedNetworkImage(imageUrl: '$kMediaBase/images/$stem.jpg', fit: BoxFit.cover, errorWidget: (_, _, _) => fallback),
      ),
    );
  }
}

/// Animation de l'exercice avec la mention de l'ayant droit ; rien si aucune correspondance.
class ExerciseAnimation extends ConsumerWidget {
  const ExerciseAnimation({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? stem = _stem(ref, name);
    if (stem == null) return const SizedBox.shrink();
    return Column(
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            color: Colors.white,
            width: double.infinity,
            height: 220,
            child: CachedNetworkImage(
              imageUrl: '$kMediaBase/videos/$stem.gif',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              placeholder: (_, _) => const Center(child: CircularProgressIndicator()),
              errorWidget: (_, _, _) => const Center(child: Icon(Icons.cloud_off)),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: Text(kMediaAttribution, style: Theme.of(context).textTheme.labelSmall),
        ),
      ],
    );
  }
}
