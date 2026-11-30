import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/api_exceptions.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/mapa/presentation/mapa_screen.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/ofertas.dart';

void main() {
  setUpAll(cargarFontes);

  User usuario({
    List<UserRole> roles = const [UserRole.comprador],
    int id = 1,
  }) => User(
    id: id,
    nomeCompleto: 'Ana Souza',
    email: 'ana@example.test',
    roles: roles,
    latitude: -22.9056,
    longitude: -47.0608,
  );

  Future<RepositorioDeMentira> abrir(
    WidgetTester tester,
    List<Oferta> ofertas, {
    User? quem,
    Object? erro,
  }) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    final repo = RepositorioDeMentira(ofertas, erro: erro);
    await tester.pumpWidget(
      h.appCom(MapaScreen(usuario: quem ?? usuario(), repositorio: repo)),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  Future<void> expandirFolha(WidgetTester tester) async {
    await tester.fling(
      find.text('Buscar material ou empresa').first,
      const Offset(0, -700),
      3000,
    );
    await tester.pumpAndSettle();
  }

  final pead = oferta(id: 1);
  final pebd = oferta(
    id: 2,
    titulo: 'Filme stretch PEBD',
    preco: 96000,
    quantidade: 'Aprox. 800 kg',
    modelo: 'fixo_negociavel',
    lat: -22.8219,
    lng: -47.2669,
    modalidades: ['terceirizada'],
    frete: 14000,
  );
  final soProposta = oferta(
    id: 3,
    titulo: 'PET cristal prensado',
    preco: null,
    modelo: 'negociavel',
    quantidade: 'Aprox. 3.000 kg',
    lat: -22.95,
    lng: -47.1,
    geradorId: 5,
    geradorNome: 'EcoPack Indústria',
  );

  group('lista de ofertas', () {
    testWidgets('mostra o preço do lote com o valor por quilo estimado', (
      tester,
    ) async {
      await abrir(tester, [pead, pebd]);
      await expandirFolha(tester);

      expect(find.text('Aparas de PEAD'), findsOneWidget);
      expect(find.text('R\$ 2.220'), findsOneWidget);
      expect(find.text('≈ R\$ 1,85/kg'), findsOneWidget);
      expect(find.text('R\$ 960'), findsOneWidget);
      expect(find.text('≈ R\$ 1,20/kg'), findsOneWidget);
      // Distância real até o endereço do cadastro.
      expect(find.text('1 km'), findsOneWidget);
    });

    testWidgets('só proposta mostra "Proposta", sem preço nem por quilo', (
      tester,
    ) async {
      await abrir(tester, [soProposta]);
      await expandirFolha(tester);
      expect(find.text('Proposta'), findsOneWidget);
      expect(find.textContaining('≈'), findsNothing);
    });

    testWidgets('a faixa de cima diz quantas ofertas há no mapa', (
      tester,
    ) async {
      await abrir(tester, [pead, pebd, soProposta]);
      expect(find.text('3 ofertas no mapa'), findsOneWidget);
      // A saudação muda com a hora do dia (bom dia, boa tarde, boa noite).
      expect(find.textContaining(', Ana'), findsOneWidget);
    });

    testWidgets('sem ofertas, a lista diz o que acontece', (tester) async {
      await abrir(tester, const []);
      await expandirFolha(tester);
      expect(find.text('Nenhuma oferta no mapa agora'), findsOneWidget);
    });

    testWidgets('erro mostra a mensagem e tenta de novo', (tester) async {
      final repo = await abrir(
        tester,
        const [],
        erro: const ApiException('Servidor fora do ar'),
      );
      await expandirFolha(tester);
      expect(find.text('Não deu para carregar as ofertas'), findsOneWidget);
      expect(find.text('Servidor fora do ar'), findsOneWidget);

      repo.erro = null;
      repo.ofertas = [pead];
      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Aparas de PEAD'), findsOneWidget);
      expect(repo.chamadas, 2);
    });
  });

  group('card da oferta', () {
    testWidgets('preço fixo: um botão, o preço do lote e o por quilo', (
      tester,
    ) async {
      await abrir(tester, [pead]);
      await expandirFolha(tester);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();

      expect(find.text('R\$ 2.220,00'), findsOneWidget);
      expect(find.text('preço fixo do lote'), findsOneWidget);
      expect(
        find.text('≈ R\$ 1,85 por kg, estimado pela quantidade aproximada'),
        findsOneWidget,
      );
      expect(find.text('Aprox. 1.200 kg'), findsOneWidget);
      // O frete vem num texto composto ("R$ 180,00  só com entrega").
      expect(
        find.textContaining('R\$ 180,00', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('só com entrega', findRichText: true),
        findsOneWidget,
      );
      // Servidor sem `modosTransporte`: as modalidades, com o texto de quem
      // compra.
      expect(find.text('Como sai'), findsOneWidget);
      expect(find.text('Eu busco'), findsOneWidget);
      expect(find.text('Transportadora'), findsOneWidget);
      expect(find.text('Comprar por R\$ 2.220,00'), findsOneWidget);
      expect(find.text('Enviar proposta'), findsNothing);
    });

    testWidgets('com os modos do servidor, diz quem faz o transporte', (
      tester,
    ) async {
      final comModos = Oferta.fromJson({
        ...ofertaJson(id: 7, titulo: 'Sucata de cobre'),
        'modosTransporte': ['vendedor', 'comprador'],
      });
      await abrir(tester, [comModos]);
      await expandirFolha(tester);
      await tester.tap(find.text('Sucata de cobre'));
      await tester.pumpAndSettle();

      expect(find.text('Transporte'), findsOneWidget);
      expect(find.text('Como sai'), findsNothing);
      // Um por linha, na ordem terceiro, comprador, vendedor (e não na que o
      // servidor mandou).
      expect(
        find.text('Você busca ou transportadora\nO vendedor entrega'),
        findsOneWidget,
      );
    });

    testWidgets('aceita proposta: dois botões', (tester) async {
      await abrir(tester, [pebd]);
      await expandirFolha(tester);
      await tester.tap(find.text('Filme stretch PEBD'));
      await tester.pumpAndSettle();

      expect(find.text('Aceita proposta'), findsOneWidget);
      expect(find.text('Enviar proposta'), findsOneWidget);
      expect(find.text('Comprar por R\$ 960,00'), findsOneWidget);
    });

    testWidgets('só proposta: um botão, sem preço', (tester) async {
      await abrir(tester, [soProposta]);
      await expandirFolha(tester);
      await tester.tap(find.text('PET cristal prensado'));
      await tester.pumpAndSettle();

      expect(find.text('Somente propostas'), findsOneWidget);
      expect(find.text('Enviar proposta'), findsOneWidget);
      expect(find.textContaining('Comprar por'), findsNothing);
      expect(find.textContaining('≈'), findsNothing);
    });

    testWidgets('no anúncio da própria pessoa os botões somem', (tester) async {
      await abrir(tester, [
        oferta(id: 9, geradorId: 1),
      ], quem: usuario(roles: [UserRole.comprador, UserRole.gerador], id: 1));
      await expandirFolha(tester);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();

      expect(
        find.text('Este anúncio é seu e está visível para compradores.'),
        findsOneWidget,
      );
      expect(find.textContaining('Comprar por'), findsNothing);
    });

    testWidgets('sem o papel de comprador o card explica, não esconde', (
      tester,
    ) async {
      await abrir(tester, [pead], quem: usuario(roles: [UserRole.gerador]));
      await expandirFolha(tester);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Para comprar ou propor, a conta precisa do papel de comprador.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Comprar por'), findsNothing);
    });

    testWidgets('quantidade sem peso legível: sem valor por quilo', (
      tester,
    ) async {
      await abrir(tester, [oferta(quantidade: '2 caçambas')]);
      await expandirFolha(tester);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();

      expect(find.text('R\$ 2.220,00'), findsOneWidget);
      expect(find.textContaining('estimado pela quantidade'), findsNothing);
    });

    testWidgets('fechar o card volta ao mapa', (tester) async {
      await abrir(tester, [pead]);
      await expandirFolha(tester);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();
      expect(find.text('Comprar por R\$ 2.220,00'), findsNothing);
    });
  });

  group('filtros e busca', () {
    testWidgets('filtrar por material e ver o botão com a contagem', (
      tester,
    ) async {
      await abrir(tester, [
        pead,
        oferta(id: 2, titulo: 'Papelão OCC', categoria: 'papelao'),
      ]);
      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      expect(find.text('Ver 2 ofertas'), findsOneWidget);

      await tester.tap(find.text('Papelão').last);
      await tester.pumpAndSettle();
      expect(find.text('Ver 1 oferta'), findsOneWidget);

      await tester.tap(find.text('Ver 1 oferta'));
      await tester.pumpAndSettle();
      expect(find.text('1 oferta'), findsOneWidget);
      // O botão de filtros ganha o selo com o número de filtros ligados.
      expect(find.byTooltip('Filtros, 1 ligados'), findsOneWidget);
    });

    testWidgets('filtro sem resultado mostra a tela de vazio com atalho', (
      tester,
    ) async {
      await abrir(tester, [pead]);
      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vidro').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver 0 ofertas'));
      await tester.pumpAndSettle();
      await expandirFolha(tester);

      expect(find.text('Nenhuma oferta com esses filtros'), findsOneWidget);
      await tester.tap(find.text('Limpar filtros'));
      await tester.pumpAndSettle();
      expect(find.text('Aparas de PEAD'), findsOneWidget);
    });

    testWidgets('a busca acha a oferta e abre o card', (tester) async {
      await abrir(tester, [pead, pebd]);
      await tester.tap(find.text('Buscar material ou empresa').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'stretch');
      await tester.pumpAndSettle();

      expect(find.text('Ofertas'), findsOneWidget);
      await tester.tap(find.text('Filme stretch PEBD').last);
      await tester.pumpAndSettle();
      expect(find.text('Comprar por R\$ 960,00'), findsOneWidget);
    });

    testWidgets('busca sem resultado diz que nada foi encontrado', (
      tester,
    ) async {
      await abrir(tester, [pead]);
      await tester.tap(find.text('Buscar material ou empresa').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'zzzzzz');
      await tester.pumpAndSettle();
      expect(find.text('Nada encontrado'), findsOneWidget);
    });
  });

  testWidgets('duas ofertas no mesmo ponto viram uma bolha com lista', (
    tester,
  ) async {
    await abrir(tester, [
      pead,
      oferta(
        id: 2,
        titulo: 'Big bag de PP',
        preco: 38000,
        lat: -22.90561,
        lng: -47.06082,
      ),
    ]);
    // A bolha mostra o número de ofertas.
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.text('2 ofertas neste ponto'), findsOneWidget);
    expect(find.text('Big bag de PP'), findsWidgets);
    await tester.tap(find.text('Big bag de PP').last);
    await tester.pumpAndSettle();
    expect(find.text('Comprar por R\$ 380,00'), findsOneWidget);
  });
}
