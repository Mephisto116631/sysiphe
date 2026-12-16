/// Cellule d'un fichier CSV : guillemets si besoin (virgule, point-virgule,
/// guillemet, retour à la ligne).
///
/// Un texte qui commence par `=`, `+`, `-`, `@`, une tabulation ou un retour
/// chariot serait pris pour une formule par Excel ou Google Sheets (« CSV
/// injection ») : il est précédé d'une apostrophe, qui le garde en texte.
/// Les nombres (une charge négative, par exemple) restent des nombres.
String csvCell(Object? v) {
  if (v == null) return '';
  var t = v.toString();
  if (v is! num && t.isNotEmpty && '=+-@\t\r'.contains(t[0])) t = "'$t";
  return t.contains(RegExp(r'[",;\n\r]')) ? '"${t.replaceAll('"', '""')}"' : t;
}
