import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sysiphe/models/streak.dart';
import 'package:sysiphe/screens/settings/streak_page.dart';
import 'package:sysiphe/services/reminders.dart';
import 'package:sysiphe/widgets/streak_chip.dart';

DateTime d(int day) => DateTime(2026, 12, day, 18);

void main() {
  group('computeStreak', () {
    test('trop peu de séances : rien', () {
      expect(computeStreak([d(1), d(3), d(5)], DateTime(2026, 12, 6)), isNull);
    });

    test('un jour sur deux : 2 jours de repos permis', () {
      final days = [for (var k = 1; k <= 15; k += 2) d(k)]; // 1,3,…,15
      final s = computeStreak(days, DateTime(2026, 12, 16))!;
      expect(s.meanRest, 1);
      expect(s.allowedRest, 2);
      expect(s.current, 8);
      expect(s.best, 8);
      expect(s.deadline, DateTime(2026, 12, 18));
      expect(s.lastChance(DateTime(2026, 12, 18, 9)), isTrue);
      expect(s.lastChance(DateTime(2026, 12, 17)), isFalse);
      // 3 jours de repos depuis le 15 : cassé.
      expect(computeStreak(days, DateTime(2026, 12, 19))!.current, 0);
    });

    test('un trou casse la série, le record reste', () {
      final days = [
        for (var k = 1; k <= 10; k++) d(k), // tous les jours (10)
        d(20), d(21), d(22), // 9 jours de repos : nouvelle série
      ];
      final s = computeStreak(days, DateTime(2026, 12, 22))!;
      expect(s.allowedRest, greaterThanOrEqualTo(1));
      expect(s.current, 3);
      expect(s.best, 10);
    });

    test('les longues coupures ne comptent pas dans la moyenne', () {
      final days = [
        DateTime(2026, 9, 1), // 2 mois avant
        for (var k = 1; k <= 8; k++) d(k),
      ];
      final s = computeStreak(days, DateTime(2026, 12, 8))!;
      expect(s.meanRest, 0);
      expect(s.allowedRest, 1);
      expect(s.current, 8);
    });
  });

  group('rappel du streak', () {
    final days = [for (var k = 1; k <= 15; k += 2) d(k)];

    test('le dernier jour, à l\'heure des rappels', () {
      final now = DateTime(2026, 12, 15, 20);
      final plan = planReminders(
        sessionDates: days,
        inactivityDays: 0,
        hour: 18,
        now: now,
        streak: computeStreak(days, now),
      );
      final r = plan.singleWhere((r) => r.id == kReminderStreakId);
      expect(r.at, DateTime(2026, 12, 18, 18));
      expect(r.body, contains('8 séances'));
    });

    test('remplace la séance conseillée le même jour', () {
      final now = DateTime(2026, 12, 15, 20);
      final plan = planReminders(
        sessionDates: days,
        inactivityDays: 0,
        hour: 18,
        now: now,
        restChoice: const RestChoice(2, 'Test'),
        streak: computeStreak(days, now),
      );
      expect(plan.map((r) => r.id), [kReminderStreakId]);
    });

    test('sans streak : pas de rappel', () {
      final plan = planReminders(
          sessionDates: days,
          inactivityDays: 0,
          hour: 18,
          now: DateTime(2026, 12, 15, 20));
      expect(plan.where((r) => r.id == kReminderStreakId), isEmpty);
    });
  });

  group('écrans', () {
    setUpAll(() => initializeDateFormatting('fr_FR'));
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('pastille et détail', (t) async {
      final days = [for (var k = 1; k <= 15; k += 2) d(k)];
      final now = DateTime(2026, 12, 16, 10);
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              appBar: AppBar(actions: [
        StreakChip(streak: computeStreak(days, now)!, now: now)
      ]))));
      expect(find.text('🔥 8'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('streak-chip')));
      await t.pumpAndSettle();
      expect(find.text('🔥 8 séances d\'affilée'), findsOneWidget);
      expect(find.textContaining('vendredi 18 déc.'), findsOneWidget);
      expect(find.textContaining('ne dépasses pas 2 jours de repos'),
          findsOneWidget);
    });

    testWidgets('désactivable par profil', (t) async {
      await t.pumpWidget(const MaterialApp(home: StreakPage(userId: 'u1')));
      await t.pumpAndSettle();
      final sw = find.byKey(const ValueKey('streak-on'));
      expect(t.widget<SwitchListTile>(sw).value, isTrue);
      await t.tap(sw);
      await t.pumpAndSettle();
      expect(await StreakPrefs.enabled('u1'), isFalse);
      expect(await StreakPrefs.enabled('u2'), isTrue);
    });
  });
}
