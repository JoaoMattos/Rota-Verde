import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/ui/nav.dart';
import 'package:rota_verde/features/admin/presentation/ajustes_screen.dart';
import 'package:rota_verde/features/admin/presentation/anuncios_screen.dart';
import 'package:rota_verde/features/admin/presentation/auditoria_screen.dart';
import 'package:rota_verde/features/admin/presentation/logs_screen.dart';
import 'package:rota_verde/features/admin/presentation/saude_screen.dart';

import '../../support/admin_de_mentira.dart';
import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';

/// O painel dentro do aplicativo inteiro: a barra de abas do administrador, o
/// grupo da aba Mais, o "sem acesso" e o que sobra na memória depois de sair.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = servidorDoAdmin();
  });

  Future<AppHarness> abrir(WidgetTester tester) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(
      roles: [UserRole.admin],
      handler: servidor.atender,
    );
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> irParaAba(WidgetTester tester, String rotulo) async {
    await tester.tap(
      find.descendant(of: find.byType(JTabBar), matching: find.text(rotulo)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('o administrador entra direto na Torre, e só ela consulta', (
    tester,
  ) async {
    await abrir(tester);
    expect(find.text('Torre de controle'), findsOneWidget);
    expect(find.text('PEDIDOS ATIVOS'), findsOneWidget);
    expect(servidor.de('GET admin/torre'), hasLength(1));
    // As outras abas estão vivas, mas ainda não leram nada.
    expect(servidor.de('GET admin/pedidos'), isEmpty);
    expect(servidor.de('GET admin/contas'), isEmpty);
    expect(servidor.de('GET admin/financeiro'), isEmpty);
  });

  testWidgets(
    'cada aba lê quando a pessoa chega a ela, e a Torre lê de novo ao voltar',
    (tester) async {
      await abrir(tester);
      await irParaAba(tester, 'Pedidos');
      expect(servidor.de('GET admin/pedidos'), hasLength(1));
      expect(find.text('PED-000012'), findsOneWidget);
      await irParaAba(tester, 'Contas');
      expect(servidor.de('GET admin/contas'), hasLength(1));
      expect(find.text('Plasmar Embalagens'), findsOneWidget);
      await irParaAba(tester, 'Dinheiro');
      expect(servidor.de('GET admin/financeiro'), hasLength(1));
      expect(find.text('RECEITA DA PLATAFORMA'), findsOneWidget);
      await irParaAba(tester, 'Torre');
      expect(servidor.de('GET admin/torre'), hasLength(2));
      // Voltar a uma aba que já leu não repete a primeira leitura à toa, mas
      // atualiza: muita coisa muda enquanto ela está escondida.
      await irParaAba(tester, 'Pedidos');
      expect(servidor.de('GET admin/pedidos'), hasLength(2));
    },
  );

  testWidgets(
    'a aba Mais do administrador: o acesso confirmado e as cinco entradas',
    (tester) async {
      await abrir(tester);
      await irParaAba(tester, 'Mais');
      expect(find.text('Anúncios'), findsOneWidget);
      expect(find.text('Logs'), findsOneWidget);
      expect(find.text('Auditoria'), findsOneWidget);
      expect(find.text('Saúde'), findsOneWidget);
      expect(find.text('Ajustes'), findsOneWidget);
      expect(
        find.text(
          'Acesso de administrador confirmado pelo servidor para Ana Souza.',
        ),
        findsOneWidget,
      );
      expect(servidor.de('GET admin/acesso'), hasLength(1));
      // O administrador não vê o que é do aplicativo de usuário.
      expect(find.text('Relatórios'), findsNothing);
      expect(find.text('Documentos'), findsNothing);
      // E continua com configurações e a saída.
      expect(find.text('Configurações'), findsOneWidget);
      expect(find.text('Sair'), findsOneWidget);
    },
  );

  testWidgets('cada entrada do Mais abre a sua tela', (tester) async {
    await abrir(tester);
    await irParaAba(tester, 'Mais');
    Future<void> voltar() async {
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
    }

    await tocar(tester, find.text('Anúncios'));
    expect(find.byType(AnunciosScreen), findsOneWidget);
    await voltar();
    await tocar(tester, find.text('Logs'));
    expect(find.byType(LogsScreen), findsOneWidget);
    await voltar();
    await tocar(tester, find.text('Auditoria'));
    expect(find.byType(AuditoriaScreen), findsOneWidget);
    await voltar();
    await tocar(tester, find.text('Saúde'));
    expect(find.byType(SaudeScreen), findsOneWidget);
    await voltar();
    await tocar(tester, find.text('Ajustes'));
    expect(find.byType(AjustesScreen), findsOneWidget);
    await voltar();
  });

  testWidgets('o servidor diz que não há acesso: o grupo some e o aviso fica', (
    tester,
  ) async {
    servidor.erro(
      'GET admin/acesso',
      'Acesso restrito a administradores.',
      status: 403,
    );
    await abrir(tester);
    await irParaAba(tester, 'Mais');
    expect(find.text('Sem acesso ao painel'), findsOneWidget);
    expect(find.text('Anúncios'), findsNothing);
    expect(find.text('Logs'), findsNothing);
    expect(find.text('Auditoria'), findsNothing);
  });

  testWidgets(
    'sem acesso, as abas do painel dizem o mesmo e não mostram dado nenhum',
    (tester) async {
      servidor.erro(
        'GET admin/torre',
        'Acesso restrito a administradores.',
        status: 403,
      );
      servidor.erro(
        'GET admin/pedidos',
        'Acesso restrito a administradores.',
        status: 403,
      );
      servidor.erro(
        'GET admin/contas',
        'Acesso restrito a administradores.',
        status: 403,
      );
      servidor.erro(
        'GET admin/financeiro',
        'Acesso restrito a administradores.',
        status: 403,
      );
      await abrir(tester);
      expect(find.text('Sem acesso ao painel'), findsOneWidget);
      for (final aba in ['Pedidos', 'Contas', 'Dinheiro']) {
        await irParaAba(tester, aba);
        expect(find.text('Sem acesso ao painel'), findsOneWidget, reason: aba);
      }
      expect(find.text('PED-000012'), findsNothing);
      expect(find.text('Plasmar Embalagens'), findsNothing);
      expect(find.text('RECEITA DA PLATAFORMA'), findsNothing);
    },
  );

  testWidgets('"Sair da conta" na tela sem acesso leva ao login', (
    tester,
  ) async {
    servidor.erro('GET admin/torre', 'Acesso restrito.', status: 403);
    final h = await abrir(tester);
    await tocar(tester, find.text('Sair da conta'));
    expect(h.auth.state.user, isNull);
    expect(find.text('Torre de controle'), findsNothing);
  });

  testWidgets(
    'depois de sair, nada do painel fica na tela nem volta a consultar',
    (tester) async {
      final h = await abrir(tester);
      await irParaAba(tester, 'Contas');
      expect(find.text('Plasmar Embalagens'), findsOneWidget);
      await irParaAba(tester, 'Mais');
      await tocar(tester, find.text('Sair'));

      expect(h.auth.state.user, isNull);
      for (final texto in [
        'Torre de controle',
        'PEDIDOS ATIVOS',
        'Plasmar Embalagens',
        'Contas',
        'Anúncios',
      ]) {
        expect(find.text(texto), findsNothing, reason: texto);
      }
      final antes = servidor.chamadas.length;
      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();
      expect(
        servidor.chamadas.length,
        antes,
        reason: 'nenhuma leitura depois de sair',
      );
    },
  );

  testWidgets('quem não é administrador nunca vê as abas do painel', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(
      roles: [UserRole.gerador],
      handler: servidor.atender,
    );
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
    final abas = tester
        .widget<JTabBar>(find.byType(JTabBar))
        .items
        .map((i) => i.label)
        .toList();
    expect(abas, isNot(contains('Torre')));
    expect(abas, isNot(contains('Contas')));
    expect(abas, isNot(contains('Dinheiro')));
    expect(
      servidor.chamadas.where((c) => c.caminho.startsWith('admin')),
      isEmpty,
    );
  });
}
