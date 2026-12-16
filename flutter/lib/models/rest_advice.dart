import 'perf.dart';

/// Réglages du repos conseillé (option « Auto »), communs à tous les profils
/// (app_config.rest_advice, modifiables par l'admin).
class RestAdviceConfig {
  /// Paliers : intensité minimale (0..1) → repos (s), du plus dur au plus
  /// léger ; le dernier palier (0 %) sert de plancher.
  final List<(double, int)> table;

  /// Part de la série à garder sur la suivante (0,90 = 90 %).
  final double retention;
  final int minS, maxS;

  /// Paires de séries (avec repos enregistré) nécessaires sur l'exercice
  /// pour utiliser tes données, et par tranche de repos.
  final int minPairs, minPerBucket;

  /// Record de référence : meilleur des [recordDays] derniers jours (0 =
  /// de tous les temps). Un vieux record (avant une pause) ne fait plus
  /// paraître légères les séries d'aujourd'hui.
  final int recordDays;

  /// Fréquence au record : une séance est « au record » si sa meilleure
  /// série atteint [freqThreshold] du record à cette date.
  final double freqThreshold;

  /// Séances regardées (les plus récentes, hors aujourd'hui) et minimum
  /// pour appliquer la réduction.
  final int freqSessions, freqMinSessions;

  /// Part des séances au record → réduction du repos, de la plus forte à la
  /// plus faible.
  final List<(double, double)> freqSteps;

  const RestAdviceConfig({
    this.table = const [(0.90, 180), (0.75, 120), (0.60, 90), (0.0, 60)],
    this.retention = 0.90,
    this.minS = 45,
    this.maxS = 300,
    this.minPairs = 10,
    this.minPerBucket = 3,
    this.recordDays = 90,
    this.freqThreshold = 0.95,
    this.freqSessions = 10,
    this.freqMinSessions = 5,
    this.freqSteps = const [(0.80, 0.35), (0.60, 0.25), (0.40, 0.15)],
  });

  /// Réduction du repos pour [atRecord] séances au record sur [sessions].
  double reductionFor(int atRecord, int sessions) {
    if (sessions < freqMinSessions || sessions == 0) return 0;
    final share = atRecord / sessions;
    for (final (min, r) in freqSteps) {
      if (share >= min - 1e-9) return r;
    }
    return 0;
  }

  /// Intensité d'une série coupée avant l'objectif (au moins).
  static const cutIntensity = 0.90;

  /// Exercice sans record : intensité supposée.
  static const unknownIntensity = 0.75;

  Map<String, dynamic> toJson() => {
        'paliers': [
          for (final (p, s) in table) {'pct': (p * 100).round(), 'repos_s': s}
        ],
        'retention_pct': (retention * 100).round(),
        'min_s': minS,
        'max_s': maxS,
        'min_paires': minPairs,
        'min_par_tranche': minPerBucket,
        'record_jours': recordDays,
        'frequence_pct': (freqThreshold * 100).round(),
        'frequence_seances': freqSessions,
        'frequence_min': freqMinSessions,
        'reductions': [
          for (final (p, r) in freqSteps)
            {'part_pct': (p * 100).round(), 'reduction_pct': (r * 100).round()}
        ],
      };

  /// Lecture tolérante : ce qui manque ou est invalide garde sa valeur par
  /// défaut.
  static RestAdviceConfig fromJson(Object? j) {
    const d = RestAdviceConfig();
    if (j is! Map) return d;
    int? i(String k) => (j[k] as num?)?.toInt();
    var table = d.table;
    final raw = j['paliers'];
    if (raw is List && raw.isNotEmpty) {
      final t = <(double, int)>[
        for (final e in raw)
          if (e is Map && e['pct'] is num && e['repos_s'] is num)
            (((e['pct'] as num).toDouble() / 100).clamp(0.0, 1.5),
                (e['repos_s'] as num).toInt().clamp(0, 900))
      ]..sort((a, b) => b.$1.compareTo(a.$1));
      if (t.isNotEmpty) {
        if (t.last.$1 > 0) t.add((0.0, t.last.$2));
        table = t;
      }
    }
    final minS = (i('min_s') ?? d.minS).clamp(0, 900);
    final maxS = (i('max_s') ?? d.maxS).clamp(minS, 1800);
    var steps = d.freqSteps;
    final rr = j['reductions'];
    if (rr is List) {
      steps = <(double, double)>[
        for (final e in rr)
          if (e is Map && e['part_pct'] is num && e['reduction_pct'] is num)
            (((e['part_pct'] as num).toDouble() / 100).clamp(0.0, 1.0),
                ((e['reduction_pct'] as num).toDouble() / 100).clamp(0.0, 0.9))
      ]..sort((a, b) => b.$1.compareTo(a.$1));
    }
    final sessions = (i('frequence_seances') ?? d.freqSessions).clamp(1, 100);
    return RestAdviceConfig(
      table: table,
      retention: ((i('retention_pct') ?? 90) / 100).clamp(0.5, 1.0),
      minS: minS,
      maxS: maxS,
      minPairs: (i('min_paires') ?? d.minPairs).clamp(1, 1000),
      minPerBucket: (i('min_par_tranche') ?? d.minPerBucket).clamp(1, 100),
      recordDays: (i('record_jours') ?? d.recordDays).clamp(0, 3650),
      freqThreshold:
          ((i('frequence_pct') ?? 95) / 100).clamp(0.5, 1.0).toDouble(),
      freqSessions: sessions,
      freqMinSessions:
          (i('frequence_min') ?? d.freqMinSessions).clamp(1, sessions),
      freqSteps: steps,
    );
  }

  /// Index du palier d'une intensité.
  int level(double intensity) {
    for (var k = 0; k < table.length; k++) {
      if (intensity >= table[k].$1) return k;
    }
    return table.length - 1;
  }

  int clampS(int s) => s.clamp(minS, maxS);
}

/// Repos conseillé et pourquoi.
class RestAdvice {
  final int seconds;
  final double intensity; // part du record (0..1+)
  final bool fromData; // tes données, sinon la table

  /// Fréquence au record : séances au record / séances regardées, et la
  /// réduction appliquée (0 : aucune).
  final int atRecord, sessions;
  final double reduction;

  const RestAdvice(this.seconds, this.intensity, this.fromData,
      {this.atRecord = 0, this.sessions = 0, this.reduction = 0});

  /// « série à 92 % de ton record (tes données) », puis la réduction :
  /// « · record atteint 7 séances sur 10 → repos −25 % ».
  String get reason {
    final base = 'série à ${(intensity * 100).round()} % de ton record '
        '(${fromData ? 'tes données' : 'table'})';
    if (reduction <= 0) return base;
    return '$base · record atteint $atRecord séance${atRecord > 1 ? 's' : ''} '
        'sur $sessions → repos −${(reduction * 100).round()} %';
  }
}

/// Valeur comparable d'une série : effort pour la planche, reps × kg en
/// salle (à charge égale, comme les reps), sinon la valeur (reps ou
/// secondes).
double seriesValue(Perf p) => p.isPlanche
    ? (p.effortPondere ?? 0).toDouble()
    : p.isGym
        ? p.tonnage
        : p.performance;

String _key(String ex) => ex.trim().toLowerCase();
DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Repos conseillé après la série [done], d'après l'historique [history]
/// (séries du profil, [done] comprise ou non).
///
/// 1. Intensité = valeur de la série ÷ record de l'exercice (meilleur des
///    [RestAdviceConfig.recordDays] derniers jours) ; série coupée avant
///    l'objectif ([cut]) : au moins 90 %.
/// 2. Table : palier de l'intensité → repos.
/// 3. Tes données : paires de séries consécutives (même exercice, même
///    jour, repos enregistré). Pour le palier de la série, la plus courte
///    tranche de repos (30 s) où tu gardes en moyenne au moins
///    [RestAdviceConfig.retention] de la série précédente.
/// 4. Fréquence au record : sur tes 10 dernières séances de l'exercice
///    (hors aujourd'hui), part de celles dont la meilleure série atteint
///    95 % du record à cette date → repos réduit (−15 / −25 / −35 %).
///    Pas de réduction après une série coupée.
RestAdvice adviseRest(Perf done, Iterable<Perf> history,
    {RestAdviceConfig cfg = const RestAdviceConfig(), bool cut = false}) {
  final ex = _key(done.exercice);
  final today = _day(done.date);
  final from = cfg.recordDays > 0
      ? today.subtract(Duration(days: cfg.recordDays))
      : DateTime(0);
  final all = [
    for (final p in history)
      if (_key(p.exercice) == ex &&
          p.unite == done.unite &&
          !_day(p.date).isAfter(today))
        p
  ];
  final same = [
    for (final p in all)
      if (!_day(p.date).isBefore(from)) p
  ];
  var record = seriesValue(done);
  for (final p in same) {
    final v = seriesValue(p);
    if (v > record) record = v;
  }
  final v = seriesValue(done);
  var intensity = record > 0 && v > 0
      ? v / record
      : RestAdviceConfig.unknownIntensity;
  if (same.isEmpty) intensity = RestAdviceConfig.unknownIntensity;
  if (cut && intensity < RestAdviceConfig.cutIntensity) {
    intensity = RestAdviceConfig.cutIntensity;
  }
  final level = cfg.level(intensity);
  final tableS = cfg.clampS(cfg.table[level].$2);

  // Paires de séries consécutives avec repos enregistré.
  final byDay = <DateTime, List<Perf>>{};
  for (final p in same) {
    (byDay[_day(p.date)] ??= []).add(p);
  }
  // tranche de repos (s) → (somme gardée, nombre) pour le palier visé.
  final buckets = <int, (double, int)>{};
  var pairs = 0;
  for (final list in byDay.values) {
    list.sort((a, b) => a.serie.compareTo(b.serie));
    for (var i = 1; i < list.length; i++) {
      final prev = list[i - 1], cur = list[i];
      final rest = cur.reposS;
      final pv = seriesValue(prev);
      if (rest == null || pv <= 0 || record <= 0) continue;
      pairs++;
      if (cfg.level(pv / record) != level) continue;
      final b = ((rest / 30).round() * 30).clamp(0, 1800);
      final kept = seriesValue(cur) / pv;
      final s = buckets[b] ?? (0.0, 0);
      buckets[b] = (s.$1 + kept, s.$2 + 1);
    }
  }
  var seconds = tableS;
  var fromData = false;
  if (pairs >= cfg.minPairs) {
    final ok = (buckets.keys.toList()..sort()).where((b) {
      final s = buckets[b]!;
      return s.$2 >= cfg.minPerBucket && s.$1 / s.$2 >= cfg.retention;
    });
    if (ok.isNotEmpty) {
      seconds = cfg.clampS(ok.first);
      fromData = true;
    }
  }

  final (atRecord, sessions) = recordFrequency(all, today, cfg);
  final reduction = cut ? 0.0 : cfg.reductionFor(atRecord, sessions);
  if (reduction > 0) {
    // Arrondi à 5 s, jamais sous le repos minimum.
    final r = (seconds * (1 - reduction) / 5).round() * 5;
    seconds = cfg.clampS(r);
  }
  return RestAdvice(seconds, intensity, fromData,
      atRecord: atRecord, sessions: sessions, reduction: reduction);
}

/// Séances au record parmi les [RestAdviceConfig.freqSessions] dernières
/// séances de l'exercice avant [today] : meilleure série du jour ≥
/// [RestAdviceConfig.freqThreshold] × record à cette date (meilleur des
/// [RestAdviceConfig.recordDays] jours précédents, jour compris ; pas
/// rétroactif). Retourne (au record, séances regardées).
(int, int) recordFrequency(
    Iterable<Perf> sets, DateTime today, RestAdviceConfig cfg) {
  final best = <DateTime, double>{};
  for (final p in sets) {
    final d = _day(p.date);
    final v = seriesValue(p);
    if (v > (best[d] ?? 0)) best[d] = v;
  }
  final days = best.keys.toList()..sort();
  final past = [
    for (final d in days)
      if (d.isBefore(today)) d
  ];
  final look = past.length > cfg.freqSessions
      ? past.sublist(past.length - cfg.freqSessions)
      : past;
  var at = 0;
  for (final d in look) {
    final from = cfg.recordDays > 0
        ? d.subtract(Duration(days: cfg.recordDays))
        : DateTime(0);
    var rec = 0.0;
    for (final e in days) {
      if (e.isAfter(d)) break;
      if (!e.isBefore(from) && best[e]! > rec) rec = best[e]!;
    }
    if (rec > 0 && best[d]! >= cfg.freqThreshold * rec - 1e-9) at++;
  }
  return (at, look.length);
}
