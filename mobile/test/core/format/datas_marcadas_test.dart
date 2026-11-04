import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/format/datas.dart';

void main() {
  // O servidor guarda o relógio de parede em UTC: 09:00 marcado chega como
  // 09:00Z, e tem de continuar 09:00 em qualquer fuso do aparelho.
  final marcada = DateTime.utc(2026, 10, 29, 9);

  group('diaEHoraMarcados', () {
    test('lê o dia e a hora em UTC', () {
      expect(diaEHoraMarcados(marcada), 'qui 29/10 · 09:00');
      expect(
        diaEHoraMarcados(DateTime.utc(2026, 1, 5, 14, 5)),
        'seg 05/01 · 14:05',
      );
    });

    test(
      'um horário já convertido para o fuso local não desloca a leitura',
      () {
        expect(diaEHoraMarcados(marcada.toLocal()), 'qui 29/10 · 09:00');
      },
    );

    test('sem data, nada', () {
      expect(diaEHoraMarcados(null), isNull);
    });
  });

  group('rotuloDoDiaMarcado', () {
    test('hoje, amanhã e depois', () {
      expect(
        rotuloDoDiaMarcado(marcada, DateTime(2026, 10, 29, 23, 59)),
        'Hoje',
      );
      expect(rotuloDoDiaMarcado(marcada, DateTime(2026, 10, 28)), 'Amanhã');
      expect(rotuloDoDiaMarcado(marcada, DateTime(2026, 10, 27)), 'qui 29/10');
    });

    test('um dia que já passou volta a ser escrito pela data', () {
      expect(rotuloDoDiaMarcado(marcada, DateTime(2026, 10, 30)), 'qui 29/10');
    });
  });
}
