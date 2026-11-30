import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/coletas_api.dart';
import 'package:rota_verde/core/api/endpoints/compras_api.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/relatorios/data/exportacao.dart';
import 'package:rota_verde/features/relatorios/data/periodo.dart';
import 'package:rota_verde/features/relatorios/data/recolha.dart';
import 'package:rota_verde/features/relatorios/presentation/recolha_detalhe_controller.dart';
import 'package:rota_verde/features/relatorios/presentation/relatorios_controller.dart';

import '../../support/dispositivos.dart';
import '../../support/relatorios_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;

  RelatoriosController criar({int porPagina = 100, int paginasMaximas = 5}) {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final c = RelatoriosController(
      usuarioId: 5,
      coletas: ColetasApi(cliente),
      agora: () => agoraDoRelatorio,
      porPagina: porPagina,
      paginasMaximas: paginasMaximas,
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    servidor = ServidorDeMentira();
  });

  group('a leitura', () {
    test('fica com as coletas da pessoa, vendas, compras e fretes', () async {
      servidor.json('GET coletas', {
        'data': [
          ...coletasDeOutubro(),
          coletaDoRelatorio(
            20,
            geradorId: 2,
            transportadoraId: 5,
            status: 'em_transito',
          ),
        ],
      });
      final c = criar();
      await c.carregar();

      expect(c.estado, EstadoDaLista.pronto);
      expect(c.recolhas.map((r) => r.id), [1, 2, 3, 4, 5, 6, 7, 8, 10, 20]);
      expect(c.recolhas.last.papel, PapelNaRecolha.transportou);
      expect(c.truncado, isFalse);
      final consulta = servidor.de('GET coletas').single.consulta;
      expect(consulta['page'], '1');
      expect(consulta['limit'], '100');
      expect(consulta.containsKey('gerador_id'), isFalse);
    });

    test('abre no mês de agora', () {
      servidor.json('GET coletas', {'data': []});
      expect(criar().periodo, const PeriodoDoRelatorio.mes(2026, 10));
    });

    test('lê as páginas até o fim', () async {
      servidor.rota('GET coletas', (req) {
        final pagina = req.url.queryParameters['page'];
        final lista = pagina == '1'
            ? [coletaDoRelatorio(1), coletaDoRelatorio(2)]
            : [coletaDoRelatorio(3)];
        return jsonResposta({
          'data': lista,
          'meta': {'total': 3, 'page': int.parse(pagina!), 'totalPages': 2},
        });
      });
      final c = criar(porPagina: 2);
      await c.carregar();

      expect(c.recolhas.map((r) => r.id), [1, 2, 3]);
      expect(c.truncado, isFalse);
      expect(servidor.de('GET coletas'), hasLength(2));
    });

    test(
      'se a plataforma tem mais do que cabe, lê as vendas à parte e avisa',
      () async {
        servidor.rota('GET coletas', (req) {
          final q = req.url.queryParameters;
          if (q['gerador_id'] == '5') {
            // As vendas da pessoa, completas: uma já veio na lista geral (1) e
            // outra, mais antiga, só vem por aqui (9).
            return jsonResposta({
              'data': [coletaDoRelatorio(1), coletaDoRelatorio(9)],
              'meta': {'totalPages': 1},
            });
          }
          final primeira = req.url.queryParameters['page'] == '1';
          return jsonResposta({
            'data': primeira
                ? [
                    coletaDoRelatorio(1),
                    coletaDoRelatorio(2, geradorId: 2, compradorId: 5),
                  ]
                // O anúncio novo empurrou o 2 para a página seguinte: a mesma
                // coleta chega duas vezes.
                : [
                    coletaDoRelatorio(2, geradorId: 2, compradorId: 5),
                    coletaDoRelatorio(3, geradorId: 2, transportadoraId: 5),
                  ],
            'meta': {'total': 99, 'totalPages': 50},
          });
        });
        final c = criar(porPagina: 2, paginasMaximas: 2);
        await c.carregar();

        expect(c.truncado, isTrue);
        expect(c.recolhas.map((r) => r.id).toSet(), {1, 2, 3, 9});
        // Cada coleta uma vez só, mesmo a que veio nas duas páginas.
        expect(c.recolhas, hasLength(4));
        // Duas páginas da lista geral e uma das vendas.
        expect(servidor.de('GET coletas'), hasLength(3));
      },
    );

    test(
      'resposta de erro vira estado de erro com a mensagem do servidor',
      () async {
        servidor.erro('GET coletas', 'Servidor fora do ar.', status: 500);
        final c = criar();
        await c.carregar();

        expect(c.estado, EstadoDaLista.erro);
        expect(c.erro, 'Servidor fora do ar.');
      },
    );

    test('a atualização silenciosa que falha mantém o que já estava', () async {
      servidor.json('GET coletas', {'data': coletasDeOutubro()});
      final c = criar();
      await c.carregar();
      servidor.erro('GET coletas', 'Instável.', status: 500);

      await c.carregar(silencioso: true);

      expect(c.estado, EstadoDaLista.pronto);
      expect(c.recolhas, isNotEmpty);
    });

    test(
      'resposta que não é lista de coletas é erro, não tela vazia',
      () async {
        servidor.json('GET coletas', {'qualquer': 'coisa'});
        final c = criar();
        await c.carregar();

        expect(c.estado, EstadoDaLista.erro);
      },
    );
  });

  group('o período e o histórico', () {
    late RelatoriosController c;

    setUp(() async {
      servidor.json('GET coletas', {'data': coletasDeOutubro()});
      c = criar();
      await c.carregar();
    });

    test(
      'o histórico é o do período, da data mais recente para a mais antiga',
      () {
        expect(c.historico.map((r) => r.id), [5, 4, 6, 3, 7, 8, 2, 1]);
        expect(c.quantas(null), 8);
        expect(c.quantas(GrupoDeRecolha.realizada), 5);
        expect(c.quantas(GrupoDeRecolha.pendente), 2);
        expect(c.quantas(GrupoDeRecolha.cancelada), 1);
      },
    );

    test('filtra por estado e por busca, juntos', () {
      c.escolherGrupo(GrupoDeRecolha.realizada);
      expect(c.historico.map((r) => r.id), [4, 3, 8, 2, 1]);

      c.buscar('papelao');
      expect(c.historico.map((r) => r.id), [3, 1]);

      c.escolherGrupo(null);
      // A empresa também entra na busca (o "Buscar empresa" da web).
      c.buscar('vale verde');
      expect(c.historico.map((r) => r.id), [3]);

      c.buscar('nada disso');
      expect(c.historico, isEmpty);
    });

    test('trocar de período zera o filtro e a busca', () {
      c.escolherGrupo(GrupoDeRecolha.cancelada);
      c.buscar('vidro');
      c.escolherPeriodo(const PeriodoDoRelatorio.mes(2026, 9));

      expect(c.grupo, isNull);
      expect(c.busca, '');
      expect(c.historico.map((r) => r.id), [10]);
      expect(c.resumo.realizadas, 1);
    });

    test('os períodos: o mês atual, os meses com recolha e tudo', () {
      expect(c.periodosDisponiveis, const [
        PeriodoDoRelatorio.mes(2026, 10),
        PeriodoDoRelatorio.mes(2026, 9),
        PeriodoDoRelatorio.tudo(),
      ]);
    });

    test('o mês atual aparece mesmo sem recolhas nele', () async {
      servidor.json('GET coletas', {
        'data': [
          coletaDoRelatorio(10, finalizadaEm: '2026-08-10T15:00:00.000Z'),
        ],
      });
      final outro = criar();
      await outro.carregar();

      expect(
        outro.periodosDisponiveis.first,
        const PeriodoDoRelatorio.mes(2026, 10),
      );
      expect(outro.resumo.vazio, isTrue);
    });
  });

  group('o compartilhamento', () {
    test('entrega o CSV do período e o resumo à folha do sistema', () async {
      servidor.json('GET coletas', {'data': coletasDeOutubro()});
      final c = criar();
      await c.carregar();
      final folha = CompartilhadorDeMentira();

      expect(await c.compartilhar(folha), isTrue);

      final enviado = folha.enviados.single;
      expect(enviado.nome, 'relatorio-rota-verde-2026-10.csv');
      expect(enviado.mime, 'text/csv');
      expect(utf8.decode(enviado.bytes.sublist(3)), startsWith('Anúncio;'));
      expect(enviado.texto, contains('Relatório Rota Verde · Outubro de 2026'));
      expect(c.erroDeAcao, isNull);
    });

    test('entrega o PDF do período e o resumo à folha do sistema', () async {
      servidor.json('GET coletas', {'data': coletasDeOutubro()});
      final c = criar();
      await c.carregar();
      final folha = CompartilhadorDeMentira();

      expect(
        await c.compartilhar(
          folha,
          formato: FormatoDoRelatorio.pdf,
          agora: DateTime(2026, 10, 30),
        ),
        isTrue,
      );

      final enviado = folha.enviados.single;
      expect(enviado.nome, 'relatorio-rota-verde-2026-10.pdf');
      expect(enviado.mime, 'application/pdf');
      expect(String.fromCharCodes(enviado.bytes.take(5)), '%PDF-');
      expect(enviado.texto, contains('Relatório Rota Verde · Outubro de 2026'));
      expect(c.erroDeAcao, isNull);
    });

    test('se a folha falha, diz por quê e libera o botão', () async {
      servidor.json('GET coletas', {'data': coletasDeOutubro()});
      final c = criar();
      await c.carregar();
      final folha = CompartilhadorDeMentira()..erro = Exception('sem espaço');

      expect(await c.compartilhar(folha), isFalse);

      expect(c.erroDeAcao, 'Não foi possível compartilhar o relatório.');
      expect(c.compartilhando, isFalse);
    });
  });

  group('o detalhe de uma recolha', () {
    RecolhaDetalheController detalhe(Map<String, dynamic> coleta) {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      final d = RecolhaDetalheController(
        recolha: Recolha.de(Oferta.fromJson(coleta), 5)!,
        coletas: ColetasApi(cliente),
        compras: ComprasApi(cliente),
      );
      addTearDown(d.dispose);
      return d;
    }

    test('recolhida: lê as partes e o fechamento da compra', () async {
      servidor
        ..json('GET coletas/1', {
          ...coletasDeOutubro().first,
          'comprador': {'nomeCompleto': 'Coop. Recicla Norte'},
          'transportadora': null,
          'disponibilidades': [],
        })
        ..json('GET compras/1/transacao', transacaoDeVenda());
      final d = detalhe(coletasDeOutubro().first);
      await d.carregar();

      expect(d.detalhe?.compradorNome, 'Coop. Recicla Norte');
      expect(d.transacao?.valorCompraCentavos, 115200);
      expect(d.transacao?.comissaoVendedorCentavos, 2304);
      expect(d.erroDosValores, isNull);
    });

    test(
      'só a recolhida tem valores: as outras nem pedem o fechamento',
      () async {
        servidor.json('GET coletas/5', {
          ...coletasDeOutubro()[4],
          'comprador': null,
          'disponibilidades': [],
        });
        final d = detalhe(coletasDeOutubro()[4]);
        await d.carregar();

        expect(d.temValores, isFalse);
        expect(servidor.de('GET compras/5/transacao'), isEmpty);
      },
    );

    test(
      'se o fechamento falha, a ficha continua e diz o que faltou',
      () async {
        servidor
          ..json('GET coletas/1', {
            ...coletasDeOutubro().first,
            'comprador': {'nomeCompleto': 'Coop. Recicla Norte'},
            'disponibilidades': [],
          })
          ..erro(
            'GET compras/1/transacao',
            'Transação não encontrada.',
            status: 404,
          );
        final d = detalhe(coletasDeOutubro().first);
        await d.carregar();

        expect(d.transacao, isNull);
        expect(
          d.erroDosValores,
          'Não foi possível carregar os valores desta recolha.',
        );
        expect(d.detalhe?.compradorNome, 'Coop. Recicla Norte');

        // Tentar de novo, agora com a rota respondendo.
        servidor.json('GET compras/1/transacao', transacaoDeVenda());
        await d.recarregarValores();
        expect(d.transacao, isNotNull);
        expect(d.erroDosValores, isNull);
      },
    );

    test('se o detalhe falha, os valores aparecem mesmo assim', () async {
      servidor.json('GET compras/1/transacao', transacaoDeVenda());
      final d = detalhe(coletasDeOutubro().first);
      await d.carregar();

      expect(d.detalhe, isNull);
      expect(d.carregandoDetalhe, isFalse);
      expect(d.transacao, isNotNull);
    });
  });
}
