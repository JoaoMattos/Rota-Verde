import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';
import 'package:rota_verde/features/mapa/presentation/mapa_screen.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/ofertas.dart';

/// A folha de filtros do mapa (tela 3.2): região, material, faixa de quantidade
/// e como o material sai.
void main() {
  setUpAll(cargarFontes);

  final cambui = oferta(id: 1, endereco: 'Rua Barão de Jaguara, 215, Cambuí');
  final centro = oferta(
    id: 2,
    titulo: 'Papelão OCC',
    categoria: 'papel',
    quantidade: 'Aprox. 5.000 kg',
    endereco: 'Rua General Osório, 40, Centro',
    lat: -22.91,
    lng: -47.07,
    modalidades: ['terceirizada'],
  );
  final sucata = oferta(
    id: 3,
    titulo: 'Sucata de alumínio',
    categoria: 'metal',
    quantidade: 'Aprox. 300 kg',
    endereco: 'Av. Brasil, 900, Cambuí',
    lat: -22.92,
    lng: -47.08,
    modalidades: ['retirada'],
  );

  Future<void> abrir(WidgetTester tester) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    await tester.pumpWidget(
      h.appCom(
        MapaScreen(
          usuario: const User(
            id: 1,
            nomeCompleto: 'Ana Souza',
            email: 'ana@example.test',
            roles: [UserRole.comprador],
            latitude: -22.9056,
            longitude: -47.0608,
          ),
          repositorio: RepositorioDeMentira([cambui, centro, sucata]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filtros'));
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// O que está **dentro da folha de filtros**: o mapa por baixo dela também
  /// tem chips de material e um "Limpar".
  Finder naFolha(Finder f) => find.descendant(
    of: find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_FiltrosSheet',
    ),
    matching: f,
  );

  Finder chip(String rotulo) => naFolha(find.widgetWithText(JChip, rotulo));
  Finder aplicar(String rotulo) =>
      naFolha(find.widgetWithText(JButton, rotulo));

  testWidgets('sem filtro, o botão diz quantas ofertas há', (tester) async {
    await abrir(tester);
    expect(aplicar('Ver 3 ofertas'), findsOneWidget);
  });

  testWidgets('escolher um material atualiza a contagem e filtra o mapa', (
    tester,
  ) async {
    await abrir(tester);

    await tocar(tester, chip('Papel'));
    expect(aplicar('Ver 1 oferta'), findsOneWidget);

    await tocar(tester, aplicar('Ver 1 oferta'));
    expect(
      find.text('1 oferta no mapa'),
      findsNothing,
      reason: 'o cabeçalho conta todas as ofertas, o filtro é da lista',
    );
    expect(find.byTooltip('Filtros, 1 ligados'), findsOneWidget);
  });

  testWidgets('tocar de novo no material o desliga', (tester) async {
    await abrir(tester);
    await tocar(tester, chip('Papel'));
    await tocar(tester, chip('Papel'));
    expect(aplicar('Ver 3 ofertas'), findsOneWidget);
  });

  testWidgets('a região vem de uma lista e "Todas as regiões" a tira', (
    tester,
  ) async {
    await abrir(tester);

    await tocar(tester, find.text('Todas as regiões'));
    expect(find.text('Região ou bairro'), findsWidgets);
    expect(find.text('Cambuí'), findsOneWidget);
    expect(find.text('Centro'), findsOneWidget);

    await tocar(tester, find.text('Cambuí'));
    expect(aplicar('Ver 2 ofertas'), findsOneWidget);
    expect(
      find.text('Cambuí'),
      findsOneWidget,
      reason: 'a linha agora mostra a região',
    );

    await tocar(tester, find.text('Cambuí'));
    await tocar(tester, find.text('Todas as regiões'));
    expect(aplicar('Ver 3 ofertas'), findsOneWidget);
  });

  testWidgets('a faixa de quantidade só aceita números e filtra por peso', (
    tester,
  ) async {
    await abrir(tester);
    final minimo = find.descendant(
      of: find.byWidgetPredicate((w) => w is JTextField && w.label == 'Mínimo'),
      matching: find.byType(TextField),
    );
    final maximo = find.descendant(
      of: find.byWidgetPredicate((w) => w is JTextField && w.label == 'Máximo'),
      matching: find.byType(TextField),
    );

    await tester.enterText(minimo, '1abc000');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(minimo).controller!.text, '1000');
    // 1.200 kg e 5.000 kg passam; 300 kg não.
    expect(aplicar('Ver 2 ofertas'), findsOneWidget);

    await tester.enterText(maximo, '2000');
    await tester.pumpAndSettle();
    expect(aplicar('Ver 1 oferta'), findsOneWidget);

    await tester.enterText(minimo, '');
    await tester.enterText(maximo, '');
    await tester.pumpAndSettle();
    expect(aplicar('Ver 3 ofertas'), findsOneWidget);
  });

  testWidgets(
    'o transporte filtra por modalidade, com o texto de quem compra',
    (tester) async {
      await abrir(tester);
      expect(find.text('Transporte'), findsOneWidget);
      expect(chip('Vendedor entrega'), findsOneWidget);

      await tocar(tester, chip('Transportadora'));
      // A oferta padrão aceita retirada e transportadora; a do papelão só a
      // transportadora; a sucata só retirada.
      expect(aplicar('Ver 2 ofertas'), findsOneWidget);

      // "Eu busco" é a retirada: o comprador vai com transporte próprio.
      await tocar(tester, chip('Eu busco'));
      expect(aplicar('Ver 3 ofertas'), findsOneWidget);
    },
  );

  testWidgets('"Limpar" do alto zera tudo, e só liga quando há filtro', (
    tester,
  ) async {
    await abrir(tester);

    // Sem filtro ligado o "Limpar" do alto não faz nada.
    await tester.tap(find.text('Limpar').first);
    await tester.pumpAndSettle();
    expect(aplicar('Ver 3 ofertas'), findsOneWidget);

    await tocar(tester, chip('Papel'));
    await tocar(tester, chip('Eu busco'));
    expect(aplicar('Ver 0 ofertas'), findsOneWidget);

    await tester.tap(find.text('Limpar').first);
    await tester.pumpAndSettle();
    expect(aplicar('Ver 3 ofertas'), findsOneWidget);
    expect(tester.widget<JChip>(chip('Papel')).selected, isFalse);
  });

  testWidgets('"Limpar" de baixo fecha a folha sem filtros', (tester) async {
    await abrir(tester);
    await tocar(tester, chip('Papel'));
    await tocar(tester, aplicar('Ver 1 oferta'));
    expect(find.byTooltip('Filtros, 1 ligados'), findsOneWidget);

    await tester.tap(find.byTooltip('Filtros, 1 ligados'));
    await tester.pumpAndSettle();
    await tocar(tester, find.widgetWithText(JButton, 'Limpar'));

    expect(find.byTooltip('Filtros'), findsOneWidget);
  });
}
