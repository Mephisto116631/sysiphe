import 'dart:math' as math;
import 'package:intl/intl.dart';

class Perf {
  final int? id; // perfs.id est un bigint (identity), croissant à l'insertion
  final String userId;
  final DateTime date;
  final String exercice;
  final String variante;
  final String forme;
  final int serie;
  // Schéma partagé avec l'app Streamlit (supabase_io.py / ui_saisie.py) :
  //   performance = valeur de la série : secondes (Sec) ou répétitions
  //                 (Reps, et Kg depuis la 2.38.0)
  //   charge      = poids en kg : lest externe pour Reps (tractions
  //                 lestées…), charge soulevée pour Kg (salle), 0 sinon
  final double performance;
  final double charge;
  final String unite; // "Sec" | "Reps" | "Kg"
  final String categorie; // libre (rangement de l'utilisateur)
  final String elastique;
  final String tension;
  final String ecartement; // écart des mains (exercices assistables)
  final int? effortPondere;

  /// Repos réellement pris avant cette série, en secondes (null : pas de
  /// repos automatique). Plus court que prévu = repos passé ou raccourci.
  final int? reposS;

  /// Repos prévu à ce moment-là (réglage + ajustements ±15 s), en secondes.
  final int? reposPrevuS;

  /// Identifiant créé sur le téléphone (mode hors ligne) : un second envoi de
  /// la même série est ignoré par le serveur (perfs.client_id unique).
  final String? clientId;

  /// Série enregistrée hors ligne, pas encore envoyée (identifiant local < 0).
  bool get pending => (id ?? 0) < 0;

  /// Repos passé ou raccourci de plus de 10 s.
  bool get reposPasse =>
      reposS != null && reposPrevuS != null && reposPrevuS! - reposS! > 10;

  const Perf({
    this.id,
    required this.userId,
    required this.date,
    required this.exercice,
    this.variante = 'Full',
    this.forme = 'Normal',
    this.serie = 1,
    this.performance = 0.0,
    this.charge = 0.0,
    this.unite = 'Sec',
    this.categorie = 'Musculation',
    this.elastique = 'Aucun',
    this.tension = 'N/A',
    this.ecartement = 'N/A',
    this.effortPondere,
    this.reposS,
    this.reposPrevuS,
    this.clientId,
  });

  /// Même série rangée dans une autre catégorie.
  Perf copyWithCategorie(String c) => Perf(
        id: id,
        userId: userId,
        date: date,
        exercice: exercice,
        variante: variante,
        forme: forme,
        serie: serie,
        performance: performance,
        charge: charge,
        unite: unite,
        categorie: c,
        elastique: elastique,
        tension: tension,
        ecartement: ecartement,
        effortPondere: effortPondere,
        reposS: reposS,
        reposPrevuS: reposPrevuS,
      );

  factory Perf.fromJson(Map<String, dynamic> json) => Perf(
        id: (json['id'] as num?)?.toInt(),
        userId: json['user_id'] as String,
        date: DateTime.parse(json['date'] as String),
        exercice: (json['exercice'] as String?)?.trim() ?? '',
        variante: (json['variante'] as String?)?.trim() ??
            'Tuck', // comme load_data()
        forme: (json['forme'] as String?)?.trim() ?? 'Normal',
        serie: (json['serie'] as num?)?.toInt() ?? 1,
        performance: (json['performance'] as num?)?.toDouble() ?? 0.0,
        charge: (json['charge'] as num?)?.toDouble() ?? 0.0,
        unite: (json['unite'] as String?)?.trim() ?? 'Sec',
        categorie: (json['categorie'] as String?)?.trim() ?? 'Musculation',
        elastique: (json['elastique'] as String?)?.trim() ?? 'Aucun',
        tension: (json['tension'] as String?)?.trim() ?? 'N/A',
        ecartement: (json['ecartement'] as String?)?.trim() ?? 'N/A',
        effortPondere: (json['effort_pondere'] as num?)?.toInt(),
        reposS: (json['repos_s'] as num?)?.toInt(),
        reposPrevuS: (json['repos_prevu_s'] as num?)?.toInt(),
        clientId: json['client_id'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'date': DateFormat('yyyy-MM-dd').format(date),
        'exercice': exercice,
        'variante': variante,
        'forme': forme,
        'serie': serie,
        'performance': performance,
        'charge': charge,
        'unite': unite,
        'categorie': categorie,
        'elastique': elastique,
        'tension': tension,
        'ecartement': ecartement,
        'effort_pondere': effortPondere ?? 0,
        // Envoyé seulement s'il est connu : une base sans la colonne
        // repos_s accepte toujours les séries sans repos.
        if (reposS != null) 'repos_s': reposS,
        if (reposPrevuS != null) 'repos_prevu_s': reposPrevuS,
        if (clientId != null) 'client_id': clientId,
      };

  String get displayValue {
    if (unite == 'Sec') return '${performance.toStringAsFixed(0)}s';
    if (isGym) {
      final reps = _fmt(performance);
      return charge > 0 ? '$reps × ${_fmt(charge)} kg' : '$reps reps';
    }
    final v = performance % 1 == 0
        ? '${performance.toInt()} $unite'
        : '${performance.toStringAsFixed(1)} $unite';
    return charge > 0 ? '$v · +${_fmt(charge)} kg' : v;
  }

  static String _fmt(double x) =>
      x % 1 == 0 ? x.toInt().toString() : x.toStringAsFixed(1);

  /// Exercice de salle (unité « Kg ») : répétitions × charge soulevée.
  bool get isGym => unite == 'Kg';

  /// Tonnage de la série : répétitions × kg (lest ou charge), sinon la
  /// valeur brute (série sans poids).
  double get tonnage => charge > 0 ? performance * charge : performance;

  /// Valeur d'une série pour les records : la charge soulevée pour un
  /// exercice de salle, sinon la valeur (reps ou secondes).
  double get recordValue => isGym ? charge : performance;

  /// Même règle que l'app Streamlit : la planche est identifiée par son nom.
  bool get isPlanche => isPlancheName(exercice);

  /// Planche activée pour le profil actif (Réglages → Exercices → Planche,
  /// user_settings.include_planche). Désactivée : la planche est un exercice
  /// en secondes comme les autres (ni options, ni effort, ni Modèle).
  static bool plancheEnabled = true;

  static bool isPlancheName(String exercice) =>
      plancheEnabled && isPlancheRawName(exercice);

  /// Nom de la planche, que la planche soit activée ou non (réglages).
  static bool isPlancheRawName(String exercice) =>
      exercice.trim().toLowerCase() == 'planche';
}

// ─── Calcul d'effort planche (port fidèle de data.py) ────────────────────────

const kVariantes = {
  'Full': 10.0,
  'Straddle': 9.0,
  'Half_Lay': 9.0,
  'Diamond': 5.0,
  'Maltese': 11.0,
  'Tuck': 2.0,
  'Adv_Tuck': 3.0,
};
const kFormes = {
  'Normal': 47.6,
  'High': 34.0,
  'Bas': 66.64,
  'Dead': 93.296,
};
const kElastiques = {
  'Aucun': 0.0,
  'Rouge/Violet': 35.0,
  'Jaune+Bleu': 40.0,
  'Jaune': 25.0,
  'Bleu': 15.0,
  'Vert': 45.0,
};
const kTensions = {
  'N/A': 0.70,
  'Ecarté': 0.85,
  'Normal': 0.70,
  'Serré': 0.60,
};

/// Écartement des mains (catégories) → coefficient de difficulté. Réglable
/// via user_settings.ecartements_config.
const kEcartements = {
  'Serré': 1.0,
  'Standard': 1.0,
  'Large': 1.15,
  'Très large': 1.3,
};

/// Effort d'un exercice assistable (tractions avec élastique…), non arrondi :
/// même logique que la planche, adaptée aux répétitions —
///   poids effectif = poids + lest − force élastique × ratio de tension
///   effort = reps × (poids effectif / 100)² × coefficient d'écartement^1,2
double effortAssisteExact({
  required double reps,
  required String elastique,
  required String tension,
  required String ecartement,
  required double weight,
  double lest = 0,
  Map<String, double>? elastiquesMap,
  Map<String, double>? tensions,
  Map<String, double>? ecartements,
}) {
  if (reps <= 0) return 0;
  final forceE = (elastiquesMap ?? kElastiques)[elastique] ?? 0.0;
  final ratioT = (tensions ?? kTensions)[tension] ?? 0.70;
  final coef = (ecartements ?? kEcartements)[ecartement] ?? 1.0;
  final poidsEff = weight + lest - forceE * ratioT;
  if (poidsEff <= 0) return 0;
  return reps *
      math.pow(poidsEff / 100, 2).toDouble() *
      math.pow(coef, 1.2).toDouble();
}

int calculerEffortAssiste({
  required double reps,
  required String elastique,
  required String tension,
  required String ecartement,
  required double weight,
  double lest = 0,
  Map<String, double>? elastiquesMap,
  Map<String, double>? tensions,
  Map<String, double>? ecartements,
}) =>
    effortAssisteExact(
      reps: reps,
      elastique: elastique,
      tension: tension,
      ecartement: ecartement,
      weight: weight,
      lest: lest,
      elastiquesMap: elastiquesMap,
      tensions: tensions,
      ecartements: ecartements,
    ).round();

/// Fusionne une config JSONB stockée (user_settings) avec les valeurs par
/// défaut, comme load_user_settings() côté Python : les clés absentes ou non
/// numériques gardent leur valeur par défaut.
Map<String, double> mergeConfig(dynamic raw, Map<String, double> defaults) {
  final merged = Map<String, double>.of(defaults);
  if (raw is Map) {
    raw.forEach((k, v) {
      if (v is num) merged[k.toString()] = v.toDouble();
    });
  }
  return merged;
}

int calculerEffort({
  required String variante,
  required String elastique,
  required String tension,
  required String forme,
  required double temps,
  required double weight,
  Map<String, double>? variantes,
  Map<String, double>? formes,
  Map<String, double>? elastiquesMap,
  Map<String, double>? tensions,
}) {
  final v = variantes ?? kVariantes;
  final f = formes ?? kFormes;
  final e = elastiquesMap ?? kElastiques;
  final t = tensions ?? kTensions;

  try {
    final forceE = e[elastique] ?? 0.0;
    final ratioT = t[tension] ?? 0.70;
    final scoreV = v[variante] ?? 0.0;
    final scoreF = f[forme] ?? 0.0;

    if (scoreV == 0 || scoreF == 0 || temps <= 0) return 0;

    final poidsEff = weight - forceE * ratioT;
    final facteurE = math.pow(poidsEff / 100, 2).toDouble();
    final facteurM = math.pow(scoreV * scoreF, 1.2).toDouble();

    return ((temps * facteurE * facteurM) / 100).round();
  } catch (_) {
    return 0;
  }
}

// ─── Records ────────────────────────────────────────────────────────────────

/// Planche : le record est l'effort pondéré le plus élevé (comme l'onglet
/// Records du web), puis le temps. Exercices de salle : la charge la plus
/// lourde, puis le plus de reps. Autres exercices : la valeur la plus
/// haute, puis le lest le plus lourd.
bool isBetterRecord(Perf a, Perf b) {
  if (a.isPlanche) {
    final ea = a.effortPondere ?? 0, eb = b.effortPondere ?? 0;
    if (ea != eb) return ea > eb;
    return a.performance > b.performance;
  }
  if (a.isGym) {
    if (a.charge != b.charge) return a.charge > b.charge;
    return a.performance > b.performance;
  }
  if (a.performance != b.performance) return a.performance > b.performance;
  return a.charge > b.charge;
}
