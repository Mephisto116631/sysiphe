/// Streak personnalisé : une suite de séances où le repos entre deux séances
/// ne dépasse pas ta moyenne de repos (arrondie au-dessus) + 1 jour de
/// marge. Un jour de repos ne casse jamais rien tant qu'il reste dans ton
/// rythme habituel.
class Streak {
  final int current; // séances d'affilée (0 : cassé ou pas commencé)
  final int best;
  final double meanRest; // repos moyen entre deux séances (jours)
  final int allowedRest; // jours de repos possibles sans casser
  final DateTime lastDay; // dernière séance
  final DateTime deadline; // dernier jour pour s'entraîner sans casser

  const Streak({
    required this.current,
    required this.best,
    required this.meanRest,
    required this.allowedRest,
    required this.lastDay,
    required this.deadline,
  });

  /// Aujourd'hui est le dernier jour pour garder le streak (pas encore de
  /// séance aujourd'hui).
  bool lastChance(DateTime now) =>
      current > 0 && _day(now) == deadline && lastDay != _day(now);
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

int _between(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

/// Longues coupures (vacances, blessure) exclues de la moyenne.
const kStreakMaxGapForMean = 30;

/// null tant qu'il n'y a pas au moins 3 repos (4 jours de séance) pour
/// calculer une moyenne.
Streak? computeStreak(Iterable<DateTime> sessionDates, DateTime now) {
  final days = {for (final d in sessionDates) _day(d)}.toList()..sort();
  if (days.length < 4) return null;
  final rests = [
    for (var i = 1; i < days.length; i++) _between(days[i - 1], days[i]) - 1
  ];
  // Moyenne sur les 8 dernières semaines ; sinon les 10 derniers repos.
  final from = days.last.subtract(const Duration(days: 56));
  var recent = [
    for (var i = 1; i < days.length; i++)
      if (!days[i].isBefore(from) && rests[i - 1] <= kStreakMaxGapForMean)
        rests[i - 1]
  ];
  if (recent.length < 3) {
    recent = [
      for (final r in rests)
        if (r <= kStreakMaxGapForMean) r
    ];
    if (recent.length > 10) recent = recent.sublist(recent.length - 10);
  }
  if (recent.isEmpty) return null;
  final mean = recent.reduce((a, b) => a + b) / recent.length;
  // Arrondi au dixième avant l'arrondi au-dessus (1,0000001 → 1).
  final allowed = ((mean * 10).round() / 10).ceil() + 1;

  var run = 1, best = 1;
  for (final r in rests) {
    run = r <= allowed ? run + 1 : 1;
    if (run > best) best = run;
  }
  final last = days.last;
  final restSoFar = _between(last, _day(now)) - 1;
  final current = restSoFar <= allowed ? run : 0;
  return Streak(
    current: current,
    best: best,
    meanRest: mean,
    allowedRest: allowed,
    lastDay: last,
    deadline: DateTime(last.year, last.month, last.day + allowed + 1),
  );
}
