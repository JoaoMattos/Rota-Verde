import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/format/datas.dart';
import 'package:rota_verde/features/compra/data/janela.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';

Map<String, dynamic> janelaJson({
  int id = 1,
  String dia = '2026-10-29T00:00:00.000Z',
  String inicio = '1970-01-01T09:00:00.000Z',
  String fim = '1970-01-01T11:00:00.000Z',
  Object? tipos = const ['retirada'],
}) => {
  'id': id,
  'dia': dia,
  'horaInicio': inicio,
  'horaFim': fim,
  'tiposLogistica': tipos,
  'reservado': false,
};

void main() {
  group('Janela.fromJson', () {
    test('lê o dia e a hora como o vendedor digitou (UTC)', () {
      final j = Janela.fromJson(janelaJson());
      expect(j.dia, DateTime(2026, 10, 29));
      expect(j.faixa, '09:00 às 11:00');
      expect(diaCurto(j.dia), 'qui 29/10');
    });

    test('meia-noite UTC continua no mesmo dia, em qualquer fuso', () {
      // 2026-10-29T00:00Z em Brasília seria 28/10 21:00; a data é a do vendedor.
      final j = Janela.fromJson(janelaJson(dia: '2026-10-29T00:00:00.000Z'));
      expect(j.dia.day, 29);
    });

    test('modalidades como lista', () {
      final j = Janela.fromJson(
        janelaJson(tipos: ['retirada', 'terceirizada']),
      );
      expect(j.modalidades, [Modalidade.retirada, Modalidade.terceirizada]);
      expect(j.modalidadeUnica, isNull);
      expect(j.semModalidade, isFalse);
    });

    test('modalidades como texto com a lista (linha gravada como string)', () {
      final j = Janela.fromJson(janelaJson(tipos: '["entrega_gerador"]'));
      expect(j.modalidades, [Modalidade.entregaGerador]);
      expect(j.modalidadeUnica, Modalidade.entregaGerador);
    });

    test('coluna nula, lixo ou tipo desconhecido: janela sem modalidade', () {
      expect(Janela.fromJson(janelaJson(tipos: null)).semModalidade, isTrue);
      expect(
        Janela.fromJson(janelaJson(tipos: 'não é json')).semModalidade,
        isTrue,
      );
      expect(Janela.fromJson(janelaJson(tipos: ['voo'])).semModalidade, isTrue);
    });
  });

  group('agruparPorDia', () {
    test('agrupa por dia, em ordem de data e depois de hora', () {
      final janelas = [
        Janela.fromJson(janelaJson(id: 3, dia: '2026-10-30T00:00:00.000Z')),
        Janela.fromJson(
          janelaJson(
            id: 2,
            inicio: '1970-01-01T14:00:00.000Z',
            fim: '1970-01-01T16:00:00.000Z',
          ),
        ),
        Janela.fromJson(janelaJson(id: 1)),
      ];
      final porDia = agruparPorDia(janelas);
      expect(porDia.keys.toList(), [
        DateTime(2026, 10, 29),
        DateTime(2026, 10, 30),
      ]);
      expect(porDia[DateTime(2026, 10, 29)]!.map((j) => j.id), [1, 2]);
      expect(porDia[DateTime(2026, 10, 30)]!.map((j) => j.id), [3]);
    });

    test('sem janelas, nenhum dia', () {
      expect(agruparPorDia(const []), isEmpty);
    });
  });

  group('datas em português', () {
    test('nomes', () {
      final d = DateTime(2026, 10, 29);
      expect(diaDaSemana(d), 'quinta-feira');
      expect(diaExtenso(d), 'quinta-feira, 29 de outubro');
      expect(mesEAno(d), 'outubro de 2026');
      expect(hora(9, 5), '09:05');
    });
  });
}
