import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/theme/app_theme.dart';
import 'package:rota_verde/core/ui/nav.dart';
import 'package:rota_verde/features/navigation/controllers/navigation_controller.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/app_shell.dart';
import 'package:rota_verde/features/shell/widgets/navegacao_do_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';

void _nada(AbaId aba) {}

List<String> _rotulos(WidgetTester tester) => tester
    .widget<JTabBar>(find.byType(JTabBar))
    .items
    .map((item) => item.label)
    .toList();

List<String> _abas(Modo modo, List<UserRole> roles) =>
    abasDoModo(modo, roles).map((a) => a.label).toList();

/// Aba de mentira com um contador em `State`: prova que o `IndexedStack`
/// preserva o estado de uma aba ao alternar para outra.
class _Contador extends StatefulWidget {
  const _Contador(this.nome);

  final String nome;

  @override
  State<_Contador> createState() => _ContadorState();
}

class _ContadorState extends State<_Contador> {
  int _n = 0;

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => setState(() => _n++),
      child: Text(
        '${widget.nome}: $_n',
        key: ValueKey('contador-${widget.nome}'),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(cargarFontes);

  group('abas por papel (regra pura)', () {
    test('quem só anuncia vê Vender, e não Comprar', () {
      expect(_abas(Modo.empresa, [UserRole.gerador]), [
        'Mapa',
        'Vender',
        'Mensagens',
        'Mais',
      ]);
    });

    test('quem só compra vê Comprar, e não Vender', () {
      expect(_abas(Modo.empresa, [UserRole.comprador]), [
        'Mapa',
        'Comprar',
        'Mensagens',
        'Mais',
      ]);
    });

    test('quem compra e anuncia vê as duas abas, separadas', () {
      expect(_abas(Modo.empresa, [UserRole.gerador, UserRole.comprador]), [
        'Mapa',
        'Comprar',
        'Vender',
        'Mensagens',
        'Mais',
      ]);
    });

    test('transportadora tem Fretes e Rota, e nunca Comprar ou Vender', () {
      final abas = _abas(Modo.transportadora, [UserRole.transportadora]);
      expect(abas, ['Mapa', 'Fretes', 'Rota', 'Mensagens', 'Mais']);
      expect(abas, isNot(contains('Comprar')));
      expect(abas, isNot(contains('Vender')));
    });

    test('administrador tem as abas do painel', () {
      expect(_abas(Modo.admin, [UserRole.admin]), [
        'Torre',
        'Pedidos',
        'Contas',
        'Dinheiro',
        'Mais',
      ]);
    });

    test('toda barra tem entre 2 e 5 abas, com Mais no fim', () {
      for (final modo in Modo.values) {
        final abas = abasDoModo(modo, UserRole.values);
        expect(abas.length, inInclusiveRange(2, 5));
        expect(abas.last.id, AbaId.mais);
      }
    });

    test('cooperativa recebe do servidor comprador e transportadora', () {
      final papeis = [
        UserRole.cooperativa,
        UserRole.comprador,
        UserRole.transportadora,
      ];
      expect(modosDaConta(papeis), [Modo.empresa, Modo.transportadora]);
      // Cooperativa não implica gerador: sem Vender.
      expect(_abas(Modo.empresa, papeis), [
        'Mapa',
        'Comprar',
        'Mensagens',
        'Mais',
      ]);
    });

    test('administrador substitui o aplicativo de usuário, como na web', () {
      expect(modosDaConta([UserRole.admin]), [Modo.admin]);
      expect(modosDaConta([UserRole.gerador, UserRole.admin]), [Modo.admin]);
    });

    test('papel desconhecido não abre modo nenhum', () {
      expect(modosDaConta(const []), isEmpty);
    });
  });

  group('casca do aplicativo', () {
    testWidgets('gerador vê só as abas de gerador', (tester) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.gerador]);
      addTearDown(h.dispose);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();

      expect(_rotulos(tester), ['Mapa', 'Vender', 'Mensagens', 'Mais']);
    });

    testWidgets('comprador vê só as abas de comprador', (tester) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.comprador]);
      addTearDown(h.dispose);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();

      expect(_rotulos(tester), ['Mapa', 'Comprar', 'Mensagens', 'Mais']);
    });

    testWidgets('administrador vê o painel no lugar do app', (tester) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.admin]);
      addTearDown(h.dispose);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();

      expect(_rotulos(tester), [
        'Torre',
        'Pedidos',
        'Contas',
        'Dinheiro',
        'Mais',
      ]);
    });

    testWidgets('cooperativa sem outros papéis abre só mapa e mensagens', (
      tester,
    ) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.cooperativa]);
      addTearDown(h.dispose);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();
      // É melhor uma barra curta do que nenhuma: Mapa, Mensagens e Mais.
      expect(_rotulos(tester), ['Mapa', 'Mensagens', 'Mais']);
    });

    testWidgets('uma aba publica o selo de pendências no próprio ícone', (
      tester,
    ) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.comprador]);
      addTearDown(h.dispose);
      await tester.pumpWidget(
        h.app(
          // O `context` do builder é o da casca, acima do escopo: a aba pede o
          // escopo ao próprio contexto, como a tela de Comprar faz.
          abaBuilder: (context, aba, usuario) => Builder(
            builder: (dentro) => Center(
              child: GestureDetector(
                onTap: () =>
                    NavegacaoDoShell.maybeOf(dentro)!.definirSelo(aba, 3),
                child: Text('Publicar ${aba.name}'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder seloDoIcone(String numero) => find.descendant(
        of: find.byType(JTabBar),
        matching: find.text(numero),
      );
      expect(seloDoIcone('3'), findsNothing);

      // Só a aba Mapa está na frente; o selo vai para o ícone dela.
      await tester.tap(find.text('Publicar mapa'));
      await tester.pumpAndSettle();
      expect(seloDoIcone('3'), findsOneWidget);
    });

    testWidgets('o shell diz a cada aba se ela está à vista', (tester) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.comprador]);
      addTearDown(h.dispose);
      await tester.pumpWidget(
        h.app(
          abaBuilder: (context, aba, usuario) => Builder(
            builder: (dentro) => Center(
              child: Text(
                '${aba.name}=${NavegacaoDoShell.abaEstaAtiva(dentro, aba)}',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder estado(String t) => find.text(t, skipOffstage: false);
      expect(estado('mapa=true'), findsOneWidget);
      expect(estado('comprar=false'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(JTabBar),
          matching: find.text('Comprar'),
        ),
      );
      await tester.pumpAndSettle();
      expect(estado('mapa=false'), findsOneWidget);
      expect(estado('comprar=true'), findsOneWidget);
    });

    test('sem shell por perto toda aba conta como à vista', () {
      const semAbaAtiva = NavegacaoDoShell(irPara: _nada, child: SizedBox());
      expect(semAbaAtiva.estaAtiva(AbaId.rota), isTrue);
      const naFrente = NavegacaoDoShell(
        irPara: _nada,
        abaAtiva: AbaId.mapa,
        child: SizedBox(),
      );
      expect(naFrente.estaAtiva(AbaId.mapa), isTrue);
      expect(naFrente.estaAtiva(AbaId.rota), isFalse);
    });

    testWidgets('cada aba guarda o seu estado ao trocar de aba', (
      tester,
    ) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(
        roles: [UserRole.gerador, UserRole.comprador],
      );
      addTearDown(h.dispose);
      await tester.pumpWidget(
        h.app(abaBuilder: (context, aba, usuario) => _Contador(aba.name)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('contador-mapa')));
      await tester.tap(find.byKey(const ValueKey('contador-mapa')));
      await tester.pump();
      expect(find.text('mapa: 2'), findsOneWidget);

      await tester.tap(find.text('Vender'));
      await tester.pumpAndSettle();
      expect(find.text('vender: 0'), findsOneWidget);

      await tester.tap(find.text('Mapa'));
      await tester.pumpAndSettle();
      expect(find.text('mapa: 2'), findsOneWidget);
    });

    testWidgets('o botão voltar do sistema volta à aba anterior', (
      tester,
    ) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.gerador]);
      addTearDown(h.dispose);
      await tester.pumpWidget(
        h.app(abaBuilder: (c, aba, u) => _Contador(aba.name)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Vender'));
      await tester.pumpAndSettle();
      expect(tester.widget<JTabBar>(find.byType(JTabBar)).index, 1);

      final context = tester.element(find.byType(JTabBar));
      final voltou = await Navigator.maybePop<void>(context);
      await tester.pumpAndSettle();

      expect(voltou, isTrue);
      expect(tester.widget<JTabBar>(find.byType(JTabBar)).index, 0);
    });

    testWidgets(
      'cooperativa troca de modo em "Atuando como" e a escolha fica',
      (tester) async {
        usarTelaDeCelular(tester);
        final h = await AppHarness.criar(
          roles: [
            UserRole.cooperativa,
            UserRole.comprador,
            UserRole.transportadora,
          ],
        );
        addTearDown(h.dispose);
        await tester.pumpWidget(h.app());
        await tester.pumpAndSettle();

        // Abre como empresa: o servidor concedeu comprador e transportadora.
        expect(_rotulos(tester), ['Mapa', 'Comprar', 'Mensagens', 'Mais']);

        await tester.tap(find.text('Mais'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Atuando como'));
        await tester.pumpAndSettle();
        expect(find.text('Fretes, rotas e entregas'), findsOneWidget);
        await tester.tap(find.text('Transportadora').last);
        await tester.pumpAndSettle();

        expect(_rotulos(tester), [
          'Mapa',
          'Fretes',
          'Rota',
          'Mensagens',
          'Mais',
        ]);
        // Trocar de modo reinicia a aba e o histórico.
        expect(tester.widget<JTabBar>(find.byType(JTabBar)).index, 0);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('navegacao.modo_ativo.1'), 'transportadora');

        // Reabre o app do zero: a casca nova lê a escolha salva.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(h.app());
        await tester.pumpAndSettle();
        expect(_rotulos(tester), [
          'Mapa',
          'Fretes',
          'Rota',
          'Mensagens',
          'Mais',
        ]);
      },
    );

    testWidgets('modo salvo que a conta não tem mais é ignorado', (
      tester,
    ) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.comprador]);
      addTearDown(h.dispose);
      SharedPreferences.setMockInitialValues({
        'navegacao.modo_ativo.1': 'transportadora',
      });
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();

      // O servidor manda nos papéis: preferência antiga não ressuscita um papel
      // que a conta não tem.
      expect(_rotulos(tester), ['Mapa', 'Comprar', 'Mensagens', 'Mais']);
    });

    testWidgets('mudança de papéis refaz as abas e zera o histórico', (
      tester,
    ) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.transportadora]);
      addTearDown(h.dispose);
      final servicos = AppServices.from(h.auth, h.theme);
      final usuario = h.auth.state.user!;
      Widget casca(List<UserRole> papeis) => MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) =>
            AppScope(services: servicos, child: child!),
        home: AppShell(
          user: usuario,
          roles: papeis,
          abaBuilder: (context, aba, usuario) => _Contador(aba.name),
        ),
      );

      await tester.pumpWidget(casca([UserRole.transportadora]));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rota'));
      await tester.pumpAndSettle();
      expect(tester.widget<JTabBar>(find.byType(JTabBar)).index, 2);

      // O servidor tirou o papel de transportadora e deu o de comprador.
      await tester.pumpWidget(casca([UserRole.comprador]));
      await tester.pumpAndSettle();
      expect(_rotulos(tester), ['Mapa', 'Comprar', 'Mensagens', 'Mais']);
      expect(find.text('Rota'), findsNothing);
      expect(tester.widget<JTabBar>(find.byType(JTabBar)).index, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Mais mostra quem está logado e sai da conta', (tester) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.gerador]);
      addTearDown(h.dispose);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mais'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('ana@example.test'), findsOneWidget);
      // Quem tem um papel só não vê "Atuando como".
      expect(find.text('Atuando como'), findsNothing);

      await tester.tap(find.text('Sair'));
      await tester.pumpAndSettle();
      expect(find.text('Resíduo vira negócio'), findsOneWidget);
    });

    testWidgets('o tema se escolhe em Configurações e vale na hora', (
      tester,
    ) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(roles: [UserRole.gerador]);
      addTearDown(h.dispose);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mais'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Configurações'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aparência'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Escuro'));
      await tester.pumpAndSettle();

      expect(h.theme.themeMode, ThemeMode.dark);
      final contexto = tester.element(
        find.text('Como o Rota Verde aparece para você.'),
      );
      expect(Theme.of(contexto).brightness, Brightness.dark);
    });
  });

  test('o sinalizador de polling pausa e retoma com o ciclo de vida', () {
    final controller = NavigationController();
    addTearDown(controller.dispose);
    expect(controller.pollingPaused, isFalse);

    controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(controller.pollingPaused, isTrue);

    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(controller.pollingPaused, isFalse);
  });
}
