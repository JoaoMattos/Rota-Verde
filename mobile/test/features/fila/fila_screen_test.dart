import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/fila/acao_na_fila.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/nav.dart';
import 'package:rota_verde/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rota_verde/features/fila/presentation/fila_screen.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/screens/mais_screen.dart';
import 'package:rota_verde/features/shell/widgets/app_shell.dart';

import '../../support/app_harness.dart';
import '../../support/fila_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';

AcaoNaFila acao(
  String id,
  TipoDeAcao tipo, {
  EstadoDaAcao estado = EstadoDaAcao.naFila,
  String? motivo,
  String titulo = '',
  String detalhe = '',
  DateTime? criadaEm,
  int coleta = 1,
}) => AcaoNaFila(
  id: id * 16,
  usuarioId: 1,
  tipo: tipo,
  coletaId: coleta,
  titulo: titulo.isEmpty ? tipo.rotulo : titulo,
  detalhe: detalhe,
  metodo: tipo == TipoDeAcao.mensagem ? 'POST' : 'PATCH',
  caminho: switch (tipo) {
    TipoDeAcao.mensagem => 'mensagens/$coleta',
    TipoDeAcao.confirmarRecebimento => 'compras/$coleta/finalizar-entrega',
    TipoDeAcao.iniciarViagem => 'coletas/$coleta/status',
  },
  corpo: tipo == TipoDeAcao.mensagem ? const {'texto': 'oi'} : null,
  criadaEm: criadaEm ?? DateTime.now(),
  estado: estado,
  motivo: motivo,
);

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;
  late ArmazenamentoEmMemoria armazenamento;
  late AppHarness h;

  setUp(() {
    servidor = ServidorDeMentira();
    armazenamento = ArmazenamentoEmMemoria();
  });

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<AppServices> montar(
    WidgetTester tester,
    Widget Function(AppServices s) tela, {
    List<AcaoNaFila> guardadas = const [],
    bool entrar = false,
  }) async {
    usarTelaDeCelular(tester);
    h = await AppHarness.criar(
      entrar: entrar,
      roles: entrar ? [UserRole.gerador] : null,
    );
    addTearDown(h.dispose);
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    if (guardadas.isNotEmpty) {
      armazenamento.arquivos[1] = AcaoNaFila.codificar(guardadas);
    }
    final s = AppServices(
      client: cliente,
      auth: h.auth,
      theme: h.theme,
      armazenamentoDaFila: armazenamento,
    );
    await tester.pumpWidget(h.appCom(tela(s), servicos: s));
    await tester.pumpAndSettle();
    // O que já estava guardado não é enviado ao abrir: o teste decide quando o
    // sinal volta.
    if (guardadas.isNotEmpty) s.conexao.registrarFalhaDeRede();
    await s.fila.abrir(1);
    await tester.pumpAndSettle();
    return s;
  }

  group('a fila de ações (12.2)', () {
    testWidgets('vazia, diz que não há nada esperando e para que serve', (
      tester,
    ) async {
      final s = await montar(tester, (_) => const FilaScreen());

      expect(find.text('Fila de ações'), findsOneWidget);
      // O subtítulo e o vazio.
      expect(find.text('Nada esperando'), findsNWidgets(2));
      expect(find.textContaining('fica aqui e é enviado'), findsOneWidget);
      expect(find.textContaining('código único'), findsOneWidget);

      encerrarFilaDe(s);
    });

    testWidgets('mostra o que espera, na ordem, e as falhas com o motivo', (
      tester,
    ) async {
      final s = await montar(
        tester,
        (_) => FilaScreen(agora: () => DateTime(2026, 10, 26, 15)),
        guardadas: [
          acao(
            'a',
            TipoDeAcao.confirmarRecebimento,
            detalhe: 'Lote um · com foto',
            criadaEm: DateTime(2026, 10, 26, 9, 12),
          ),
          acao(
            'b',
            TipoDeAcao.mensagem,
            detalhe: 'Plasmar Embalagens · “oi”',
            criadaEm: DateTime(2026, 10, 25, 9, 14),
          ),
          acao(
            'c',
            TipoDeAcao.mensagem,
            estado: EstadoDaAcao.falhou,
            motivo: 'A imagem deve ter no máximo 2 MB.',
            titulo: 'Mensagem com imagem',
          ),
        ],
      );

      expect(find.text('2 itens esperando'), findsOneWidget);
      expect(find.text('NA FILA'), findsOneWidget);
      expect(find.text('FALHAS'), findsOneWidget);
      expect(find.text('Confirmar recebimento'), findsOneWidget);
      // A hora de hoje, e o dia + hora do que é de ontem.
      expect(find.text('Lote um · com foto · 09:12'), findsOneWidget);
      expect(
        find.text('Plasmar Embalagens · “oi” · 25/10 · 09:14'),
        findsOneWidget,
      );
      expect(find.text('Na fila'), findsNWidgets(2));
      expect(find.text('Mensagem com imagem'), findsOneWidget);
      expect(find.text('A imagem deve ter no máximo 2 MB.'), findsOneWidget);
      expect(find.text('Tentar'), findsOneWidget);

      encerrarFilaDe(s);
    });

    testWidgets('sem conexão avisa, e "Enviar agora" fica desligado', (
      tester,
    ) async {
      final s = await montar(
        tester,
        (_) => const FilaScreen(),
        guardadas: [acao('a', TipoDeAcao.iniciarViagem)],
      );
      JNavAction enviar() => tester.widget<JNavAction>(
        find.widgetWithText(JNavAction, 'Enviar agora'),
      );
      servidor.erro('PATCH coletas/1/status', 'caiu', status: 500);

      expect(find.text('Sem conexão'), findsOneWidget);
      expect(enviar().onTap, isNull);

      // O servidor volta a responder (com erro passageiro): o aviso some e a
      // ação segue esperando, agora com "Enviar agora" ligado.
      s.conexao.registrarContato();
      await tester.pumpAndSettle();
      expect(find.text('Sem conexão'), findsNothing);
      expect(s.fila.acoes.single.estado, EstadoDaAcao.naFila);
      expect(enviar().onTap, isNotNull);

      encerrarFilaDe(s);
    });

    testWidgets('"Enviar agora" manda o que espera', (tester) async {
      servidor.erro('PATCH coletas/1/status', 'caiu', status: 500);
      final s = await montar(
        tester,
        (_) => const FilaScreen(),
        guardadas: [acao('a', TipoDeAcao.iniciarViagem)],
      );
      s.conexao.registrarContato();
      await tester.pumpAndSettle();
      // O servidor respondeu 500: a ação segue na fila.
      expect(s.fila.acoes, hasLength(1));

      servidor.json('PATCH coletas/1/status', {'ok': true});
      await tocar(tester, find.text('Enviar agora'));

      expect(s.fila.acoes, isEmpty);
      expect(find.text('Nada esperando'), findsNWidgets(2));

      encerrarFilaDe(s);
    });

    testWidgets('numa falha: "Tentar de novo" reenvia e "Descartar" tira', (
      tester,
    ) async {
      final s = await montar(
        tester,
        (_) => const FilaScreen(),
        guardadas: [
          acao(
            'a',
            TipoDeAcao.iniciarViagem,
            estado: EstadoDaAcao.falhou,
            motivo: 'Pagamento não confirmado.',
            titulo: 'Iniciar viagem',
            coleta: 1,
          ),
          acao(
            'b',
            TipoDeAcao.mensagem,
            estado: EstadoDaAcao.falhou,
            motivo: 'Você não participa mais desta coleta.',
            coleta: 2,
          ),
        ],
      );
      // Com sinal: "Tentar de novo" só envia quando o servidor está ao alcance.
      s.conexao.registrarContato();
      await tester.pumpAndSettle();

      await tocar(tester, find.text('Pagamento não confirmado.'));
      expect(botao('Tentar de novo'), findsOneWidget);
      expect(botao('Descartar'), findsOneWidget);
      servidor.json('PATCH coletas/1/status', {'ok': true});
      await tocar(tester, botao('Tentar de novo'));
      expect(servidor.de('PATCH coletas/1/status'), hasLength(1));
      expect(s.fila.acoes.map((a) => a.coletaId), [2]);

      await tocar(tester, find.text('Você não participa mais desta coleta.'));
      await tocar(tester, botao('Descartar'));
      expect(s.fila.acoes, isEmpty);
      expect(servidor.de('POST mensagens/2'), isEmpty);

      encerrarFilaDe(s);
    });

    testWidgets('o que espera pode ser descartado, mas não "tentar de novo"', (
      tester,
    ) async {
      final s = await montar(
        tester,
        (_) => const FilaScreen(),
        guardadas: [acao('a', TipoDeAcao.mensagem, detalhe: 'Plasmar · “oi”')],
      );
      s.conexao.registrarFalhaDeRede();
      await tester.pumpAndSettle();

      await tocar(tester, find.textContaining('Plasmar · “oi”'));
      expect(botao('Tentar de novo'), findsNothing);
      await tocar(tester, botao('Voltar'));
      expect(s.fila.acoes, hasLength(1));

      await tocar(tester, find.textContaining('Plasmar · “oi”'));
      await tocar(tester, botao('Descartar'));
      expect(s.fila.acoes, isEmpty);

      encerrarFilaDe(s);
    });
  });

  group('quandoNaFila', () {
    test('hoje só a hora; outro dia, o dia e a hora', () {
      final agora = DateTime(2026, 10, 26, 15);
      expect(quandoNaFila(DateTime(2026, 10, 26, 9, 5), agora), '09:05');
      expect(
        quandoNaFila(DateTime(2026, 10, 25, 23, 59), agora),
        '25/10 · 23:59',
      );
    });
  });

  group('o aviso "sem conexão" (12.1)', () {
    testWidgets('aparece quando o servidor não responde e some quando volta', (
      tester,
    ) async {
      final s = await montar(
        tester,
        (s) => Scaffold(
          body: AvisoSemConexao(conexao: s.conexao, fila: s.fila),
        ),
      );
      expect(find.text('Sem conexão'), findsNothing);

      s.conexao.registrarFalhaDeRede();
      await tester.pumpAndSettle();
      expect(find.text('Sem conexão'), findsOneWidget);
      expect(
        find.textContaining('Algumas ações ficam na fila'),
        findsOneWidget,
      );
      // Sem nada na fila, não oferece o atalho.
      expect(find.textContaining('Ver a fila'), findsNothing);

      s.conexao.registrarContato();
      await tester.pumpAndSettle();
      expect(find.text('Sem conexão'), findsNothing);

      encerrarFilaDe(s);
    });

    testWidgets('com ação na fila, oferece abrir a fila', (tester) async {
      final s = await montar(
        tester,
        (s) => Scaffold(
          body: AvisoSemConexao(conexao: s.conexao, fila: s.fila),
        ),
        guardadas: [
          acao('a', TipoDeAcao.mensagem),
          acao('b', TipoDeAcao.mensagem),
        ],
      );
      s.conexao.registrarFalhaDeRede();
      await tester.pumpAndSettle();

      await tocar(tester, find.text('Ver a fila (2)'));
      expect(find.text('Fila de ações'), findsOneWidget);

      encerrarFilaDe(s);
    });

    testWidgets('na casca do app, fica no alto e a barra de abas continua', (
      tester,
    ) async {
      usarTelaDeCelular(tester);
      final casca = await AppHarness.criar(roles: [UserRole.gerador]);
      addTearDown(casca.dispose);
      await tester.pumpWidget(casca.app());
      await tester.pumpAndSettle();
      final s = AppScope.of(tester.element(find.byType(AppShell)));
      expect(find.text('Sem conexão'), findsNothing);

      s.conexao.registrarFalhaDeRede();
      await tester.pumpAndSettle();
      expect(find.text('Sem conexão'), findsOneWidget);
      expect(find.byType(JTabBar), findsOneWidget);
      // O aviso fica acima do conteúdo.
      expect(
        tester.getTopLeft(find.text('Sem conexão')).dy,
        lessThan(tester.getTopLeft(find.byType(JTabBar)).dy),
      );

      s.conexao.registrarContato();
      await tester.pumpAndSettle();
      expect(find.text('Sem conexão'), findsNothing);
    });
  });

  group('em Mais', () {
    Future<AppServices> abrirMais(
      WidgetTester tester, {
      List<AcaoNaFila> guardadas = const [],
    }) => montar(
      tester,
      (s) {
        final usuario = h.auth.state.user!;
        return MaisScreen(
          user: usuario,
          modo: Modo.empresa,
          modos: const [Modo.empresa],
          onTrocarModo: (_) {},
        );
      },
      guardadas: guardadas,
      entrar: true,
    );

    testWidgets('a linha da fila conta o que espera e o que falhou', (
      tester,
    ) async {
      final s = await abrirMais(tester);
      expect(find.text('Fila de ações'), findsOneWidget);
      expect(find.text('Nada esperando'), findsOneWidget);

      s.conexao.registrarFalhaDeRede();
      await s.fila.enfileirar(
        tipo: TipoDeAcao.mensagem,
        coletaId: 1,
        titulo: 'Mensagem',
        detalhe: '',
        metodo: 'POST',
        caminho: 'mensagens/1',
      );
      await s.fila.enfileirar(
        tipo: TipoDeAcao.mensagem,
        coletaId: 1,
        titulo: 'Mensagem',
        detalhe: '',
        metodo: 'POST',
        caminho: 'mensagens/1',
      );
      await tester.pumpAndSettle();
      expect(find.text('2 esperando a conexão'), findsOneWidget);

      await tocar(tester, find.text('Fila de ações'));
      expect(find.text('2 itens esperando'), findsOneWidget);

      encerrarFilaDe(s);
    });

    testWidgets('sair sem nada na fila sai direto', (tester) async {
      final s = await abrirMais(tester);
      await tocar(tester, find.text('Sair'));

      expect(find.text('Sair e descartar a fila?'), findsNothing);
      expect(h.auth.state.status, AuthStatus.unauthenticated);

      encerrarFilaDe(s);
    });

    testWidgets('sair com ação na fila avisa que ela será descartada', (
      tester,
    ) async {
      final s = await abrirMais(
        tester,
        guardadas: [acao('a', TipoDeAcao.mensagem)],
      );
      s.conexao.registrarFalhaDeRede();
      await tester.pumpAndSettle();

      await tocar(tester, find.text('Sair'));
      expect(find.text('Sair e descartar a fila?'), findsOneWidget);
      expect(find.textContaining('Há 1 ação'), findsOneWidget);

      // Continuar no app: nada muda.
      await tocar(tester, botao('Continuar no app'));
      expect(h.auth.state.status, AuthStatus.authenticated);
      expect(s.fila.acoes, hasLength(1));

      await tocar(tester, find.text('Sair'));
      await tocar(tester, botao('Sair e descartar'));
      await tester.pumpAndSettle();

      expect(h.auth.state.status, AuthStatus.unauthenticated);
      expect(s.fila.acoes, isEmpty);
      expect(armazenamento.apagados, contains(1));

      encerrarFilaDe(s);
    });

    testWidgets('falhas na fila também entram no aviso de saída', (
      tester,
    ) async {
      final s = await abrirMais(
        tester,
        guardadas: [
          acao('a', TipoDeAcao.mensagem, estado: EstadoDaAcao.falhou),
          acao('b', TipoDeAcao.mensagem, estado: EstadoDaAcao.falhou),
        ],
      );
      await tocar(tester, find.text('Sair'));
      expect(find.textContaining('Há 2 ações'), findsOneWidget);
      await tocar(tester, botao('Continuar no app'));

      encerrarFilaDe(s);
    });
  });
}
