import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/features/admin/presentation/pedidos_screen.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/navegacao_do_shell.dart';

import '../../support/admin_de_mentira.dart';
import '../../support/dispositivos.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;
  late CompartilhadorDeMentira folha;
  final agora = DateTime.utc(2026, 10, 26, 12);

  setUp(() {
    servidor = servidorDoAdmin();
  });

  Future<void> abrir(WidgetTester tester) async {
    folha = await abrirNoAdmin(
      tester,
      servidor,
      PedidosScreen(atualizarACada: null, agora: () => agora),
      envolver: (filho) => NavegacaoDoShell(
        irPara: (_) {},
        abaAtiva: AbaId.pedidos,
        child: Scaffold(body: filho),
      ),
    );
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Chamada ultima() => servidor.de('GET admin/pedidos').last;

  group('a lista de pedidos', () {
    testWidgets(
      'cada pedido mostra número, status, partes, valores e pagamento',
      (tester) async {
        await abrir(tester);

        expect(find.text('Pedidos'), findsOneWidget);
        expect(find.text('PED-000012'), findsOneWidget);
        expect(find.text('PED-000011'), findsOneWidget);
        // Status em palavras (no cartão e na ficha).
        expect(find.text('Aguardando pagamento'), findsWidgets);
        expect(find.text('Em transporte'), findsWidgets);
        expect(find.text('Aparas de PEAD'), findsNWidgets(2));
        expect(
          find.text('Coop. Recicla Norte compra de Plasmar Embalagens'),
          findsNWidgets(2),
        );
        expect(
          find.text(
            'Material R\$ 2.220,50 · frete R\$ 180,00 · Transportadora',
          ),
          findsNWidgets(2),
        );
        expect(
          find.text('Pagamento aguardando · Pix · R\$ 2.400,50'),
          findsOneWidget,
        );
        expect(
          find.text('Pagamento em custódia · Crédito · R\$ 900,00'),
          findsOneWidget,
        );
        expect(find.text('NF-e emitido · MTR pendente'), findsOneWidget);
        expect(find.text('Mostrando 2 de 2'), findsOneWidget);
        await desmontarAdmin(tester);
      },
    );

    testWidgets(
      'a primeira leitura leva a página, o tamanho e o período de 90 dias',
      (tester) async {
        await abrir(tester);
        final c = servidor.de('GET admin/pedidos').single;
        expect(c.consulta['pagina'], '1');
        expect(c.consulta['tamanho'], '25');
        expect(
          c.consulta['desde'],
          agora.subtract(const Duration(days: 90)).toIso8601String(),
        );
        expect(c.consulta.containsKey('busca'), isFalse);
        expect(c.consulta.containsKey('status'), isFalse);
        await desmontarAdmin(tester);
      },
    );

    testWidgets('as fichas contam por status, e tocar numa filtra', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.text('Todos · 7'), findsOneWidget);
      await tocarFicha(tester, 'Aguardando pagamento · 2');
      expect(ultima().consulta['status'], 'aguardando_pagamento');
      // Tocar de novo tira o filtro.
      await tocarFicha(tester, 'Aguardando pagamento · 2');
      expect(ultima().consulta.containsKey('status'), isFalse);
      await desmontarAdmin(tester);
    });

    testWidgets('a busca vai por texto, ao tocar em "Buscar" no teclado', (
      tester,
    ) async {
      await abrir(tester);
      await tester.enterText(find.byType(TextField), '  PED-000012 ');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(ultima().consulta['busca'], 'PED-000012');
      expect(ultima().consulta['pagina'], '1');
      await desmontarAdmin(tester);
    });

    testWidgets('filtros: transporte e período', (tester) async {
      await abrir(tester);
      await tocar(tester, find.byIcon(Icons.tune_rounded));
      expect(find.text('Filtrar pedidos'), findsOneWidget);
      await tocar(tester, find.text('Transportadora'));
      await tocar(tester, find.text('Últimos 7 dias'));
      await tocar(tester, find.text('Aplicar'));
      final c = ultima();
      expect(c.consulta['logistica'], 'terceirizada');
      expect(
        c.consulta['desde'],
        agora.subtract(const Duration(days: 7)).toIso8601String(),
      );
      await desmontarAdmin(tester);
    });

    testWidgets('"Desde o início" não manda período', (tester) async {
      await abrir(tester);
      await tocar(tester, find.byIcon(Icons.tune_rounded));
      await tocar(tester, find.text('Desde o início'));
      await tocar(tester, find.text('Aplicar'));
      expect(ultima().consulta.containsKey('desde'), isFalse);
      await desmontarAdmin(tester);
    });

    testWidgets('"Carregar mais" traz a página seguinte', (tester) async {
      servidor.rota('GET admin/pedidos', (r) {
        final pagina = r.url.queryParameters['pagina'];
        final itens = pagina == '2'
            ? [pedidoJson(10)]
            : [pedidoJson(12), pedidoJson(11)];
        return http.Response.bytes(
          utf8.encode(jsonEncode(pedidosJson(itens, total: 3))),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await abrir(tester);
      expect(find.text('Mostrando 2 de 3'), findsOneWidget);
      await tocar(tester, find.text('Carregar mais'));
      expect(ultima().consulta['pagina'], '2');
      expect(find.text('PED-000010'), findsOneWidget);
      expect(find.text('Mostrando 3 de 3'), findsOneWidget);
      expect(find.text('Carregar mais'), findsNothing);
      await desmontarAdmin(tester);
    });

    testWidgets('sem pedido nenhum, diz que a lista está vazia', (
      tester,
    ) async {
      servidor.json('GET admin/pedidos', pedidosJson([]));
      await abrir(tester);
      expect(find.text('Nenhum pedido'), findsOneWidget);
      expect(find.text('Nenhum pedido com esses filtros.'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets(
      'rastreio de pedidos sem tabela: diz o que falta, não "vazio"',
      (tester) async {
        servidor.json(
          'GET admin/pedidos',
          pedidosJson(
            [],
            disponivel: false,
            motivo: 'A tabela pedido ainda não existe.',
          ),
        );
        await abrir(tester);
        expect(
          find.text('Rastreio de pedidos ainda não ativo'),
          findsOneWidget,
        );
        expect(find.text('A tabela pedido ainda não existe.'), findsOneWidget);
        expect(find.text('Nenhum pedido'), findsNothing);
        await desmontarAdmin(tester);
      },
    );

    testWidgets('403: sem acesso', (tester) async {
      servidor.erro('GET admin/pedidos', 'Acesso restrito.', status: 403);
      await abrir(tester);
      expect(find.text('Sem acesso ao painel'), findsOneWidget);
      expect(find.text('PED-000012'), findsNothing);
      await desmontarAdmin(tester);
    });
  });

  group('sincronizar e exportar', () {
    testWidgets('sincronizar confere as compras e lê a lista de novo', (
      tester,
    ) async {
      servidor.json('POST admin/pedidos/sincronizar', {
        'verificadas': 4,
        'criados': 1,
        'atualizados': 2,
        'encerrados': 0,
        'ativo': true,
        'ultimoErro': null,
      });
      await abrir(tester);
      await tocar(tester, find.text('Sincronizar'));
      expect(servidor.de('POST admin/pedidos/sincronizar'), hasLength(1));
      expect(
        find.text(
          'Sincronizado: 4 compras verificadas, 1 pedidos novos, 2 atualizados, 0 encerrados.',
        ),
        findsOneWidget,
      );
      expect(servidor.de('GET admin/pedidos'), hasLength(2));
      await desmontarAdmin(tester);
    });

    testWidgets('rastreio desligado: o aviso diz o motivo, em vermelho', (
      tester,
    ) async {
      servidor.json('POST admin/pedidos/sincronizar', {
        'verificadas': 0,
        'ativo': false,
        'ultimoErro': 'Tabela pedido ausente.',
      });
      await abrir(tester);
      await tocar(tester, find.text('Sincronizar'));
      expect(find.text('Não deu certo'), findsOneWidget);
      expect(find.text('Tabela pedido ausente.'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('sincronizar que falha mostra a mensagem do servidor', (
      tester,
    ) async {
      servidor.erro(
        'POST admin/pedidos/sincronizar',
        'Banco fora do ar.',
        status: 500,
      );
      await abrir(tester);
      await tocar(tester, find.text('Sincronizar'));
      expect(find.text('Banco fora do ar.'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets(
      'exportar manda os filtros da tela e abre a folha de compartilhamento',
      (tester) async {
        servidor.rota(
          'GET admin/pedidos/exportar',
          (_) => http.Response.bytes(utf8.encode('numero\nPED-000012'), 200),
        );
        await abrir(tester);
        await tocarFicha(tester, 'Aguardando pagamento · 2');
        await tocar(tester, find.text('Exportar CSV'));
        final c = servidor.de('GET admin/pedidos/exportar').single;
        expect(c.consulta['status'], 'aguardando_pagamento');
        expect(
          c.consulta.containsKey('pagina'),
          isFalse,
          reason: 'exporta tudo',
        );
        expect(folha.enviados.single.mime, 'text/csv');
        expect(folha.enviados.single.nome, startsWith('pedidos-'));
        await desmontarAdmin(tester);
      },
    );

    testWidgets('exportação recusada: o aviso aparece e nada é compartilhado', (
      tester,
    ) async {
      servidor.erro(
        'GET admin/pedidos/exportar',
        'Acesso restrito.',
        status: 403,
      );
      await abrir(tester);
      await tocar(tester, find.text('Exportar CSV'));
      expect(find.text('Acesso restrito.'), findsOneWidget);
      expect(folha.enviados, isEmpty);
      await desmontarAdmin(tester);
    });
  });

  group('o pedido aberto', () {
    Future<void> abrirPedido(WidgetTester tester) async {
      await abrir(tester);
      await tocar(tester, find.text('PED-000012').first);
    }

    testWidgets('abre pelo toque e mostra situação, andamento e abas', (
      tester,
    ) async {
      await abrirPedido(tester);
      expect(servidor.de('GET admin/pedidos/12'), hasLength(1));
      expect(find.text('Pedido'), findsOneWidget);
      expect(find.text('PED-000012'), findsWidgets);
      expect(
        find.text(
          'Coop. Recicla Norte compra de Plasmar Embalagens · Aparas de PEAD',
        ),
        findsOneWidget,
      );
      expect(find.text('Situação'), findsOneWidget);
      expect(find.text('Preço fixo aceito'), findsOneWidget);
      // O andamento: cada etapa em palavras.
      expect(find.text('Andamento'), findsOneWidget);
      expect(find.text('etapa atual'), findsOneWidget);
      expect(find.text('a fazer'), findsWidgets);
      // As nove abas.
      for (final aba in [
        'Geral',
        'Vendedor',
        'Comprador',
        'Transporte',
        'Entrega',
        'Pagamento',
        'Comissão',
        'Documentos',
        'Histórico',
      ]) {
        await tocarFicha(tester, aba);
        expect(find.text(aba), findsWidgets, reason: aba);
      }
      await desmontarAdmin(tester);
    });

    testWidgets('a aba Pagamento mostra a cobrança e as transições', (
      tester,
    ) async {
      await abrirPedido(tester);
      await tocarFicha(tester, 'Pagamento');
      // O título do bloco é um texto com duas partes (título e nota).
      expect(
        find.textContaining('Cobrança #7', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('R\$ 2.422,70'), findsOneWidget);
      expect(find.text('visa final 4242 · 3x'), findsOneWidget);
      expect(find.text('em_custodia'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets(
      'baixar o DANFE abre a folha de compartilhamento com o nome "simulada"',
      (tester) async {
        servidor.rota(
          'GET admin/pedidos/12/documentos/31/pdf',
          (_) => http.Response.bytes([37, 80, 68, 70], 200),
        );
        await abrirPedido(tester);
        await tocarFicha(tester, 'Documentos');
        await tocar(tester, find.text('Baixar DANFE (PDF)'));
        expect(
          servidor.de('GET admin/pedidos/12/documentos/31/pdf'),
          hasLength(1),
        );
        expect(folha.enviados.single.nome, 'ped-000012-nfe-simulada-31.pdf');
        expect(
          folha.enviados.single.texto,
          'Documento simulado, sem valor fiscal.',
        );
        await desmontarAdmin(tester);
      },
    );

    testWidgets('baixar que o servidor recusa avisa, e nada é compartilhado', (
      tester,
    ) async {
      servidor.erro(
        'GET admin/pedidos/12/documentos/31/pdf',
        'Documento de outra compra.',
        status: 404,
      );
      await abrirPedido(tester);
      await tocarFicha(tester, 'Documentos');
      await tocar(tester, find.text('Baixar DANFE (PDF)'));
      expect(find.text('Não foi possível baixar'), findsOneWidget);
      expect(find.text('Documento de outra compra.'), findsOneWidget);
      expect(folha.enviados, isEmpty);
      await tester.pump(const Duration(seconds: 5));
      await desmontarAdmin(tester);
    });

    testWidgets('pedido que o servidor não acha: erro, com "Tentar de novo"', (
      tester,
    ) async {
      servidor.erro(
        'GET admin/pedidos/12',
        'Pedido PED-000012 não encontrado',
        status: 404,
      );
      await abrirPedido(tester);
      expect(find.text('Pedido PED-000012 não encontrado'), findsOneWidget);
      servidor.json('GET admin/pedidos/12', pedidoDetalheJson());
      await tocar(tester, find.text('Tentar de novo'));
      expect(find.text('Andamento'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('403 no detalhe: sem acesso', (tester) async {
      servidor.erro('GET admin/pedidos/12', 'Acesso restrito.', status: 403);
      await abrirPedido(tester);
      expect(find.text('Sem acesso ao painel'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('pedido cancelado mostra o encerramento no andamento', (
      tester,
    ) async {
      servidor.json('GET admin/pedidos/12', {
        ...pedidoDetalheJson(status: 'cancelado', rotulo: 'Cancelado'),
        'fluxo': [
          {
            'status': 'aguardando_agendamento',
            'rotulo': 'Aguardando agendamento',
            'descricao': null,
            'situacao': 'feita',
            'em': '2026-10-25T12:00:00.000Z',
          },
          {
            'status': 'cancelado',
            'rotulo': 'Cancelado',
            'descricao': 'A compra foi desfeita.',
            'situacao': 'atual',
            'em': '2026-10-25T13:00:00.000Z',
          },
        ],
      });
      await abrirPedido(tester);
      expect(find.text('Cancelado'), findsWidgets);
      expect(find.text('A compra foi desfeita.'), findsOneWidget);
      expect(find.text(quando('2026-10-25T13:00:00.000Z')), findsWidgets);
      await desmontarAdmin(tester);
    });
  });
}
