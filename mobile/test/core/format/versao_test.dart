import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/format/versao.dart';

void main() {
  group('partesDaVersao', () {
    test('lê os números antes do + e do -', () {
      expect(partesDaVersao('1.2.3'), [1, 2, 3]);
      expect(partesDaVersao('1.2.3+45'), [1, 2, 3]);
      expect(partesDaVersao('1.2.3-beta.1'), [1, 2, 3]);
      expect(partesDaVersao(' 2.0 '), [2, 0]);
      expect(partesDaVersao('7'), [7]);
    });

    test('devolve null quando não é uma versão', () {
      for (final v in ['', ' ', 'abc', '1..2', '1.x.3', '.1', '1.', '-1.2']) {
        expect(partesDaVersao(v), isNull, reason: '"$v"');
      }
    });
  });

  group('compararVersoes', () {
    test('compara número a número', () {
      expect(compararVersoes('1.2.3', '1.2.4'), isNegative);
      expect(compararVersoes('1.2.4', '1.2.3'), isPositive);
      expect(compararVersoes('1.2.3', '1.2.3'), 0);
      expect(compararVersoes('1.10.0', '1.9.0'), isPositive);
      expect(compararVersoes('2.0.0', '1.99.99'), isPositive);
    });

    test('parte que falta vale zero, e o build não conta', () {
      expect(compararVersoes('1.2', '1.2.0'), 0);
      expect(compararVersoes('1.2.0.1', '1.2'), isPositive);
      expect(compararVersoes('1.0.0+3', '1.0.0+9'), 0);
      expect(compararVersoes('1.0.0-beta', '1.0.0'), 0);
    });

    test('não decide nada por palpite: lixo devolve null', () {
      expect(compararVersoes('abc', '1.0.0'), isNull);
      expect(compararVersoes('1.0.0', ''), isNull);
    });
  });
}
