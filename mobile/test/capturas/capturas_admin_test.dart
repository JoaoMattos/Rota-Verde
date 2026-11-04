import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/ui/nav.dart';
import 'package:rota_verde/features/admin/presentation/ajustes_screen.dart';
import 'package:rota_verde/features/admin/presentation/anuncios_screen.dart';
import 'package:rota_verde/features/admin/presentation/auditoria_screen.dart';
import 'package:rota_verde/features/admin/presentation/logs_screen.dart';
import 'package:rota_verde/features/admin/presentation/saude_screen.dart';

import '../support/admin_de_mentira.dart';
import '../support/app_harness.dart';
import '../support/capturas.dart';
import '../support/fontes.dart';
import '../support/servidor_de_mentira.dart';

/// Capturas do painel de administração (telas 13.1 a 13.18). Pulado sem
/// `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  void escuro(WidgetTester tester, bool valor) {
    tester.platformDispatcher.platformBrightnessTestValue = valor
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> rolarAte(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> irParaAba(WidgetTester tester, String rotulo) async {
    await tester.tap(
      find.descendant(of: find.byType(JTabBar), matching: find.text(rotulo)),
    );
    await tester.pumpAndSettle();
  }

  /// O aplicativo inteiro, como administradora, falando com [servidor].
  Future<void> abrirApp(WidgetTester tester, ServidorDeMentira servidor) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(
      roles: [UserRole.admin],
      handler: servidor.atender,
    );
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
  }

  ServidorDeMentira servidorCheio() {
    final s = servidorDoAdmin();
    s.json(
      'GET admin/pedidos',
      pedidosJson([
        pedidoJson(14),
        pedidoJson(
          13,
          status: 'em_transporte',
          rotulo: 'Em transporte',
          materiais: 'Papelão OCC',
          valorMaterial: 1480,
          frete: 120,
          transportadora: transLog,
          pagamento: {
            'situacao': 'em_custodia',
            'meio': 'credito',
            'valor': 1612,
          },
          documentos: [
            {'tipo': 'nfe', 'situacao': 'emitido'},
            {'tipo': 'mtr', 'situacao': 'emitido'},
          ],
        ),
        pedidoJson(
          12,
          status: 'cancelado',
          rotulo: 'Cancelado',
          materiais: 'Filme stretch PEBD',
          valorMaterial: 640,
          frete: null,
          logistica: 'retirada',
          pagamento: {'situacao': 'recusado', 'meio': 'pix', 'valor': 640},
          motivoEncerramento: 'Comprador desistiu',
        ),
        pedidoJson(
          11,
          status: 'concluido',
          rotulo: 'Concluído',
          materiais: 'Big bag de PP',
          valorMaterial: 3100.9,
          pagamento: {
            'situacao': 'liberado',
            'meio': 'debito',
            'valor': 3290.9,
          },
          documentos: [
            {'tipo': 'nfe', 'situacao': 'emitido'},
          ],
        ),
      ], total: 4),
    );
    s.json(
      'GET admin/anuncios',
      anunciosJson([
        anuncioJson(44, status: 'disponivel'),
        anuncioJson(43, status: 'finalizada', comprador: reciclaNorte),
        anuncioJson(42, status: 'cancelada', excluida: true),
      ]),
    );
    s.json(
      'GET admin/contas',
      contasJson([
        contaJson(1, 'Ana Souza', papeis: ['admin', 'gerador']),
        contaJson(2, 'Plasmar Embalagens', papeis: ['gerador', 'comprador']),
        contaJson(
          7,
          'Marcos Dias',
          papeis: ['transportadora'],
          ativo: false,
          ultimoAcesso: null,
        ),
        contaJson(
          9,
          'Coop. Recicla Norte',
          papeis: ['comprador', 'cooperativa'],
        ),
      ]),
    );
    s.json(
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
        chamadaJson(
          3,
          metodo: 'GET',
          caminho: '/api/coletas',
          status: 200,
          duracaoMs: 90,
          entidade: null,
          entidadeId: null,
        ),
        chamadaJson(
          4,
          metodo: 'POST',
          caminho: '/api/auth/login',
          status: 401,
          duracaoMs: 60,
          erro: 'Credenciais inválidas',
          usuario: null,
          entidade: 'usuario',
          entidadeId: 7,
        ),
      ]),
    );
    s.json(
      'GET admin/logs/navegador',
      logsNavegadorJson([
        erroNavegadorJson(1),
        erroNavegadorJson(
          2,
          tipo: 'tela',
          mensagem: 'A tela de pagamento quebrou',
          ocorrencias: 1,
        ),
        erroNavegadorJson(
          3,
          tipo: 'servico_externo',
          mensagem: 'ViaCEP respondeu 503',
          ocorrencias: 5,
        ),
      ]),
    );
    s.json(
      'GET admin/logs/processos',
      processosJson([
        eventoDeProcessoJson('a', ator: reciclaNorte),
        eventoDeProcessoJson(
          'b',
          processo: 'pagamento',
          titulo: 'Pagamento recusado',
          alerta: true,
          em: '2026-10-26T13:00:00.000Z',
          ator: reciclaNorte,
        ),
        eventoDeProcessoJson(
          'c',
          processo: 'cadastro',
          titulo: 'Nova conta: Vale Verde Papéis',
          coletaId: null,
          em: '2026-10-26T12:00:00.000Z',
          ator: parte(21, 'Vale Verde Papéis'),
        ),
        eventoDeProcessoJson(
          'd',
          processo: 'administracao',
          titulo: 'Conta suspensa: Marcos Dias',
          coletaId: null,
          em: '2026-10-26T11:00:00.000Z',
          ator: parte(1, 'Ana Souza'),
        ),
      ]),
    );
    s.json(
      'GET admin/auditoria',
      auditoriaJson([
        eventoAuditoriaJson(1),
        eventoAuditoriaJson(
          2,
          acao: 'login',
          antes: null,
          depois: {'resultado': 'falha', 'motivo': 'senha_incorreta'},
          falha: true,
        ),
        eventoAuditoriaJson(
          3,
          acao: 'exportar',
          entidade: 'coleta',
          entidadeId: null,
          antes: null,
          depois: {'linhas': 120, 'truncado': false},
        ),
      ]),
    );
    return s;
  }

  for (final modoEscuro in [false, true]) {
    final s = modoEscuro ? 'escuro' : 'claro';

    testWidgets('torre $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirApp(tester, servidorCheio());
      await foto(tester, '13.1-torre-$s');
      await tester.scrollUntilVisible(
        find.text('Coleta #43 publicada'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await foto(tester, '13.1-torre-eventos-$s');
      await rolarAte(tester, find.text('Erros 5xx na última hora'));
      await foto(tester, '13.1-torre-series-$s');
    }, skip: pular != null);

    testWidgets('pedidos $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirApp(tester, servidorCheio());
      await irParaAba(tester, 'Pedidos');
      await foto(tester, '13.2-pedidos-$s');
    }, skip: pular != null);

    testWidgets('pedido $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = servidorCheio();
      await abrirApp(tester, servidor);
      await irParaAba(tester, 'Pedidos');
      await tocar(tester, find.text('PED-000012').first);
      await foto(tester, '13.3-pedido-geral-$s');
      await tocarFicha(tester, 'Pagamento');
      await rolarAte(
        tester,
        find.textContaining('Cobrança #7', findRichText: true),
      );
      await foto(tester, '13.4-pedido-pagamento-$s');
      await tocarFicha(tester, 'Comissão');
      await rolarAte(
        tester,
        find.textContaining('Comissão da plataforma', findRichText: true),
      );
      await foto(tester, '13.4-pedido-comissao-$s');
      await tocarFicha(tester, 'Documentos');
      await rolarAte(tester, find.text('Baixar DANFE (PDF)'));
      await foto(tester, '13.4-pedido-documentos-$s');
    }, skip: pular != null);

    testWidgets('anúncios $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = servidorCheio();
      await abrirApp(tester, servidor);
      await irParaAba(tester, 'Mais');
      await tocar(tester, find.text('Anúncios'));
      await foto(tester, '13.5-anuncios-$s');
      await tocar(tester, find.text('Anúncio #42 · excluído'));
      await foto(tester, '13.6-anuncio-$s');
      await tocarFicha(tester, 'Negociação e frete');
      await rolarAte(tester, find.text('Leilão · TransLog Express'));
      await foto(tester, '13.6-anuncio-negociacao-$s');
    }, skip: pular != null);

    testWidgets('contas $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = servidorCheio();
      await abrirApp(tester, servidor);
      await irParaAba(tester, 'Contas');
      await foto(tester, '13.7-contas-$s');
      await tocar(tester, find.text('Plasmar Embalagens'));
      await foto(tester, '13.8-conta-$s');
      await tocarFicha(tester, 'Entradas');
      await rolarAte(tester, find.text('Não entrou · falha'));
      await foto(tester, '13.8-conta-entradas-$s');
    }, skip: pular != null);

    testWidgets('ações da conta $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = servidorCheio();
      await abrirApp(tester, servidor);
      await irParaAba(tester, 'Contas');
      await tocar(tester, find.text('Plasmar Embalagens'));
      await tocar(tester, find.text('Gerenciar acesso e papéis'));
      await foto(tester, '13.9-acoes-$s');
      await tester.enterText(
        find.byType(TextField).first,
        'documentos falsos no cadastro',
      );
      await tester.pumpAndSettle();
      await foto(tester, '13.9-acoes-motivo-$s');
      await tocar(tester, find.text('Acesso de administrador'));
      await tester.enterText(
        find.byType(TextField).last,
        'Pedro vai acompanhar os testes',
      );
      await tester.pumpAndSettle();
      await foto(tester, '13.9-acoes-administrador-$s');
      await tocar(tester, find.text('Salvar e dar acesso de administrador'));
      await foto(tester, '13.9-acoes-confirmar-$s');
    }, skip: pular != null);

    testWidgets('conta suspensa $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = servidorCheio()
        ..json(
          'GET admin/contas/7',
          contaDetalheJson(
            id: 7,
            nome: 'Marcos Dias',
            papeis: ['transportadora'],
            ativo: false,
          ),
        );
      await abrirApp(tester, servidor);
      await irParaAba(tester, 'Contas');
      await tocar(tester, find.text('Marcos Dias'));
      await tocar(tester, find.text('Gerenciar acesso e papéis'));
      await foto(tester, '13.9-conta-suspensa-$s');
    }, skip: pular != null);

    testWidgets('dinheiro $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirApp(tester, servidorCheio());
      await irParaAba(tester, 'Dinheiro');
      await foto(tester, '13.10-dinheiro-$s');
      await rolarAte(
        tester,
        find.textContaining('Funil do pagamento', findRichText: true),
      );
      await foto(tester, '13.10-dinheiro-funil-$s');
      await rolarAte(tester, find.text('Aguardando → Recusado'));
      await foto(tester, '13.10-dinheiro-livro-$s');
    }, skip: pular != null);

    testWidgets('logs $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirNoAdmin(
        tester,
        servidorCheio(),
        const LogsScreen(atualizarACada: null),
      );
      await foto(tester, '13.12-logs-processos-$s');
      await tocar(tester, find.text('Chamadas'));
      await foto(tester, '13.11-logs-api-$s');
      await rolarAte(tester, find.text('POST /api/pagamentos/42/confirmar'));
      await foto(tester, '13.11-logs-api-lista-$s');
      await tocar(tester, find.text('Navegador'));
      await foto(tester, '13.13-logs-navegador-$s');
    }, skip: pular != null);

    testWidgets('auditoria $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirNoAdmin(tester, servidorCheio(), const AuditoriaScreen());
      await foto(tester, '13.14-auditoria-$s');
      await rolarAte(tester, find.text('ativo: true → false'));
      await foto(tester, '13.14-auditoria-lista-$s');
      await tocar(tester, find.text('ativo: true → false'));
      await foto(tester, '13.15-auditoria-evento-$s');
    }, skip: pular != null);

    testWidgets('saúde e ajustes $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirNoAdmin(
        tester,
        servidorCheio(),
        const SaudeScreen(
          atualizarACada: null,
          ambiente: 'DEV',
          enderecoDaApi: 'https://rota-verde-api.onrender.com/api',
        ),
      );
      await foto(tester, '13.16-saude-$s');
      await rolarAte(
        tester,
        find.textContaining('Rotas mais lentas', findRichText: true),
      );
      await foto(tester, '13.16-saude-rotas-$s');
      await desmontarAdmin(tester);
      await abrirNoAdmin(
        tester,
        servidorCheio(),
        const AjustesScreen(
          enderecoDaApi: 'https://rota-verde-api.onrender.com/api',
        ),
      );
      await foto(tester, '13.17-ajustes-$s');
      await rolarAte(tester, find.text('Provedores'));
      await foto(tester, '13.17-ajustes-provedores-$s');
    }, skip: pular != null);

    testWidgets('mais do administrador $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirApp(tester, servidorCheio());
      await irParaAba(tester, 'Mais');
      await foto(tester, '13.18-mais-administrador-$s');
    }, skip: pular != null);

    testWidgets('sem acesso $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = servidorCheio()
        ..erro(
          'GET admin/acesso',
          'Acesso restrito a administradores.',
          status: 403,
        )
        ..erro(
          'GET admin/torre',
          'Acesso restrito a administradores.',
          status: 403,
        );
      await abrirApp(tester, servidor);
      await foto(tester, '13.18-sem-acesso-torre-$s');
      await irParaAba(tester, 'Mais');
      await foto(tester, '13.18-sem-acesso-mais-$s');
    }, skip: pular != null);
  }

  // O ponto de entrada dos anúncios, que também abre por Mais, fica coberto
  // acima; esta referência mantém os imports de telas soltas usados.
  test('as telas soltas existem', () {
    expect(const AnunciosScreen(), isA<Widget>());
  });
}
