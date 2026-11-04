import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/fila/acao_na_fila.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_screen.dart';
import 'package:rota_verde/features/fila/presentation/fila_screen.dart';
import 'package:rota_verde/features/mensagens/presentation/conversa_screen.dart';
import 'package:rota_verde/features/shell/widgets/app_shell.dart';
import 'package:rota_verde/features/shell/widgets/navegacao_do_shell.dart';
import 'package:rota_verde/features/transporte/presentation/rota_screen.dart';

import '../support/app_harness.dart';
import '../support/capturas.dart';
import '../support/compras_de_mentira.dart';
import '../support/dispositivos.dart';
import '../support/fila_de_mentira.dart';
import '../support/fontes.dart';
import '../support/mensagens_de_mentira.dart';
import '../support/servidor_de_mentira.dart';
import '../support/transporte_de_mentira.dart';
import '../support/vendas_de_mentira.dart' show custodiaDa;

/// Capturas do que muda sem sinal: o aviso "sem conexão" (12.1), a fila de
/// ações (12.2), a confirmação de recebimento guardada, a mensagem na fila e o
/// início de viagem na fila. Pulado sem `CAPTURAS`.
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

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  AcaoNaFila acao(
    String id,
    TipoDeAcao tipo, {
    required String detalhe,
    required DateTime criadaEm,
    EstadoDaAcao estado = EstadoDaAcao.naFila,
    String? motivo,
    String? titulo,
  }) => AcaoNaFila(
    id: id * 16,
    usuarioId: 1,
    tipo: tipo,
    coletaId: 1,
    titulo: titulo ?? tipo.rotulo,
    detalhe: detalhe,
    metodo: 'PATCH',
    caminho: 'coletas/1/status',
    corpo: const {'texto': 'oi'},
    criadaEm: criadaEm,
    estado: estado,
    motivo: motivo,
  );

  final agora = DateTime(2026, 10, 26, 9, 30);

  for (final modo in [false, true]) {
    final sufixo = modo ? 'escuro' : 'claro';

    testWidgets('12.2 fila de ações ($sufixo)', (tester) async {
      escuro(tester, modo);
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);
      final servidor = ServidorDeMentira();
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      final arm = ArmazenamentoEmMemoria()
        ..arquivos[1] = AcaoNaFila.codificar([
          acao(
            'a',
            TipoDeAcao.confirmarRecebimento,
            detalhe: 'PED-000203 · com foto',
            criadaEm: DateTime(2026, 10, 26, 9, 12),
          ),
          acao(
            'b',
            TipoDeAcao.iniciarViagem,
            detalhe: 'Filme stretch PEBD',
            criadaEm: DateTime(2026, 10, 26, 9, 13),
          ),
          acao(
            'c',
            TipoDeAcao.mensagem,
            detalhe: 'Plasmar Embalagens · “Chego em 20 minutos.”',
            criadaEm: DateTime(2026, 10, 26, 9, 14),
          ),
          acao(
            'd',
            TipoDeAcao.mensagem,
            detalhe: '',
            criadaEm: DateTime(2026, 10, 26, 9, 10),
            estado: EstadoDaAcao.falhou,
            motivo: 'A imagem deve ter no máximo 2 MB. Tente outra foto.',
            titulo: 'Mensagem com imagem',
          ),
        ]);
      final s = AppServices(
        client: cliente,
        auth: h.auth,
        theme: h.theme,
        armazenamentoDaFila: arm,
      );
      await tester.pumpWidget(
        h.appCom(FilaScreen(agora: () => agora), servicos: s),
      );
      await tester.pumpAndSettle();
      s.conexao.registrarFalhaDeRede();
      await s.fila.abrir(1);
      await foto(tester, 'fila_12_2_fila_$sufixo');
      encerrarFilaDe(s);
    }, skip: pular != null);

    testWidgets('12.1 sem sinal ($sufixo)', (tester) async {
      escuro(tester, modo);
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);
      final servidor = ServidorDeMentira()
        ..json('GET compras/minhas-propostas', {'data': []})
        ..json('GET pagamentos/3', cobranca(3, situacao: 'em_custodia'))
        ..json('GET pagamentos/9', null)
        ..json('GET coletas', {
          'data': [
            coleta(
              3,
              status: 'em_transito',
              titulo: 'Filme stretch PEBD',
              logistica: 'terceirizada',
            ),
            coleta(
              9,
              status: 'agendada',
              titulo: 'Papelão OCC',
              logistica: 'retirada',
            ),
          ],
        });
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      final s = AppServices(
        client: cliente,
        auth: h.auth,
        theme: h.theme,
        armazenamentoDaFila: ArmazenamentoEmMemoria(),
      );
      await tester.pumpWidget(
        h.appCom(
          NavegacaoDoShell(
            irPara: (_) {},
            definirSelo: (_, _) {},
            child: Scaffold(
              body: Column(
                children: [
                  AvisoSemConexao(conexao: s.conexao, fila: s.fila),
                  Expanded(
                    child: Builder(
                      builder: (context) => MediaQuery.removePadding(
                        context: context,
                        removeTop: true,
                        child: const MinhasComprasScreen(
                          usuario: usuarioComprador,
                          atualizarACada: null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          servicos: s,
        ),
      );
      await tester.pumpAndSettle();
      await s.fila.abrir(1);
      s.conexao.registrarFalhaDeRede();
      await s.fila.enfileirar(
        tipo: TipoDeAcao.confirmarRecebimento,
        coletaId: 3,
        titulo: 'Confirmar recebimento',
        detalhe: 'Filme stretch PEBD · com foto',
        metodo: 'PATCH',
        caminho: 'compras/3/finalizar-entrega',
      );
      await foto(tester, 'fila_12_1_sem_sinal_$sufixo');
      encerrarFilaDe(s);
    }, skip: pular != null);
  }

  testWidgets('recebimento guardado na fila', (tester) async {
    final servidor = ServidorDeMentira()
      ..json('GET compras/minhas-propostas', {'data': []})
      ..json('GET pagamentos/1', cobranca(1, situacao: 'em_custodia'))
      ..rota(
        'PATCH compras/1/finalizar-entrega',
        (_) => throw http.ClientException('sem rede'),
      );
    await abrirMinhasCompras(
      tester,
      servidor,
      [
        coleta(
          1,
          status: 'em_transito',
          titulo: 'Filme stretch PEBD',
          logistica: 'terceirizada',
        ),
      ],
      seletor: SeletorDeMentira(foto: FotoEscolhida(bytes: pngMinimo)),
    );
    final s = servicosDa<MinhasComprasScreen>(tester);
    await s.fila.abrir(1);
    await tester.tap(botao('Confirmar recebimento'));
    await tester.pumpAndSettle();
    await tester.tap(botao('Tirar foto'));
    await tester.pumpAndSettle();
    await tocar(tester, botao('Confirmar e concluir'));
    await tester.tap(botao('Confirmar e concluir').last);
    await tester.pumpAndSettle();
    await foto(tester, 'fila_recebimento_guardado_claro');
    encerrarFilaDe(s);
  }, skip: pular != null);

  testWidgets('mensagem na fila', (tester) async {
    final servidor = ServidorDeMentira()
      ..json('GET mensagens/11', aberturaJson([]))
      ..json('GET health', {
        'status': 'ok',
        'recursos': {'idempotencia': true},
      })
      ..rota(
        'POST mensagens/11',
        (_) => throw http.ClientException('sem rede'),
      );
    await abrirConversaDeTeste(tester, servidor);
    final s = servicosDa<ConversaScreen>(tester);
    await s.fila.abrir(usuarioDoChat.id);
    await s.conexao.sondar();
    await tester.enterText(find.byType(TextField), 'Chego em 20 minutos.');
    await tester.pumpAndSettle();
    await tocar(tester, find.byTooltip('Enviar'));
    await foto(tester, 'fila_mensagem_na_fila_claro');
    encerrarFilaDe(s);
    await desmontar(tester);
  }, skip: pular != null);

  testWidgets('início da viagem na fila', (tester) async {
    final servidor = ServidorDeMentira()
      ..json('GET pagamentos/11', custodiaDa(11))
      ..json('GET coletas/11', coletaDaViagem(11))
      ..rota(
        'PATCH coletas/11/status',
        (_) => throw http.ClientException('sem rede'),
      );
    await abrirRota(
      tester,
      servidor,
      propostas: [
        propostaDeFrete(
          1,
          coletaId: 11,
          minha: true,
          status: 'aceita',
          transportadoraId: 30,
          respondidaEm: '2026-10-25T11:00:00.000Z',
        ),
      ],
    );
    final s = servicosDa<RotaScreen>(tester);
    await s.fila.abrir(30);
    await tocar(tester, find.text('Aparas de PEAD'));
    await tocar(tester, botao('Iniciar viagem').last);
    await tester.tap(botao('Iniciar viagem').last);
    await tester.pumpAndSettle();
    await foto(tester, 'fila_inicio_na_fila_claro');
    encerrarFilaDe(s);
  }, skip: pular != null);
}
