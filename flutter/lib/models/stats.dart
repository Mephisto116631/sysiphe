import 'perf.dart';

/// Une valeur agrégée par jour de séance.
class DayPoint {
  final DateTime date;
  final double value;
  const DayPoint(this.date, this.value);
}

/// Ce que mesure la courbe d'un exercice (même logique que l'onglet Stats web).
enum StatMetric {
  /// Planche : effort pondéré maximal du jour.
  effort,

  /// Reps avec lest et exercices de salle : tonnage du jour,
  /// Σ reps × kg.
  tonnage,

  /// Volume du jour, Σ performance : reps (salle comprise) ou secondes
  /// (planche comprise).
  volume,

  /// Meilleure série du jour (au choix, ou unités mélangées) ; charge la
  /// plus lourde pour un exercice de salle.
  best;

  String get label => switch (this) {
        StatMetric.effort => 'Effort pondéré',
        StatMetric.tonnage => 'Tonnage (kg)',
        StatMetric.volume => 'Volume',
        StatMetric.best => 'Meilleure valeur',
      };

  String unit(String unite) => switch (this) {
        StatMetric.effort => ' pts',
        StatMetric.tonnage => ' kg',
        StatMetric.volume => unite == 'Sec' ? 's' : ' reps',
        StatMetric.best => switch (unite) {
            'Sec' => 's',
            'Kg' => ' kg',
            _ => ' $unite',
          },
      };
}

/// Courbe d'un exercice : volume par défaut, pour tous les profils (reps ou
/// secondes cumulées du jour ; tonnage avec du lest et en salle). [best] :
/// meilleure série du jour. Unités mélangées : meilleure série.
StatMetric metricFor(List<Perf> perfs, {bool best = false}) {
  if (perfs.isEmpty) return StatMetric.best;
  if (perfs.first.isPlanche) return StatMetric.effort;
  if (best) return StatMetric.best;
  if (perfs.every((p) => p.isGym)) return StatMetric.tonnage;
  if (perfs.every((p) => p.unite == 'Reps')) {
    return perfs.any((p) => p.charge > 0)
        ? StatMetric.tonnage
        : StatMetric.volume;
  }
  if (perfs.every((p) => p.unite == 'Sec')) return StatMetric.volume;
  return StatMetric.best;
}

/// Courbes proposées pour un exercice, dans l'ordre d'affichage ; celle par
/// défaut est [metricFor]. Le volume est toujours proposé, sauf si les
/// unités sont mélangées (additionner secondes et reps n'a pas de sens).
List<StatMetric> metricsFor(List<Perf> perfs) {
  if (perfs.isEmpty) return const [StatMetric.best];
  if (perfs.first.isPlanche) {
    return const [StatMetric.effort, StatMetric.best, StatMetric.volume];
  }
  if (perfs.map((p) => p.unite).toSet().length > 1) {
    return const [StatMetric.best];
  }
  return [
    if (metricFor(perfs) == StatMetric.tonnage) StatMetric.tonnage,
    StatMetric.volume,
    StatMetric.best,
  ];
}

/// Agrège les séries d'un exercice en une valeur par jour, triée par date.
List<DayPoint> dailySeries(List<Perf> perfs, StatMetric metric) {
  final byDay = <DateTime, double>{};
  for (final p in perfs) {
    final d = DateTime(p.date.year, p.date.month, p.date.day);
    final v = switch (metric) {
      StatMetric.effort => (p.effortPondere ?? 0).toDouble(),
      // Une série sans lest compte pour sa valeur brute, comme sur le web.
      StatMetric.tonnage => p.tonnage,
      StatMetric.volume => p.performance,
      StatMetric.best => p.recordValue,
    };
    final cumulative =
        metric == StatMetric.tonnage || metric == StatMetric.volume;
    final prev = byDay[d];
    byDay[d] = prev == null
        ? v
        : cumulative
            ? prev + v
            : (v > prev ? v : prev);
  }
  final out = byDay.entries.map((e) => DayPoint(e.key, e.value)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  return out;
}

enum Trend { progress, plateau, regression, insufficientData }

class PlateauResult {
  final Trend status;
  final double slope;
  final double relativeSlope;
  final int nPoints;
  const PlateauResult(
      this.status, this.slope, this.relativeSlope, this.nPoints);
}

/// Port fidèle de `detect_plateau` (data.py) : régression linéaire sur les
/// [windowDays] derniers jours ; pente relative comparée à ±[threshold].
PlateauResult detectPlateau(List<DayPoint> points,
    {int windowDays = 21, double threshold = 0.05}) {
  if (points.isEmpty) {
    return const PlateauResult(Trend.insufficientData, 0, 0, 0);
  }
  final sorted = [...points]..sort((a, b) => a.date.compareTo(b.date));
  final cutoff = sorted.last.date.subtract(Duration(days: windowDays));
  final win = sorted.where((p) => !p.date.isBefore(cutoff)).toList();
  if (win.length < 3) {
    return PlateauResult(Trend.insufficientData, 0, 0, win.length);
  }
  final x0 = win.first.date;
  // Jours entiers depuis le premier point (équivalent des ordinaux Python).
  final x = win
      .map((p) => DateTime.utc(p.date.year, p.date.month, p.date.day)
          .difference(DateTime.utc(x0.year, x0.month, x0.day))
          .inDays
          .toDouble())
      .toList();
  final y = win.map((p) => p.value).toList();
  final n = x.length;
  final sx = x.reduce((a, b) => a + b);
  final sy = y.reduce((a, b) => a + b);
  var sx2 = 0.0, sxy = 0.0;
  for (var i = 0; i < n; i++) {
    sx2 += x[i] * x[i];
    sxy += x[i] * y[i];
  }
  final denom = n * sx2 - sx * sx;
  final slope = denom != 0 ? (n * sxy - sx * sy) / denom : 0.0;
  var mean = sy / n;
  if (mean == 0) mean = 1;
  final rel = (slope * windowDays) / mean;
  final status = rel > threshold
      ? Trend.progress
      : rel < -threshold
          ? Trend.regression
          : Trend.plateau;
  return PlateauResult(status, slope, rel, n);
}

// ─── Récupération (onglet Repos du web) ─────────────────────────────────────

/// Repos entre deux séances : [restDays] jours sans séance avant [resume].
class RestGap {
  final DateTime resume;
  final int restDays;
  const RestGap(this.resume, this.restDays);
}

class RestStats {
  final List<RestGap> gaps; // chronologique
  final double mean;
  final int mode; // repos habituel
  final int longest;
  final DateTime nextSession;
  final Map<int, int> distribution; // jours de repos → nombre d'occurrences

  const RestStats(this.gaps, this.mean, this.mode, this.longest,
      this.nextSession, this.distribution);
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Port de render_repos_tab + suggest_next_session (data.py) : repos entre
/// séances distinctes, repos habituel = mode (le plus petit en cas
/// d'égalité, comme pandas), prochaine séance = dernière + mode + 1 jour.
/// null s'il y a moins de deux jours de séance.
RestStats? computeRest(Iterable<DateTime> sessionDates) {
  final days = {for (final d in sessionDates) _day(d)}.toList()..sort();
  if (days.length < 2) return null;
  final gaps = <RestGap>[
    for (var i = 1; i < days.length; i++)
      RestGap(
        days[i],
        DateTime.utc(days[i].year, days[i].month, days[i].day)
                .difference(DateTime.utc(
                    days[i - 1].year, days[i - 1].month, days[i - 1].day))
                .inDays -
            1,
      ),
  ];
  final dist = <int, int>{};
  for (final g in gaps) {
    dist[g.restDays] = (dist[g.restDays] ?? 0) + 1;
  }
  final maxCount = dist.values.reduce((a, b) => a > b ? a : b);
  final mode =
      (dist.entries.where((e) => e.value == maxCount).map((e) => e.key).toList()
            ..sort())
          .first;
  final mean =
      gaps.map((g) => g.restDays).reduce((a, b) => a + b) / gaps.length;
  final longest = gaps.map((g) => g.restDays).reduce((a, b) => a > b ? a : b);
  final last = days.last;
  final next = DateTime(last.year, last.month, last.day + mode + 1);
  return RestStats(gaps, mean, mode, longest, next, dist);
}

// ─── Indicateurs de Saisie (panneau KPI et blocs exercice du web) ──────────

class PeriodComparison {
  final double current;
  final double previous;
  final double? deltaPct; // null si la période précédente est à 0
  const PeriodComparison(this.current, this.previous, this.deltaPct);
}

/// Port de compute_period_comparison (data.py) : somme de [value] sur deux
/// fenêtres de dates incluses ; delta arrondi à 0,1 %.
PeriodComparison comparePeriods(
  Iterable<Perf> perfs,
  double Function(Perf) value, {
  required DateTime currentStart,
  required DateTime currentEnd,
  required DateTime previousStart,
  required DateTime previousEnd,
}) {
  bool inRange(DateTime d, DateTime a, DateTime b) =>
      !_day(d).isBefore(_day(a)) && !_day(d).isAfter(_day(b));
  var cur = 0.0, prev = 0.0;
  for (final p in perfs) {
    if (inRange(p.date, currentStart, currentEnd)) cur += value(p);
    if (inRange(p.date, previousStart, previousEnd)) prev += value(p);
  }
  final delta =
      prev == 0 ? null : (((cur - prev) / prev * 100) * 10).round() / 10;
  return PeriodComparison(cur, prev, delta);
}

/// Semaine en cours (lundi → dimanche) vs semaine précédente, en volume de
/// reps (salle comprise), comme le panneau « Cette semaine vs précédente »
/// du web.
PeriodComparison weekVolume(Iterable<Perf> perfs, DateTime today) {
  final monday = _day(today).subtract(Duration(days: today.weekday - 1));
  return comparePeriods(
    perfs.where((p) => p.unite == 'Reps' || p.isGym),
    (p) => p.performance,
    currentStart: monday,
    currentEnd: monday.add(const Duration(days: 6)),
    previousStart: monday.subtract(const Duration(days: 7)),
    previousEnd: monday.subtract(const Duration(days: 1)),
  );
}

/// Nombre de jours de séance dans le mois de [day].
int sessionsInMonth(Iterable<Perf> perfs, DateTime day) => {
      for (final p in perfs)
        if (p.date.year == day.year && p.date.month == day.month) _day(p.date)
    }.length;

/// Indicateurs d'un exercice, comme l'en-tête des blocs du web :
/// record en une série, volume moyen des [nbDaysAvg] dernières séances.
class ExerciseInsight {
  final double prSerie;
  final double avgVolume; // 0 si pas d'historique
  final int sessions;

  /// Séries (dans l'ordre) des [nbDaysAvg] dernières séances : sert à comparer
  /// « à série égale » pendant la séance.
  final List<List<double>> recent;
  const ExerciseInsight(this.prSerie, this.avgVolume, this.sessions,
      {this.recent = const []});

  /// Écart en % d'un volume par rapport à la moyenne (null sans moyenne).
  double? deltaPct(double volume) =>
      avgVolume > 0 ? (volume / avgVolume - 1) * 100 : null;

  /// Volume moyen cumulé après [nSets] séries sur les dernières séances
  /// (une séance plus courte compte pour son total). 0 sans historique.
  double avgVolumeAt(int nSets) {
    if (recent.isEmpty || nSets <= 0) return 0;
    final sums =
        recent.map((s) => s.take(nSets).fold(0.0, (a, b) => a + b)).toList();
    return sums.reduce((a, b) => a + b) / sums.length;
  }

  /// Écart en % du cumul du jour ([volume] après [nSets] séries) par rapport
  /// à la moyenne cumulée au même nombre de séries. Pas de faux négatif en
  /// cours de séance. Null sans référence.
  double? deltaPctAtSets(double volume, int nSets) {
    final ref = avgVolumeAt(nSets);
    return ref > 0 ? (volume / ref - 1) * 100 : null;
  }
}

/// Volume d'une série dans la Saisie : reps × kg pour un exercice de
/// salle, sinon la valeur (reps ou secondes).
double setVolume(Perf p) => p.isGym ? p.tonnage : p.performance;

/// [history] : séries passées de l'exercice. La séance du jour est exclue
/// de la moyenne pour que la comparaison « aujourd'hui vs moyenne » ait un
/// sens (le web l'incluait). Par défaut, volume en [setVolume] et record en
/// [Perf.recordValue] (charge la plus lourde en salle) ; [valueOf] sert aux
/// deux.
ExerciseInsight? insightFor(List<Perf> history, DateTime today,
    {int nbDaysAvg = 5, double Function(Perf p)? valueOf}) {
  final val = valueOf ?? setVolume;
  final rec = valueOf ?? (Perf p) => p.recordValue;
  final past = history.where((p) => _day(p.date).isBefore(_day(today)));
  if (past.isEmpty) return null;
  final pr = past.map(rec).reduce((a, b) => a > b ? a : b);
  final byDay = <DateTime, double>{};
  final setsByDay = <DateTime, List<(int, int, double)>>{};
  var order = 0;
  for (final p in past) {
    final d = _day(p.date);
    byDay[d] = (byDay[d] ?? 0) + val(p);
    (setsByDay[d] ??= []).add((p.serie, order++, val(p)));
  }
  final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  final recentDays = days.take(nbDaysAvg).toList();
  final recent = recentDays.map((d) => byDay[d]!).toList();
  final avg = recent.reduce((a, b) => a + b) / recent.length;
  final recentSets = [
    for (final d in recentDays)
      [
        for (final t in (setsByDay[d]!
          ..sort((a, b) =>
              a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2))))
          t.$3
      ]
  ];
  return ExerciseInsight(pr, avg, byDay.length, recent: recentSets);
}

// ─── Records (onglet Records du web) ───────────────────────────────────────

class PlancheRecord {
  final String variante, elastique, tension;
  final Perf best;
  const PlancheRecord(this.variante, this.elastique, this.tension, this.best);
}

/// Meilleure série de planche (effort, puis temps) pour chaque combinaison
/// variante / élastique / tension, triées par effort décroissant.
List<PlancheRecord> plancheRecords(Iterable<Perf> perfs) {
  final best = <String, Perf>{};
  for (final p in perfs) {
    if (!p.isPlanche || (p.effortPondere ?? 0) <= 0) continue;
    final k = '${p.variante}|${p.elastique}|${p.tension}';
    final cur = best[k];
    if (cur == null || isBetterRecord(p, cur)) best[k] = p;
  }
  final out = [
    for (final p in best.values)
      PlancheRecord(p.variante, p.elastique, p.tension, p),
  ]..sort((a, b) {
      final c =
          (b.best.effortPondere ?? 0).compareTo(a.best.effortPondere ?? 0);
      return c != 0 ? c : b.best.performance.compareTo(a.best.performance);
    });
  return out;
}

class VolumeRecord {
  final String exercice;
  final double volume; // Σ reps, ou Σ reps × kg si lesté / en salle
  final bool tonnage;
  final DateTime date;
  final double bestSerie; // charge la plus lourde en salle
  final bool gym; // exercice de salle : meilleure série en kg
  const VolumeRecord(
      this.exercice, this.volume, this.tonnage, this.date, this.bestSerie,
      {this.gym = false});
}

/// Hors planche : meilleure séance (volume ou tonnage du jour) et meilleure
/// série de chaque exercice, triés par volume décroissant.
List<VolumeRecord> volumeRecords(Iterable<Perf> perfs) {
  final byEx = <String, List<Perf>>{};
  for (final p in perfs) {
    if (!p.isPlanche) (byEx[p.exercice] ??= []).add(p);
  }
  final out = <VolumeRecord>[];
  byEx.forEach((ex, list) {
    final metric = metricFor(list);
    final series = dailySeries(
        list,
        metric == StatMetric.tonnage || metric == StatMetric.volume
            ? metric
            : StatMetric.best);
    final top = series.reduce((a, b) => b.value > a.value ? b : a);
    final bestSerie =
        list.map((p) => p.recordValue).reduce((a, b) => a > b ? a : b);
    out.add(VolumeRecord(
        ex, top.value, metric == StatMetric.tonnage, top.date, bestSerie,
        gym: list.every((p) => p.isGym)));
  });
  out.sort((a, b) => b.volume.compareTo(a.volume));
  return out;
}

/// Jours de séance depuis [days] jours avant [now] (null = tout).
List<DateTime> sessionDatesSince(Iterable<DateTime> dates, int? days,
    {DateTime? now}) {
  if (days == null) return dates.toList();
  final ref = _day(now ?? DateTime.now());
  final from = ref.subtract(Duration(days: days));
  return [
    for (final d in dates)
      if (!_day(d).isBefore(from)) d
  ];
}

// ─── Stats enrichies : variantes, comparaison, catégories ──────────────────

/// Une courbe par variante de planche : effort maximal du jour (ou meilleur
/// temps si [time]), comme le graphe « Évolution Planche » du web.
Map<String, List<DayPoint>> seriesByVariante(Iterable<Perf> perfs,
    {bool time = false, StatMetric? metric}) {
  final byVar = <String, List<Perf>>{};
  for (final p in perfs) {
    final v = p.variante.trim().isEmpty ? 'Full' : p.variante.trim();
    (byVar[v] ??= []).add(p);
  }
  final m = metric ?? (time ? StatMetric.best : StatMetric.effort);
  final out = <String, List<DayPoint>>{
    for (final e in byVar.entries) e.key: dailySeries(e.value, m),
  };
  // Variantes dans l'ordre de leur meilleure valeur (la plus dure d'abord).
  double best(List<DayPoint> s) =>
      s.isEmpty ? 0 : s.map((p) => p.value).reduce((a, b) => a > b ? a : b);
  final keys = out.keys.toList()
    ..sort((a, b) => best(out[b]!).compareTo(best(out[a]!)));
  return {for (final k in keys) k: out[k]!};
}

/// Aligne plusieurs courbes sur les mêmes dates en reportant la dernière
/// valeur connue (équivalent du `ffill` du web). Avant le premier point d'une
/// courbe, rien n'est inventé.
Map<String, List<DayPoint>> forwardFill(Map<String, List<DayPoint>> series) {
  final dates = <DateTime>{
    for (final s in series.values)
      for (final p in s) p.date
  }.toList()
    ..sort();
  return {
    for (final e in series.entries)
      e.key: () {
        final byDate = {for (final p in e.value) p.date: p.value};
        final out = <DayPoint>[];
        double? last;
        for (final d in dates) {
          last = byDate[d] ?? last;
          if (last != null) out.add(DayPoint(d, last));
        }
        return out;
      }(),
  };
}

// ─── Bilan de la période ───────────────────────────────────────────────────

enum ProgressTrend { up, flat, down }

/// Progression d'un exercice sur une période : moyenne des premières séances
/// contre moyenne des dernières (jusqu'à 3 de chaque côté), dans la mesure
/// de sa courbe (volume, tonnage, effort de la planche…).
class ExerciseProgress {
  final String exercice;
  final int sessions;
  final double? pct; // null : départ à 0
  final StatMetric metric;
  const ExerciseProgress(this.exercice, this.sessions, this.pct, this.metric);

  /// ±3 % : stable.
  ProgressTrend get trend => pct == null || pct!.abs() < 3
      ? ProgressTrend.flat
      : pct! > 0
          ? ProgressTrend.up
          : ProgressTrend.down;
}

/// Exercices avec au moins 2 séances sur la période, du plus grand progrès
/// au plus grand recul.
List<ExerciseProgress> progressByExercise(Iterable<Perf> perfs) {
  final byEx = <String, List<Perf>>{};
  for (final p in perfs) {
    if (p.exercice.isEmpty) continue;
    (byEx[p.exercice] ??= []).add(p);
  }
  final out = <ExerciseProgress>[];
  byEx.forEach((ex, list) {
    final metric = metricFor(list);
    final pts = dailySeries(list, metric);
    if (pts.length < 2) return;
    final k = (pts.length ~/ 2).clamp(1, 3);
    double mean(Iterable<DayPoint> x) =>
        x.map((p) => p.value).reduce((a, b) => a + b) / x.length;
    final start = mean(pts.take(k));
    final end = mean(pts.skip(pts.length - k));
    out.add(ExerciseProgress(ex, pts.length,
        start > 0 ? (end - start) / start * 100 : null, metric));
  });
  out.sort((a, b) => (b.pct ?? double.negativeInfinity)
      .compareTo(a.pct ?? double.negativeInfinity));
  return out;
}

// ─── Repos le plus efficace (jours entre deux séances) ─────────────────────

/// Résultat d'un nombre de jours de repos : qualité moyenne des séances qui
/// l'ont suivi (1,0 = séance moyenne) et nombre de séances.
class RestBucket {
  final int days; // 4 = « 4 jours et plus »
  final double score;
  final int sessions;
  const RestBucket(this.days, this.score, this.sessions);
}

class OptimalRest {
  final int bestDays;
  final double bestScore;
  final List<RestBucket> buckets; // 0, 1, 2, 3, 4+
  const OptimalRest(this.bestDays, this.bestScore, this.buckets);
}

const kRestBucketMax = 4;

/// Quel repos (en jours) précède tes meilleures séances ?
///
/// Chaque exercice est comparé à lui-même : sa valeur du jour (volume,
/// effort…, comme les Stats) divisée par sa moyenne. Une séance vaut la
/// moyenne de ses exercices (1,10 = 10 % au-dessus de ton habitude). On
/// regroupe les séances selon les jours de repos qui les précèdent ; le repos
/// optimal est celui dont les séances sont les meilleures (au moins
/// [minSessions] séances). null s'il n'y a pas au moins deux repos
/// comparables.
OptimalRest? optimalRest(Iterable<Perf> perfs, {int minSessions = 2}) {
  final byEx = <String, List<Perf>>{};
  for (final p in perfs) {
    if (p.exercice.trim().isEmpty) continue;
    (byEx[p.exercice] ??= []).add(p);
  }
  // Valeur relative de chaque exercice, par jour.
  final dayScores = <DateTime, List<double>>{};
  for (final list in byEx.values) {
    final pts = dailySeries(list, metricFor(list));
    if (pts.length < 3) continue; // trop peu de séances pour une moyenne
    final mean = pts.fold<double>(0, (a, p) => a + p.value) / pts.length;
    if (mean <= 0) continue;
    for (final p in pts) {
      (dayScores[_day(p.date)] ??= []).add(p.value / mean);
    }
  }
  final rest = computeRest(perfs.map((p) => p.date));
  if (rest == null) return null;
  final sums = <int, (double, int)>{};
  for (final g in rest.gaps) {
    final s = dayScores[_day(g.resume)];
    if (s == null || s.isEmpty) continue;
    final score = s.reduce((a, b) => a + b) / s.length;
    final k = g.restDays.clamp(0, kRestBucketMax);
    final prev = sums[k] ?? (0.0, 0);
    sums[k] = (prev.$1 + score, prev.$2 + 1);
  }
  final buckets = [
    for (final e in (sums.entries.toList()..sort((a, b) => a.key - b.key)))
      RestBucket(e.key, e.value.$1 / e.value.$2, e.value.$2)
  ];
  final ok = [for (final b in buckets) if (b.sessions >= minSessions) b];
  if (ok.length < 2) return null;
  final best = ok.reduce((a, b) => b.score > a.score ? b : a);
  return OptimalRest(best.days, best.score, buckets);
}

/// « 2 j », « 4 j et + ».
String restDaysLabel(int d) =>
    d >= kRestBucketMax ? '$kRestBucketMax j et +' : '$d j';

/// Un jour du calendrier : séries, proximité des records, records battus.
class DayIntensity {
  final int sets;

  /// Moyenne, sur les exercices du jour, de « meilleure série du jour ÷
  /// record à cette date » (0–1). Pas rétroactif : un record battu plus tard
  /// ne change pas la couleur des jours passés.
  final double pct;

  /// Exercices dont le record a été battu ce jour-là (égalé : non compté ;
  /// première séance d'un exercice : non comptée).
  final List<String> records;

  const DayIntensity(this.sets, this.pct, this.records);
}

/// Proximité des records jour par jour (calendrier).
Map<DateTime, DayIntensity> dayIntensities(Iterable<Perf> perfs) {
  final byDay = <DateTime, List<Perf>>{};
  for (final p in perfs) {
    if (p.exercice.trim().isEmpty) continue;
    (byDay[_day(p.date)] ??= []).add(p);
  }
  final days = byDay.keys.toList()..sort();
  final record = <String, double>{};
  final out = <DateTime, DayIntensity>{};
  for (final d in days) {
    final list = byDay[d]!;
    final best = <String, double>{};
    final names = <String, String>{};
    for (final p in list) {
      final k = '${p.exercice.trim().toLowerCase()}|${p.unite}';
      final v = p.isPlanche && (p.effortPondere ?? 0) > 0
          ? p.effortPondere!.toDouble()
          : p.recordValue;
      if (v > (best[k] ?? double.negativeInfinity)) best[k] = v;
      names[k] ??= p.exercice.trim();
    }
    final ratios = <double>[];
    final beaten = <String>[];
    for (final e in best.entries) {
      final prev = record[e.key];
      final top = prev == null || e.value > prev ? e.value : prev;
      if (top > 0) ratios.add((e.value / top).clamp(0.0, 1.0));
      if (prev != null && e.value > prev) beaten.add(names[e.key]!);
      record[e.key] = top;
    }
    final pct =
        ratios.isEmpty ? 0.0 : ratios.reduce((a, b) => a + b) / ratios.length;
    out[d] = DayIntensity(list.length, pct, beaten);
  }
  return out;
}
