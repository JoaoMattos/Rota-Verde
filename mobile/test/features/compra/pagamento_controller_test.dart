import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/compras_api.dart';
import 'package:rota_verde/core/api/endpoints/pagamentos_api.dart';
import 'package:rota_verde/features/compra/data/pagamento.dart';
import 'package:rota_verde/features/compra/presentation/pagamento_controller.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';

import '../../support/servidor_de_mentira.dart';

/// Os valores saem em **reais**, como o servidor os manda (texto de um
/// `Decimal`); o `MoneyCodec` do cliente os converte em centavos.
Map<String, dynamic> provedor({int parcelas = 3}) => {
  'nome': 'simulado',
  'simulado': true,
  'aviso': 'Nenhum pagamento real é processado.',
  'meios': ['pix', 'credito', 'debito'],
  'parcelasMaximas': parcelas,
  'cartoesTeste': [
    {'id': 'aprovado', 'rotulo': 'Aprovado', 'descricao': 'A cobrança passa'},
    {
      'id': 'recusado_saldo',
      'rotulo': 'Recusado por saldo',
      'descricao': 'O provedor recusa',
    },
  ],
};

Map<String, dynamic> resumo() => {
  'resumoFinanceiro': {
    'valorMaterial': '2220.00',
    'freteCobrado': '180.00',
    'comissaoComprador': '22.20',
    'totalComprador': '2422.20',
  },
  'valorAPagar': '2422.20',
  'proximaEtapa': 'pagamento',
};

Map<String, dynamic> cobranca({
  int id = 7,
  String situacao = 'aguardando',
  String meio = 'pix',
  String? motivo,
}) => {
  'id': id,
  'coletaId': 1,
  'situacao': situacao,
  'meio': meio,
  'simulado': true,
  'valorMaterial': '2220.00',
  'valorFrete': '180.00',
  'comissaoComprador': '22.20',
  'valorTotal': '2422.20',
  if (meio == 'pix') 'pixCopiaECola': 'SIMULACAO-0002012658',
  if (motivo != null) 'motivoRecusa': motivo,
};

void main() {
  late ServidorDeMentira servidor;

  PagamentoController criar({Modalidade? tipo = Modalidade.terceirizada}) {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final c = PagamentoController(
      coletaId: 1,
      tipoLogistica: tipo,
      compras: ComprasApi(cliente),
      pagamentos: PagamentosApi(cliente),
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('GET pagamentos/provedor', provedor())
      ..json('GET pagamentos/1', null)
      ..json('PATCH compras/1/logistica', resumo());
  });

  group('carregar', () {
    test(
      'sem cobrança, pede a conta ao servidor e deixa escolher o meio',
      () async {
        final c = criar();
        await c.carregar();

        expect(c.etapa, EtapaDoPagamento.escolherMeio);
        // A conta é a do servidor: o app não soma frete nem taxa.
        expect(c.resumo!.valorMaterialCentavos, 222000);
        expect(c.resumo!.freteCobradoCentavos, 18000);
        expect(c.resumo!.comissaoCompradorCentavos, 2220);
        expect(c.resumo!.totalCompradorCentavos, 242220);
        expect(c.totalCentavos, 242220);
        expect(c.meiosAceitos, MeioDePagamento.values);
        expect(c.podePagar, isTrue);
        expect(servidor.de('PATCH compras/1/logistica').single.corpo, {
          'tipoLogistica': 'terceirizada',
        });
      },
    );

    test('cobrança já em custódia não recalcula nada', () async {
      servidor.json('GET pagamentos/1', cobranca(situacao: 'em_custodia'));
      final c = criar();
      await c.carregar();

      expect(c.etapa, EtapaDoPagamento.emCustodia);
      expect(c.totalCentavos, 242220);
      expect(servidor.de('PATCH compras/1/logistica'), isEmpty);
    });

    test('Pix aberto volta para a tela do código', () async {
      servidor.json('GET pagamentos/1', cobranca());
      final c = criar();
      await c.carregar();

      expect(c.etapa, EtapaDoPagamento.aguardandoPix);
      expect(c.pagamento!.pixCopiaECola, startsWith('SIMULACAO-'));
    });

    test('cobrança cancelada ou expirada deixa abrir outra', () async {
      servidor.json('GET pagamentos/1', cobranca(situacao: 'cancelado'));
      final c = criar();
      await c.carregar();

      expect(c.etapa, EtapaDoPagamento.escolherMeio);
      expect(c.resumo, isNotNull);
    });

    test('sem o catálogo do provedor valem os três meios', () async {
      servidor.erro('GET pagamentos/provedor', 'Fora do ar.', status: 404);
      final c = criar();
      await c.carregar();

      expect(c.etapa, EtapaDoPagamento.escolherMeio);
      expect(c.provedor, isNull);
      expect(c.meiosAceitos, hasLength(3));
    });

    test('se a conta não vem, explica e não deixa pagar', () async {
      servidor.erro('PATCH compras/1/logistica', 'A entrega já foi definida.');
      final c = criar();
      await c.carregar();

      expect(c.etapa, EtapaDoPagamento.escolherMeio);
      expect(c.resumo, isNull);
      expect(c.erro, 'A entrega já foi definida.');
      expect(c.podePagar, isFalse);
    });

    test('falha ao ler a cobrança vira erro com "tentar de novo"', () async {
      servidor.erro('GET pagamentos/1', 'Sem permissão.', status: 403);
      final c = criar();
      await c.carregar();

      expect(c.etapa, EtapaDoPagamento.erro);
      expect(c.erro, 'Sem permissão.');
    });
  });

  group('pagar', () {
    test('Pix abre a cobrança sem cartão nem parcelas', () async {
      servidor.json('POST pagamentos/1', cobranca());
      final c = criar();
      await c.carregar();
      await c.pagar();

      expect(c.etapa, EtapaDoPagamento.aguardandoPix);
      expect(servidor.de('POST pagamentos/1').single.corpo, {'meio': 'pix'});
    });

    test('cartão só paga depois de escolher o cenário de teste', () async {
      servidor.json(
        'POST pagamentos/1',
        cobranca(meio: 'credito', situacao: 'em_custodia'),
      );
      final c = criar();
      await c.carregar();

      c.escolherMeio(MeioDePagamento.credito);
      expect(c.podePagar, isFalse);
      c.escolherCartaoTeste('aprovado');
      c.escolherParcelas(3);
      expect(c.podePagar, isTrue);

      await c.pagar();
      expect(c.etapa, EtapaDoPagamento.emCustodia);
      expect(servidor.de('POST pagamentos/1').single.corpo, {
        'meio': 'credito',
        'cartaoTeste': 'aprovado',
        'parcelas': 3,
      });
    });

    test('as parcelas respeitam o máximo do provedor', () async {
      final c = criar();
      await c.carregar();
      c.escolherParcelas(99);
      expect(c.parcelas, 3);
      c.escolherParcelas(0);
      expect(c.parcelas, 1);
    });

    test(
      'débito é à vista e não manda parcelas nem sobra cartão do Pix',
      () async {
        servidor.json(
          'POST pagamentos/1',
          cobranca(meio: 'debito', situacao: 'em_custodia'),
        );
        final c = criar();
        await c.carregar();
        c.escolherMeio(MeioDePagamento.credito);
        c.escolherCartaoTeste('aprovado');
        c.escolherParcelas(3);
        c.escolherMeio(MeioDePagamento.debito);
        expect(c.parcelas, 1);
        c.escolherMeio(MeioDePagamento.pix);
        expect(c.cartaoTeste, isNull);

        c.escolherMeio(MeioDePagamento.debito);
        c.escolherCartaoTeste('aprovado');
        await c.pagar();
        expect(servidor.de('POST pagamentos/1').single.corpo, {
          'meio': 'debito',
          'cartaoTeste': 'aprovado',
        });
      },
    );

    test('erro ao abrir a cobrança volta à escolha com o motivo', () async {
      servidor.erro('POST pagamentos/1', 'Já existe uma cobrança aberta.');
      final c = criar();
      await c.carregar();
      await c.pagar();

      expect(c.etapa, EtapaDoPagamento.escolherMeio);
      expect(c.erro, 'Já existe uma cobrança aberta.');
    });

    test(
      'cartão que o provedor deixa sem resposta mantém a cobrança aberta',
      () async {
        servidor
          ..json('POST pagamentos/1', cobranca(meio: 'credito'))
          ..json(
            'PATCH pagamentos/7/cancelar',
            cobranca(meio: 'credito', situacao: 'cancelado'),
          );
        final c = criar();
        await c.carregar();
        c.escolherMeio(MeioDePagamento.credito);
        c.escolherCartaoTeste('aprovado');
        await c.pagar();
        expect(c.etapa, EtapaDoPagamento.semResposta);

        await c.cancelarCobranca();
        expect(c.etapa, EtapaDoPagamento.escolherMeio);
        expect(servidor.de('PATCH pagamentos/7/cancelar'), hasLength(1));
        // Cancelar pede a conta de novo: ela vale para a próxima cobrança.
        expect(c.resumo, isNotNull);
      },
    );
  });

  group('Pix simulado', () {
    test('confirmar leva à custódia', () async {
      servidor
        ..json('POST pagamentos/1', cobranca())
        ..json(
          'POST pagamentos/7/confirmar-simulado',
          cobranca(situacao: 'em_custodia'),
        );
      final c = criar();
      await c.carregar();
      await c.pagar();
      await c.confirmarPix();

      expect(c.etapa, EtapaDoPagamento.emCustodia);
      expect(servidor.de('POST pagamentos/7/confirmar-simulado').single.corpo, {
        'resultado': 'aprovado',
      });
    });

    test('recusa mostra o motivo e deixa tentar outro meio', () async {
      servidor
        ..json('POST pagamentos/1', cobranca())
        ..json(
          'POST pagamentos/7/confirmar-simulado',
          cobranca(situacao: 'recusado', motivo: 'Saldo insuficiente.'),
        );
      final c = criar();
      await c.carregar();
      await c.pagar();
      await c.confirmarPix(aprovado: false);

      expect(c.etapa, EtapaDoPagamento.recusado);
      expect(c.pagamento!.motivoRecusa, 'Saldo insuficiente.');
      expect(servidor.de('POST pagamentos/7/confirmar-simulado').single.corpo, {
        'resultado': 'recusado',
      });

      await c.tentarOutroMeio();
      expect(c.etapa, EtapaDoPagamento.escolherMeio);
      expect(c.pagamento, isNull);
      expect(c.podePagar, isTrue);
    });

    test('falha ao confirmar mantém o Pix aberto', () async {
      servidor
        ..json('POST pagamentos/1', cobranca())
        ..erro('POST pagamentos/7/confirmar-simulado', 'Cobrança expirada.');
      final c = criar();
      await c.carregar();
      await c.pagar();
      await c.confirmarPix();

      expect(c.etapa, EtapaDoPagamento.aguardandoPix);
      expect(c.erro, 'Cobrança expirada.');
    });
  });
}
