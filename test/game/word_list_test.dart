import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:letras/game/game.dart';

void main() {
  test('busca en una lista ordenada', () {
    final list = WordList('ARBOL\nGATO\nPATO\nPATOS\nÑANDU\n');
    expect(list.length, 5);
    for (final w in ['ARBOL', 'GATO', 'PATO', 'PATOS', 'ÑANDU']) {
      expect(list.contains(w), isTrue, reason: w);
    }
    for (final w in ['A', 'PAT', 'PATOSS', 'ZORRO', '', 'ÑANDUS']) {
      expect(list.contains(w), isFalse, reason: w);
    }
  });

  test('tolera fin de línea de Windows y líneas vacías', () {
    final list = WordList('ARBOL\r\nGATO\r\n\r\nPATO');
    expect(list.length, 3);
    expect(list.contains('GATO'), isTrue);
    expect(list.contains('PATO'), isTrue);
    expect(list.contains('ARBOL'), isTrue);
  });

  group('diccionario real', () {
    final list = WordList(File('assets/dictionary/es.txt').readAsStringSync());

    test('tiene formas conjugadas, plurales y chilenismos', () {
      expect(list.length, greaterThan(400000));
      for (final w in ['PATO', 'GATOS', 'CANCION', 'NIÑO', 'PINGUINO', 'HABLARIAMOS', 'PALTA', 'CHILE']) {
        expect(list.contains(w), isTrue, reason: w);
      }
      for (final w in ['XYZQ', 'PATOO', 'ADN']) {
        expect(list.contains(w), isFalse, reason: w);
      }
    });

    test('está ordenado como compara Dart', () {
      final lines = File('assets/dictionary/es.txt').readAsLinesSync().where((l) => l.isNotEmpty).toList();
      for (var i = 1; i < lines.length; i++) {
        expect(lines[i - 1].compareTo(lines[i]), lessThan(0), reason: 'línea $i');
      }
    });
  });
}
