import 'package:flutter_test/flutter_test.dart';
import 'package:sysiphe/models/csv.dart';

void main() {
  test('csvCell : valeurs simples et guillemets', () {
    expect(csvCell(null), '');
    expect(csvCell('Tractions'), 'Tractions');
    expect(csvCell(12.5), '12.5');
    expect(csvCell('Dips, lestés'), '"Dips, lestés"');
    expect(csvCell('dit "planche"'), '"dit ""planche"""');
    expect(csvCell('a;b'), '"a;b"');
  });

  test('csvCell : un texte en forme de formule reste du texte', () {
    expect(csvCell('=HYPERLINK("x")'), '"\'=HYPERLINK(""x"")"');
    expect(csvCell('+33'), "'+33");
    expect(csvCell('-Planche'), "'-Planche");
    expect(csvCell('@cmd'), "'@cmd");
  });

  test('csvCell : les nombres négatifs restent des nombres', () {
    expect(csvCell(-5), '-5');
    expect(csvCell(-2.5), '-2.5');
  });
}
