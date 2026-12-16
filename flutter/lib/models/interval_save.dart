import 'effort_settings.dart';
import 'interval_plan.dart';
import 'perf.dart';

/// Exercice déjà enregistré auquel le minuteur peut ajouter ses séries.
class KnownExercise {
  /// Nom exact dans l'historique (« Planche », pas « planche »).
  final String name;

  /// Dernière série faite : unité, catégorie et options de la planche.
  final Perf last;

  const KnownExercise(this.name, this.last);

  String get unite => last.unite;
  String get categorie => last.categorie;

  /// Le minuteur compte des secondes : impossible d'ajouter ses séries à un
  /// exercice compté en répétitions ou en kilos.
  bool get countsSeconds => unite == 'Sec';
}

String _key(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Exercice de l'historique qui porte ce nom (majuscules et espaces
/// ignorés), avec sa série la plus récente ; null s'il n'existe pas.
KnownExercise? findExercise(Iterable<Perf> history, String name) {
  final k = _key(name);
  if (k.isEmpty) return null;
  Perf? last;
  for (final p in history) {
    if (_key(p.exercice) != k) continue;
    if (last == null ||
        p.date.isAfter(last.date) ||
        (p.date == last.date && (p.id ?? 0) > (last.id ?? 0))) {
      last = p;
    }
  }
  return last == null ? null : KnownExercise(last.exercice, last);
}

/// Exercices en secondes de l'historique, du plus récent au plus ancien :
/// suggestions pour nommer le minuteur.
List<String> secondsExercises(Iterable<Perf> history) {
  final last = <String, Perf>{};
  for (final p in history) {
    if (p.exercice.trim().isEmpty) continue;
    final cur = last[p.exercice];
    if (cur == null ||
        p.date.isAfter(cur.date) ||
        (p.date == cur.date && (p.id ?? 0) > (cur.id ?? 0))) {
      last[p.exercice] = p;
    }
  }
  final names = [
    for (final e in last.entries)
      if (e.value.unite == 'Sec') e.key
  ]..sort((a, b) {
      final pa = last[a]!, pb = last[b]!;
      final c = pb.date.compareTo(pa.date);
      return c != 0 ? c : (pb.id ?? 0).compareTo(pa.id ?? 0);
    });
  return names;
}

/// Séries à enregistrer pour une séance au minuteur : une par cycle, en
/// secondes. Sous le nom d'un exercice existant ([known]), elles reprennent
/// son nom exact et sa catégorie ; pour la planche, les options de la
/// dernière série et l'effort pondéré ([effort] : réglages du profil).
List<Perf> intervalPerfs({
  required IntervalLog log,
  required String name,
  required String userId,
  required DateTime day,
  required int firstSerie,
  KnownExercise? known,
  EffortSettings effort = const EffortSettings(),
}) {
  final exercice = known?.name ?? name.trim();
  final planche = Perf.isPlancheName(exercice);
  final model = known?.last;
  final variante = planche ? model?.variante ?? 'Full' : 'Full';
  final forme = planche ? model?.forme ?? 'Normal' : 'Normal';
  final elastique = planche ? model?.elastique ?? 'Aucun' : 'Aucun';
  final tension = planche ? model?.tension ?? 'N/A' : 'N/A';
  return [
    for (var i = 0; i < log.rounds.length; i++)
      Perf(
        userId: userId,
        date: DateTime(day.year, day.month, day.day),
        exercice: exercice,
        serie: firstSerie + i,
        performance: log.rounds[i].workS.toDouble(),
        unite: 'Sec',
        categorie: known?.categorie ?? 'Cardio',
        variante: variante,
        forme: forme,
        elastique: elastique,
        tension: tension,
        effortPondere: planche
            ? effort.planche(
                variante: variante,
                forme: forme,
                elastique: elastique,
                tension: tension,
                temps: log.rounds[i].workS.toDouble())
            : null,
        reposS: log.rounds[i].restBeforeS,
        reposPrevuS:
            log.rounds[i].restBeforeS == null ? null : log.rounds[i].restPlannedS,
      ),
  ];
}
