import 'muscles.dart';
import 'perf.dart';
import 'stats.dart';

/// Volume d'un groupe musculaire sur une période : répétitions et secondes
/// séparées (on ne mélange pas les unités), comparées à la période précédente
/// de même durée.
class MuscleVolume {
  final Muscle muscle;
  final int sets;
  final double reps;
  final double secs;
  final double prevReps;
  final double prevSecs;

  /// Volume par semaine (lundi de la semaine), ordre chronologique.
  final List<DayPoint> repsWeekly;
  final List<DayPoint> secsWeekly;

  const MuscleVolume({
    required this.muscle,
    required this.sets,
    required this.reps,
    required this.secs,
    required this.prevReps,
    required this.prevSecs,
    required this.repsWeekly,
    required this.secsWeekly,
  });

  /// Variation en % ; null sans période précédente comparable.
  double? get repsChange => _change(reps, prevReps);
  double? get secsChange => _change(secs, prevSecs);

  static double? _change(double cur, double prev) =>
      prev > 0 ? (cur - prev) / prev * 100 : null;
}

/// Lundi (à minuit) de la semaine de [d].
DateTime weekStart(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - 1));
}

class _Acc {
  int sets = 0;
  double reps = 0, secs = 0, prevReps = 0, prevSecs = 0;
  final weekReps = <DateTime, double>{};
  final weekSecs = <DateTime, double>{};
}

/// Volume par groupe sur les [days] derniers jours (tout l'historique si
/// null, sans comparaison). Une série compte pour chacun des groupes de son
/// exercice ; seules les séries en reps et en secondes sont comptées.
/// Triés par nombre de séries décroissant.
List<MuscleVolume> muscleProgress(
  List<Perf> perfs,
  Map<String, Set<Muscle>> overrides, {
  int? days,
  DateTime? now,
}) {
  final t = now ?? DateTime.now();
  final end = DateTime(t.year, t.month, t.day).add(const Duration(days: 1));
  final from = days == null ? null : end.subtract(Duration(days: days));
  final prevFrom = from == null ? null : from.subtract(Duration(days: days!));
  final cache = <String, Set<Muscle>>{};
  final acc = <Muscle, _Acc>{};

  for (final p in perfs) {
    if (p.performance <= 0) continue;
    final isReps = p.unite == 'Reps';
    if (!isReps && p.unite != 'Sec') continue;
    final d = DateTime(p.date.year, p.date.month, p.date.day);
    if (!d.isBefore(end)) continue;
    final current = from == null || !d.isBefore(from);
    final previous = !current && prevFrom != null && !d.isBefore(prevFrom);
    if (!current && !previous) continue;
    final groups = cache.putIfAbsent(
        p.exercice, () => musclesOf(p.exercice, overrides: overrides));
    final week = weekStart(d);
    for (final m in groups) {
      final a = acc.putIfAbsent(m, _Acc.new);
      if (current) {
        a.sets++;
        if (isReps) {
          a.reps += p.performance;
          a.weekReps[week] = (a.weekReps[week] ?? 0) + p.performance;
        } else {
          a.secs += p.performance;
          a.weekSecs[week] = (a.weekSecs[week] ?? 0) + p.performance;
        }
      } else if (isReps) {
        a.prevReps += p.performance;
      } else {
        a.prevSecs += p.performance;
      }
    }
  }

  List<DayPoint> points(Map<DateTime, double> m) =>
      [for (final k in (m.keys.toList()..sort())) DayPoint(k, m[k]!)];

  final out = [
    for (final e in acc.entries)
      MuscleVolume(
        muscle: e.key,
        sets: e.value.sets,
        reps: e.value.reps,
        secs: e.value.secs,
        prevReps: e.value.prevReps,
        prevSecs: e.value.prevSecs,
        repsWeekly: points(e.value.weekReps),
        secsWeekly: points(e.value.weekSecs),
      ),
  ]..sort((a, b) {
      final c = b.sets.compareTo(a.sets);
      return c != 0 ? c : a.muscle.label.compareTo(b.muscle.label);
    });
  return out;
}

/// Nombre de séries (toutes unités) de chaque groupe sur les [days] derniers
/// jours : sert à la carte de chaleur.
Map<Muscle, int> muscleHeat(
  List<Perf> perfs,
  Map<String, Set<Muscle>> overrides, {
  required int days,
  DateTime? now,
}) {
  final t = now ?? DateTime.now();
  final end = DateTime(t.year, t.month, t.day).add(const Duration(days: 1));
  final from = end.subtract(Duration(days: days));
  final cache = <String, Set<Muscle>>{};
  final out = <Muscle, int>{};
  for (final p in perfs) {
    final d = DateTime(p.date.year, p.date.month, p.date.day);
    if (d.isBefore(from) || !d.isBefore(end)) continue;
    final groups = cache.putIfAbsent(
        p.exercice, () => musclesOf(p.exercice, overrides: overrides));
    for (final m in groups) {
      out[m] = (out[m] ?? 0) + 1;
    }
  }
  return out;
}
