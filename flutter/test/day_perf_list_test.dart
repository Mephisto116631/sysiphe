import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sysiphe/models/perf.dart';
import 'package:sysiphe/widgets/saisie/perf_tile.dart';

Perf tabata(int serie, double v, {int? repos = 10}) => Perf(
    id: serie,
    userId: 'u',
    date: DateTime(2026, 12, 17),
    exercice: 'Tabata',
    serie: serie,
    performance: v,
    unite: 'Sec',
    reposS: repos,
    reposPrevuS: repos);

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  test('regroupe seulement les séries identiques qui se suivent', () {
    final g = groupPerfs([
      for (var i = 8; i >= 1; i--) tabata(i, i == 5 ? 10 : 20),
      Perf(
          id: 50,
          userId: 'u',
          date: DateTime(2026, 12, 17),
          exercice: 'Pompe',
          serie: 1,
          performance: 20,
          unite: 'Reps'),
    ]);
    expect([for (final x in g) x.length], [3, 1, 4, 1]);
    // Le repos n'entre pas dans le critère : sans repos ou repos passé,
    // la série reste dans le groupe.
    expect(groupPerfs([tabata(2, 20), tabata(1, 20, repos: null)]).length, 1);
  });

  testWidgets('pauses passées comptées dans la carte', (t) async {
    final perfs = [
      for (var i = 4; i >= 1; i--)
        Perf(
            id: i,
            userId: 'u',
            date: DateTime(2026, 12, 17),
            exercice: 'Tabata',
            serie: i,
            performance: 20,
            unite: 'Sec',
            reposS: i == 1 ? null : 10,
            reposPrevuS: i == 3 ? 50 : (i == 1 ? null : 10)),
    ];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DayPerfList(
            date: DateTime(2026, 12, 17),
            loading: false,
            perfs: perfs,
            onEdit: (_) {},
            onDelete: (_) {},
          ),
        ),
      ),
    ));
    expect(find.text('S1–4'), findsOneWidget);
    expect(find.textContaining('4 × 20s · repos 0:10 · 1 pause passée'),
        findsOneWidget);
  });

  testWidgets('une carte « 16 × 20s », dépliable pour corriger', (t) async {
    final deleted = <int>[];
    final perfs = [for (var i = 16; i >= 1; i--) tabata(i, 20)];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DayPerfList(
            date: DateTime(2026, 12, 17),
            loading: false,
            perfs: perfs,
            onEdit: (_) {},
            onDelete: (p) => deleted.add(p.id!),
          ),
        ),
      ),
    ));
    expect(find.text('S1–16'), findsOneWidget);
    expect(find.textContaining('16 × 20s · repos 0:10'), findsOneWidget);
    expect(find.byType(PerfTile), findsNothing);

    await t.tap(find.text('Tabata'));
    await t.pump();
    expect(find.byType(PerfTile), findsNWidgets(16));
    await t.tap(find.byIcon(Icons.delete_outline).first);
    expect(deleted, [16]);

    await t.tap(find.text('S1–16'));
    await t.pump();
    expect(find.byType(PerfTile), findsNothing);
  });
}
