import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/features/admin/presentation/anuncios_screen.dart';
import 'package:rota_verde/features/admin/presentation/auditoria_screen.dart';
import 'package:rota_verde/features/admin/presentation/logs_screen.dart';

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

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  group('Anúncios', () {
    Future<void> abrir(WidgetTester tester) async {
      folha = await abrirNoAdmin(
        tester,
        servidor,
        AnunciosScreen(atualizarACada: null, agora: () => agora),
      );
    }

    testWidgets(
      'cada anúncio mostra as partes, o valor, a logística e a conversa',
      (tester) async {
        servidor.json(
          'GET admin/anuncios',
          anunciosJson([
            anuncioJson(42),
            anuncioJson(
              43,
              status: 'finalizada',
              comprador: reciclaNorte,
              excluida: true,
            ),
          ]),
        );
        await abrir(tester);
        expect(find.text('Anúncios'), findsOneWidget);
        expect(find.text('Anúncio #42'), findsOneWidget);
        expect(find.text('Anúncio #43 · excluído'), findsOneWidget);
        expect(
          find.text('Aparas de PEAD, Papelão · 1.501 kg'),
          findsNWidgets(2),
        );
        expect(
          find.text('Vendedor Plasmar Embalagens · ainda sem comprador'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Vendedor Plasmar Embalagens · comprador Coop. Recicla Norte',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Valor R\$ 2.220,50 · Retirada pelo comprador'),
          findsNWidgets(2),
        );
        expect(find.text('NF-e emitido'), findsNWidgets(2));
        expect(
          find.textContaining('2 propostas · 5 mensagens · criado'),
          findsNWidgets(2),
        );
        await desmontarAdmin(tester);
      },
    );

    testWidgets(
      'o período padrão é de 30 dias; as fichas contam por situação',
      (tester) async {
        await abrir(tester);
        final c = servidor.de('GET admin/anuncios').single;
        expect(
          c.consulta['desde'],
          agora.subtract(const Duration(days: 30)).toIso8601String(),
        );
        expect(find.text('Todos · 15'), findsOneWidget);
        await tocarFicha(tester, 'Negociando · 2');
        expect(
          servidor.de('GET admin/anuncios').last.consulta['status'],
          'negociando',
        );
        await desmontarAdmin(tester);
      },
    );

    testWidgets(
      'exportar manda os filtros e abre a folha de compartilhamento',
      (tester) async {
        servidor.rota(
          'GET admin/anuncios/exportar',
          (_) => http.Response.bytes(utf8.encode('pedido\n42'), 200),
        );
        await abrir(tester);
        await tocar(tester, find.text('Exportar CSV'));
        expect(servidor.de('GET admin/anuncios/exportar'), hasLength(1));
        expect(folha.enviados.single.nome, startsWith('anuncios-'));
        expect(folha.enviados.single.mime, 'text/csv');
        await desmontarAdmin(tester);
      },
    );

    testWidgets('abrir o anúncio mostra o resumo, os pedidos e as cinco abas', (
      tester,
    ) async {
      await abrir(tester);
      await tocar(tester, find.text('Anúncio #42'));
      expect(servidor.de('GET admin/anuncios/42'), hasLength(1));
      expect(find.text('Resumo'), findsOneWidget);
      expect(find.text('PED-000012'), findsOneWidget);
      await tocarFicha(tester, 'Negociação e frete');
      await tester.scrollUntilVisible(
        find.text('R\$ 190,00 (proposto)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Leilão · TransLog Express'), findsOneWidget);
      await tocarFicha(tester, 'Chamadas à API');
      await tester.scrollUntilVisible(
        find.textContaining('Registro indisponível', findRichText: true),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await desmontarAdmin(tester);
    });

    testWidgets('o pedido listado no anúncio abre o pedido', (tester) async {
      await abrir(tester);
      await tocar(tester, find.text('Anúncio #42'));
      await tocar(tester, find.text('PED-000012'));
      expect(servidor.de('GET admin/pedidos/12'), hasLength(1));
      await desmontarAdmin(tester);
    });

    testWidgets('403: sem acesso', (tester) async {
      servidor.erro('GET admin/anuncios', 'Acesso restrito.', status: 403);
      await abrir(tester);
      expect(find.text('Sem acesso ao painel'), findsOneWidget);
      await desmontarAdmin(tester);
    });
  });

  group('Logs', () {
    Future<void> abrir(
      WidgetTester tester, {
      LogsAba aba = LogsAba.processos,
      Duration? atualizarACada,
      int? usuarioId,
    }) async {
      folha = await abrirNoAdmin(
        tester,
        servidor,
        LogsScreen(
          abaInicial: aba,
          atualizarACada: atualizarACada,
          usuarioId: usuarioId,
          agora: () => agora,
        ),
      );
    }

    testWidgets(
      'abre pelos processos e só lê as outras visões quando a pessoa vai a elas',
      (tester) async {
        await abrir(tester);
        expect(find.text('Logs'), findsOneWidget);
        expect(servidor.de('GET admin/logs/processos'), hasLength(1));
        expect(servidor.de('GET admin/logs/api'), isEmpty);
        expect(servidor.de('GET admin/logs/navegador'), isEmpty);
        await tocar(tester, find.text('Chamadas'));
        expect(servidor.de('GET admin/logs/api'), hasLength(1));
        await tocar(tester, find.text('Navegador'));
        expect(servidor.de('GET admin/logs/navegador'), hasLength(1));
        await desmontarAdmin(tester);
      },
    );

    group('processos', () {
      testWidgets('a linha do tempo mostra o processo, o ator e o anúncio', (
        tester,
      ) async {
        servidor.json(
          'GET admin/logs/processos',
          processosJson([
            eventoDeProcessoJson('a', ator: reciclaNorte),
            eventoDeProcessoJson(
              'b',
              processo: 'administracao',
              titulo: 'Conta suspensa',
              alerta: true,
              coletaId: null,
              ator: parte(1, 'Ana Souza'),
            ),
          ]),
        );
        await abrir(tester);
        expect(find.text('Pagamento em custódia'), findsOneWidget);
        expect(find.text('Pagamento'), findsWidgets);
        expect(find.text('Administração'), findsWidgets);
        expect(
          find.textContaining('por Coop. Recicla Norte · anúncio #42'),
          findsOneWidget,
        );
        expect(find.text('Conta suspensa'), findsOneWidget);
        expect(
          find.textContaining('por Ana Souza · cartão sem limite'),
          findsOneWidget,
        );
        final c = servidor.de('GET admin/logs/processos').single;
        expect(c.consulta['limite'], '100');
        expect(
          c.consulta['desde'],
          agora.subtract(const Duration(days: 7)).toIso8601String(),
        );
        await desmontarAdmin(tester);
      });

      testWidgets('os chips escolhem os processos', (tester) async {
        await abrir(tester);
        // A faixa de processos rola de lado e só constrói o que está perto.
        Future<void> chip(String texto) async {
          await tester.scrollUntilVisible(
            find.text(texto),
            100,
            scrollable: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axis == Axis.horizontal,
            ),
          );
          await tocar(tester, find.text(texto));
        }

        await chip('Pagamento · 1');
        expect(
          servidor.de('GET admin/logs/processos').last.consulta['processos'],
          'pagamento',
        );
        await chip('Entrega');
        expect(
          servidor.de('GET admin/logs/processos').last.consulta['processos'],
          'pagamento,entrega',
        );
        await desmontarAdmin(tester);
      });

      testWidgets('"Carregar mais antigos" pede a partir do último instante', (
        tester,
      ) async {
        servidor.rota('GET admin/logs/processos', (r) {
          final ate = r.url.queryParameters['ate'];
          final corpo = ate == null
              ? processosJson([
                  eventoDeProcessoJson('a'),
                  eventoDeProcessoJson('b', titulo: 'Segundo'),
                ], proximoAte: '2026-10-26T13:00:00.000Z')
              : processosJson([
                  eventoDeProcessoJson('b', titulo: 'Segundo'),
                  eventoDeProcessoJson('c', titulo: 'Terceiro'),
                ]);
          return http.Response.bytes(
            utf8.encode(jsonEncode(corpo)),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        });
        await abrir(tester);
        await tocar(tester, find.text('Carregar mais antigos'));
        expect(
          servidor.de('GET admin/logs/processos').last.consulta['ate'],
          '2026-10-26T13:00:00.000Z',
        );
        expect(find.text('Terceiro'), findsOneWidget);
        expect(find.text('Segundo'), findsOneWidget, reason: 'sem repetir');
        expect(find.text('Carregar mais antigos'), findsNothing);
        await desmontarAdmin(tester);
      });

      testWidgets('403: sem acesso', (tester) async {
        servidor.erro(
          'GET admin/logs/processos',
          'Acesso restrito.',
          status: 403,
        );
        await abrir(tester);
        expect(find.text('Sem acesso ao painel'), findsOneWidget);
        await desmontarAdmin(tester);
      });
    });

    group('chamadas à API', () {
      testWidgets('o histograma, os totais e as rotas com mais erros', (
        tester,
      ) async {
        await abrir(tester, aba: LogsAba.api);
        expect(
          find.textContaining('Chamadas por hora', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('300'), findsOneWidget);
        expect(find.text('12'), findsOneWidget);
        expect(find.text('POST /api/pagamentos/:id/confirmar'), findsOneWidget);
        expect(find.text('Chamadas que mudam algo e erros.'), findsOneWidget);
        expect(find.text('90 dias'), findsOneWidget);
        await desmontarAdmin(tester);
      });

      testWidgets(
        'cada chamada mostra método, caminho, situação, duração e quem',
        (tester) async {
          servidor.json(
            'GET admin/logs/api',
            logsApiJson([
              chamadaJson(1),
              chamadaJson(
                2,
                caminho: '/api/pagamentos/42/confirmar',
                status: 502,
                duracaoMs: 5100,
                erro: 'provedor fora do ar',
              ),
            ]),
          );
          await abrir(tester, aba: LogsAba.api);
          await tester.scrollUntilVisible(
            find.text('POST /api/pagamentos/42/confirmar'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('POST /api/pagamentos/42'), findsOneWidget);
          expect(find.text('201'), findsOneWidget);
          expect(find.text('502'), findsOneWidget);
          expect(find.text('provedor fora do ar'), findsOneWidget);
          expect(
            find.textContaining('5.100 ms · Coop. Recicla Norte'),
            findsOneWidget,
          );
          expect(find.text('Sobre: Pagamento #7'), findsNWidgets(2));
          await desmontarAdmin(tester);
        },
      );

      testWidgets(
        'tocar numa rota com erros filtra por método, caminho e erros',
        (tester) async {
          await abrir(tester, aba: LogsAba.api);
          await tocar(tester, find.text('POST /api/pagamentos/:id/confirmar'));
          final c = servidor.de('GET admin/logs/api').last;
          expect(c.consulta['metodo'], 'POST');
          expect(c.consulta['rota'], '/api/pagamentos');
          expect(c.consulta['status'], 'erro');
          await desmontarAdmin(tester);
        },
      );

      testWidgets('tocar numa chamada abre o detalhe, com o IP e o erro', (
        tester,
      ) async {
        servidor.json(
          'GET admin/logs/api',
          logsApiJson([chamadaJson(2, status: 500, erro: 'Falha geral')]),
        );
        await abrir(tester, aba: LogsAba.api);
        await tester.scrollUntilVisible(
          find.text('Falha geral'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tocar(tester, find.text('Falha geral'));
        expect(find.text('IP de origem'), findsOneWidget);
        expect(find.text('177.1.2.3'), findsOneWidget);
        expect(find.text('Erro devolvido'), findsOneWidget);
        expect(find.text('POST /api/pagamentos/:id'), findsOneWidget);
        await desmontarAdmin(tester);
      });

      testWidgets('abrir já filtrada pela conta ("Ver todas na tela Logs")', (
        tester,
      ) async {
        await abrir(tester, aba: LogsAba.api, usuarioId: 9);
        expect(
          servidor.de('GET admin/logs/api').single.consulta['usuarioId'],
          '9',
        );
        await desmontarAdmin(tester);
      });

      testWidgets('filtros: método, situação e período', (tester) async {
        await abrir(tester, aba: LogsAba.api);
        await tocar(tester, find.text('Filtros'));
        await tocar(tester, find.text('GET').first);
        await tocar(tester, find.text('5xx · falha do servidor'));
        await tocar(tester, find.text('Últimos 7 dias'));
        await tocar(tester, find.text('Aplicar'));
        final c = servidor.de('GET admin/logs/api').last;
        expect(c.consulta['metodo'], 'GET');
        expect(c.consulta['status'], '5xx');
        expect(
          c.consulta['desde'],
          agora.subtract(const Duration(days: 7)).toIso8601String(),
        );
        await desmontarAdmin(tester);
      });

      testWidgets('registro que não existe ainda: diz o que falta', (
        tester,
      ) async {
        servidor.json('GET admin/logs/api', logsApiJson([], disponivel: false));
        servidor.json(
          'GET admin/logs/api/resumo',
          logsApiResumoJson(disponivel: false),
        );
        await abrir(tester, aba: LogsAba.api);
        expect(
          find.text('Registro de chamadas ainda não ativo'),
          findsOneWidget,
        );
        expect(
          find.text('A tabela log_requisicao ainda não existe.'),
          findsOneWidget,
        );
        expect(find.text('Nenhuma chamada'), findsNothing);
        await desmontarAdmin(tester);
      });

      testWidgets('exportar manda os filtros e abre a folha', (tester) async {
        servidor.rota(
          'GET admin/logs/api/exportar',
          (_) => http.Response.bytes(utf8.encode('id\n1'), 200),
        );
        await abrir(tester, aba: LogsAba.api);
        await tocar(tester, find.text('Exportar CSV'));
        expect(servidor.de('GET admin/logs/api/exportar'), hasLength(1));
        expect(folha.enviados.single.nome, startsWith('logs-api-'));
        await desmontarAdmin(tester);
      });

      testWidgets('403: sem acesso', (tester) async {
        servidor.erro('GET admin/logs/api', 'Acesso restrito.', status: 403);
        await abrir(tester, aba: LogsAba.api);
        expect(find.text('Sem acesso ao painel'), findsOneWidget);
        await desmontarAdmin(tester);
      });
    });

    group('erros do navegador', () {
      testWidgets('as fichas contam por tipo, e a lista diz o que aconteceu', (
        tester,
      ) async {
        await abrir(tester, aba: LogsAba.navegador);
        expect(find.text('Todos · 5'), findsOneWidget);
        expect(find.text('Erro de JavaScript · 4'), findsOneWidget);
        expect(
          find.text('TypeError: x.toFixed is not a function'),
          findsOneWidget,
        );
        expect(find.text('POST /api/pagamentos'), findsOneWidget);
        expect(
          find.text('tela pagamento · 3 vezes · Coop. Recicla Norte'),
          findsOneWidget,
        );
        await desmontarAdmin(tester);
      });

      testWidgets('tocar numa ficha filtra pelo tipo', (tester) async {
        await abrir(tester, aba: LogsAba.navegador);
        await tocarFicha(tester, 'Erro de JavaScript · 4');
        expect(
          servidor.de('GET admin/logs/navegador').last.consulta['tipo'],
          'erro_js',
        );
        await desmontarAdmin(tester);
      });

      testWidgets('o detalhe traz a pilha e o aparelho', (tester) async {
        await abrir(tester, aba: LogsAba.navegador);
        await tocar(
          tester,
          find.text('TypeError: x.toFixed is not a function'),
        );
        expect(find.text('Chrome 120'), findsOneWidget);
        expect(find.text('20261024c'), findsOneWidget);
        expect(
          find.textContaining('at Pagamento (pagamento.js:10)'),
          findsOneWidget,
        );
        await desmontarAdmin(tester);
      });

      testWidgets('registro que não existe ainda: diz o que falta', (
        tester,
      ) async {
        servidor.json(
          'GET admin/logs/navegador',
          logsNavegadorJson([], disponivel: false),
        );
        await abrir(tester, aba: LogsAba.navegador);
        expect(
          find.text('Registro do navegador ainda não ativo'),
          findsOneWidget,
        );
        await desmontarAdmin(tester);
      });

      testWidgets('403: sem acesso', (tester) async {
        servidor.erro(
          'GET admin/logs/navegador',
          'Acesso restrito.',
          status: 403,
        );
        await abrir(tester, aba: LogsAba.navegador);
        expect(find.text('Sem acesso ao painel'), findsOneWidget);
        await desmontarAdmin(tester);
      });
    });

    testWidgets('só a visão à frente se atualiza sozinha', (tester) async {
      await abrir(
        tester,
        aba: LogsAba.api,
        atualizarACada: const Duration(seconds: 30),
      );
      await tocar(tester, find.text('Processos'));
      expect(servidor.de('GET admin/logs/processos'), hasLength(1));
      final antes = servidor.de('GET admin/logs/api').length;
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(servidor.de('GET admin/logs/processos'), hasLength(2));
      expect(
        servidor.de('GET admin/logs/api'),
        hasLength(antes),
        reason: 'escondida',
      );
      await desmontarAdmin(tester);
    });
  });

  group('Auditoria', () {
    Future<void> abrir(WidgetTester tester) async {
      folha = await abrirNoAdmin(
        tester,
        servidor,
        AuditoriaScreen(agora: () => agora),
      );
    }

    testWidgets('mostra o histograma, os totais e cada evento', (tester) async {
      servidor.json(
        'GET admin/auditoria',
        auditoriaJson([
          eventoAuditoriaJson(1),
          eventoAuditoriaJson(
            2,
            acao: 'login',
            entidade: 'usuario',
            antes: null,
            depois: {'resultado': 'falha', 'motivo': 'senha_incorreta'},
            falha: true,
          ),
        ]),
      );
      await abrir(tester);
      expect(find.text('Auditoria'), findsOneWidget);
      expect(find.text('48'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('Ana Souza'), findsNWidgets(2));
      expect(find.text('ativo: true → false'), findsOneWidget);
      expect(find.text('falha · senha incorreta'), findsOneWidget);
      expect(find.text('usuario #2'), findsNWidgets(2));
      expect(find.text('IP 177.1.2.3'), findsNWidgets(2));
      final c = servidor.de('GET admin/auditoria').single;
      expect(c.consulta['pagina'], '1');
      expect(c.consulta['tamanho'], '25');
      expect(
        c.consulta['desde'],
        agora.subtract(const Duration(hours: 24)).toIso8601String(),
      );
      expect(c.consulta.containsKey('apenasAdmin'), isFalse);
      await desmontarAdmin(tester);
    });

    testWidgets('tocar num evento mostra o antes e o depois, com o que mudou', (
      tester,
    ) async {
      await abrir(tester);
      await tocar(tester, find.text('ativo: true → false'));
      expect(find.text('Evento selecionado'), findsNothing);
      expect(
        find.textContaining('Evento selecionado', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('O que mudou'), findsOneWidget);
      expect(find.text('ANTES'), findsOneWidget);
      expect(find.text('DEPOIS'), findsOneWidget);
      // O que mudou leva sinal, e o que não mudou fica sem.
      expect(find.text('− "ativo": true'), findsOneWidget);
      expect(find.text('+ "ativo": false'), findsOneWidget);
      expect(find.text('  "papeis": ["gerador"]'), findsNWidgets(2));
      expect(find.text('+ "motivo": "teste encerrado"'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('evento sem dados diz que não guardou antes e depois', (
      tester,
    ) async {
      servidor.json(
        'GET admin/auditoria',
        auditoriaJson([eventoAuditoriaJson(1, antes: null, depois: null)]),
      );
      await abrir(tester);
      await tocar(tester, find.text('—'));
      expect(
        find.text('Este evento não guardou dados de antes e depois.'),
        findsOneWidget,
      );
      await desmontarAdmin(tester);
    });

    testWidgets('filtros: ações, ator, só falhas e período', (tester) async {
      await abrir(tester);
      await tocar(tester, find.text('Filtros'));
      await tocar(tester, find.text('login'));
      await tocar(tester, find.text('exportar'));
      await tocar(tester, find.text('Últimos 7 dias'));
      await tester.enterText(find.byType(TextField).at(1), 'ana@example.test');
      await tester.pumpAndSettle();
      await tocar(tester, find.byType(CupertinoSwitch).last);
      await tocar(tester, find.text('Aplicar'));
      final c = servidor.de('GET admin/auditoria').last;
      expect(c.consulta['acoes'], 'login,exportar');
      expect(c.consulta['ator'], 'ana@example.test');
      expect(c.consulta['apenasFalhas'], 'true');
      expect(
        c.consulta['desde'],
        agora.subtract(const Duration(days: 7)).toIso8601String(),
      );
      await desmontarAdmin(tester);
    });

    testWidgets(
      'exportar abre a folha, e a lista é lida de novo (a exportação entra na trilha)',
      (tester) async {
        servidor.rota(
          'GET admin/auditoria/exportar',
          (_) => http.Response.bytes(utf8.encode('id\n1'), 200),
        );
        await abrir(tester);
        await tocar(tester, find.text('Exportar CSV'));
        expect(servidor.de('GET admin/auditoria/exportar'), hasLength(1));
        expect(folha.enviados.single.nome, startsWith('auditoria-'));
        expect(servidor.de('GET admin/auditoria'), hasLength(2));
        await desmontarAdmin(tester);
      },
    );

    testWidgets('exportação recusada: avisa e não compartilha', (tester) async {
      servidor.erro(
        'GET admin/auditoria/exportar',
        'Acesso restrito.',
        status: 403,
      );
      await abrir(tester);
      await tocar(tester, find.text('Exportar CSV'));
      expect(find.text('Exportação falhou'), findsOneWidget);
      expect(folha.enviados, isEmpty);
      await desmontarAdmin(tester);
    });

    testWidgets('403: sem acesso', (tester) async {
      servidor.erro('GET admin/auditoria', 'Acesso restrito.', status: 403);
      await abrir(tester);
      expect(find.text('Sem acesso ao painel'), findsOneWidget);
      await desmontarAdmin(tester);
    });
  });
}
