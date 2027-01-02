import 'package:flutter_test/flutter_test.dart';
import 'package:sysiphe/models/perf.dart';
import 'package:sysiphe/widgets/stats/exercise_search_sheet.dart';
import 'package:sysiphe/widgets/stats/stats_summary_sections.dart';

void main() {
  test('records récents : période et ordre', () {
    final now = DateTime(2027, 1, 10);
    final perfs = [
      Perf(
          userId: 'u',
          date: DateTime(2027, 1, 8),
          exercice: 'Pompes',
          performance: 30,
          unite: 'Reps'),
      Perf(
          userId: 'u',
          date: DateTime(2026, 10, 1),
          exercice: 'Abdos',
          performance: 50,
          unite: 'Reps'),
    ];
    final recent = recentRecords(perfs, days: 30, now: now);
    expect(recent.map((r) => r.exercice), ['Pompes']);
    final all = recentRecords(perfs, now: now);
    expect(all.map((r) => r.exercice), ['Pompes', 'Abdos']);
    expect(all.first.value, contains('reps'));
  });

  test('recherche sans accents ni casse', () {
    expect(foldText('Développé Couché'), 'developpe couche');
    expect(foldText('Tractions lestées'), contains('lestees'));
  });
}
