import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/coletas_api.dart';
import 'package:rota_verde/core/api/endpoints/compras_api.dart';
import 'package:rota_verde/core/api/endpoints/pagamentos_api.dart';
import 'package:rota_verde/features/compra/data/etapa_compra.dart';
import 'package:rota_verde/features/compra/data/proposta.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart';

import '../../support/ofertas.dart';
import '../../support/servidor_de_mentira.dart';

/// Coleta no formato do servidor (valores em reais).
Map<String, dynamic> coleta(
  int id, {
  required String status,
  int? comprador = 1,
  String? logistica,
  String? agendadaPara,
  String atualizadoEm = '2026-10-25T10:00:00.000Z',
  String titulo = 'Aparas de PEAD',
}) => ofertaJson(
  id: id,
  titulo: titulo,
  status: status,
  preco: 2220,
  frete: 180,
  compradorId: comprador,
  tipoLogistica: logistica,
  agendadaPara: agendadaPara,
  atualizadoEm: atualizadoEm,
);

Map<String, dynamic> custodia(int coletaId) => {
  'id': 70 + coletaId,
  'coletaId': coletaId,
  'situacao': 'em_custodia',
  'meio': 'pix',
  'simulado': true,
  'valorMaterial': '2220.00',
  'comissaoComprador': '22.20',
  'valorTotal': '2422.20',
};

void main() {
  late ServidorDeMentira servidor;

  MinhasComprasController criar() {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final c = MinhasComprasController(
      usuarioId: 1,
      coletas: ColetasApi(cliente),
      compras: ComprasApi(cliente),
      pagamentos: PagamentosApi(cliente),
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() => servidor = ServidorDeMentira());

  group('compras', () {
    test('fica só com as coletas em que a pessoa é a compradora', () async {
      servidor.json('GET coletas', {
        'data': [
          coleta(1, status: 'negociando'),
          coleta(2, status: 'disponivel', comprador: null),
          coleta(3, status: 'agendada', comprador: 9),
          coleta(4, status: 'finalizada'),
        ],
      });
      final c = criar();
      await c.carregar();

      expect(c.estado, EstadoDaLista.pronto);
      expect(c.todas.map((o) => o.id), [1, 4]);
    });

    test('as mais recentes vêm primeiro', () async {
      servidor.json('GET coletas', {
        'data': [
          coleta(
            1,
            status: 'negociando',
            atualizadoEm: '2026-10-20T10:00:00.000Z',
          ),
          coleta(
            2,
            status: 'negociando',
            atualizadoEm: '2026-10-25T10:00:00.000Z',
          ),
          coleta(
            3,
            status: 'negociando',
            atualizadoEm: '2026-10-22T10:00:00.000Z',
          ),
        ],
      });
      final c = criar();
      await c.carregar();

      expect(c.todas.map((o) => o.id), [2, 3, 1]);
    });

    test('o filtro vale só para a lista, sem nova chamada', () async {
      servidor.json('GET coletas', {
        'data': [
          coleta(1, status: 'negociando'),
          coleta(2, status: 'em_transito'),
          coleta(3, status: 'finalizada'),
        ],
      });
      final c = criar();
      await c.carregar();
      c.escolherFiltro(FiltroDeCompras.emTransito);

      expect(c.visiveis.map((o) => o.id), [2]);
      expect(servidor.de('GET coletas'), hasLength(1));
    });

    test('uma linha ilegível não derruba as outras', () async {
      servidor.json('GET coletas', {
        'data': [
          {'id': 'quebrado'},
          coleta(1, status: 'negociando'),
        ],
      });
      final c = criar();
      await c.carregar();

      expect(c.todas.map((o) => o.id), [1]);
    });

    test('erro na primeira carga mostra a mensagem do servidor', () async {
      servidor.erro('GET coletas', 'Sessão expirada.', status: 403);
      final c = criar();
      await c.carregar();

      expect(c.estado, EstadoDaLista.erro);
      expect(c.erro, 'Sessão expirada.');
    });

    test('recarga silenciosa que falha mantém a lista que já estava', () async {
      servidor.json('GET coletas', {
        'data': [coleta(1, status: 'negociando')],
      });
      final c = criar();
      await c.carregar();

      servidor.erro('GET coletas', 'Sem conexão.', status: 403);
      await c.carregar(silencioso: true);

      expect(c.estado, EstadoDaLista.pronto);
      expect(c.todas, hasLength(1));
    });
  });

  group('pagamento', () {
    test('só consulta a cobrança de quem está na etapa de pagamento', () async {
      servidor
        ..json('GET coletas', {
          'data': [
            coleta(1, status: 'negociando'),
            coleta(2, status: 'agendada', logistica: 'terceirizada'),
            coleta(3, status: 'agendada', logistica: 'retirada'),
          ],
        })
        ..json('GET pagamentos/2', custodia(2))
        ..json('GET pagamentos/3', null);
      final c = criar();
      await c.carregar();

      expect(servidor.de('GET pagamentos/1'), isEmpty);
      expect(servidor.de('GET pagamentos/2'), hasLength(1));
      expect(servidor.de('GET pagamentos/3'), hasLength(1));
    });

    test('paga e em custódia não pede mais ação; sem pagar, pede', () async {
      servidor
        ..json('GET coletas', {
          'data': [
            coleta(1, status: 'negociando'),
            coleta(2, status: 'agendada', logistica: 'terceirizada'),
            coleta(3, status: 'agendada', logistica: 'retirada'),
          ],
        })
        ..json('GET pagamentos/2', custodia(2))
        ..json('GET pagamentos/3', null);
      final c = criar();
      await c.carregar();
      final por = {for (final o in c.todas) o.id: o};

      expect(c.pago(por[2]!), isTrue);
      expect(c.pedeAcao(por[2]!), isFalse);
      expect(c.pago(por[3]!), isFalse);
      expect(c.pedeAcao(por[3]!), isTrue);
      // Escolher a data (1) e pagar sem ter pago (3) pedem; a paga (2), não.
      expect(c.pedemAcao, 2);
    });

    test(
      'sem resposta da cobrança, a compra segue pedindo o pagamento',
      () async {
        servidor
          ..json('GET coletas', {
            'data': [coleta(5, status: 'agendada', logistica: 'terceirizada')],
          })
          ..erro('GET pagamentos/5', 'Fora do ar.', status: 404);
        final c = criar();
        await c.carregar();

        expect(c.pago(c.todas.single), isFalse);
        expect(c.pedeAcao(c.todas.single), isTrue);
      },
    );
  });

  group('propostas', () {
    Map<String, dynamic> proposta(int id, String status) => {
      'id': id,
      'coletaId': 3,
      'valorProposto': '960.00',
      'status': status,
      'rodada': 1,
      'coleta': {
        'id': 3,
        'precoSugerido': '1050.00',
        'quantidadeEstimada': 'Aprox. 600 kg',
        'materiais': [
          {'categoria': 'plastico', 'descricao': 'Aparas de PEBD'},
        ],
        'gerador': {'nomeCompleto': 'EcoPack Indústria'},
      },
    };

    test(
      'lê valor, anúncio e vendedor, e conta as que esperam resposta',
      () async {
        servidor.json('GET compras/minhas-propostas', {
          'data': [
            proposta(1, 'contra_proposta'),
            proposta(2, 'pendente'),
            proposta(3, 'aceita'),
            proposta(4, 'recusada'),
          ],
        });
        final c = criar();
        await c.carregarPropostas();

        expect(c.propostasCarregadas, isTrue);
        final primeira = c.propostas.first;
        expect(primeira.valorCentavos, 96000);
        expect(primeira.anunciadoCentavos, 105000);
        expect(primeira.titulo, 'Aparas de PEBD');
        expect(primeira.vendedor, 'EcoPack Indústria');
        expect(primeira.status, StatusProposta.contraProposta);
        expect(c.propostasEmAberto, 2);
      },
    );

    test('erro guarda a mensagem e não marca como carregada', () async {
      servidor.erro('GET compras/minhas-propostas', 'Sem acesso.', status: 403);
      final c = criar();
      await c.carregarPropostas();

      expect(c.propostasCarregadas, isFalse);
      expect(c.erroPropostas, 'Sem acesso.');
    });
  });
}
