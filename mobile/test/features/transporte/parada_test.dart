import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/transporte/data/parada.dart';

import '../../support/transporte_de_mentira.dart';

void main() {
  group('etapaDaParada', () {
    test('agendada espera o pagamento, ou está pronta para sair', () {
      expect(etapaDaParada('agendada'), EtapaDaParada.aguardandoPagamento);
      expect(etapaDaParada('agendada', pago: true), EtapaDaParada.pronta);
    });

    test('o resto vem do estado da coleta', () {
      expect(etapaDaParada('em_transito'), EtapaDaParada.emTransito);
      expect(etapaDaParada('finalizada'), EtapaDaParada.entregue);
      expect(etapaDaParada('cancelada'), EtapaDaParada.cancelada);
    });

    test('coleta que voltou ao mapa deixa o frete sem efeito', () {
      expect(etapaDaParada('disponivel'), EtapaDaParada.desfeita);
      expect(etapaDaParada('negociando'), EtapaDaParada.desfeita);
      expect(etapaDaParada(null), EtapaDaParada.desfeita);
    });

    test('só a viagem pronta pede ação, com o botão "Iniciar viagem"', () {
      for (final e in EtapaDaParada.values) {
        expect(e.pedeAcao, e == EtapaDaParada.pronta, reason: e.name);
        expect(e.acao, e == EtapaDaParada.pronta ? 'Iniciar viagem' : isNull);
      }
    });

    test('abertas: por fazer ou a caminho', () {
      final abertas = EtapaDaParada.values.where((e) => e.aberta).toList();
      expect(abertas, [
        EtapaDaParada.aguardandoPagamento,
        EtapaDaParada.pronta,
        EtapaDaParada.emTransito,
      ]);
    });

    test('toda etapa tem uma frase', () {
      for (final e in EtapaDaParada.values) {
        expect(situacaoDaParada(e), isNotEmpty, reason: e.name);
      }
    });
  });

  group('quandoDaParada', () {
    // Quinta, 29/10/2026, 09:00 (o servidor guarda o relógio de parede em UTC).
    final marcada = DateTime.utc(2026, 10, 29, 9);

    test('hoje, amanhã e um dia mais longe', () {
      expect(
        quandoDaParada(marcada, DateTime(2026, 10, 29, 7)),
        'Hoje · 09:00',
      );
      expect(
        quandoDaParada(marcada, DateTime(2026, 10, 28, 20)),
        'Amanhã · 09:00',
      );
      expect(
        quandoDaParada(marcada, DateTime(2026, 10, 25, 12)),
        'qui 29/10 · 09:00',
      );
    });

    test('sem data, nada', () {
      expect(quandoDaParada(null, DateTime(2026, 10, 25)), isNull);
    });
  });

  group('DetalheDaParada.fromJson', () {
    test('o vendedor com contato, o comprador e o destino', () {
      final d = DetalheDaParada.fromJson(coletaDaViagem(1));
      expect(d.vendedor, 'Plasmar Embalagens');
      expect(d.telefone, '(19) 99999-0000');
      expect(d.email, 'vendas@plasmar.example');
      expect(d.lugarDoVendedor, 'Campinas, SP');
      expect(d.comprador, 'Coop. Recicla Norte');
      expect(d.lugarDoComprador, 'Sumaré, SP');
      expect(d.destino, isNull);
      expect(d.observacoes, 'Portão 2, falar com o Sr. Paulo.');
    });

    test('a quantidade da carga chega com a coleta', () {
      final d = DetalheDaParada.fromJson(coletaDaViagem(1));
      expect(d.quantidadeTexto, 'Aprox. 1.200 kg');
      expect(d.materiais.single.descricao, 'Aparas de PEAD');
    });

    test('sem texto de quantidade, soma os quilos por material', () {
      final json = coletaDaViagem(1)..['quantidadeEstimada'] = null;
      (json['materiais'] as List)[0]['quantidadeEstimadaKg'] = '800.000';
      expect(DetalheDaParada.fromJson(json).quantidadeTexto, '800 kg');
      expect(const DetalheDaParada().quantidadeTexto, isNull);
    });

    test('campos em branco ou ausentes viram nulo', () {
      final d = DetalheDaParada.fromJson(
        coletaDaViagem(1, telefone: '  ', email: null, observacoes: ''),
      );
      expect(d.telefone, isNull);
      expect(d.email, isNull);
      expect(d.observacoes, isNull);
      expect(const DetalheDaParada().vendedor, isNull);
    });

    test('o desfecho: data de entrega e motivo do cancelamento', () {
      final d = DetalheDaParada.fromJson(
        coletaDaViagem(
          1,
          status: 'finalizada',
          finalizadaEm: '2026-10-30T15:00:00.000Z',
          motivoCancelamento: 'Sem motivo',
        ),
      );
      expect(d.finalizadaEm, DateTime.utc(2026, 10, 30, 15));
      expect(d.motivoCancelamento, 'Sem motivo');
    });
  });
}
