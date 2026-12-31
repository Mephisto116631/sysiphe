import 'package:flutter_test/flutter_test.dart';
import 'package:sysiphe/models/muscle_progress.dart';
import 'package:sysiphe/models/muscles.dart';
import 'package:sysiphe/models/perf.dart';

Perf p(String ex, DateTime d, double v, {String unite = 'Reps'}) => Perf(
    userId: 'u', date: d, exercice: ex, performance: v, unite: unite);

void main() {
  heatTests();
  final now = DateTime(2026, 12, 30); // mercredi

  test('reps et secondes séparées, une série compte pour chaque groupe', () {
    final r = muscleProgress([
      p('Dips', DateTime(2026, 12, 29), 10),
      p('Dips', DateTime(2026, 12, 28), 12),
      p('Gainage', DateTime(2026, 12, 29), 60, unite: 'Sec'),
    ], {}, days: 30, now: now);
    final triceps = r.firstWhere((v) => v.muscle == Muscle.triceps);
    final pecs = r.firstWhere((v) => v.muscle == Muscle.pectoraux);
    final abdos = r.firstWhere((v) => v.muscle == Muscle.abdos);
    expect(triceps.reps, 22);
    expect(pecs.reps, 22);
    expect(triceps.secs, 0);
    expect(abdos.secs, 60);
    expect(abdos.reps, 0);
  });

  test('variation vs période précédente de même durée', () {
    final r = muscleProgress([
      p('Abdos', DateTime(2026, 12, 20), 150), // période courante
      p('Abdos', DateTime(2026, 11, 20), 100), // période précédente
    ], {}, days: 30, now: now);
    final a = r.firstWhere((v) => v.muscle == Muscle.abdos);
    expect(a.reps, 150);
    expect(a.prevReps, 100);
    expect(a.repsChange, closeTo(50, 0.001));
  });

  test('semaines regroupées au lundi, ordre chronologique', () {
    final r = muscleProgress([
      p('Abdos', DateTime(2026, 12, 30), 10), // semaine du 28/12
      p('Abdos', DateTime(2026, 12, 28), 5),
      p('Abdos', DateTime(2026, 12, 21), 7), // semaine du 21/12
    ], {}, days: 30, now: now);
    final w = r.firstWhere((v) => v.muscle == Muscle.abdos).repsWeekly;
    expect(w.map((e) => e.date), [DateTime(2026, 12, 21), DateTime(2026, 12, 28)]);
    expect(w.map((e) => e.value), [7, 15]);
  });

  test('sans période : tout l\'historique, aucune comparaison ; kg ignorés',
      () {
    final r = muscleProgress([
      p('Abdos', DateTime(2025, 1, 5), 40),
      p('Squats', DateTime(2026, 12, 1), 80, unite: 'Kg'),
    ], {}, now: now);
    expect(r.single.muscle, Muscle.abdos);
    expect(r.single.repsChange, isNull);
  });

  test('le classement de l\'utilisateur est pris en compte', () {
    final r = muscleProgress([p('Tabata', DateTime(2026, 12, 29), 20, unite: 'Sec')],
        {'Tabata': {Muscle.quadriceps}}, days: 30, now: now);
    expect(r.single.muscle, Muscle.quadriceps);
    expect(r.single.secs, 20);
  });
}

void heatTests() {
  final now = DateTime(2026, 12, 31);
  test('chaleur : séries par groupe sur la fenêtre, toutes unités', () {
    final h = muscleHeat([
      p('Dips', DateTime(2026, 12, 30), 10),
      p('Dips', DateTime(2026, 12, 29), 12),
      p('Squats', DateTime(2026, 12, 29), 80, unite: 'Kg'),
      p('Dips', DateTime(2026, 11, 1), 10), // hors des 7 jours
    ], {}, days: 7, now: now);
    expect(h[Muscle.triceps], 2);
    expect(h[Muscle.pectoraux], 2);
    expect(h[Muscle.quadriceps], 1);
    expect(h[Muscle.mollets], isNull);
  });
}
