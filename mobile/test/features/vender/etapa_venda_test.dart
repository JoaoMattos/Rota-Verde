import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/compra/data/proposta.dart';
import 'package:rota_verde/features/vender/data/etapa_venda.dart';
import 'package:rota_verde/features/vender/data/proposta_recebida.dart';

import '../../support/ofertas.dart';
import '../../support/vendas_de_mentira.dart';

void main() {
  group('etapaDaVenda', () {
    test('sem comprador: disponível ou negociando', () {
      expect(
        etapaDaVenda(oferta(status: 'disponivel')),
        EtapaDaVenda.disponivel,
      );
      expect(
        etapaDaVenda(oferta(status: 'negociando')),
        EtapaDaVenda.negociando,
      );
    });

    test('com comprador: escolhendo a data, depois compra a aceitar', () {
      expect(
        etapaDaVenda(oferta(status: 'negociando', compradorId: 9)),
        EtapaDaVenda.aguardandoData,
      );
      expect(
        etapaDaVenda(
          oferta(
            status: 'negociando',
            compradorId: 9,
            agendadaPara: '2026-10-29T09:00:00.000Z',
          ),
        ),
        EtapaDaVenda.aceitarCompra,
      );
    });

    test('agendada depende do pagamento: só pago libera a entrega', () {
      final o = oferta(status: 'agendada', compradorId: 9);
      expect(etapaDaVenda(o), EtapaDaVenda.aguardandoPagamento);
      expect(etapaDaVenda(o, pago: true), EtapaDaVenda.iniciarEntrega);
    });

    test('em trânsito, finalizada e cancelada', () {
      expect(
        etapaDaVenda(oferta(status: 'em_transito')),
        EtapaDaVenda.emTransito,
      );
      expect(
        etapaDaVenda(oferta(status: 'finalizada')),
        EtapaDaVenda.concluida,
      );
      expect(etapaDaVenda(oferta(status: 'cancelada')), EtapaDaVenda.cancelada);
    });

    test('só duas etapas pedem ação do vendedor', () {
      final pedem = EtapaDaVenda.values.where((e) => e.pedeAcao).toList();
      expect(pedem, [EtapaDaVenda.aceitarCompra, EtapaDaVenda.iniciarEntrega]);
      expect(EtapaDaVenda.aceitarCompra.acao, 'Responder à compra');
      expect(EtapaDaVenda.iniciarEntrega.acao, 'Iniciar entrega');
      expect(EtapaDaVenda.aguardandoPagamento.acao, isNull);
    });
  });

  group('situacaoDaVenda', () {
    test('conta as propostas pendentes', () {
      final o = oferta(status: 'negociando');
      expect(situacaoDaVenda(o), 'Em negociação.');
      expect(situacaoDaVenda(o, propostasPendentes: 1), '1 proposta pendente.');
      expect(
        situacaoDaVenda(o, propostasPendentes: 3),
        '3 propostas pendentes.',
      );
    });

    test('compra a aceitar sem prazo conhecido só pede a resposta', () {
      final o = oferta(
        status: 'negociando',
        compradorId: 9,
        agendadaPara: '2026-10-29T09:00:00.000Z',
      );
      expect(situacaoDaVenda(o), 'Responda à compra.');
    });

    test('cancelada mostra o motivo do servidor, ou um texto padrão', () {
      expect(
        situacaoDaVenda(
          oferta(status: 'cancelada', motivoCancelamento: 'Prazo vencido.'),
        ),
        'Prazo vencido.',
      );
      expect(
        situacaoDaVenda(oferta(status: 'cancelada')),
        'Este anúncio foi cancelado.',
      );
    });
  });

  test('os filtros de Minhas coletas', () {
    expect(FiltroDeColetas.values.map((f) => f.rotulo), [
      'Todas',
      'Disponíveis',
      'Negociando',
      'Agendadas',
      'Em trânsito',
      'Finalizadas',
    ]);
    final agendada = oferta(status: 'agendada');
    expect(FiltroDeColetas.todas.aceita(agendada), isTrue);
    expect(FiltroDeColetas.agendadas.aceita(agendada), isTrue);
    expect(FiltroDeColetas.disponiveis.aceita(agendada), isFalse);
  });

  group('PropostaRecebida', () {
    final agora = DateTime(2026, 10, 25, 12);

    // Direto no modelo, sem passar pelo cliente: o valor já é em centavos (o
    // `MoneyCodec` do cliente é quem converte os reais do servidor).
    PropostaRecebida lida(Map<String, dynamic> json) =>
        PropostaRecebida.fromJson({...json, 'valorProposto': 82000});

    test('lê valor, proponente, lugar e justificativa', () {
      final p = lida(propostaRecebida(7));
      expect(p.valorCentavos, 82000);
      expect(p.proponente, 'Coop. Recicla Norte');
      expect(p.lugar, 'Sumaré, SP');
      expect(p.titulo, 'Filme stretch PEBD');
      expect(p.justificativa, 'Retiramos no mesmo dia e pagamos à vista.');
      expect(p.status, StatusProposta.pendente);
    });

    test('justificativa em branco vira nula', () {
      expect(
        lida(propostaRecebida(7, justificativa: '  ')).justificativa,
        isNull,
      );
    });

    test('pendente dentro do prazo pode ser respondida', () {
      final p = lida(propostaRecebida(7));
      expect(p.podeResponder(agora), isTrue);
      expect(p.estadoEm(agora), StatusProposta.pendente);
    });

    test('pendente que passou do prazo já conta como expirada', () {
      final p = lida(propostaRecebida(7, expiraEm: '2026-10-25T10:00:00.000Z'));
      expect(p.vencida(agora), isTrue);
      expect(p.podeResponder(agora), isFalse);
      expect(p.estadoEm(agora), StatusProposta.expirada);
    });

    test('proposta já respondida não é "vencida" e mantém o estado', () {
      final p = lida(
        propostaRecebida(
          7,
          status: 'aceita',
          expiraEm: '2026-10-25T10:00:00.000Z',
        ),
      );
      expect(p.vencida(agora), isFalse);
      expect(p.podeResponder(agora), isFalse);
      expect(p.estadoEm(agora), StatusProposta.aceita);
    });
  });
}
