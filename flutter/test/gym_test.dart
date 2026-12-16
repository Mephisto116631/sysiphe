import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sysiphe/models/perf.dart';
import 'package:sysiphe/models/rest_advice.dart';
import 'package:sysiphe/models/session.dart';
import 'package:sysiphe/models/stats.dart';
import 'package:sysiphe/theme.dart';
import 'package:sysiphe/widgets/exercise_card.dart';
import 'package:sysiphe/widgets/saisie/dialogs.dart';
import 'package:sysiphe/widgets/saisie/new_exercice_dialog.dart';

/// Exercice de salle (unité « Kg ») : reps dans `performance`, charge
/// soulevée dans `charge`.
Perf g(DateTime d, double reps, double kg,
        {int serie = 1, String ex = 'Squat', int? id}) =>
    Perf(
        id: id,
        userId: 'u',
        date: d,
        exercice: ex,
        serie: serie,
        performance: reps,
        charge: kg,
        unite: 'Kg',
        categorie: 'Musculation');

void main() {
  final j1 = DateTime(2026, 12, 1), j2 = DateTime(2026, 12, 3);

  group('modèle', () {
    test('affichage : reps × kg', () {
      expect(g(j1, 8, 60).displayValue, '8 × 60 kg');
      expect(g(j1, 5, 62.5).displayValue, '5 × 62.5 kg');
      expect(g(j1, 10, 0).displayValue, '10 reps');
      // Les autres unités ne changent pas.
      final lest = Perf(
          userId: 'u',
          date: j1,
          exercice: 'Traction',
          performance: 6,
          charge: 10,
          unite: 'Reps');
      expect(lest.displayValue, '6 Reps · +10 kg');
      expect(lest.isGym, isFalse);
    });

    test('tonnage et valeur de record', () {
      final p = g(j1, 8, 60);
      expect(p.isGym, isTrue);
      expect(p.tonnage, 480);
      expect(p.recordValue, 60); // la charge, pas les reps
      expect(setVolume(p), 480);
    });

    test('record : la charge la plus lourde, puis le plus de reps', () {
      expect(isBetterRecord(g(j1, 3, 80), g(j1, 10, 60)), isTrue);
      expect(isBetterRecord(g(j1, 10, 60), g(j1, 3, 80)), isFalse);
      expect(isBetterRecord(g(j1, 6, 80), g(j1, 5, 80)), isTrue);
    });

    test('résumé de séance', () {
      final t = ExerciseTemplate(
          'Squat', 'Kg', [g(j1, 8, 60), g(j1, 8, 60, serie: 2)]);
      expect(t.summary, '2 × 8 × 60 kg');
    });
  });

  group('stats', () {
    final perfs = [
      g(j1, 10, 50),
      g(j1, 8, 60, serie: 2),
      g(j2, 5, 70),
    ];

    test('courbe par défaut : tonnage', () {
      expect(metricFor(perfs), StatMetric.tonnage);
      expect(metricFor(perfs, best: true), StatMetric.best);
    });

    test('tonnage, reps et charge max par jour', () {
      expect(dailySeries(perfs, StatMetric.tonnage).map((e) => e.value),
          [980, 350]);
      expect(dailySeries(perfs, StatMetric.volume).map((e) => e.value),
          [18, 5]);
      expect(
          dailySeries(perfs, StatMetric.best).map((e) => e.value), [60, 70]);
    });

    test('records : meilleure séance en tonnage, charge max', () {
      final r = volumeRecords(perfs).single;
      expect(r.tonnage, isTrue);
      expect(r.gym, isTrue);
      expect(r.volume, 980);
      expect(r.bestSerie, 70);
    });

    test('Saisie : record en kg, moyenne en tonnage', () {
      final i = insightFor(perfs, DateTime(2026, 12, 5))!;
      expect(i.prSerie, 70);
      expect(i.avgVolume, (980 + 350) / 2);
      expect(i.recent.first, [350]); // séance la plus récente d'abord
    });

    test('reps de la semaine : la salle compte', () {
      final w = weekVolume([g(DateTime(2026, 12, 15), 8, 60)],
          DateTime(2026, 12, 16));
      expect(w.current, 8);
    });

    test('calendrier : record battu sur la charge', () {
      final d = dayIntensities([g(j1, 10, 60), g(j2, 3, 70)]);
      expect(d[j2]!.records, ['Squat']);
    });

    test('repos : intensité en reps × kg', () {
      expect(seriesValue(g(j1, 8, 60)), 480);
      // À charge égale, comme les reps : 6/8 de la meilleure série.
      final a = adviseRest(g(j2, 6, 60), [g(j1, 8, 60)]);
      expect(a.intensity, closeTo(0.75, 1e-9));
    });
  });

  group('carte d\'exercice', () {
    Future<List<CardEntry>> pump(WidgetTester t,
        {ExerciseTemplate? last, Map<int, Perf> todaySets = const {}}) async {
      SharedPreferences.setMockInitialValues({});
      final saved = <CardEntry>[];
      t.view.physicalSize = const Size(360 * 3, 900 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ExerciseCard(
              exercice: 'Squat',
              unite: 'Kg',
              kind: CardKind.plain,
              done: todaySets.length,
              last: last,
              helper: null,
              insight: null,
              // Lest désactivé : la charge de la salle reste affichée.
              enableCharges: false,
              variantes: const ['Full'],
              formes: const ['Normal'],
              elastiques: const ['Aucun'],
              tensions: const ['N/A'],
              ecartements: const ['Standard'],
              todaySets: todaySets,
              onSave: (e) async {
                saved.add(e);
                return true;
              },
            ),
          ),
        ),
      ));
      return saved;
    }

    Finder reps() => find.byType(TextField).first;
    Finder kg() => find.byKey(const ValueKey('card-lest'));

    testWidgets('champs Reps et Charge (kg), même sans lest', (t) async {
      await pump(t);
      expect(find.text('Reps'), findsWidgets);
      expect(find.text('Charge (kg)'), findsOneWidget);
    });

    testWidgets('charge obligatoire : pas d\'enregistrement sans elle',
        (t) async {
      final saved = await pump(t);
      await t.enterText(reps(), '8');
      await t.pump(const Duration(seconds: 2)); // pas d'enregistrement auto
      expect(saved, isEmpty);
      await t.tap(find.text('Enregistrer'));
      await t.pumpAndSettle();
      expect(saved, isEmpty);
      expect(find.text('Requis'), findsOneWidget);
    });

    testWidgets('reps + charge : enregistré, la charge reste', (t) async {
      final saved = await pump(t);
      await t.enterText(kg(), '60');
      await t.enterText(reps(), '8');
      await t.pump(const Duration(milliseconds: 1100));
      await t.pumpAndSettle();
      expect(saved.single.value, 8);
      expect(saved.single.lest, 60);
      expect(saved.single.unite, 'Kg');
      expect(t.widget<TextField>(reps()).controller!.text, isEmpty);
      expect(t.widget<TextField>(kg()).controller!.text, '60');
    });

    testWidgets('charge de la dernière fois reprise', (t) async {
      final saved = await pump(t,
          last: ExerciseTemplate('Squat', 'Kg', [g(j1, 8, 62.5)]));
      expect(t.widget<TextField>(kg()).controller!.text, '62.5');
      await t.enterText(reps(), '7');
      await t.tap(find.text('Enregistrer'));
      await t.pumpAndSettle();
      expect(saved.single.lest, 62.5);
    });

    testWidgets('série déjà faite : changer la charge la corrige', (t) async {
      final done = g(j1, 8, 60, id: 5);
      final saved = await pump(t, todaySets: {1: done});
      await t.tap(find.byIcon(Icons.remove));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(reps()).controller!.text, '8');
      expect(t.widget<TextField>(kg()).controller!.text, '60');
      await t.enterText(kg(), '65');
      await t.tap(find.text('Corriger S1'));
      await t.pumpAndSettle();
      expect(saved.single.existingId, 5);
      expect(saved.single.lest, 65);
      expect(saved.single.value, 8);
    });
  });

  group('correction d\'une série', () {
    Future<PerfEdit?> open(
        WidgetTester t, Perf p, Future<void> Function() act) async {
      PerfEdit? got;
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            onPressed: () async => got = await askPerfEdit(ctx, p),
            child: const Text('ouvrir'),
          ),
        ),
      ));
      await t.tap(find.text('ouvrir'));
      await t.pumpAndSettle();
      await act();
      await t.tap(find.byKey(const ValueKey('edit-ok')));
      await t.pumpAndSettle();
      return got;
    }

    testWidgets('salle : reps et charge modifiables', (t) async {
      final p = g(j1, 8, 60, id: 4);
      final e = await open(t, p, () async {
        expect(find.text('Répétitions'), findsOneWidget);
        expect(find.text('Charge (kg)'), findsOneWidget);
        await t.enterText(find.byKey(const ValueKey('edit-charge')), '62,5');
      });
      expect(e!.value, 8);
      expect(e.charge, 62.5);
      expect(e.changes(p), isTrue);
    });

    testWidgets('salle : charge vide refusée', (t) async {
      final e = await open(t, g(j1, 8, 60, id: 4), () async {
        await t.enterText(find.byKey(const ValueKey('edit-charge')), '');
      });
      expect(e, isNull);
      expect(find.byKey(const ValueKey('edit-charge')), findsOneWidget);
    });

    testWidgets('reps sans lest : pas de champ poids', (t) async {
      final p = Perf(
          id: 2,
          userId: 'u',
          date: j1,
          exercice: 'Pompe',
          performance: 20,
          unite: 'Reps');
      final e = await open(t, p, () async {
        expect(find.byKey(const ValueKey('edit-charge')), findsNothing);
      });
      expect(e!.charge, isNull);
      expect(e.changes(p), isFalse);
    });
  });

  testWidgets('nouvel exercice : unité « Reps × kg »', (t) async {
    (String, String, String)? got;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => TextButton(
          onPressed: () async => got = await showDialog(
              context: ctx,
              builder: (_) =>
                  const NewExerciceDialog(existing: [], categories: {})),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'Développé couché');
    await t.tap(find.text('Reps × kg'));
    await t.pumpAndSettle();
    await t.tap(find.text('Créer'));
    await t.pumpAndSettle();
    expect(got?.$1, 'Développé couché');
    expect(got?.$2, 'Kg');
  });
}
