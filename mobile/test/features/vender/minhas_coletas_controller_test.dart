import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/coletas_api.dart';
import 'package:rota_verde/core/api/endpoints/compras_api.dart';
import 'package:rota_verde/core/api/endpoints/pagamentos_api.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import 'package:rota_verde/features/vender/data/etapa_venda.dart';
import 'package:rota_verde/features/vender/presentation/minhas_coletas_controller.dart';

import '../../support/servidor_de_mentira.dart';
import '../../support/vendas_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;
  final agora = DateTime(2026, 10, 25, 12);

  MinhasColetasController criar() {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final c = MinhasColetasController(
      usuarioId: 2,
      coletas: ColetasApi(cliente),
      compras: ComprasApi(cliente),
      pagamentos: PagamentosApi(cliente),
      agora: () => agora,
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('GET compras/propostas-recebidas', {'data': []})
      ..json('GET coletas', {'data': []});
  });

  group('os anúncios', () {
    test('pede à API só os do vendedor e ainda confere o dono', () async {
      servidor.json('GET coletas', {
        'data': [
          anuncio(1, status: 'disponivel', titulo: 'Meu'),
          // Não devia vir, mas a rota é pública: o app não confia.
          ofertaDeOutro(),
        ],
      });
      final c = criar();
      await c.carregar();

      expect(c.todas.map((o) => o.id), [1]);
      final consulta = servidor.de('GET coletas').first.consulta;
      expect(consulta['gerador_id'], '2');
      expect(consulta['limit'], '100');
    });

    test('as mais recentes vêm primeiro', () async {
      servidor.json('GET coletas', {
        'data': [
          anuncio(
            1,
            status: 'disponivel',
            titulo: 'a',
            atualizadoEm: '2026-10-20T10:00:00.000Z',
          ),
          anuncio(
            2,
            status: 'disponivel',
            titulo: 'b',
            atualizadoEm: '2026-10-25T10:00:00.000Z',
          ),
        ],
      });
      final c = criar();
      await c.carregar();

      expect(c.todas.map((o) => o.id), [2, 1]);
    });

    test('o filtro vale só para a lista', () async {
      servidor.json('GET coletas', {
        'data': [
          anuncio(1, status: 'disponivel', titulo: 'a'),
          anuncio(2, status: 'negociando', titulo: 'b'),
        ],
      });
      final c = criar();
      await c.carregar();
      c.escolherFiltro(FiltroDeColetas.negociando);

      expect(c.visiveis.map((o) => o.id), [2]);
      expect(servidor.de('GET coletas'), hasLength(1));
    });

    test('erro na primeira carga mostra a mensagem do servidor', () async {
      servidor.erro('GET coletas', 'Sessão expirada.', status: 403);
      final c = criar();
      await c.carregar();

      expect(c.estado, EstadoDaLista.erro);
      expect(c.erro, 'Sessão expirada.');
    });

    test('recarga silenciosa que falha mantém a lista', () async {
      servidor.json('GET coletas', {
        'data': [anuncio(1, status: 'disponivel', titulo: 'a')],
      });
      final c = criar();
      await c.carregar();
      servidor.erro('GET coletas', 'Sem conexão.', status: 403);
      await c.carregar(silencioso: true);

      expect(c.estado, EstadoDaLista.pronto);
      expect(c.todas, hasLength(1));
    });
  });

  group('pagamento e entrega', () {
    setUp(() {
      servidor.json('GET coletas', {
        'data': [
          anuncio(
            1,
            status: 'agendada',
            titulo: 'paga',
            comprador: 9,
            logistica: 'terceirizada',
          ),
          anuncio(
            2,
            status: 'agendada',
            titulo: 'sem pagar',
            comprador: 9,
            logistica: 'retirada',
          ),
          anuncio(3, status: 'disponivel', titulo: 'livre'),
        ],
      });
    });

    test('só consulta a cobrança dos anúncios agendados', () async {
      servidor
        ..json('GET pagamentos/1', custodiaDa(1))
        ..json('GET pagamentos/2', null);
      final c = criar();
      await c.carregar();

      expect(servidor.de('GET pagamentos/1'), hasLength(1));
      expect(servidor.de('GET pagamentos/2'), hasLength(1));
      expect(servidor.de('GET pagamentos/3'), isEmpty);
    });

    test(
      'em custódia libera a entrega; sem pagar, ela fica bloqueada',
      () async {
        servidor
          ..json('GET pagamentos/1', custodiaDa(1))
          ..json('GET pagamentos/2', null);
        final c = criar();
        await c.carregar();

        expect(c.etapa(c.coletaPorId(1)!), EtapaDaVenda.iniciarEntrega);
        expect(c.etapa(c.coletaPorId(2)!), EtapaDaVenda.aguardandoPagamento);
      },
    );

    test('sem resposta da cobrança, a entrega segue bloqueada', () async {
      servidor
        ..json('GET pagamentos/1', custodiaDa(1))
        ..erro('GET pagamentos/2', 'Fora do ar.', status: 404);
      final c = criar();
      await c.carregar();

      expect(c.pago(c.coletaPorId(2)!), isFalse);
    });

    test(
      'o selo conta compras a aceitar, entregas a iniciar e propostas',
      () async {
        servidor
          ..json('GET pagamentos/1', custodiaDa(1))
          ..json('GET pagamentos/2', null)
          ..json('GET coletas', {
            'data': [
              anuncio(1, status: 'agendada', titulo: 'paga', comprador: 9),
              anuncio(2, status: 'agendada', titulo: 'sem pagar', comprador: 9),
              anuncio(
                4,
                status: 'negociando',
                titulo: 'aceitar',
                comprador: 9,
                agendadaPara: '2026-10-29T09:00:00.000Z',
              ),
            ],
          })
          ..json('GET compras/propostas-recebidas', {
            'data': [
              propostaRecebida(10, coletaId: 5),
              propostaRecebida(11, coletaId: 5, status: 'recusada'),
            ],
          });
        final c = criar();
        await c.carregar();

        // 1 entrega a iniciar + 1 compra a aceitar + 1 proposta em aberto.
        expect(c.pedemAcao, 3);
        expect(c.comprasAAceitar.map((o) => o.id), [4]);
        expect(c.vendasEmAndamento.map((o) => o.id).toSet(), {1, 2});
      },
    );
  });

  group('propostas', () {
    setUp(() {
      servidor.json('GET compras/propostas-recebidas', {
        'data': [
          propostaRecebida(10, coletaId: 1),
          propostaRecebida(
            11,
            coletaId: 1,
            expiraEm: '2026-10-25T10:00:00.000Z',
          ),
          propostaRecebida(12, coletaId: 1, status: 'aceita'),
          propostaRecebida(13, coletaId: 2),
        ],
      });
    });

    test('separa as que ainda dá para responder do histórico', () async {
      final c = criar();
      await c.carregar();

      expect(c.propostasEmAberto.map((p) => p.id), [10, 13]);
      expect(c.propostasDoHistorico.map((p) => p.id), [11, 12]);
      expect(c.pendentesDe(1), 1);
      expect(c.pendentesDe(2), 1);
    });

    test('a contraproposta aberta separa o que espera o comprador', () async {
      servidor.json('GET compras/propostas-recebidas', {
        'data': [
          propostaRecebida(10, coletaId: 1),
          propostaRecebida(
            14,
            coletaId: 1,
            status: 'contra_proposta',
            contraproposta: rodadaJson(21),
          ),
          propostaRecebida(
            15,
            coletaId: 1,
            status: 'contra_proposta',
            contraproposta: rodadaJson(22, status: 'aceita'),
          ),
        ],
        'maxRodadas': 4,
      });
      final c = criar();
      await c.carregar();

      expect(c.maxRodadas, 4);
      expect(c.propostasEmAberto.map((p) => p.id), [10]);
      expect(c.propostasAguardandoComprador.map((p) => p.id), [14]);
      expect(c.propostasDoHistorico.map((p) => p.id), [15]);
      // Esperar o comprador não pede nada do vendedor.
      expect(c.pedemAcao, 1);
    });

    test('contrapropor manda o valor ligado à proposta e recarrega', () async {
      servidor.json('POST compras/1/proposta', {'id': 21, 'rodada': 2});
      final c = criar();
      await c.carregar();
      final p = c.propostasEmAberto.first;

      expect(
        await c.contrapropor(
          p,
          valorCentavos: 90000,
          justificativa: 'Prensado',
        ),
        isTrue,
      );
      expect(servidor.de('POST compras/1/proposta').single.corpo, {
        'valorProposto': 900,
        'justificativa': 'Prensado',
        'negociacaoPaiId': 10,
      });
      expect(
        servidor.de('GET compras/propostas-recebidas').length,
        greaterThanOrEqualTo(2),
      );
    });

    test('as rodadas: lidas da rota, ou nulas se ela falhar', () async {
      servidor.json(
        'GET compras/negociacao/10/rodadas',
        historicoJson([rodadaJson(21), rodadaJson(10, rodada: 1)]),
      );
      final c = criar();
      final h = await c.carregarRodadas(10);
      expect([for (final r in h!.rodadas) r.rodada], [1, 2]);

      servidor.erro(
        'GET compras/negociacao/10/rodadas',
        'Proibido',
        status: 403,
      );
      expect(await c.carregarRodadas(10), isNull);
    });

    test('erro nas propostas não derruba a lista de anúncios', () async {
      servidor.erro(
        'GET compras/propostas-recebidas',
        'Sem acesso.',
        status: 403,
      );
      servidor.json('GET coletas', {
        'data': [anuncio(1, status: 'disponivel', titulo: 'a')],
      });
      final c = criar();
      await c.carregar();

      expect(c.estado, EstadoDaLista.pronto);
      expect(c.propostasCarregadas, isFalse);
      expect(c.erroPropostas, 'Sem acesso.');
    });
  });

  group('as ações do vendedor', () {
    setUp(() {
      servidor.json('GET coletas', {
        'data': [
          anuncio(
            4,
            status: 'negociando',
            titulo: 'aceitar',
            comprador: 9,
            agendadaPara: '2026-10-29T09:00:00.000Z',
          ),
        ],
      });
      servidor.json('GET compras/propostas-recebidas', {
        'data': [propostaRecebida(10, coletaId: 4)],
      });
    });

    test('aceitar proposta chama a rota certa e recarrega', () async {
      servidor.json('PATCH compras/negociacao/10/aceitar', {'message': 'ok'});
      final c = criar();
      await c.carregar();
      final ok = await c.aceitarProposta(c.propostasEmAberto.single);

      expect(ok, isTrue);
      expect(servidor.de('PATCH compras/negociacao/10/aceitar'), hasLength(1));
      expect(servidor.de('GET coletas').length, greaterThanOrEqualTo(2));
      expect(c.agindoEm, isNull);
    });

    test('recusar proposta', () async {
      servidor.json('PATCH compras/negociacao/10/recusar', {'message': 'ok'});
      final c = criar();
      await c.carregar();

      expect(await c.recusarProposta(c.propostasEmAberto.single), isTrue);
      expect(servidor.de('PATCH compras/negociacao/10/recusar'), hasLength(1));
    });

    test('a recusa do servidor vira mensagem e não recarrega', () async {
      servidor.erro(
        'PATCH compras/negociacao/10/aceitar',
        'Esta proposta expirou',
      );
      final c = criar();
      await c.carregar();
      final ok = await c.aceitarProposta(c.propostasEmAberto.single);

      expect(ok, isFalse);
      expect(c.erroDeAcao, 'Esta proposta expirou');
      expect(servidor.de('GET coletas'), hasLength(1));
      expect(c.agindoEm, isNull);
    });

    test('aceitar e recusar a compra mandam {aceitar} certo', () async {
      servidor.json('PATCH compras/4/responder-compra', {'message': 'ok'});
      final c = criar();
      await c.carregar();
      final compra = c.comprasAAceitar.single;

      expect(await c.responderCompra(compra, aceitar: true), isTrue);
      expect(await c.responderCompra(compra, aceitar: false), isTrue);
      expect(
        servidor.de('PATCH compras/4/responder-compra').map((x) => x.corpo),
        [
          {'aceitar': true},
          {'aceitar': false},
        ],
      );
    });

    test(
      'iniciar entrega e cancelar anúncio usam as ações do servidor',
      () async {
        servidor.json('PATCH coletas/4/status', {'status': 'em_transito'});
        final c = criar();
        await c.carregar();
        final o = c.todas.single;

        await c.iniciarEntrega(o);
        await c.cancelarAnuncio(o);
        expect(servidor.de('PATCH coletas/4/status').map((x) => x.corpo), [
          {'action': 'start_transit'},
          {'action': 'cancel'},
        ]);
      },
    );

    test('o servidor recusar iniciar a entrega mostra o motivo', () async {
      servidor.erro(
        'PATCH coletas/4/status',
        'A entrega só começa depois que o comprador paga.',
      );
      final c = criar();
      await c.carregar();

      expect(await c.iniciarEntrega(c.todas.single), isFalse);
      expect(c.erroDeAcao, 'A entrega só começa depois que o comprador paga.');
    });
  });
}

/// Um anúncio de outro vendedor (geradorId 99), para provar o filtro do app.
Map<String, dynamic> ofertaDeOutro() => {
  ...anuncio(50, status: 'disponivel', titulo: 'de outro'),
  'geradorId': 99,
};
