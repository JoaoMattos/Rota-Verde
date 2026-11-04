import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/compra/data/etapa_compra.dart';

import '../../support/ofertas.dart';

void main() {
  group('etapaDaCompra', () {
    test('negociando sem data é "escolher data"; com data, "aguardando"', () {
      expect(
        etapaDaCompra(oferta(status: 'negociando', compradorId: 1)),
        EtapaCompra.escolherData,
      );
      expect(
        etapaDaCompra(
          oferta(
            status: 'negociando',
            compradorId: 1,
            agendadaPara: '2026-10-29T09:00:00.000Z',
          ),
        ),
        EtapaCompra.aguardandoVendedor,
      );
    });

    test(
      'agendada sem entrega escolhida pede a entrega; com ela, o pagamento',
      () {
        expect(
          etapaDaCompra(oferta(status: 'agendada', compradorId: 1)),
          EtapaCompra.escolherEntrega,
        );
        expect(
          etapaDaCompra(
            oferta(
              status: 'agendada',
              compradorId: 1,
              tipoLogistica: 'terceirizada',
            ),
          ),
          EtapaCompra.pagamento,
        );
      },
    );

    test('em trânsito, finalizada e cancelada', () {
      expect(
        etapaDaCompra(oferta(status: 'em_transito', compradorId: 1)),
        EtapaCompra.aCaminho,
      );
      expect(
        etapaDaCompra(oferta(status: 'finalizada', compradorId: 1)),
        EtapaCompra.concluida,
      );
      expect(
        etapaDaCompra(oferta(status: 'cancelada', compradorId: 1)),
        EtapaCompra.cancelada,
      );
    });

    test('só as etapas que dependem da pessoa pedem ação', () {
      expect(EtapaCompra.escolherData.pedeAcao, isTrue);
      expect(EtapaCompra.escolherEntrega.pedeAcao, isTrue);
      expect(EtapaCompra.pagamento.pedeAcao, isTrue);
      expect(EtapaCompra.aguardandoVendedor.pedeAcao, isFalse);
      expect(EtapaCompra.concluida.pedeAcao, isFalse);
      expect(EtapaCompra.cancelada.pedeAcao, isFalse);
      expect(EtapaCompra.aguardandoVendedor.acao, isNull);
      expect(EtapaCompra.pagamento.acao, 'Pagar');
      expect(EtapaCompra.aCaminho.acao, 'Confirmar recebimento');
    });
  });

  group('textos', () {
    test(
      'a coleta é lida em UTC, como as janelas (sem deslocar o horário)',
      () {
        final o = oferta(
          status: 'negociando',
          compradorId: 1,
          agendadaPara: '2026-10-29T09:00:00.000Z',
        );
        expect(coletaAgendadaTexto(o), 'qui 29/10 · 09:00');
      },
    );

    test('sem data não há texto de coleta', () {
      expect(coletaAgendadaTexto(oferta()), isNull);
    });

    test(
      'cancelada mostra o motivo que o servidor deu, ou um texto padrão',
      () {
        expect(
          situacaoDaCompra(
            oferta(
              status: 'cancelada',
              compradorId: 1,
              motivoCancelamento: 'O vendedor não aceitou em 48 h.',
            ),
          ),
          'O vendedor não aceitou em 48 h.',
        );
        expect(
          situacaoDaCompra(oferta(status: 'cancelada', compradorId: 1)),
          'Esta compra foi desfeita.',
        );
      },
    );
  });

  test('os filtros são os mesmos da web', () {
    expect(FiltroDeCompras.values.map((f) => f.rotulo), [
      'Todas',
      'Negociando',
      'Agendadas',
      'Em trânsito',
      'Finalizadas',
    ]);
    final negociando = oferta(status: 'negociando', compradorId: 1);
    final agendada = oferta(status: 'agendada', compradorId: 1);
    expect(FiltroDeCompras.todas.aceita(agendada), isTrue);
    expect(FiltroDeCompras.negociando.aceita(negociando), isTrue);
    expect(FiltroDeCompras.negociando.aceita(agendada), isFalse);
    expect(FiltroDeCompras.agendadas.aceita(agendada), isTrue);
  });
}
