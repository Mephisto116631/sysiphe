import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sysiphe/models/perf.dart';
import 'package:sysiphe/screens/stats_screen.dart';
import 'package:sysiphe/theme.dart';
import 'package:sysiphe/widgets/stats/multi_line_chart.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  // Trois semaines récentes : planche (deux variantes), tractions, pompes.
  final now = DateTime.now();
  DateTime day(int ago) => DateTime(now.year, now.month, now.day - ago);
  final perfs = [
    for (final ago in [20, 15, 10, 5, 1]) ...[
      Perf(
          userId: 'u',
          date: day(ago),
          exercice: 'Planche',
          variante: 'Tuck',
          performance: 30.0 + ago,
          unite: 'Sec',
          categorie: 'Force isométrique',
          effortPondere: 40 + ago),
      Perf(
          userId: 'u',
          date: day(ago),
          exercice: 'Planche',
          variante: 'Straddle',
          performance: 10,
          unite: 'Sec',
          categorie: 'Force Iso',
          effortPondere: 80 - ago),
      Perf(
          userId: 'u',
          date: day(ago),
          exercice: 'Tractions lestées',
          performance: 8,
          charge: 10.0 + ago,
          unite: 'Reps'),
      Perf(
          userId: 'u',
          date: day(ago),
          exercice: 'Pompes',
          performance: 20.0 + ago,
          unite: 'Reps'),
    ],
  ];

  /// Ouvre les Stats et va sur l'onglet Détail (le Résumé est l'accueil).
  Future<void> pump(WidgetTester t,
      {Map<String, Object> prefs = const {}, bool detail = true}) async {
    SharedPreferences.setMockInitialValues(prefs);
    t.view.physicalSize = const Size(360 * 3, 780 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: StatsScreen(userId: 'u', initialPerfs: perfs),
    ));
    await t.pumpAndSettle();
    if (detail) {
      await t.tap(find.text('Détail'));
      await t.pumpAndSettle();
    }
  }

  testWidgets('Exercice : planche par défaut, courbe par variante', (t) async {
    await pump(t);
    expect(find.text('Effort pondéré'), findsOneWidget);
    expect(find.byType(MultiLineChart), findsOneWidget);
    await t.ensureVisible(find.text('Par variante'));
    await t.tap(find.text('Par variante'));
    await t.pumpAndSettle();
    expect(find.text('Effort pondéré par variante'), findsOneWidget);
    // Légende : la variante la plus dure d'abord, chacune masquable.
    expect(find.text('Straddle'), findsOneWidget);
    expect(find.text('Tuck'), findsOneWidget);
    await t.ensureVisible(find.text('Tuck'));
    await t.tap(find.text('Tuck'));
    await t.pumpAndSettle();
    final chart = t.widget<MultiLineChart>(find.byType(MultiLineChart));
    expect(chart.series.map((s) => s.name), ['Straddle']);
    expect(
        (await SharedPreferences.getInstance()).getBool('stats_par_variante'),
        true);
    expect(t.takeException(), isNull);
  });

  testWidgets('Exercice : volume par défaut, ou meilleure série', (t) async {
    await pump(t, prefs: {'stats_exercice_u': 'Pompes'});
    expect(find.text('Volume'), findsWidgets);
    await t.ensureVisible(find.text('Meilleure série'));
    await t.tap(find.text('Meilleure série'));
    await t.pumpAndSettle();
    expect(find.text('Meilleure valeur'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('stats_metric'),
        'best');
    expect(t.takeException(), isNull);
  });

  testWidgets('Planche : effort, temps ou volume (secondes du jour)',
      (t) async {
    await pump(t);
    await t.ensureVisible(find.text('Volume'));
    await t.tap(find.text('Volume'));
    await t.pumpAndSettle();
    // Jour le plus récent : 31 s (Tuck) + 10 s (Straddle) = 41 s.
    final chart = t.widget<MultiLineChart>(find.byType(MultiLineChart));
    expect(chart.series.single.points.last.value, 41);
    expect(
        (await SharedPreferences.getInstance())
            .getString('stats_metric_planche'),
        'volume');
    expect(t.takeException(), isNull);
  });

  testWidgets('Lestés : tonnage par défaut, volume en reps, sans débordement',
      (t) async {
    await pump(t, prefs: {'stats_exercice_u': 'Tractions lestées'});
    expect(find.text('Tonnage (kg)'), findsOneWidget);
    expect(find.text('Meilleure série'), findsOneWidget);
    await t.ensureVisible(find.text('Volume'));
    await t.tap(find.text('Volume'));
    await t.pumpAndSettle();
    final chart = t.widget<MultiLineChart>(find.byType(MultiLineChart));
    expect(chart.series.single.points.last.value, 8); // 8 reps ce jour-là
    expect(t.takeException(), isNull);
  });

  testWidgets('ancien réglage « meilleure série » repris', (t) async {
    await pump(t,
        prefs: {'stats_exercice_u': 'Pompes', 'stats_best_set': true});
    expect(find.text('Meilleure valeur'), findsOneWidget);
  });

  testWidgets('Résumé : progression par exercice, ouvre la courbe', (t) async {
    await pump(t, prefs: {'stats_period': 'd30'});
    expect(find.text('Comparer'), findsNothing);
    expect(find.text('Catégories'), findsNothing);
    await t.tap(find.text('Résumé'));
    await t.pumpAndSettle();
    expect(find.text('Progression par exercice'), findsOneWidget);
    expect(find.text('Séances'), findsOneWidget);
    final row = find.byKey(const ValueKey('bilan-Pompes'));
    expect(row, findsOneWidget);
    await t.tap(row);
    await t.pumpAndSettle();
    // Onglet Détail, sur les pompes.
    expect(find.text('Meilleure série'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('stats_exercice_u'),
        'Pompes');
    expect(t.takeException(), isNull);
  });

  testWidgets('Poids : onglet présent', (t) async {
    await pump(t);
    final tab = find.text('Poids');
    await t.ensureVisible(tab);
    await t.pumpAndSettle();
    expect(tab, findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('préfiltre catégorie, puis niveau groupe musculaire', (t) async {
    await pump(t);
    expect(find.text('Effort pondéré'), findsOneWidget); // planche par défaut
    // Catégorie Musculation : la planche n'est plus affichée.
    await t.tap(find.byKey(const ValueKey('stats-cat-Musculation')));
    await t.pumpAndSettle();
    expect(find.text('Effort pondéré'), findsNothing);
    expect(find.byKey(const ValueKey('stats-pick-exercise')), findsOneWidget);
    // Par groupe : plus de choix d'exercice, on reste au niveau du groupe.
    await t.tap(find.text('Par groupe'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-pick-exercise')), findsNothing);
    // Pectoraux : les pompes seules (5 séries, 151 reps).
    final pec = find.byKey(const ValueKey('stats-muscle-pectoraux'));
    await t.ensureVisible(pec);
    await t.tap(pec);
    await t.pumpAndSettle();
    expect(find.text('Pectoraux'), findsWidgets);
    expect(find.textContaining('151'), findsWidgets);
    expect(find.text('5 séries sur la période'), findsOneWidget);
    // Dorsaux : les tractions lestées (5 séries de 8 reps = 40).
    final dos = find.byKey(const ValueKey('stats-muscle-dorsaux'));
    await t.ensureVisible(dos);
    await t.tap(dos);
    await t.pumpAndSettle();
    expect(find.textContaining('40'), findsWidgets);
    expect(find.textContaining('151'), findsNothing);
    // Retour au mode exercice : la recherche d'exercice revient.
    await t.tap(find.text('Par exercice'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-pick-exercise')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Résumé : groupes et records, un groupe ouvre le détail',
      (t) async {
    await pump(t, detail: false);
    // La liste est paresseuse : on défile jusqu'à chaque section.
    Future<void> scrollTo(Finder f) => t.scrollUntilVisible(f, 300,
        scrollable: find
            .descendant(
                of: find.byType(ListView).first,
                matching: find.byType(Scrollable))
            .first);
    await scrollTo(find.text('Groupes musculaires'));
    expect(find.text('Groupes musculaires'), findsOneWidget);
    final row = find.byKey(const ValueKey('resume-group-pectoraux'));
    await scrollTo(row);
    await scrollTo(find.text('Records récents'));
    expect(find.text('Records récents'), findsOneWidget);
    await scrollTo(row);
    await t.tap(row);
    await t.pumpAndSettle();
    // Détail, niveau groupe : pas de choix d'exercice.
    expect(find.byKey(const ValueKey('stats-pick-exercise')), findsNothing);
    expect(find.textContaining('séries sur la période'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Détail : recherche d\'exercice', (t) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey('stats-pick-exercise')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('stats-search')), 'pomp');
    await t.pumpAndSettle();
    expect(find.text('Tractions lestées'), findsNothing);
    await t.tap(find.text('Pompes'));
    await t.pumpAndSettle();
    expect(find.text('Meilleure série'), findsOneWidget); // pompes, en reps
    expect((await SharedPreferences.getInstance()).getString('stats_exercice_u'),
        'Pompes');
    expect(t.takeException(), isNull);
  });
}
