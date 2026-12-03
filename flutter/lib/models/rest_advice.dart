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

  const RestAdviceConfig({
    this.table = const [(0.90, 180), (0.75, 120), (0.60, 90), (0.0, 60)],
    this.retention = 0.90,
    this.minS = 45,
    this.maxS = 300,
    this.minPairs = 10,
    this.minPerBucket = 3,
  });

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
    return RestAdviceConfig(
      table: table,
      retention: ((i('retention_pct') ?? 90) / 100).clamp(0.5, 1.0),
      minS: minS,
      maxS: maxS,
      minPairs: (i('min_paires') ?? d.minPairs).clamp(1, 1000),
      minPerBucket: (i('min_par_tranche') ?? d.minPerBucket).clamp(1, 100),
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
  const RestAdvice(this.seconds, this.intensity, this.fromData);

  /// « série à 92 % de ton record (tes données) ».
  String get reason => 'série à ${(intensity * 100).round()} % de ton record '
      '(${fromData ? 'tes données' : 'table'})';
}

/// Valeur comparable d'une série : effort pour la planche, sinon la valeur
/// (reps ou secondes).
double seriesValue(Perf p) =>
    p.isPlanche ? (p.effortPondere ?? 0).toDouble() : p.performance;

String _key(String ex) => ex.trim().toLowerCase();
DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Repos conseillé après la série [done], d'après l'historique [history]
/// (séries du profil, [done] comprise ou non).
///
/// 1. Intensité = valeur de la série ÷ record de l'exercice ; série coupée
///    avant l'objectif ([cut]) : au moins 90 %.
/// 2. Table : palier de l'intensité → repos.
/// 3. Tes données : paires de séries consécutives (même exercice, même
///    jour, repos enregistré). Pour le palier de la série, la plus courte
///    tranche de repos (30 s) où tu gardes en moyenne au moins
///    [RestAdviceConfig.retention] de la série précédente.
RestAdvice adviseRest(Perf done, Iterable<Perf> history,
    {RestAdviceConfig cfg = const RestAdviceConfig(), bool cut = false}) {
  final ex = _key(done.exercice);
  final same = [
    for (final p in history)
      if (_key(p.exercice) == ex && p.unite == done.unite) p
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
  if (pairs >= cfg.minPairs) {
    final ok = (buckets.keys.toList()..sort()).where((b) {
      final s = buckets[b]!;
      return s.$2 >= cfg.minPerBucket && s.$1 / s.$2 >= cfg.retention;
    });
    if (ok.isNotEmpty) {
      return RestAdvice(cfg.clampS(ok.first), intensity, true);
    }
  }
  return RestAdvice(tableS, intensity, false);
}
