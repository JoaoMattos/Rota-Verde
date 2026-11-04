import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/admin/presentation/ajustes_screen.dart';
import 'package:rota_verde/features/admin/presentation/dinheiro_screen.dart';
import 'package:rota_verde/features/admin/presentation/saude_screen.dart';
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

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  group('Dinheiro', () {
    Future<void> abrir(
      WidgetTester tester, {
      Duration? atualizarACada,
      AbaId abaAtiva = AbaId.dinheiro,
    }) => abrirNoAdmin(
      tester,
      servidor,
      DinheiroScreen(atualizarACada: atualizarACada),
      envolver: (filho) => NavegacaoDoShell(
        irPara: (_) {},
        abaAtiva: abaAtiva,
        child: Scaffold(body: filho),
      ),
    );

    testWidgets('mostra os indicadores sem refazer nenhuma conta', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.text('Dinheiro'), findsOneWidget);
      expect(find.text('RECEITA DA PLATAFORMA'), findsOneWidget);
      expect(find.text('R\$ 4.621'), findsOneWidget);
      expect(
        find.text(
          '▲ aumento de 12,5% sobre o período anterior · 2,0% do volume',
        ),
        findsOneWidget,
      );
      expect(find.text('R\$ 231.000'), findsOneWidget);
      expect(find.text('sem período anterior para comparar'), findsOneWidget);
      expect(find.text('3 pagamentos'), findsOneWidget);
      expect(find.text('14 pagamentos'), findsOneWidget);
      expect(find.text('1 estorno'), findsOneWidget);
      expect(find.text('R\$ 900 aguardando'), findsOneWidget);
      expect(
        servidor.de('GET admin/financeiro').single.consulta['periodo'],
        '30d',
      );
      await desmontarAdmin(tester);
    });

    testWidgets(
      'a tarja SIMULADO está à vista enquanto o provedor é simulado',
      (tester) async {
        await abrir(tester);
        expect(find.text('PAGAMENTOS SIMULADOS'), findsOneWidget);
        expect(
          find.textContaining('nenhum valor abaixo move dinheiro real'),
          findsOneWidget,
        );
        await desmontarAdmin(tester);
      },
    );

    testWidgets('com provedor real o aviso some', (tester) async {
      servidor.json('GET admin/financeiro', financeiroJson(simulado: false));
      await abrir(tester);
      expect(find.text('PAGAMENTOS SIMULADOS'), findsNothing);
      await desmontarAdmin(tester);
    });

    testWidgets('sem movimento nenhum, o aviso continua (lado seguro)', (
      tester,
    ) async {
      servidor.json('GET admin/financeiro', {
        ...financeiroJson(simulado: false),
        'livroRazao': [],
      });
      await abrir(tester);
      expect(find.text('PAGAMENTOS SIMULADOS'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('trocar o período lê de novo com o período novo', (
      tester,
    ) async {
      await abrir(tester);
      await tocar(tester, find.text('7 d'));
      expect(
        servidor.de('GET admin/financeiro').last.consulta['periodo'],
        '7d',
      );
      await tocar(tester, find.text('12 m'));
      expect(
        servidor.de('GET admin/financeiro').last.consulta['periodo'],
        '12m',
      );
      await tocar(tester, find.text('24 h'));
      expect(
        servidor.de('GET admin/financeiro').last.consulta['periodo'],
        '24h',
      );
      await desmontarAdmin(tester);
    });

    testWidgets('o funil e os meios mostram os números em palavras', (
      tester,
    ) async {
      await abrir(tester);
      await tester.scrollUntilVisible(
        find.text('Liberado'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Aguardando'), findsOneWidget);
      expect(find.text('Em custódia'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Débito'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Pix'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('40%'), findsOneWidget);
      expect(find.text('10%'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('o livro-razão destaca as exceções, e "Só exceções" filtra', (
      tester,
    ) async {
      await abrir(tester);
      await tester.scrollUntilVisible(
        find.text('Aguardando → Recusado'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Aguardando → Em custódia'), findsOneWidget);
      expect(find.text('Aguardando → Recusado'), findsOneWidget);
      expect(find.textContaining('cartão sem limite'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Só exceções'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tocar(tester, find.byType(CupertinoSwitch));
      expect(find.text('Aguardando → Em custódia'), findsNothing);
      expect(find.text('Aguardando → Recusado'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('lê de novo a cada 30 s com a aba à vista, e não escondida', (
      tester,
    ) async {
      await abrir(tester, atualizarACada: const Duration(seconds: 30));
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(servidor.de('GET admin/financeiro'), hasLength(2));
      await desmontarAdmin(tester);

      final outro = servidorDoAdmin();
      await abrirNoAdmin(
        tester,
        outro,
        const DinheiroScreen(atualizarACada: Duration(seconds: 30)),
        envolver: (filho) => NavegacaoDoShell(
          irPara: (_) {},
          abaAtiva: AbaId.torre,
          child: Scaffold(body: filho),
        ),
      );
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(outro.de('GET admin/financeiro'), isEmpty);
      await desmontarAdmin(tester);
    });

    testWidgets('403: sem acesso', (tester) async {
      servidor.erro('GET admin/financeiro', 'Acesso restrito.', status: 403);
      await abrir(tester);
      expect(find.text('Sem acesso ao painel'), findsOneWidget);
      expect(find.text('RECEITA DA PLATAFORMA'), findsNothing);
      await desmontarAdmin(tester);
    });

    testWidgets('falha: erro com "Tentar de novo"', (tester) async {
      servidor.erro('GET admin/financeiro', 'Banco fora do ar.', status: 500);
      await abrir(tester);
      expect(find.text('Banco fora do ar.'), findsOneWidget);
      servidor.json('GET admin/financeiro', financeiroJson());
      await tocar(tester, find.text('Tentar de novo'));
      expect(find.text('RECEITA DA PLATAFORMA'), findsOneWidget);
      await desmontarAdmin(tester);
    });
  });

  group('Saúde', () {
    Future<void> abrir(WidgetTester tester, {Duration? atualizarACada}) =>
        abrirNoAdmin(
          tester,
          servidor,
          SaudeScreen(
            atualizarACada: atualizarACada,
            ambiente: 'DEV',
            enderecoDaApi: 'https://api.test/api',
          ),
        );

    testWidgets('mostra os quatro serviços com o estado em palavras', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.text('Saúde do sistema'), findsOneWidget);
      expect(find.text('OPERANDO'), findsOneWidget);
      expect(find.text('ATENÇÃO'), findsOneWidget);
      expect(find.text('SIMULADO'), findsWidgets);
      expect(
        find.textContaining('API (NestJS)', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Banco MySQL', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Render · rota-verde-api', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('5 h 0 min'), findsOneWidget);
      expect(find.text('3 de 1.000'), findsOneWidget);
      expect(find.text('620 ms'), findsOneWidget);
      expect(find.text('4 de 100'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Provedor simulado', findRichText: true).last,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('SIMULADO'), findsWidgets);
      await desmontarAdmin(tester);
    });

    testWidgets('avisa que os três ambientes falam com a mesma API', (
      tester,
    ) async {
      await abrir(tester);
      expect(
        find.text('OS TRÊS AMBIENTES FALAM COM A MESMA API'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Este aplicativo está em DEV e consulta https://api.test/api',
        ),
        findsOneWidget,
      );
      await desmontarAdmin(tester);
    });

    testWidgets('rotas lentas, armazenamento e maiores tabelas', (
      tester,
    ) async {
      await abrir(tester);
      await tester.scrollUntilVisible(
        find.textContaining('Maiores tabelas', findRichText: true),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('GET /api/coletas'), findsOneWidget);
      expect(find.text('910 ms'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      expect(find.text('40,0 MB nas tabelas com arquivo'), findsOneWidget);
      expect(find.text('50,0 MB no total'), findsOneWidget);
      expect(find.text('30,0 MB · ~900 linhas'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('lê de novo a cada 30 s', (tester) async {
      await abrir(tester, atualizarACada: const Duration(seconds: 30));
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(servidor.de('GET admin/saude'), hasLength(2));
      await desmontarAdmin(tester);
    });

    testWidgets('403: sem acesso', (tester) async {
      servidor.erro('GET admin/saude', 'Acesso restrito.', status: 403);
      await abrir(tester);
      expect(find.text('Sem acesso ao painel'), findsOneWidget);
      await desmontarAdmin(tester);
    });
  });

  group('Ajustes', () {
    Future<void> abrir(WidgetTester tester) => abrirNoAdmin(
      tester,
      servidor,
      const AjustesScreen(enderecoDaApi: 'https://api.test/api'),
    );

    testWidgets('só leitura: comissões, prazos, limites e administradores', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.text('Ajustes'), findsOneWidget);
      expect(find.text('SOMENTE LEITURA'), findsOneWidget);
      expect(find.text('Comissões'), findsOneWidget);
      expect(find.text('48 h'), findsOneWidget);
      expect(find.text('2 MB'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Ana Souza'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('ativa'), findsOneWidget);
      expect(find.text('Pedro Lima'), findsOneWidget);
      expect(find.text('suspensa'), findsOneWidget);
      // Nenhum campo editável: não há botão de salvar.
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Salvar'), findsNothing);
      await desmontarAdmin(tester);
    });

    testWidgets(
      'segurança e provedores: o que está pendente e o que é simulado',
      (tester) async {
        await abrir(tester);
        await tester.scrollUntilVisible(
          find.text('Provedores'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('pendente'), findsOneWidget);
        expect(find.text('Nenhum dinheiro real se move.'), findsNWidgets(2));
        expect(find.text('Simulado'), findsOneWidget);
        expect(find.text('Emissor simulado'), findsOneWidget);
        expect(servidor.de('GET pagamentos/provedor'), hasLength(1));
        expect(
          servidor.de('GET documentos/provedor'),
          hasLength(greaterThanOrEqualTo(1)),
        );
        await desmontarAdmin(tester);
      },
    );

    testWidgets('provedor fora do ar não derruba a tela', (tester) async {
      servidor.erro('GET pagamentos/provedor', 'fora', status: 500);
      await abrir(tester);
      await tester.scrollUntilVisible(
        find.text('Provedores'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('sem leitura'), findsOneWidget);
      await desmontarAdmin(tester);
    });

    testWidgets('403: sem acesso', (tester) async {
      servidor.erro('GET admin/ajustes', 'Acesso restrito.', status: 403);
      await abrir(tester);
      expect(find.text('Sem acesso ao painel'), findsOneWidget);
      await desmontarAdmin(tester);
    });
  });
}
