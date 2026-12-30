import 'categorize.dart' show exerciseTokens;

/// Groupes musculaires proposés sur la page « Muscles ».
enum Muscle {
  pectoraux('Pectoraux'),
  epaules('Épaules'),
  biceps('Biceps'),
  triceps('Triceps'),
  avantBras('Avant-bras'),
  abdos('Abdos'),
  obliques('Obliques'),
  trapezes('Trapèzes'),
  dorsaux('Dorsaux'),
  lombaires('Lombaires'),
  fessiers('Fessiers'),
  quadriceps('Quadriceps'),
  ischios('Ischios'),
  mollets('Mollets');

  final String label;
  const Muscle(this.label);

  static Muscle? byName(String name) {
    for (final m in values) {
      if (m.name == name) return m;
    }
    return null;
  }
}

/// Exercices pré-enregistrés par groupe (proposés même s'ils n'ont jamais
/// été faits). Un exercice peut figurer dans plusieurs groupes.
const kMusclePresets = <Muscle, List<String>>{
  Muscle.pectoraux: [
    'Pompes',
    'Pompes diamant',
    'Pompes archer',
    'Pompes déclinées',
    'Dips',
    'Développé couché',
    'Écartés',
  ],
  Muscle.epaules: [
    'Pompes pike',
    'Handstand push-up',
    'Développé militaire',
    'Élévations latérales',
    'Planche',
  ],
  Muscle.biceps: [
    'Tractions supination',
    'Curl biceps',
    'Curl marteau',
    'Rowing inversé',
  ],
  Muscle.triceps: [
    'Dips',
    'Dips banc',
    'Pompes diamant',
    'Extensions triceps',
  ],
  Muscle.avantBras: [
    'Suspension à la barre',
    'Curl poignets',
    'Farmer walk',
  ],
  Muscle.abdos: [
    'Abdos',
    'Gainage',
    'Relevés de jambes',
    'Hollow body',
    'L-sit',
    'Roue abdominale',
  ],
  Muscle.obliques: [
    'Gainage latéral',
    'Russian twist',
    'Mountain climbers',
  ],
  Muscle.trapezes: [
    'Shrugs',
    'Tirage menton',
    'Face pull',
    'Rowing inversé',
  ],
  Muscle.dorsaux: [
    'Tractions',
    'Muscle-up',
    'Rowing inversé',
    'Tirage vertical',
    'Front lever',
  ],
  Muscle.lombaires: [
    'Superman',
    'Good morning',
    'Soulevé de terre',
    'Extensions lombaires',
  ],
  Muscle.fessiers: [
    'Pont fessier',
    'Hip thrust',
    'Squats',
    'Fentes',
  ],
  Muscle.quadriceps: [
    'Squats',
    'Fentes',
    'Pistol squat',
    'Squat bulgare',
    'Presse',
  ],
  Muscle.ischios: [
    'Leg curl',
    'Nordic curl',
    'Soulevé de terre jambes tendues',
    'Pont fessier',
  ],
  Muscle.mollets: [
    'Mollets debout',
    'Mollets assis',
    'Corde à sauter',
  ],
};

/// Mots précis (cherchés d'abord) puis mots généraux, tels que les rend
/// [exerciseTokens] : minuscules, sans accents, au singulier.
const _specific = <String, Set<Muscle>>{
  'legcurl': {Muscle.ischios},
  'nordic': {Muscle.ischios},
  'pike': {Muscle.epaules, Muscle.triceps},
  'diamant': {Muscle.triceps, Muscle.pectoraux},
  'archer': {Muscle.pectoraux, Muscle.triceps},
  'militaire': {Muscle.epaules, Muscle.triceps},
  'elevation': {Muscle.epaules},
  'releve': {Muscle.abdos},
  'gainagelateral': {Muscle.obliques, Muscle.abdos},
  'twist': {Muscle.obliques},
  'climber': {Muscle.abdos, Muscle.obliques},
  'thrust': {Muscle.fessiers},
  'couche': {Muscle.pectoraux, Muscle.triceps, Muscle.epaules},
  'ecarte': {Muscle.pectoraux},
  'supination': {Muscle.biceps, Muscle.dorsaux},
};

const _general = <String, Set<Muscle>>{
  'pompe': {Muscle.pectoraux, Muscle.triceps, Muscle.epaules},
  'dip': {Muscle.triceps, Muscle.pectoraux},
  'traction': {Muscle.dorsaux, Muscle.biceps},
  'tirage': {Muscle.dorsaux},
  'rowing': {Muscle.dorsaux, Muscle.biceps},
  'muscleup': {Muscle.dorsaux, Muscle.triceps, Muscle.pectoraux},
  'curl': {Muscle.biceps},
  'abdo': {Muscle.abdos},
  'gainage': {Muscle.abdos},
  'crunch': {Muscle.abdos},
  'hollow': {Muscle.abdos},
  'lsit': {Muscle.abdos},
  'oblique': {Muscle.obliques},
  'planche': {Muscle.epaules, Muscle.pectoraux, Muscle.abdos},
  'tuck': {Muscle.epaules, Muscle.pectoraux, Muscle.abdos},
  'handstand': {Muscle.epaules, Muscle.triceps},
  'lever': {Muscle.dorsaux, Muscle.abdos},
  'developpe': {Muscle.pectoraux, Muscle.triceps, Muscle.epaules},
  'squat': {Muscle.quadriceps, Muscle.fessiers},
  'fente': {Muscle.quadriceps, Muscle.fessiers},
  'pistol': {Muscle.quadriceps, Muscle.fessiers},
  'presse': {Muscle.quadriceps, Muscle.fessiers},
  'souleve': {Muscle.lombaires, Muscle.ischios, Muscle.fessiers},
  'pont': {Muscle.fessiers, Muscle.ischios},
  'mollet': {Muscle.mollets},
  'corde': {Muscle.mollets},
  'shrug': {Muscle.trapezes},
  'superman': {Muscle.lombaires},
  'lombaire': {Muscle.lombaires},
  'suspension': {Muscle.avantBras},
  'farmer': {Muscle.avantBras, Muscle.trapezes},
  'poignet': {Muscle.avantBras},
};

/// Unité proposée pour un exercice pré-enregistré : « Sec » pour les tenues
/// (gainage, planche…), « Reps » sinon.
String presetUnit(String exercice) {
  const timed = {
    'gainage', 'gainagelateral', 'lsit', 'hollow', 'suspension',
    'farmer', 'planche', 'tuck', 'lever',
  };
  return exerciseTokens(exercice).any(timed.contains) ? 'Sec' : 'Reps';
}

String _same(String name) => exerciseTokens(name).join(' ');

/// Deux noms désignent-ils le même exercice (casse, accents, pluriel) ?
bool sameExercise(String a, String b) => _same(a) == _same(b);

/// Groupes sollicités par un exercice : choix de l'utilisateur ([overrides])
/// d'abord, puis exercices pré-enregistrés, puis mots reconnus dans le nom.
/// Vide si rien ne correspond (ex. Tabata).
Set<Muscle> musclesOf(String exercice,
    {Map<String, Set<Muscle>> overrides = const {}}) {
  final own = overrides[exercice];
  if (own != null && own.isNotEmpty) return own;
  final key = _same(exercice);
  if (key.isEmpty) return const {};
  final preset = <Muscle>{
    for (final e in kMusclePresets.entries)
      if (e.value.any((n) => _same(n) == key)) e.key,
  };
  if (preset.isNotEmpty) return preset;
  final tokens = exerciseTokens(exercice).toSet();
  for (final rules in [_specific, _general]) {
    final out = <Muscle>{
      for (final e in rules.entries)
        if (tokens.contains(e.key)) ...e.value,
    };
    if (out.isNotEmpty) return out;
  }
  return const {};
}

/// Applique [groups] à chaque exercice de [names] : [add] les ajoute aux
/// groupes actuels (auto compris), sinon les remplace. Un résultat vide
/// supprime le choix : l'exercice retourne au classement automatique.
Map<String, Set<Muscle>> assignGroups(Map<String, Set<Muscle>> overrides,
    Iterable<String> names, Set<Muscle> groups,
    {required bool add}) {
  final next = {...overrides};
  for (final n in names.toSet()) {
    final merged = add
        ? {...musclesOf(n, overrides: overrides), ...groups}
        : {...groups};
    if (merged.isEmpty) {
      next.remove(n);
    } else {
      next[n] = merged;
    }
  }
  return next;
}

/// Retire le choix de l'utilisateur pour [names] (retour à l'automatique).
Map<String, Set<Muscle>> resetGroups(
        Map<String, Set<Muscle>> overrides, Iterable<String> names) =>
    {
      for (final e in overrides.entries)
        if (!names.contains(e.key)) e.key: e.value,
    };
