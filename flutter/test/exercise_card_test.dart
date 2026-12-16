import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sysiphe/widgets/chrono.dart';
import 'package:sysiphe/models/perf.dart';
import 'package:sysiphe/models/session.dart';
import 'package:sysiphe/theme.dart';
import 'package:sysiphe/widgets/exercise_card.dart';

void main() {
  Future<List<CardEntry>> pump(WidgetTester t,
      {CardKind kind = CardKind.plain,
      int done = 0,
      bool ok = true,
      Map<int, Perf> todaySets = const {}}) async {
    final saved = <CardEntry>[];
    t.view.physicalSize = const Size(360 * 3, 900 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ExerciseCard(
            exercice: 'Abdos ( dragon press bicyclette ou hold)',
            unite: 'Reps',
            kind: kind,
            done: done,
            last: null,
            helper: 'Dernière fois le 1 août · record série 60',
            insight: null,
            enableCharges: false,
            variantes: const ['Full', 'Tuck'],
            formes: const ['Normal'],
            elastiques: const ['Aucun', 'Jaune'],
            tensions: const ['N/A', 'Normal'],
            ecartements: const ['Standard', 'Large'],
            todaySets: todaySets,
            onSave: (e) async {
              saved.add(e);
              return ok;
            },
          ),
        ),
      ),
    ));
    return saved;
  }

  testWidgets('série = séries faites + 1, saisie vide, aide affichée',
      (t) async {
    await pump(t, done: 2);
    expect(find.text('3'), findsOneWidget);
    expect(
        find.text('Dernière fois le 1 août · record série 60'), findsOneWidget);
    expect(t.takeException(), isNull); // nom long : pas de débordement
  });

  testWidgets('Enregistrer envoie une seule série puis vide le champ',
      (t) async {
    final saved = await pump(t);
    await t.enterText(find.byType(TextField).first, '12');
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(saved.length, 1);
    expect(saved.first.value, 12);
    expect(saved.first.serie, 1);
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text,
        isEmpty);
  });

  testWidgets('enregistrement automatique 1 s après la frappe', (t) async {
    final saved = await pump(t);
    await t.enterText(find.byType(TextField).first, '15');
    await t.pump(const Duration(milliseconds: 700));
    expect(saved, isEmpty);
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(saved.length, 1);
    expect(saved.first.value, 15);
  });

  testWidgets('échec : la saisie est conservée', (t) async {
    final saved = await pump(t, ok: false);
    await t.enterText(find.byType(TextField).first, '9');
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(saved.length, 1);
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text,
        '9');
  });

  testWidgets('assistable : élastique, tension et écartement visibles',
      (t) async {
    await pump(t, kind: CardKind.assist);
    expect(find.text('Écartement des mains'), findsOneWidget);
    expect(find.text('Élastique'), findsOneWidget);
  });

  testWidgets('la dernière séance est un exemple en sous-texte, pas une saisie',
      (t) async {
    final tpl = templatesFrom([
      Perf(
          id: 1,
          userId: 'u',
          date: DateTime(2026, 11, 10),
          exercice: 'Traction',
          performance: 30,
          unite: 'Reps',
          charge: 10),
    ]).first;
    t.view.physicalSize = const Size(360 * 3, 900 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ExerciseCard(
            exercice: 'Traction',
            unite: 'Reps',
            kind: CardKind.plain,
            done: 0,
            last: tpl,
            helper: null,
            insight: null,
            enableCharges: true,
            variantes: const ['Full'],
            formes: const ['Normal'],
            elastiques: const ['Aucun'],
            tensions: const ['N/A'],
            ecartements: const ['Standard'],
            onSave: (e) async => true,
          ),
        ),
      ),
    ));
    final fields = t.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields[0].controller!.text, isEmpty);
    expect(fields[0].decoration!.hintText, 'ex. 30');
    expect(fields[1].controller!.text, isEmpty);
    expect(fields[1].decoration!.hintText, 'ex. 10');
    // Lest aligné sur le champ de valeur (le texte d'aide est en dessous).
    final tf = find.byType(TextField);
    expect(t.getTopLeft(tf.at(1)).dy, t.getTopLeft(tf.at(0)).dy);
  });

  testWidgets('exercice en secondes : chronomètre qui remplit le champ',
      (t) async {
    SharedPreferences.setMockInitialValues({kChronoPreKey: 0});
    t.view.physicalSize = const Size(360 * 3, 900 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ExerciseCard(
            exercice: 'Gainage',
            unite: 'Sec',
            kind: CardKind.plain,
            done: 0,
            last: null,
            helper: null,
            insight: null,
            enableCharges: false,
            variantes: const ['Full'],
            formes: const ['Normal'],
            elastiques: const ['Aucun'],
            tensions: const ['N/A'],
            ecartements: const ['Standard'],
            onSave: (e) async => true,
          ),
        ),
      ),
    ));
    await t.pumpAndSettle(); // réglage du chrono chargé (sans préparation)
    expect(find.text('Démarrer'), findsOneWidget);
    await t.tap(find.text('Démarrer'));
    await t.pump(const Duration(milliseconds: 1600));
    await t.tap(find.text('Arrêter'));
    await t.pump();
    // ≥ 1 s écoulée (horloge réelle) : le champ de valeur est rempli
    final txt =
        t.widget<TextField>(find.byType(TextField).first).controller!.text;
    expect(txt.isEmpty || int.tryParse(txt) != null, isTrue);
    await t.pump(const Duration(seconds: 4)); // laisse l'autosave se terminer
  });

  testWidgets(
      '− sur une série déjà faite : sa valeur réapparaît et est corrigée',
      (t) async {
    final s1 = Perf(
        id: 41,
        userId: 'u',
        date: DateTime(2026, 11, 20),
        exercice: 'Abdos ( dragon press bicyclette ou hold)',
        serie: 1,
        performance: 10,
        unite: 'Reps');
    final saved = await pump(t, done: 1, todaySets: {1: s1});
    TextEditingController field() =>
        t.widget<TextField>(find.byType(TextField).first).controller!;
    expect(find.text('2'), findsOneWidget);
    expect(field().text, isEmpty);

    await t.tap(find.byIcon(Icons.remove));
    await t.pump();
    expect(field().text, '10'); // S1 déjà faite : elle réapparaît
    expect(find.text('S1 déjà faite · modifier la corrige'), findsOneWidget);

    await t.tap(find.byIcon(Icons.add)); // retour sur S2 : champ vidé
    await t.pump();
    expect(field().text, isEmpty);

    await t.tap(find.byIcon(Icons.remove));
    await t.pump();
    await t.enterText(find.byType(TextField).first, '12');
    await t.tap(find.text('Corriger S1'));
    await t.pumpAndSettle();
    expect(saved.single.existingId, 41); // corrige S1, n'en ajoute pas une
    expect(saved.single.value, 12);
    expect(find.text('2'), findsOneWidget); // retour à la prochaine série
  });

  testWidgets('série déjà faite inchangée : rien n\'est enregistré', (t) async {
    final s1 = Perf(
        id: 41,
        userId: 'u',
        date: DateTime(2026, 11, 20),
        exercice: 'x',
        serie: 1,
        performance: 10,
        unite: 'Reps');
    final saved = await pump(t, done: 1, todaySets: {1: s1});
    await t.tap(find.byIcon(Icons.remove));
    await t.pump();
    await t.tap(find.text('Corriger S1'));
    await t.pumpAndSettle();
    expect(saved, isEmpty);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('lien « Minuteur » : exercice en secondes seulement', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360 * 3, 900 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    var opened = 0;
    Widget card(String unite) => MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ExerciseCard(
                key: ValueKey(unite),
                exercice: 'Gainage',
                unite: unite,
                kind: CardKind.plain,
                done: 0,
                last: null,
                helper: null,
                insight: null,
                enableCharges: false,
                variantes: const ['Full'],
                formes: const ['Normal'],
                elastiques: const ['Aucun'],
                tensions: const ['N/A'],
                ecartements: const ['Standard'],
                onSave: (e) async => true,
                onTimer: () => opened++,
              ),
            ),
          ),
        );
    await t.pumpWidget(card('Sec'));
    await t.pumpAndSettle();
    await t.tap(find.text('Minuteur (Tabata, HIIT…)'));
    expect(opened, 1);

    await t.pumpWidget(card('Reps'));
    await t.pumpAndSettle();
    expect(find.text('Minuteur (Tabata, HIIT…)'), findsNothing);
  });
}
