// test/utils_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:muscu/core/import/strong_import.dart';
import 'package:muscu/core/utils/csv.dart';
import 'package:muscu/core/utils/format.dart';
import 'package:muscu/core/utils/one_rm.dart';
import 'package:muscu/core/utils/plates.dart';

void main() {
  group('parseCsv', () {
    test('guillemets, virgules et guillemets doublés dans un champ', () {
      expect(parseCsv('a,"b,c","d""e"\n'), <List<String>>[
        <String>['a', 'b,c', 'd"e'],
      ]);
    });

    test('retour à la ligne dans un champ, CRLF, champs vides en fin de ligne', () {
      expect(parseCsv('"x\ny",,\r\nz,w'), <List<String>>[
        <String>['x\ny', '', ''],
        <String>['z', 'w'],
      ]);
    });

    test('lignes vides ignorées, BOM retiré, séparateur point-virgule', () {
      expect(parseCsv('﻿Date;Nom\n\n1;"a;b"\n', delimiter: ';'), <List<String>>[
        <String>['Date', 'Nom'],
        <String>['1', 'a;b'],
      ]);
    });

    test('entrée vide', () {
      expect(parseCsv(''), isEmpty);
    });
  });

  test('guessDelimiter : séparateur majoritaire de l\'en-tête', () {
    expect(guessDelimiter('Date;Weight (kg);Notes\n1,5;2,5;x'), ';');
    expect(guessDelimiter('Date,Weight,Notes\n1;2;3;4;5'), ',');
    expect(guessDelimiter('Date'), ',');
  });

  test('estimateOneRm : Epley de 1 à 10 reps, null hors bornes ou sans charge', () {
    expect(estimateOneRm(100, 1), 100);
    expect(estimateOneRm(61.25, 1), 61.25); // 1 rep : la charge exacte, pas arrondie
    expect(estimateOneRm(80, 5), 93.5); // 93,33 arrondi au 0,5 kg
    expect(estimateOneRm(100, 5), 116.5);
    expect(estimateOneRm(102.5, 10), 136.5);
    expect(estimateOneRm(102.5, 5), 119.5); // 119,58
    expect(estimateOneRm(100, 10), 133.5);
    expect(estimateOneRm(102.5, 12), isNull); // 143,5 kg gonflerait les records
    expect(estimateOneRm(100, 0), isNull);
    expect(estimateOneRm(100, 11), isNull);
    expect(estimateOneRm(0, 8), isNull); // poids du corps saisi à 0
    expect(estimateOneRm(-10, 5), isNull);
  });

  test('formatKg : vraie précision (2 décimales utiles), virgule française', () {
    expect(formatKg(null), '-');
    expect(formatKg(100), '100');
    expect(formatKg(10.5), '10,5');
    expect(formatKg(102.1), '102,1');
    expect(formatKg(61.25), '61,25');
    expect(formatKg(62.5), '62,5');
    expect(formatKg(99.96), '99,96');
    expect(formatKg(99.999), '100');
    expect(formatKg(-0.0), '0');
    expect(formatKg(0.001), '0');
    expect(formatKg(119.58333), '119,58');
  });

  group('disques', () {
    test('sans barre, grosses charges, micro-disque', () {
      expect(platesPerSide(0, 0), <double>[]);
      expect(platesPerSide(140, 20), <double>[25, 25, 10]);
      expect(platesPerSide(22.5, 20), <double>[1.25]);
      expect(platesPerSide(23.75, 20), isNull); // 1,875 kg par côté : pas de disque
    });
  });

  group('format', () {
    test('parseDecimal : virgule ou point, vide ou illisible = null', () {
      expect(parseDecimal('72,5'), 72.5);
      expect(parseDecimal(' 72.5 '), 72.5);
      expect(parseDecimal(''), isNull);
      expect(parseDecimal('  '), isNull);
      expect(parseDecimal('abc'), isNull);
      expect(parseDecimal('0'), 0);
      expect(parseDecimal('NaN'), isNull);
      expect(parseDecimal('Infinity'), isNull);
      expect(parseDecimal('-5'), isNull);
      expect(parseDecimal('1e3'), isNull);
    });

    test('durées et minuteur', () {
      expect(formatDuration(const Duration(minutes: 5, seconds: 7)), '5:07');
      expect(formatDuration(const Duration(hours: 1, minutes: 5, seconds: 59)), '1h05');
      expect(formatClock(0), '0:00');
      expect(formatClock(125), '2:05');
    });

    test('volume en kg puis en tonnes', () {
      expect(formatVolume(400), '400 kg');
      expect(formatVolume(12345), '12,3 t');
      expect(formatVolume(999.6), '1,0 t'); // pas « 1000 kg »
    });
  });

  group('Strong : dates et durées', () {
    test('parseStrongDate : format Strong et ISO, null sinon', () {
      expect(parseStrongDate('2024-01-15 18:30:00'), DateTime(2024, 1, 15, 18, 30));
      expect(parseStrongDate(' 2024-01-15T18:30:00 '), DateTime(2024, 1, 15, 18, 30));
      expect(parseStrongDate(''), isNull);
      expect(parseStrongDate('15/01/2024 18:30'), isNull);
    });

    test('parseStrongDuration : variantes', () {
      expect(parseStrongDuration(''), isNull);
      expect(parseStrongDuration('1h'), 3600);
      expect(parseStrongDuration('2h 30min'), 9000);
      expect(parseStrongDuration('1h 5m 30s'), 3930);
      expect(parseStrongDuration('90'), 5400); // nombre nu = minutes par défaut
      expect(parseStrongDuration('01:05'), 3900);
      expect(parseStrongDuration('n/a'), isNull);
    });
  });
}
