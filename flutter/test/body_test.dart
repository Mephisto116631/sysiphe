import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sysiphe/models/body.dart';
import 'package:sysiphe/widgets/stats/body_stats.dart';

void main() {
  group('formules', () {
    test('IMC et catégorie', () {
      expect(bmi(80, 180), closeTo(24.69, 0.01));
      expect(bmiCategory(17), 'Insuffisance pondérale');
      expect(bmiCategory(22), 'Corpulence normale');
      expect(bmiCategory(27), 'Surpoids');
      expect(bmiCategory(31), 'Obésité');
    });

    test('masse grasse Deurenberg', () {
      // 1,2 × 24,69 + 0,23 × 30 − 10,8 − 5,4
      expect(bodyFatPct(bmi(80, 180), 30, Sex.homme), closeTo(20.33, 0.01));
      expect(bodyFatPct(22, 30, Sex.femme), closeTo(27.9, 0.01));
    });

    test('métabolisme Mifflin-St Jeor', () {
      expect(bmr(80, 180, 30, Sex.homme), 1780);
      expect(bmr(60, 165, 30, Sex.femme), closeTo(1320.25, 0.01));
    });

    test('poids conseillé : Lorentz dans la fourchette IMC normal', () {
      // Homme 180 cm : 180 − 100 − 30/4 = 72,5 (fourchette 59,9 – 81).
      expect(advisedWeight(180, Sex.homme), closeTo(72.5, 0.01));
      // Femme 150 cm : Lorentz 50 → dans [41,6 ; 56,25].
      expect(advisedWeight(150, Sex.femme), closeTo(50, 0.01));
      // Femme 250 cm : Lorentz 110 < 115,6 (bas de la fourchette) → ramené.
      expect(advisedWeight(250, Sex.femme), closeTo(115.63, 0.01));
      final (lo, hi) = normalWeightRange(180);
      expect(lo, closeTo(59.94, 0.01));
      expect(hi, closeTo(81, 0.01));
    });

    test('activité automatique d\'après les 4 dernières semaines', () {
      final now = DateTime(2026, 12, 3);
      List<DateTime> perWeek(int n) => [
            for (var w = 0; w < 4; w++)
              for (var k = 0; k < n; k++) DateTime(2026, 12, 3 - w * 7 - k, 18),
          ];
      expect(activityFromSessions([], now), Activity.sedentaire);
      expect(activityFromSessions(perWeek(2), now), Activity.leger);
      expect(activityFromSessions(perWeek(3), now), Activity.modere);
      expect(activityFromSessions(perWeek(5), now), Activity.actif);
      expect(activityFromSessions(perWeek(7), now), Activity.tresActif);
      // Séances anciennes ignorées, plusieurs séries le même jour = 1 jour.
      expect(
          activityFromSessions([
            for (var k = 0; k < 20; k++) DateTime(2026, 10, 1 + k),
            DateTime(2026, 12, 2, 9),
            DateTime(2026, 12, 2, 10),
          ], now),
          Activity.sedentaire);
    });

    test('lecture du sexe et de l\'activité', () {
      expect(sexFrom('H'), Sex.homme);
      expect(sexFrom('F'), Sex.femme);
      expect(sexFrom(null), isNull);
      expect(activityFrom('modere'), Activity.modere);
      expect(activityFrom('x'), isNull);
    });
  });

  group('onglet Corps', () {
    setUpAll(() => initializeDateFormatting('fr_FR'));
    setUp(() => SharedPreferences.setMockInitialValues({}));

    final now = DateTime(2026, 12, 3);

    Future<List<Map<String, dynamic>>> pump(WidgetTester t,
        Map<String, dynamic> settings, List<WeightPoint> log) async {
      final saved = <Map<String, dynamic>>[];
      t.view.physicalSize = const Size(360, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: BodyStatsTab(
            userId: 'u',
            sessionDays: [
              for (var k = 0; k < 28; k += 2) DateTime(2026, 12, 3 - k)
            ],
            initialSettings: settings,
            initialLog: log,
            now: now,
            save: (d) async => saved.add(d),
          ),
        ),
      ));
      await t.pumpAndSettle();
      return saved;
    }

    testWidgets('profil incomplet : invitation puis calculs', (t) async {
      final saved = await pump(t, {
        'weight': 80
      }, [
        WeightPoint(DateTime(2026, 11, 1), 82),
      ]);
      expect(find.text('Complète ton profil'), findsOneWidget);
      expect(find.textContaining('La courbe apparaîtra'), findsOneWidget);

      await t.tap(find.text('Complète ton profil'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('body-height')), '180');
      await t.enterText(find.byKey(const ValueKey('body-year')), '1996');
      await t.tap(find.text('Homme'));
      await t.tap(find.byKey(const ValueKey('body-profile-ok')));
      await t.pumpAndSettle();

      expect(saved.single, {'height_cm': 180, 'birth_year': 1996, 'sex': 'H'});
      expect(find.text('24,7'), findsOneWidget); // IMC
      expect(find.text('20,3 %'), findsOneWidget); // masse grasse
      // 14 jours sur 4 semaines = 3,5/sem. → modéré : 1780 × 1,55 = 2759.
      expect(find.textContaining(RegExp(r'^2\D?759$')), findsOneWidget);
      expect(find.text('Auto (Modéré)'), findsOneWidget);
      expect(find.text('73 kg'), findsOneWidget); // poids conseillé
      expect(find.textContaining('60 – 81 kg'), findsOneWidget);
      expect(find.textContaining('profils très musclés'), findsOneWidget);
    });

    testWidgets('courbe et nouvelle pesée', (t) async {
      final saved = await pump(t, {
        'weight': 80,
        'height_cm': 180,
        'birth_year': 1996,
        'sex': 'H',
      }, [
        WeightPoint(DateTime(2026, 11, 1), 82),
        WeightPoint(DateTime(2026, 11, 20), 80),
      ]);
      expect(
          find.textContaining('−2 kg depuis le 1 nov. 2026'), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('body-new-weight')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('body-weight')), '79,5');
      await t.tap(find.byKey(const ValueKey('body-weight-ok')));
      await t.pumpAndSettle();
      expect(saved.single, {'weight': 79.5});
      expect(find.textContaining('−2,5 kg depuis'), findsOneWidget);
    });

    testWidgets('activité choisie à la main', (t) async {
      final saved = await pump(t, {
        'weight': 80,
        'height_cm': 180,
        'birth_year': 1996,
        'sex': 'H',
      }, const []);
      await t.tap(find.byKey(const ValueKey('body-activity')));
      await t.pumpAndSettle();
      await t.tap(find.text('Très actif').last);
      await t.pumpAndSettle();
      expect(saved.single, {'activity_level': 'tresActif'});
    });
  });
}
