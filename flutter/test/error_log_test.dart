import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sysiphe/screens/settings/help_page.dart';
import 'package:sysiphe/services/error_log.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ErrorLog.instance.clear();
  });

  test('logError note l\'erreur, la plus récente en premier', () {
    logError(StateError('un'), null, 'test.a');
    logError(Exception('deux'), StackTrace.current, 'test.b');
    final e = ErrorLog.instance.entries;
    expect(e, hasLength(2));
    expect(e.first.where, 'test.b');
    expect(e.first.message, contains('deux'));
    expect(e.last.message, contains('un'));
    expect(ErrorLog.instance.asText(), contains('[test.a]'));
  });

  test('le journal garde au plus ${ErrorLog.capacity} erreurs', () {
    for (var i = 0; i < ErrorLog.capacity + 10; i++) {
      logError('erreur $i', null, 'test');
    }
    final e = ErrorLog.instance.entries;
    expect(e, hasLength(ErrorLog.capacity));
    expect(e.first.message, 'erreur ${ErrorLog.capacity + 9}');
    expect(e.last.message, 'erreur 10');
  });

  test('le journal est gardé sur le téléphone et relu', () async {
    logError('gardée', null, 'test.persistance');
    await Future<void>.delayed(Duration.zero);
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('error_log');
    expect(raw, contains('gardée'));

    await ErrorLog.instance.clear();
    SharedPreferences.setMockInitialValues({'error_log': raw!});
    await ErrorLog.instance.load();
    expect(ErrorLog.instance.entries.single.where, 'test.persistance');
  });

  test('un journal illisible est ignoré', () async {
    SharedPreferences.setMockInitialValues({'error_log': 'pas du json'});
    await ErrorLog.instance.load();
    expect(ErrorLog.instance.entries, isEmpty);
  });

  testWidgets('Mode d\'emploi → Journal des erreurs : liste puis effacement',
      (t) async {
    logError('réseau coupé', null, 'test.ecran');
    await t.pumpWidget(const MaterialApp(home: HelpPage()));
    // En bas du mode d'emploi (plus long dans la version course).
    await t.scrollUntilVisible(find.text('Journal des erreurs'), 200);
    expect(find.text('1 erreur notée'), findsOneWidget);
    await t.tap(find.text('Journal des erreurs'));
    await t.pumpAndSettle();
    expect(find.text('test.ecran'), findsOneWidget);
    expect(find.textContaining('réseau coupé'), findsOneWidget);

    await t.tap(find.byTooltip('Effacer'));
    await t.pumpAndSettle();
    expect(find.text('Aucune erreur notée.'), findsOneWidget);
  });
}
