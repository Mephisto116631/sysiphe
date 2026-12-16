import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sysiphe/models/effort_settings.dart';
import 'package:sysiphe/models/interval_plan.dart';
import 'package:sysiphe/models/interval_save.dart';
import 'package:sysiphe/models/perf.dart';
import 'package:sysiphe/screens/minuteur_screen.dart';
import 'package:sysiphe/theme.dart';

Perf p(int id, String ex, String day,
        {String unite = 'Sec',
        String categorie = 'Force Iso',
        String variante = 'Full',
        String forme = 'Normal'}) =>
    Perf(
      id: id,
      userId: 'u',
      date: DateTime.parse(day),
      exercice: ex,
      unite: unite,
      categorie: categorie,
      variante: variante,
      forme: forme,
      performance: 20,
    );

final history = [
  p(1, 'Planche', '2026-12-01', variante: 'Full'),
  p(5, 'Planche', '2026-12-10', variante: 'Straddle', forme: 'Normal'),
  p(3, 'Gainage', '2026-12-12', categorie: 'Gainage'),
  p(4, 'Pompes', '2026-12-14', unite: 'Reps', categorie: 'Musculation'),
];

IntervalLog log3() {
  const c = IntervalConfig(prep: 0, work: 0, rest: 60, cycles: 3);
  final plan = IntervalPlan(c);
  final log = IntervalLog(c);
  // effort 25, repos 60, effort 18, repos 70, effort 12
  const seconds = [25, 60, 18, 70, 12];
  for (var i = 0; i < seconds.length; i++) {
    log.phaseEnded(plan.phases[i], seconds[i]);
  }
  return log;
}

void main() {
  group('exercice reconnu', () {
    test('nom sans tenir compte des majuscules ni des espaces', () {
      final k = findExercise(history, '  planche ')!;
      expect(k.name, 'Planche');
      expect(k.last.id, 5); // la plus récente
      expect(k.countsSeconds, isTrue);
      expect(findExercise(history, 'Planche lestée'), isNull);
      expect(findExercise(history, ''), isNull);
    });

    test('exercice en Reps : pas compatible avec le minuteur', () {
      expect(findExercise(history, 'pompes')!.countsSeconds, isFalse);
    });

    test('suggestions : exercices en secondes, les plus récents d\'abord', () {
      expect(secondsExercises(history), ['Gainage', 'Planche']);
    });
  });

  group('plan libre', () {
    test('exercice sans durée, se termine avec « Fini »', () {
      final plan =
          IntervalPlan(const IntervalConfig(prep: 5, work: 0, rest: 60, cycles: 2));
      expect(plan.open, isTrue);
      expect(plan.phases.map((ph) => ph.open), [false, true, false, true]);
      expect(plan.phases[1].body, 'libre');
      // Au bout d'une heure, toujours dans le 1er exercice.
      expect(plan.at(const Duration(hours: 1)).index, 1);
      expect(intervalExerciseName(plan.config), 'Séries libres');
    });

    test('journal : temps réel de chaque série libre', () {
      expect(log3().rounds, const [
        IntervalRound(25, null, 60),
        IntervalRound(18, 60, 60),
        IntervalRound(12, 70, 60),
      ]);
    });
  });

  group('séries enregistrées', () {
    test('planche : nom exact, catégorie, options et effort', () {
      final perfs = intervalPerfs(
        log: log3(),
        name: 'planche',
        userId: 'u',
        day: DateTime(2026, 12, 16, 18),
        firstSerie: 3,
        known: findExercise(history, 'planche'),
        effort: const EffortSettings(weight: 70),
      );
      expect(perfs.map((x) => x.exercice).toSet(), {'Planche'});
      expect(perfs.map((x) => x.serie), [3, 4, 5]);
      expect(perfs.map((x) => x.performance), [25, 18, 12]);
      expect(perfs.first.categorie, 'Force Iso');
      expect(perfs.first.variante, 'Straddle');
      expect(perfs.first.unite, 'Sec');
      expect(perfs.first.date, DateTime(2026, 12, 16));
      expect(
          perfs.first.effortPondere,
          const EffortSettings(weight: 70).planche(
              variante: 'Straddle',
              forme: 'Normal',
              elastique: 'Aucun',
              tension: 'N/A',
              temps: 25));
      expect(perfs.first.effortPondere, greaterThan(0));
    });

    test('nom inconnu : Cardio, sans effort', () {
      final perfs = intervalPerfs(
          log: log3(),
          name: ' Corde à sauter ',
          userId: 'u',
          day: DateTime(2026, 12, 16),
          firstSerie: 1);
      expect(perfs.first.exercice, 'Corde à sauter');
      expect(perfs.first.categorie, 'Cardio');
      expect(perfs.first.effortPondere, isNull);
      expect(perfs[1].reposS, 60);
      expect(perfs[1].reposPrevuS, 60);
    });
  });

  group('écran', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<void> pump(WidgetTester t) async {
      t.view.physicalSize = const Size(360 * 3, 900 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: MinuteurScreen(
              userId: 'u', loadHistory: () async => history)));
      await t.pumpAndSettle();
    }

    testWidgets('minuteur libre : le temps monte, « Fini » passe au repos',
        (t) async {
      await pump(t);
      await t.tap(find.text('Libre, repos 1:00 ×5'));
      await t.pumpAndSettle();
      expect(find.text('Libre'), findsOneWidget);
      expect(find.text('Durée totale : libre'), findsOneWidget);

      await t.tap(find.text('Démarrer'));
      await t.pump(const Duration(milliseconds: 200));
      await t.tap(find.text('Passer')); // préparation
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('EXERCICE'), findsOneWidget);
      expect(find.text('0:00'), findsOneWidget); // compte à partir de 0
      expect(find.text('Fini'), findsOneWidget);
      expect(find.text('Appuie sur « Fini » à la fin de la série'),
          findsOneWidget);

      await t.tap(find.text('Fini'));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('REPOS'), findsOneWidget);
      expect(find.text('Passer'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('minuteur-stop')));
      await t.pumpAndSettle();
      await t.tap(find.text('Arrêter'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

    testWidgets('nom du minuteur : suggestion et exercice reconnu', (t) async {
      await pump(t);
      await t.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('minuteur-exercice')),
              matching: find.byType(TextField)),
          'plan');
      await t.pumpAndSettle();
      await t.tap(find.text('Planche'));
      await t.pumpAndSettle();
      expect(find.textContaining('s\'ajoutent à tes séries de « Planche »'),
          findsOneWidget);
      await t.tap(find.text('Démarrer'));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('Planche · Cycle 0/4'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('minuteur-stop')));
      await t.pumpAndSettle();
      await t.tap(find.text('Arrêter'));
      await t.pumpAndSettle();
    });
  });

  testWidgets('enregistrement : exercice en Reps refusé, connu signalé',
      (t) async {
    String? got = 'pas fermé';
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => TextButton(
          onPressed: () async => got = await showDialog<String>(
              context: ctx,
              builder: (_) => IntervalSaveDialog(
                  log: log3(), initialName: 'Pompes', history: history)),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    expect(find.textContaining('se compte en Reps'), findsOneWidget);
    FilledButton save() =>
        t.widget<FilledButton>(find.byKey(const ValueKey('interval-save')));
    expect(save().onPressed, isNull);

    await t.enterText(find.byKey(const ValueKey('interval-name')), 'gainage');
    await t.pumpAndSettle();
    expect(find.textContaining('« Gainage » (Gainage)'), findsOneWidget);
    expect(save().onPressed, isNotNull);
    await t.tap(find.byKey(const ValueKey('interval-save')));
    await t.pumpAndSettle();
    expect(got, 'gainage'); // le nom exact est repris à l'enregistrement
  });
}
