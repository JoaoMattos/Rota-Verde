import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/admin/presentation/torre_screen.dart';
import 'package:rota_verde/features/admin/presentation/widgets/graficos.dart';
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

  Future<void> abrir(
    WidgetTester tester, {
    Duration? atualizarACada,
    AbaId? abaAtiva = AbaId.torre,
  }) async {
    await abrirNoAdmin(
      tester,
      servidor,
      TorreScreen(atualizarACada: atualizarACada),
      envolver: (filho) => NavegacaoDoShell(
        irPara: (_) {},
        abaAtiva: abaAtiva,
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

  testWidgets('mostra os contadores, o mapa, os eventos e as séries', (
    tester,
  ) async {
    await abrir(tester);

    expect(find.text('Torre de controle'), findsOneWidget);
    expect(find.textContaining('AO VIVO'), findsOneWidget);
    // Os contadores.
    expect(find.text('PEDIDOS ATIVOS'), findsOneWidget);
    expect(find.text('5'), findsWidgets);
    expect(find.text('USUÁRIOS ONLINE'), findsOneWidget);
    expect(find.text('12,4'), findsOneWidget);
    expect(find.text('0,0%'), findsOneWidget);
    expect(find.text('410 ms'), findsOneWidget);
    expect(find.text('1 de 1.000 chamadas'), findsNothing);
    // A legenda do mapa diz o nome e a contagem de cada status.
    expect(find.text('Disponível 3'), findsOneWidget);
    expect(find.text('Em trânsito 2'), findsOneWidget);
    expect(
      find.text('Posição relativa das coletas, sem mapa de fundo.'),
      findsOneWidget,
    );
    // Os eventos, do mais recente.
    await tester.scrollUntilVisible(
      find.text('Coleta #43 publicada'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('#42 · aguardando → em_custodia'), findsOneWidget);
    expect(find.text('FALHA DE LOGIN'), findsNothing);
    expect(find.text('LOGIN FALHO'), findsOneWidget);
    await desmontarAdmin(tester);
  });

  testWidgets(
    'o mapa não leva a coleta sem coordenada, mas a legenda a conta',
    (tester) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester);
      await tester.ensureVisible(find.byType(DispersaoDoMapa));
      await tester.pumpAndSettle();
      // 6 coletas vivas, 5 com coordenada.
      expect(
        find.bySemanticsLabel(RegExp(r'Mapa esquemático com 5 coletas vivas.')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Agendada'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tocar(tester, find.text('Agendada'));
      await tester.ensureVisible(find.byType(DispersaoDoMapa));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp(r'Mapa esquemático com 1 coletas vivas.')),
        findsOneWidget,
      );
      semantica.dispose();
      await desmontarAdmin(tester);
    },
  );

  testWidgets('filtrar os eventos por alerta', (tester) async {
    await abrir(tester);
    await tester.scrollUntilVisible(
      find.text('Alertas · 1'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Coleta #43 publicada'), findsOneWidget);
    await tocar(tester, find.text('Alertas · 1'));
    expect(find.text('Coleta #43 publicada'), findsNothing);
    expect(find.text('Falha de login na conta #7'), findsOneWidget);
    await desmontarAdmin(tester);
  });

  testWidgets('erros 5xx acima de 2% saem em âmbar, com o número', (
    tester,
  ) async {
    servidor.json('GET admin/torre', torreJson(taxaErros: 0.03));
    await abrir(tester);
    expect(find.text('3,0%'), findsOneWidget);
    expect(find.text('30 de 1.000 chamadas'), findsOneWidget);
    await desmontarAdmin(tester);
  });

  testWidgets('lê de novo a cada 10 s com a aba à vista', (tester) async {
    await abrir(tester, atualizarACada: const Duration(seconds: 10));
    expect(servidor.de('GET admin/torre'), hasLength(1));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(servidor.de('GET admin/torre'), hasLength(2));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(servidor.de('GET admin/torre'), hasLength(3));
    await desmontarAdmin(tester);
  });

  testWidgets('escondida em outra aba, não consulta nada; ao chegar nela, lê', (
    tester,
  ) async {
    final aba = ValueNotifier<AbaId>(AbaId.dinheiro);
    addTearDown(aba.dispose);
    await abrirNoAdmin(
      tester,
      servidor,
      const TorreScreen(atualizarACada: Duration(seconds: 10)),
      envolver: (filho) => ValueListenableBuilder<AbaId>(
        valueListenable: aba,
        builder: (context, atual, _) => NavegacaoDoShell(
          irPara: (_) {},
          abaAtiva: atual,
          child: Scaffold(body: filho),
        ),
      ),
    );
    expect(servidor.de('GET admin/torre'), isEmpty);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(servidor.de('GET admin/torre'), isEmpty);

    aba.value = AbaId.torre;
    await tester.pumpAndSettle();
    expect(servidor.de('GET admin/torre'), hasLength(1));
    expect(find.text('PEDIDOS ATIVOS'), findsOneWidget);

    // E escondida de novo, para de ler.
    aba.value = AbaId.pedidos;
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(servidor.de('GET admin/torre'), hasLength(1));
    await desmontarAdmin(tester);
  });

  testWidgets('puxar para baixo lê de novo', (tester) async {
    await abrir(tester);
    await tester.fling(find.byType(ListView).first, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(servidor.de('GET admin/torre'), hasLength(2));
    await desmontarAdmin(tester);
  });

  testWidgets('403: sem acesso, e sem nenhum dado de administração na tela', (
    tester,
  ) async {
    servidor.erro(
      'GET admin/torre',
      'Acesso restrito a administradores.',
      status: 403,
    );
    await abrir(tester, atualizarACada: const Duration(seconds: 10));
    expect(find.text('Sem acesso ao painel'), findsOneWidget);
    expect(find.text('Sair da conta'), findsOneWidget);
    expect(find.text('PEDIDOS ATIVOS'), findsNothing);
    // E não insiste.
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(servidor.de('GET admin/torre'), hasLength(1));
    await desmontarAdmin(tester);
  });

  testWidgets('falha na primeira leitura: erro, e "Tentar de novo" funciona', (
    tester,
  ) async {
    servidor.erro('GET admin/torre', 'Banco fora do ar.', status: 500);
    await abrir(tester);
    expect(find.text('Não foi possível carregar'), findsOneWidget);
    expect(find.text('Banco fora do ar.'), findsOneWidget);
    servidor.json('GET admin/torre', torreJson());
    await tocar(tester, find.text('Tentar de novo'));
    expect(find.text('PEDIDOS ATIVOS'), findsOneWidget);
    expect(find.text('Não foi possível carregar'), findsNothing);
    await desmontarAdmin(tester);
  });

  testWidgets(
    'atualização que falha mantém os dados e avisa que podem estar velhos',
    (tester) async {
      await abrir(tester, atualizarACada: const Duration(seconds: 10));
      servidor.erro('GET admin/torre', 'Sem sinal.', status: 503);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('PEDIDOS ATIVOS'), findsOneWidget);
      expect(find.text('Não foi possível atualizar'), findsOneWidget);
      expect(find.textContaining('DESATUALIZADO'), findsOneWidget);
      expect(find.textContaining('AO VIVO'), findsNothing);
      await desmontarAdmin(tester);
    },
  );
}
