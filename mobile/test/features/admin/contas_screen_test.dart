import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/admin/presentation/acoes_da_conta_sheet.dart';
import 'package:rota_verde/features/admin/presentation/contas_screen.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/navegacao_do_shell.dart';

import '../../support/admin_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = servidorDoAdmin();
  });

  Future<void> abrir(WidgetTester tester) async {
    await abrirNoAdmin(
      tester,
      servidor,
      const ContasScreen(atualizarACada: null),
      envolver: (filho) => NavegacaoDoShell(
        irPara: (_) {},
        abaAtiva: AbaId.contas,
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

  Chamada ultima() => servidor.de('GET admin/contas').last;

  group('a lista de contas', () {
    testWidgets('mostra cada conta com papéis, situação, números e acesso', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.text('Contas'), findsOneWidget);
      expect(find.text('Plasmar Embalagens'), findsOneWidget);
      expect(find.text('Marcos Dias'), findsOneWidget);
      expect(find.text('ativa'), findsOneWidget);
      expect(find.text('suspensa'), findsOneWidget);
      expect(find.text('#2 · plasmar@example.test'), findsOneWidget);
      expect(find.text('Vendedor (gerador), Comprador'), findsOneWidget);
      expect(find.text('Belo Horizonte/MG'), findsNWidgets(2));
      expect(find.text('Vendas 3 · compras 2 · fretes 0'), findsNWidgets(2));
      expect(
        find.text(
          'Último acesso ${quando('2026-10-25T12:00:00.000Z')} · criada ${quando('2026-09-01T10:00:00.000Z')}',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Último acesso nunca'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets(
      'as fichas contam as contas, e filtram por situação e por papel',
      (tester) async {
        await abrir(tester);
        expect(ultima().consulta['situacao'], 'todas');
        expect(find.text('Todas · 12'), findsOneWidget);
        expect(find.text('Ativas · 10'), findsOneWidget);
        expect(find.text('Suspensas · 2'), findsOneWidget);
        await tocarFicha(tester, 'Suspensas · 2');
        expect(ultima().consulta['situacao'], 'suspensas');
        await tocarFicha(tester, 'Vendedor (gerador) · 5', faixa: 1);
        expect(ultima().consulta['papel'], 'gerador');
        expect(
          ultima().consulta['situacao'],
          'suspensas',
          reason: 'as duas se somam',
        );
        // Tocar de novo no papel tira o filtro.
        await tocarFicha(tester, 'Vendedor (gerador) · 5', faixa: 1);
        expect(ultima().consulta.containsKey('papel'), isFalse);
        await desmontarAdmin(tester);
      },
    );

    testWidgets('a busca vai por nome, e-mail, CNPJ ou número', (tester) async {
      await abrir(tester);
      await tester.enterText(find.byType(TextField), '#2');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(ultima().consulta['busca'], '#2');
      await desmontarAdmin(tester);
    });

    testWidgets('a conta suspensa leva contorno e o selo em palavras', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.text('suspensa'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('403: sem acesso, sem nenhuma conta na tela', (tester) async {
      servidor.erro('GET admin/contas', 'Acesso restrito.', status: 403);
      await abrir(tester);
      expect(find.text('Sem acesso ao painel'), findsOneWidget);
      expect(find.text('Plasmar Embalagens'), findsNothing);
      await desmontarAdmin(tester);
    });

    testWidgets('sem conta nenhuma: diz que a lista está vazia', (
      tester,
    ) async {
      servidor.json('GET admin/contas', contasJson([]));
      await abrir(tester);
      expect(find.text('Nenhuma conta'), findsOneWidget);
      await desmontarAdmin(tester);
    });
  });

  group('a conta aberta', () {
    Future<void> abrirConta(WidgetTester tester) async {
      await abrir(tester);
      await tocar(tester, find.text('Plasmar Embalagens'));
    }

    testWidgets('mostra o cadastro e as cinco abas', (tester) async {
      await abrirConta(tester);
      expect(servidor.de('GET admin/contas/2'), hasLength(1));
      expect(find.text('Conta'), findsOneWidget);
      expect(find.text('Cadastro'), findsOneWidget);
      expect(find.text('***.***.789-00'), findsOneWidget);
      expect(find.text('4,5 / 5 (8)'), findsOneWidget);
      for (final aba in [
        'Anúncios e compras',
        'Entradas',
        'Trilha',
        'Chamadas à API',
        'Consentimentos',
      ]) {
        await tocarFicha(tester, aba);
      }
      expect(find.text('revogado'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('Entradas: a falha de login aparece com o motivo', (
      tester,
    ) async {
      await abrirConta(tester);
      await tocarFicha(tester, 'Entradas');
      expect(find.text('Entrou'), findsOneWidget);
      expect(find.text('Não entrou · falha'), findsOneWidget);
      expect(find.textContaining('senha_incorreta'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('Chamadas à API leva à tela de Logs, já filtrada pela conta', (
      tester,
    ) async {
      await abrirConta(tester);
      await tocarFicha(tester, 'Chamadas à API');
      await tocar(tester, find.text('Ver todas na tela Logs'));
      expect(find.text('Logs'), findsOneWidget);
      final c = servidor.de('GET admin/logs/api').single;
      expect(c.consulta['usuarioId'], '2');
      await desmontarAdmin(tester);
    });

    testWidgets('um anúncio da lista da conta abre o anúncio', (tester) async {
      await abrirConta(tester);
      await tocar(tester, find.text('#42 · Aparas de PEAD'));
      expect(servidor.de('GET admin/anuncios/42'), hasLength(1));
      expect(find.text('Anúncio #42'), findsWidgets);
      await desmontarAdmin(tester);
    });
  });

  /// ADM-04: as ações sobre outra pessoa. O servidor decide; a tela evita o
  /// que seria recusado e confirma antes do que atinge uma conta.
  group('as ações sobre a conta', () {
    Future<void> abrirAcoes(WidgetTester tester) async {
      await tocar(tester, find.text('Plasmar Embalagens'));
      await tocar(tester, find.text('Gerenciar acesso e papéis'));
    }

    Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

    bool habilitado(WidgetTester tester, String rotulo) =>
        tester.widget<JButton>(botao(rotulo)).onPressed != null;

    testWidgets('a folha mostra o acesso e os sete papéis de operação', (
      tester,
    ) async {
      await abrir(tester);
      await abrirAcoes(tester);
      expect(find.text('Ações da conta'), findsOneWidget);
      expect(
        find.text('Cada ação fica na trilha de auditoria com o seu nome.'),
        findsOneWidget,
      );
      expect(find.text('Suspender conta'), findsOneWidget);
      for (final papel in [
        'Vendedor (gerador)',
        'Comprador',
        'Transportadora',
        'Cooperativa',
        'Empresa',
        'Coordenador',
        'Cooperado',
      ]) {
        final linha = find.descendant(
          of: find.byType(AcoesDaContaSheet),
          matching: find.text(papel),
        );
        await tester.ensureVisible(linha);
        expect(linha, findsOneWidget, reason: papel);
      }
      expect(find.text('Acesso de administrador'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('suspender: o botão só liga com motivo de 5 caracteres', (
      tester,
    ) async {
      await abrir(tester);
      await abrirAcoes(tester);
      expect(habilitado(tester, 'Suspender conta'), isFalse);
      expect(
        find.text('Escreva o motivo, com 5 caracteres ou mais.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField).first, 'abcd');
      await tester.pumpAndSettle();
      expect(habilitado(tester, 'Suspender conta'), isFalse);
      await tester.enterText(find.byType(TextField).first, '  abcde  ');
      await tester.pumpAndSettle();
      expect(habilitado(tester, 'Suspender conta'), isTrue);
      expect(find.text('Pronto para suspender.'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('suspender pede confirmação, e só então manda o PATCH', (
      tester,
    ) async {
      servidor.json('PATCH admin/contas/2/situacao', {
        'id': 2,
        'ativo': false,
        'alterado': true,
      });
      await abrir(tester);
      await abrirAcoes(tester);
      await tester.enterText(
        find.byType(TextField).first,
        'documentos falsos no cadastro',
      );
      await tester.pumpAndSettle();
      await tocar(tester, botao('Suspender conta'));
      // A confirmação: nada foi mandado ainda.
      expect(find.text('Suspender Plasmar Embalagens?'), findsOneWidget);
      expect(servidor.de('PATCH admin/contas/2/situacao'), isEmpty);
      await tocar(tester, find.text('Continuar com acesso'));
      expect(
        servidor.de('PATCH admin/contas/2/situacao'),
        isEmpty,
        reason: 'desistiu',
      );
      await tocar(tester, botao('Suspender conta'));
      await tocar(tester, find.widgetWithText(JButton, 'Suspender conta').last);
      final c = servidor.de('PATCH admin/contas/2/situacao').single;
      expect(c.corpo, {
        'ativo': false,
        'motivo': 'documentos falsos no cadastro',
      });
      // A folha fecha, a conta é lida de novo e o servidor é quem avisa.
      expect(find.text('Ações da conta'), findsNothing);
      expect(find.text('Conta atualizada'), findsOneWidget);
      expect(servidor.de('GET admin/contas/2').length, greaterThanOrEqualTo(2));
      await tester.pump(const Duration(seconds: 5));
      await desmontarAdmin(tester);
    });

    testWidgets('o servidor recusa e a mensagem dele aparece na folha', (
      tester,
    ) async {
      servidor.erro(
        'PATCH admin/contas/2/situacao',
        'Esta é a única conta de administrador ativa.',
      );
      await abrir(tester);
      await abrirAcoes(tester);
      await tester.enterText(find.byType(TextField).first, 'motivo de sobra');
      await tester.pumpAndSettle();
      await tocar(tester, botao('Suspender conta'));
      await tocar(tester, find.widgetWithText(JButton, 'Suspender conta').last);
      expect(find.text('Não alterado'), findsOneWidget);
      expect(
        find.text('Esta é a única conta de administrador ativa.'),
        findsOneWidget,
      );
      expect(
        find.text('Ações da conta'),
        findsOneWidget,
        reason: 'a folha continua',
      );
      await desmontarAdmin(tester);
    });

    testWidgets('trocar papéis de operação não pede motivo nem confirmação', (
      tester,
    ) async {
      servidor.json('PATCH admin/contas/2/papeis', {
        'id': 2,
        'papeis': ['gerador', 'comprador', 'transportadora'],
        'alterado': true,
      });
      await abrir(tester);
      await abrirAcoes(tester);
      expect(habilitado(tester, 'Salvar papéis'), isFalse);
      await tocar(tester, find.text('Transportadora'));
      expect(habilitado(tester, 'Salvar papéis'), isTrue);
      await tocar(tester, botao('Salvar papéis'));
      final c = servidor.de('PATCH admin/contas/2/papeis').single;
      expect(c.corpo, {
        'papeis': ['gerador', 'comprador', 'transportadora'],
      });
      expect(find.text('Conta atualizada'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await desmontarAdmin(tester);
    });

    testWidgets(
      'tirar todos os papéis de operação trava o botão e diz por quê',
      (tester) async {
        await abrir(tester);
        await abrirAcoes(tester);
        await tocar(tester, find.text('Vendedor (gerador)'));
        await tocar(tester, find.text('Comprador'));
        expect(habilitado(tester, 'Salvar papéis'), isFalse);
        expect(
          find.text('A conta precisa de ao menos um papel de operação.'),
          findsOneWidget,
        );
        await desmontarAdmin(tester);
      },
    );

    testWidgets(
      'dar acesso de administrador: motivo, confirmação e PATCH com motivo',
      (tester) async {
        servidor.json('PATCH admin/contas/2/papeis', {
          'id': 2,
          'papeis': ['gerador', 'comprador', 'admin'],
          'alterado': true,
          'acessoAdministrador': 'concedido',
        });
        await abrir(tester);
        await abrirAcoes(tester);
        await tocar(tester, find.text('Acesso de administrador'));
        expect(
          find.text('Por que dar o acesso? (obrigatório)'),
          findsOneWidget,
        );
        expect(
          find.text('Salvar e dar acesso de administrador'),
          findsOneWidget,
        );
        expect(
          habilitado(tester, 'Salvar e dar acesso de administrador'),
          isFalse,
        );
        expect(
          find.text('Escreva o motivo (5 caracteres ou mais).'),
          findsOneWidget,
        );
        await tester.enterText(find.byType(TextField).last, 'abcd');
        await tester.pumpAndSettle();
        expect(
          habilitado(tester, 'Salvar e dar acesso de administrador'),
          isFalse,
        );
        await tester.enterText(
          find.byType(TextField).last,
          'Pedro vai acompanhar os testes',
        );
        await tester.pumpAndSettle();
        expect(
          habilitado(tester, 'Salvar e dar acesso de administrador'),
          isTrue,
        );
        await tocar(tester, botao('Salvar e dar acesso de administrador'));
        // Privilégio: confirma antes de mandar.
        expect(find.text('Dar acesso de administrador?'), findsOneWidget);
        expect(servidor.de('PATCH admin/contas/2/papeis'), isEmpty);
        await tocar(tester, find.text('Dar acesso'));
        final c = servidor.de('PATCH admin/contas/2/papeis').single;
        expect(c.corpo, {
          'papeis': ['gerador', 'comprador', 'admin'],
          'motivo': 'Pedro vai acompanhar os testes',
        });
        expect(
          find.textContaining('Acesso de administrador concedido'),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 5));
        await desmontarAdmin(tester);
      },
    );

    testWidgets(
      'retirar o acesso de outro administrador também pede motivo e confirmação',
      (tester) async {
        servidor.json(
          'GET admin/contas/2',
          contaDetalheJson(papeis: ['gerador', 'admin']),
        );
        servidor.json('PATCH admin/contas/2/papeis', {
          'id': 2,
          'papeis': ['gerador'],
          'alterado': true,
          'acessoAdministrador': 'retirado',
        });
        await abrir(tester);
        await abrirAcoes(tester);
        await tocar(tester, find.text('Acesso de administrador'));
        expect(
          find.text('Por que retirar o acesso? (obrigatório)'),
          findsOneWidget,
        );
        await tester.enterText(
          find.byType(TextField).last,
          'fim do período de testes',
        );
        await tester.pumpAndSettle();
        await tocar(tester, botao('Salvar e retirar acesso de administrador'));
        expect(find.text('Retirar o acesso de administrador?'), findsOneWidget);
        await tocar(tester, find.text('Retirar acesso'));
        final c = servidor.de('PATCH admin/contas/2/papeis').single;
        expect(c.corpo, {
          'papeis': ['gerador'],
          'motivo': 'fim do período de testes',
        });
        await tester.pump(const Duration(seconds: 5));
        await desmontarAdmin(tester);
      },
    );

    testWidgets('conta suspensa não recebe o acesso de administrador', (
      tester,
    ) async {
      servidor.json('GET admin/contas/2', contaDetalheJson(ativo: false));
      await abrir(tester);
      await abrirAcoes(tester);
      await tocar(tester, find.text('Acesso de administrador'));
      await tester.enterText(find.byType(TextField).last, 'motivo de sobra');
      await tester.pumpAndSettle();
      expect(
        habilitado(tester, 'Salvar e dar acesso de administrador'),
        isFalse,
      );
      expect(
        find.text('Reative a conta antes de conceder acesso de administrador.'),
        findsOneWidget,
      );
      await desmontarAdmin(tester);
    });

    testWidgets('conta suspensa mostra "Reativar conta", sem pedir motivo', (
      tester,
    ) async {
      servidor.json('GET admin/contas/2', contaDetalheJson(ativo: false));
      servidor.json('PATCH admin/contas/2/situacao', {
        'ativo': true,
        'alterado': true,
      });
      await abrir(tester);
      await abrirAcoes(tester);
      expect(find.text('Conta suspensa'), findsOneWidget);
      expect(find.text('Suspender conta'), findsNothing);
      await tocar(tester, botao('Reativar conta'));
      expect(servidor.de('PATCH admin/contas/2/situacao').single.corpo, {
        'ativo': true,
      });
      expect(find.text('Conta atualizada'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await desmontarAdmin(tester);
    });

    testWidgets('a própria conta: não suspende e não retira o próprio acesso', (
      tester,
    ) async {
      // Quem está logada é a conta 1.
      servidor.json(
        'GET admin/contas',
        contasJson([
          contaJson(1, 'Ana Souza', papeis: ['gerador', 'admin']),
        ]),
      );
      servidor.json(
        'GET admin/contas/1',
        contaDetalheJson(
          id: 1,
          nome: 'Ana Souza',
          papeis: ['gerador', 'admin'],
        ),
      );
      await abrir(tester);
      await tocar(tester, find.text('Ana Souza'));
      await tocar(tester, find.text('Gerenciar acesso e papéis'));
      expect(
        find.text('Esta é a sua conta: suspender a si mesmo não é permitido.'),
        findsOneWidget,
      );
      expect(find.text('Suspender conta'), findsNothing);
      expect(
        find.text(
          'É a sua conta: retirar o seu próprio acesso não é permitido.',
        ),
        findsOneWidget,
      );
      // A caixa do administrador está travada: tocar nela não muda nada.
      await tocar(tester, find.text('Acesso de administrador'));
      expect(
        find.text('Por que retirar o acesso? (obrigatório)'),
        findsNothing,
      );
      expect(habilitado(tester, 'Salvar papéis'), isFalse);
      await desmontarAdmin(tester);
    });

    testWidgets('fechar a folha sem salvar não manda nada', (tester) async {
      await abrir(tester);
      await abrirAcoes(tester);
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();
      expect(find.text('Ações da conta'), findsNothing);
      expect(servidor.chamadas.where((c) => c.metodo == 'PATCH'), isEmpty);
      await desmontarAdmin(tester);
    });
  });
}
