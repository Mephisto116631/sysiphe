import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sysiphe/models/perf.dart';
import 'package:sysiphe/models/rest_advice.dart';
import 'package:sysiphe/screens/settings/admin_rest_page.dart';
import 'package:sysiphe/services/rest_timer.dart';
import 'package:sysiphe/widgets/rest_bar.dart';

Perf s(DateTime d, int serie, double reps, {int? repos}) => Perf(
    userId: 'u',
    date: d,
    exercice: 'Traction',
    serie: serie,
    performance: reps,
    unite: 'Reps',
    reposS: repos);

void main() {
  final day = DateTime(2026, 12, 1);
  final record = [s(day, 1, 20)]; // record : 20 reps

  group('table de départ', () {
    test('palier selon l\'intensité', () {
      RestAdvice a(double reps) =>
          adviseRest(s(DateTime(2026, 12, 3), 1, reps), record);
      expect(a(19).seconds, 180); // 95 %
      expect(a(16).seconds, 120); // 80 %
      expect(a(13).seconds, 90); // 65 %
      expect(a(8).seconds, 60); // 40 %
      expect(a(16).fromData, isFalse);
      expect(a(16).reason, 'série à 80 % de ton record (table)');
    });

    test('série coupée : au moins 90 % ; exercice nouveau : 75 %', () {
      final cut = adviseRest(s(day, 2, 8), record, cut: true);
      expect(cut.intensity, 0.90);
      expect(cut.seconds, 180);
      final fresh = adviseRest(
          Perf(userId: 'u', date: day, exercice: 'Dips', performance: 10,
              unite: 'Reps'),
          record);
      expect(fresh.intensity, 0.75);
      expect(fresh.seconds, 120);
    });
  });

  group('tes données', () {
    // 12 séances : S1 = 18 reps (90 %), S2 après 60 s ou 120 s de repos.
    List<Perf> history() => [
          ...record,
          for (var i = 0; i < 12; i++) ...[
            s(DateTime(2026, 11, i + 1), 1, 18),
            i.isEven
                // après 1 min : 15 reps (83 % gardés)
                ? s(DateTime(2026, 11, i + 1), 2, 15, repos: 60)
                // après 2 min : 17 reps (94 % gardés)
                : s(DateTime(2026, 11, i + 1), 2, 17, repos: 120),
          ],
        ];

    test('le plus court repos qui garde ≥ 90 %', () {
      final a = adviseRest(s(day, 1, 18), history());
      expect(a.fromData, isTrue);
      expect(a.seconds, 120);
    });

    test('part à garder plus basse : repos plus court', () {
      final a = adviseRest(s(day, 1, 18), history(),
          cfg: const RestAdviceConfig(retention: 0.80));
      expect(a.seconds, 60);
    });

    test('pas assez de paires : la table', () {
      final a = adviseRest(s(day, 1, 18), history().take(9));
      expect(a.fromData, isFalse);
      expect(a.seconds, 180);
    });

    test('limites min / max', () {
      final a = adviseRest(s(day, 1, 19), record,
          cfg: const RestAdviceConfig(maxS: 150));
      expect(a.seconds, 150);
    });
  });

  test('réglages : aller-retour et lecture tolérante', () {
    const c = RestAdviceConfig(
        table: [(0.85, 200), (0.7, 100), (0.5, 70), (0.0, 50)],
        retention: 0.95,
        minS: 30,
        maxS: 400,
        minPairs: 6,
        minPerBucket: 2);
    final b = RestAdviceConfig.fromJson(c.toJson());
    expect(b.table, c.table);
    expect(b.retention, 0.95);
    expect((b.minS, b.maxS, b.minPairs, b.minPerBucket), (30, 400, 6, 2));
    expect(RestAdviceConfig.fromJson('n\'importe').table,
        const RestAdviceConfig().table);
  });

  group('écrans', () {
    test('minuteur de repos en Auto : durée conseillée et raison', () {
      SharedPreferences.setMockInitialValues({});
      final now = DateTime(2026, 12, 3, 10);
      final r = RestTimer(now: () => now);
      r.setSeconds(RestTimer.auto);
      r.start(advised: 150, why: 'série à 92 % de ton record (table)');
      expect(r.left.value, const Duration(seconds: 150));
      expect(r.reason.value, contains('92 %'));
      r.stop();
      expect(r.reason.value, isNull);
      r.markCut();
      expect(r.takeCutHint(), isTrue);
      expect(r.takeCutHint(), isFalse);
      r.dispose();
    });

    testWidgets('bandeau : puce Auto, raison sous le décompte', (t) async {
      final left = ValueNotifier<Duration?>(null);
      final why = ValueNotifier<String?>(null);
      int? picked;
      Widget bar(int secs) => MaterialApp(
            home: Scaffold(
              body: RestBar(
                seconds: secs,
                onConfig: (v) => picked = v,
                left: left,
                reason: why,
                onSkip: () {},
                onAdjust: (_) {},
              ),
            ),
          );
      await t.pumpWidget(bar(90));
      await t.tap(find.byKey(const ValueKey('rest-auto')));
      expect(picked, -1);
      await t.pumpWidget(bar(-1));
      left.value = const Duration(seconds: 150);
      why.value = 'série à 92 % de ton record (tes données)';
      await t.pump();
      expect(find.text('Repos auto : série à 92 % de ton record (tes données)'),
          findsOneWidget);
    });

    testWidgets('admin : réglages enregistrés pour tous, seuils vérifiés',
        (t) async {
      RestAdviceConfig? saved;
      t.view.physicalSize = const Size(360, 1400); // toute la page visible
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          home: AdminRestPage(
              load: () async => const RestAdviceConfig(),
              save: (c) async => saved = c)));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('rest-sec-0')), '240');
      await t.enterText(find.byKey(const ValueKey('rest-retention')), '85');
      await t.tap(find.byKey(const ValueKey('rest-admin-save')));
      await t.pumpAndSettle();
      expect(saved!.table.first, (0.90, 240));
      expect(saved!.retention, 0.85);
      expect(find.text('Enregistré pour tous les profils ✓'), findsOneWidget);

      saved = null;
      await t.enterText(find.byKey(const ValueKey('rest-pct-1')), '95');
      await t.tap(find.byKey(const ValueKey('rest-admin-save')));
      await t.pump();
      expect(saved, isNull); // 90 > 95 > 60 : refusé
    });
  });
}
