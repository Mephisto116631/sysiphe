import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sysiphe/models/interval_plan.dart';
import 'package:sysiphe/models/perf.dart';
import 'package:sysiphe/screens/minuteur_screen.dart';
import 'package:sysiphe/theme.dart';

final history = [
  Perf(
      id: 1,
      userId: 'u',
      date: DateTime(2026, 12, 10),
      exercice: 'Gainage',
      unite: 'Sec',
      categorie: 'Gainage',
      performance: 40),
];

void main() {
  group('réglages', () {
    test('encodage aller-retour, illisible = null', () {
      const c = IntervalConfig(prep: 10, work: 20, rest: 10, cycles: 8);
      expect(IntervalConfig.decode(c.encode()), c);
      expect(IntervalConfig.decode('1,2,3'), isNull);
      expect(IntervalConfig.decode(null), isNull);
    });

    test('résumé lisible', () {
      expect(const IntervalConfig(prep: 10, work: 20, rest: 10).summary,
          '20 s · repos 10 s · prép. 10 s');
      expect(const IntervalConfig(prep: 0, work: 0, rest: 60).summary,
          'Libre · repos 1:00');
      expect(const IntervalConfig(prep: 0, work: 90, rest: 0).summary,
          '1:30 · sans repos');
    });
  });

  testWidgets('feuille « Série supplémentaire » : nombre et préréglage',
      (t) async {
    IntervalConfig? got;
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (ctx) => TextButton(
          onPressed: () async => got = await showModalBottomSheet(
              context: ctx,
              isScrollControlled: true,
              builder: (_) => const ExtraSetSheet(
                  current: IntervalConfig(prep: 5, work: 30, rest: 30),
                  exercise: 'Gainage')),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    expect(find.text('Série supplémentaire · Gainage'), findsOneWidget);
    expect(find.text('30 s · repos 30 s · prép. 5 s'), findsOneWidget);
    await t.tap(find.byIcon(Icons.add)); // 2 séries
    await t.pump();
    await t.tap(find.byKey(const ValueKey('extra-Tabata 20/10')));
    await t.pumpAndSettle();
    expect(got, const IntervalConfig(prep: 10, work: 20, rest: 10, cycles: 2));
  });

  group('écran', () {
    Future<List<Perf>> run(WidgetTester t,
        {Map<String, Object> prefs = const {}}) async {
      SharedPreferences.setMockInitialValues(prefs);
      t.view.physicalSize = const Size(360 * 3, 900 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final saved = <Perf>[];
      await t.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: MinuteurScreen(
            userId: 'u',
            exercise: 'gainage',
            loadHistory: () async => history,
            firstSerie: (_) async => 6,
            save: (p) async {
              saved.addAll(p);
              return true;
            },
          )));
      await t.pumpAndSettle();
      return saved;
    }

    testWidgets('ouvert depuis la carte : réglages de cet exercice', (t) async {
      await run(t, prefs: {
        'minuteur_config': '5,30,30,4',
        'minuteur_config:gainage': '10,20,10,8',
      });
      expect(find.text('Durée totale : 4:00'), findsOneWidget); // Tabata
      expect(find.textContaining('« Gainage »'), findsOneWidget);
    });

    testWidgets('série supplémentaire : enregistrée directement à la suite',
        (t) async {
      // Écran allumé : canal natif simulé (le test laisse passer du vrai
      // temps, l'appel sans réponse échouerait).
      const wake =
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';
      t.binding.defaultBinaryMessenger.setMockMessageHandler(
          wake,
          (_) async =>
              const StandardMessageCodec().encodeMessage(<Object?>[null]));
      addTearDown(() =>
          t.binding.defaultBinaryMessenger.setMockMessageHandler(wake, null));
      final saved = await run(t);
      await t.tap(find.byKey(const ValueKey('minuteur-extra')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('extra-Mes réglages')));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('gainage · Cycle 0/1'), findsOneWidget);
      await t.tap(find.text('Passer')); // préparation
      await t.pump(const Duration(milliseconds: 200));
      // Une vraie seconde d'effort (le minuteur suit l'horloge).
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
      await t.tap(find.text('Passer')); // fin de la série
      await t.pump(const Duration(milliseconds: 200));
      await t.pump(const Duration(seconds: 1)); // vibrations de fin
      await t.pumpAndSettle();
      expect(find.text('Enregistrer la séance ?'), findsNothing); // direct
      expect(saved, hasLength(1));
      expect(saved.single.exercice, 'Gainage'); // nom exact
      expect(saved.single.serie, 6); // à la suite
      expect(saved.single.categorie, 'Gainage');
      expect(saved.single.performance, greaterThanOrEqualTo(1));
      expect(find.textContaining('« Gainage » enregistré ✓ (série 6)'),
          findsOneWidget);
      // Les réglages de l'écran n'ont pas changé (4 cycles).
      await t.pump(const Duration(seconds: 6)); // message refermé
      await t.pumpAndSettle();
      await t.tap(find.text('Terminer'));
      await t.pumpAndSettle();
      expect(find.text('Durée totale : 3:35'), findsOneWidget);
    });
  });
}
