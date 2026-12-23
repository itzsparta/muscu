// lib/core/db/muscles.dart

const List<String> kMuscles = <String>[
  'pectoraux',
  'dos',
  'épaules',
  'biceps',
  'triceps',
  'avant-bras',
  'quadriceps',
  'ischios',
  'fessiers',
  'adducteurs',
  'mollets',
  'abdos',
  'cardio',
  'autre',
];

const List<String> kEquipments = <String>[
  'barre',
  'haltères',
  'machine',
  'poulie',
  'poids du corps',
  'kettlebell',
  'autre',
];

/// Muscle principal deviné depuis un nom d'exercice Strong (anglais). L'ordre compte : « leg curl » avant « curl ».
String guessMuscle(String name) {
  final String n = name.toLowerCase();
  const List<(List<String>, String)> rules = <(List<String>, String)>[
    (<String>['rowing machine', 'running', 'cycling', 'bike', 'elliptical', 'treadmill', 'stair'], 'cardio'),
    (<String>['leg curl', 'romanian', 'rdl', 'stiff leg', 'good morning', 'hamstring'], 'ischios'),
    (<String>['hip thrust', 'glute', 'kickback', 'hip abduct'], 'fessiers'),
    (<String>['hip adduct', 'adductor'], 'adducteurs'),
    (<String>['calf'], 'mollets'),
    (<String>['squat', 'leg press', 'leg extension', 'lunge', 'step up', 'hack'], 'quadriceps'),
    (<String>['wrist', 'forearm', 'farmer'], 'avant-bras'),
    (<String>['tricep', 'skull', 'dip', 'pushdown', 'close grip'], 'triceps'),
    (<String>['curl'], 'biceps'),
    (<String>['bench', 'chest', 'fly', 'flye', 'push up', 'pec deck', 'cable crossover'], 'pectoraux'),
    (<String>['overhead press', 'shoulder', 'lateral raise', 'front raise', 'face pull', 'reverse fly', 'arnold', 'upright row', 'shrug'], 'épaules'),
    (<String>['row', 'pull', 'lat ', 'lat pulldown', 'chin up', 'deadlift', 'back extension', 'hyperextension'], 'dos'),
    (<String>['crunch', 'plank', 'sit up', 'ab ', 'abs', 'leg raise', 'russian twist', 'core'], 'abdos'),
  ];
  for (final (List<String> keys, String muscle) in rules) {
    if (keys.any(n.contains)) return muscle;
  }
  return 'autre';
}

String guessEquipment(String name) {
  final String n = name.toLowerCase();
  if (n.contains('(barbell)')) return 'barre';
  if (n.contains('(dumbbell)')) return 'haltères';
  if (n.contains('(machine)') || n.contains('smith')) return 'machine';
  if (n.contains('(cable)')) return 'poulie';
  if (n.contains('(bodyweight)') || n.contains('(assisted)')) return 'poids du corps';
  if (n.contains('(kettlebell)')) return 'kettlebell';
  return 'autre';
}
