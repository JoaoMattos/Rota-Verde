import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/coletas_api.dart';
import 'package:rota_verde/core/api/endpoints/compras_api.dart';
import 'package:rota_verde/core/api/endpoints/pagamentos_api.dart';
import 'package:rota_verde/core/api/endpoints/transporte_api.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import 'package:rota_verde/features/transporte/data/parada.dart';
import 'package:rota_verde/features/transporte/presentation/rota_controller.dart';

import '../../support/servidor_de_mentira.dart';
import '../../support/transporte_de_mentira.dart';
import '../../support/vendas_de_mentira.dart' show custodiaDa;

void main() {
  late ServidorDeMentira servidor;
  late RotaController c;

  // Sábado, 24/10/2026, 10h: a quinta 29/10 está a cinco dias.
  RotaController criar() {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final controller = RotaController(
      usuarioId: usuarioTransportadora.id,
      transporte: TransporteApi(cliente),
      coletas: ColetasApi(cliente),
      compras: ComprasApi(cliente),
      pagamentos: PagamentosApi(cliente),
      agora: () => DateTime(2026, 10, 24, 10),
    );
    addTearDown(controller.dispose);
    return controller;
  }

  Map<String, dynamic> aceita(
    int id,
    int coletaId, {
    String coletaStatus = 'agendada',
    String? agendadaPara,
    String titulo = 'Aparas de PEAD',
    String respondidaEm = '2026-10-25T11:00:00.000Z',
  }) => propostaDeFrete(
    id,
    coletaId: coletaId,
    minha: true,
    status: 'aceita',
    transportadoraId: 30,
    coletaStatus: coletaStatus,
    agendadaPara: agendadaPara,
    titulo: titulo,
    respondidaEm: respondidaEm,
  );

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('GET transporte/minhas-propostas', {
        'data': [
          // Pronta para sair (paga), marcada para a quinta.
          aceita(1, 11, agendadaPara: '2026-10-29T09:00:00.000Z'),
          // Agendada, mas sem pagamento em custódia.
          aceita(
            2,
            12,
            agendadaPara: '2026-10-27T14:00:00.000Z',
            titulo: 'Papelão OCC',
          ),
          // Já a caminho.
          aceita(3, 13, coletaStatus: 'em_transito', titulo: 'Big bag de PP'),
          // Entregue e cancelada: encerradas.
          aceita(
            4,
            14,
            coletaStatus: 'finalizada',
            respondidaEm: '2026-10-20T08:00:00.000Z',
          ),
          aceita(
            5,
            15,
            coletaStatus: 'cancelada',
            respondidaEm: '2026-10-22T08:00:00.000Z',
          ),
          // Proposta que não é frete aceito: fica fora da rota.
          propostaDeFrete(
            6,
            coletaId: 16,
            minha: true,
            modelo: 'negociavel',
            valorFrete: null,
            proposto: '100.00',
            transportadoraId: 30,
          ),
          propostaDeFrete(7, coletaId: 17, minha: true, status: 'recusada'),
        ],
      })
      ..json('GET pagamentos/11', custodiaDa(11))
      ..json('GET pagamentos/12', {
        'id': 82,
        'coletaId': 12,
        'situacao': 'pendente',
      });
    c = criar();
  });

  group('carregar', () {
    test('a rota é só o frete aceito, em três grupos', () async {
      expect(c.estado, EstadoDaLista.carregando);
      await c.carregar();
      expect(c.estado, EstadoDaLista.pronto);
      expect(c.paradas.map((p) => p.id), [1, 2, 3, 4, 5]);
      expect(c.emAndamento.map((p) => p.id), [3]);
      // Por fazer, na ordem da data marcada: a de terça antes da de quinta.
      expect(c.aFazer.map((p) => p.id), [2, 1]);
      // Encerradas: as mais recentes primeiro.
      expect(c.encerradas.map((p) => p.id), [5, 4]);
    });

    test(
      'a cobrança em custódia libera a viagem; sem ela, fica bloqueada',
      () async {
        await c.carregar();
        expect(c.paradaPorId(1)!.etapa, EtapaDaParada.pronta);
        expect(c.paradaPorId(2)!.etapa, EtapaDaParada.aguardandoPagamento);
        expect(c.paradaPorId(3)!.etapa, EtapaDaParada.emTransito);
        expect(c.paradaPorId(4)!.etapa, EtapaDaParada.entregue);
        expect(c.paradaPorId(5)!.etapa, EtapaDaParada.cancelada);
        expect(c.prontas, 1);
      },
    );

    test('só consulta a cobrança das viagens agendadas', () async {
      await c.carregar();
      expect(
        servidor.chamadas
            .where((x) => x.caminho.startsWith('pagamentos/'))
            .map((x) => x.caminho),
        unorderedEquals(['pagamentos/11', 'pagamentos/12']),
      );
    });

    test('cobrança que não responde deixa a viagem bloqueada', () async {
      servidor.erro('GET pagamentos/11', 'fora do ar', status: 500);
      await c.carregar();
      expect(c.paradaPorId(1)!.etapa, EtapaDaParada.aguardandoPagamento);
      expect(c.prontas, 0);
    });

    test('o selo conta as viagens em aberto', () async {
      await c.carregar();
      // Pronta, aguardando pagamento e a caminho.
      expect(c.abertas, 3);
    });

    test('lista vazia é pronta, não erro', () async {
      servidor.json('GET transporte/minhas-propostas', {'data': []});
      await c.carregar();
      expect(c.estado, EstadoDaLista.pronto);
      expect(c.paradas, isEmpty);
      expect(c.abertas, 0);
    });

    test(
      'falha na primeira leitura é erro; na silenciosa, mantém a lista',
      () async {
        servidor.erro('GET transporte/minhas-propostas', 'caiu', status: 500);
        await c.carregar();
        expect(c.estado, EstadoDaLista.erro);
        expect(c.erro, 'caiu');

        servidor.json('GET transporte/minhas-propostas', {
          'data': [aceita(1, 11)],
        });
        await c.carregar();
        expect(c.estado, EstadoDaLista.pronto);

        servidor.erro('GET transporte/minhas-propostas', 'caiu', status: 500);
        await c.carregar(silencioso: true);
        expect(c.estado, EstadoDaLista.pronto);
        expect(c.paradas, hasLength(1));
      },
    );

    test('viagem sem data vai para o fim das por fazer', () async {
      servidor.json('GET transporte/minhas-propostas', {
        'data': [
          aceita(1, 11),
          aceita(2, 12, agendadaPara: '2026-10-27T14:00:00.000Z'),
        ],
      });
      await c.carregar();
      expect(c.aFazer.map((p) => p.id), [2, 1]);
    });
  });

  group('detalhe e fechamento', () {
    test('o detalhe sai de GET /coletas/:id', () async {
      servidor.json('GET coletas/11', coletaDaViagem(11));
      final d = await c.carregarDetalhe(11);
      expect(d!.vendedor, 'Plasmar Embalagens');
      expect(d.telefone, '(19) 99999-0000');
    });

    test('sem detalhe, devolve nulo em vez de lançar', () async {
      expect(await c.carregarDetalhe(11), isNull);
    });

    test('o repasse é o que o servidor calculou', () async {
      servidor.json('GET compras/14/transacao', fechamentoDa(14));
      final t = await c.carregarFechamento(14);
      expect(t!.liquidoTransportadoraCentavos, 17820);
    });

    test('antes da entrega não há fechamento', () async {
      servidor.erro(
        'GET compras/11/transacao',
        'Transação não encontrada. A compra ainda não foi finalizada.',
        status: 404,
      );
      expect(await c.carregarFechamento(11), isNull);
    });
  });

  group('iniciarViagem', () {
    test('PATCH status start_transit e relê a rota', () async {
      servidor.json('PATCH coletas/11/status', {'id': 11});
      await c.carregar();
      servidor.chamadas.clear();
      servidor.json('GET transporte/minhas-propostas', {
        'data': [aceita(1, 11, coletaStatus: 'em_transito')],
      });

      final ok = await c.iniciarViagem(c.paradaPorId(1)!);

      expect(ok, isTrue);
      expect(servidor.de('PATCH coletas/11/status').single.corpo, {
        'action': 'start_transit',
      });
      expect(servidor.de('GET transporte/minhas-propostas'), hasLength(1));
      expect(c.paradaPorId(1)!.etapa, EtapaDaParada.emTransito);
      expect(c.agindoEm, isNull);
    });

    test('o servidor recusa: o motivo fica e a rota é relida', () async {
      servidor.erro(
        'PATCH coletas/11/status',
        "Não é possível executar 'start_transit' no status atual "
            "'em_transito'",
      );
      await c.carregar();
      servidor.chamadas.clear();

      final ok = await c.iniciarViagem(c.paradaPorId(1)!);

      expect(ok, isFalse);
      expect(c.erroDeAcao, contains("'em_transito'"));
      expect(servidor.de('GET transporte/minhas-propostas'), hasLength(1));
      c.limparErroDeAcao();
      expect(c.erroDeAcao, isNull);
    });
  });
}
