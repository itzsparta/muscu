// lib/core/utils/csv.dart

/// Lecteur CSV minimal (RFC 4180) : guillemets, guillemets doublés, retours à la ligne dans un champ, CRLF.
List<List<String>> parseCsv(String input, {String delimiter = ','}) {
  final List<List<String>> rows = <List<String>>[];
  List<String> row = <String>[];
  final StringBuffer field = StringBuffer();
  bool quoted = false;
  int i = 0;
  final String text = input.startsWith('﻿') ? input.substring(1) : input;

  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    if (!(row.length == 1 && row.first.isEmpty)) rows.add(row);
    row = <String>[];
  }

  while (i < text.length) {
    final String c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == delimiter) {
      endField();
    } else if (c == '\n') {
      endRow();
    } else if (c != '\r') {
      field.write(c);
    }
    i++;
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

/// Devine le séparateur d'après la ligne d'en-tête (Strong exporte en `;` dans les langues à virgule décimale).
String guessDelimiter(String input) {
  final int nl = input.indexOf('\n');
  final String header = nl < 0 ? input : input.substring(0, nl);
  final int semicolons = ';'.allMatches(header).length;
  final int commas = ','.allMatches(header).length;
  return semicolons > commas ? ';' : ',';
}

/// Écrit des lignes en CSV (RFC 4180) relisible par [parseCsv] : un champ contenant le séparateur, un guillemet ou un retour à la ligne est
/// mis entre guillemets, ses guillemets doublés.
String toCsv(List<List<String>> rows, {String delimiter = ','}) {
  String field(String f) => f.contains(delimiter) || f.contains('"') || f.contains('\n') || f.contains('\r') ? '"${f.replaceAll('"', '""')}"' : f;
  return rows.map((List<String> r) => '${r.map(field).join(delimiter)}\n').join();
}
