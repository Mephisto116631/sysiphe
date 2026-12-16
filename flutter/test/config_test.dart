import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sysiphe/main.dart';

void main() {
  test('missingConfig : liste les paramètres de compilation absents', () {
    expect(missingConfig(url: 'https://x.supabase.co', key: 'k'), isEmpty);
    expect(missingConfig(url: '', key: 'k'), ['SUPABASE_URL']);
    expect(missingConfig(url: ' ', key: ''),
        ['SUPABASE_URL', 'SUPABASE_ANON_KEY']);
  });

  testWidgets('ConfigErrorApp explique ce qui manque', (t) async {
    await t.pumpWidget(const ConfigErrorApp(missing: ['SUPABASE_URL']));
    expect(find.text('Version de l\'app mal construite'), findsOneWidget);
    expect(find.textContaining('SUPABASE_URL'), findsWidgets);
  });
}
