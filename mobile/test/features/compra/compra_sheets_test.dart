import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/api/money_codec.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/lists.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/mapa/presentation/mapa_screen.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/ofertas.dart';
import '../../support/servidor_de_mentira.dart';

Map<String, dynamic> janela(
  int id, {
  String inicio = '09:00',
  String fim = '11:00',
  Object? tipos = const ['retirada', 'terceirizada'],
}) => {
  'id': id,
  'dia': '2026-10-29T00:00:00.000Z',
  'horaInicio': '1970-01-01T$inicio:00.000Z',
  'horaFim': '1970-01-01T$fim:00.000Z',
  'tiposLogistica': tipos,
  'reservado': false,
};

void main() {
  setUpAll(cargarFontes);

  const usuario = User(
    id: 1,
    nomeCompleto: 'Ana Souza',
    email: 'ana@example.test',
    roles: [UserRole.comprador],
    latitude: -22.9056,
    longitude: -47.0608,
  );

  late ServidorDeMentira servidor;

  Future<void> abrir(WidgetTester tester, List<Oferta> ofertas) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final servicos = AppServices(client: cliente, auth: h.auth, theme: h.theme);
    await tester.pumpWidget(
      h.appCom(
        MapaScreen(
          usuario: usuario,
          repositorio: RepositorioDeMentira(ofertas),
        ),
        servicos: servicos,
      ),
    );
    await tester.pumpAndSettle();
    await tester.fling(
      find.text('Buscar material ou empresa').first,
      const Offset(0, -700),
      3000,
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('POST compras/1/aceitar', {'id': 1, 'status': 'negociando'})
      ..json('GET coletas/1/disponibilidades', {
        'data': [
          janela(11),
          janela(12, inicio: '14:00', fim: '16:00', tipos: ['retirada']),
        ],
      })
      ..json('POST compras/1/agendar', {
        'message': 'Data enviada.',
        'expiraEm': '2026-10-31T12:00:00.000Z',
        'prazoAceiteHoras': 48,
      })
      ..json('PATCH compras/1/desistir', {'id': 1, 'status': 'disponivel'})
      ..json('POST compras/2/proposta', {'id': 99, 'rodada': 1});
  });

  Future<void> abrirCard(WidgetTester tester, String titulo) async {
    await tester.tap(find.text(titulo));
    await tester.pumpAndSettle();
  }

  group('comprar pelo preço anunciado', () {
    testWidgets('do botão ao "aguardando o vendedor", com o fio certo', (
      tester,
    ) async {
      await abrir(tester, [oferta(id: 1)]);
      await abrirCard(tester, 'Aparas de PEAD');
      await tester.tap(find.text('Comprar por R\$ 2.220,00'));
      await tester.pumpAndSettle();

      // A oferta foi reservada e as janelas carregadas.
      expect(servidor.de('POST compras/1/aceitar').length, 1);
      expect(find.text('Data e horário'), findsOneWidget);
      expect(find.text('09:00 às 11:00'), findsOneWidget);
      expect(find.text('14:00 às 16:00'), findsOneWidget);
      // Ainda não dá para confirmar: falta escolher a janela.
      expect(
        tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.text('Confirmar data'),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity,
        0.4,
      );

      await tester.tap(find.text('09:00 às 11:00'));
      await tester.pumpAndSettle();
      // Retirada e transportadora: é o modo do comprador, que responde se tem
      // transporte próprio.
      expect(find.text('Você tem transporte próprio?'), findsOneWidget);
      expect(find.text('Sim, eu busco'), findsOneWidget);
      expect(
        find.textContaining('O frete de R\$ 180,00 entra no total.'),
        findsOneWidget,
      );
      // As opções ficam abaixo do calendário: a pessoa rola até elas.
      await tester.ensureVisible(find.text('Não, quero uma transportadora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Não, quero uma transportadora'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirmar data'));
      await tester.pumpAndSettle();

      expect(servidor.de('POST compras/1/agendar').single.corpo, {
        'disponibilidadeId': 11,
        'tipoLogistica': 'terceirizada',
      });
      expect(find.text('Aguardando o vendedor'), findsOneWidget);
      expect(find.textContaining('O vendedor tem 48 h'), findsWidgets);

      await tester.tap(find.text('Entendi'));
      await tester.pumpAndSettle();
      expect(find.text('Aguardando o vendedor'), findsNothing);
      // Nada foi desfeito.
      expect(servidor.de('PATCH compras/1/desistir'), isEmpty);
    });

    testWidgets('janela com uma modalidade só não pergunta como chega', (
      tester,
    ) async {
      await abrir(tester, [oferta(id: 1)]);
      await abrirCard(tester, 'Aparas de PEAD');
      await tester.tap(find.text('Comprar por R\$ 2.220,00'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('14:00 às 16:00'));
      await tester.pumpAndSettle();
      expect(find.text('Como o material chega'), findsNothing);
      await tester.tap(find.text('Confirmar data'));
      await tester.pumpAndSettle();
      expect(servidor.de('POST compras/1/agendar').single.corpo, {
        'disponibilidadeId': 12,
        'tipoLogistica': 'retirada',
      });
    });

    testWidgets('sair no meio pede confirmação e desfaz a compra', (
      tester,
    ) async {
      await abrir(tester, [oferta(id: 1)]);
      await abrirCard(tester, 'Aparas de PEAD');
      await tester.tap(find.text('Comprar por R\$ 2.220,00'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();
      expect(find.text('Sair sem agendar?'), findsOneWidget);

      // "Continuar" mantém tudo como está.
      await tester.tap(find.text('Continuar a compra'));
      await tester.pumpAndSettle();
      expect(find.text('Data e horário'), findsOneWidget);
      expect(servidor.de('PATCH compras/1/desistir'), isEmpty);

      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desfazer a compra'));
      await tester.pumpAndSettle();
      expect(servidor.de('PATCH compras/1/desistir').length, 1);
      expect(find.text('Data e horário'), findsNothing);
    });

    testWidgets('reserva recusada mostra o motivo e deixa tentar de novo', (
      tester,
    ) async {
      servidor.erro('POST compras/1/aceitar', 'Esta coleta já tem comprador.');
      await abrir(tester, [oferta(id: 1)]);
      await abrirCard(tester, 'Aparas de PEAD');
      await tester.tap(find.text('Comprar por R\$ 2.220,00'));
      await tester.pumpAndSettle();

      expect(find.text('Não foi possível comprar'), findsOneWidget);
      expect(find.text('Esta coleta já tem comprador.'), findsOneWidget);
      // Sem reserva, fechar não pergunta nada nem chama o servidor.
      await tester.tap(find.text('Fechar'));
      await tester.pumpAndSettle();
      expect(servidor.de('PATCH compras/1/desistir'), isEmpty);
    });

    testWidgets('sem horários, a tela diz isso e oferece recarregar', (
      tester,
    ) async {
      servidor.json('GET coletas/1/disponibilidades', {'data': <dynamic>[]});
      await abrir(tester, [oferta(id: 1)]);
      await abrirCard(tester, 'Aparas de PEAD');
      await tester.tap(find.text('Comprar por R\$ 2.220,00'));
      await tester.pumpAndSettle();
      expect(find.text('Nenhum horário disponível'), findsOneWidget);
      expect(find.text('Recarregar'), findsOneWidget);
    });
  });

  group('quem faz o transporte, no checkout', () {
    /// A oferta com a conta prévia do servidor, como `GET /coletas` a manda
    /// (em reais; o codec a passa a centavos antes de o app ler).
    Oferta comPrevia() => Oferta.fromJson(
      MoneyCodec.decode({
            ...ofertaJson(id: 1, preco: null, frete: null),
            'precoSugerido': 2220,
            'precoFrete': 180,
            'modosTransporte': ['comprador'],
            'previaFechamento': {
              'retirada': {
                'valorMaterial': 2220,
                'freteCobrado': 0,
                'comissaoComprador': 22.2,
                'totalComprador': 2242.2,
              },
              'entrega_gerador': {
                'valorMaterial': 2220,
                'freteCobrado': 180,
                'comissaoComprador': 22.2,
                'totalComprador': 2422.2,
              },
              'terceirizada': {
                'valorMaterial': 2220,
                'freteCobrado': 180,
                'comissaoComprador': 22.2,
                'totalComprador': 2422.2,
              },
            },
          })!
          as Map<String, dynamic>,
    );

    Future<void> ateAJanela(WidgetTester tester, List<String> tipos) async {
      servidor.json('GET coletas/1/disponibilidades', {
        'data': [janela(21, tipos: tipos)],
      });
      await abrir(tester, [comPrevia()]);
      await abrirCard(tester, 'Aparas de PEAD');
      await tester.tap(find.text('Comprar por R\$ 2.220,00'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('09:00 às 11:00'));
      await tester.pumpAndSettle();
    }

    Future<void> confirmar(WidgetTester tester) async {
      await tester.tap(find.text('Confirmar data'));
      await tester.pumpAndSettle();
    }

    /// O valor da linha "Total" da conta prévia.
    String? total(WidgetTester tester) {
      final linha = find.ancestor(
        of: find.text('Total'),
        matching: find.byType(JRow),
      );
      if (linha.evaluate().isEmpty) return null;
      final textos = tester
          .widgetList<Text>(
            find.descendant(of: linha.first, matching: find.byType(Text)),
          )
          .map((t) => t.data)
          .toList();
      return textos.last;
    }

    testWidgets(
      'modo do comprador: o total muda ao trocar a resposta e o fio leva a '
      'modalidade certa',
      (tester) async {
        await ateAJanela(tester, ['retirada', 'terceirizada']);
        expect(find.text('Você tem transporte próprio?'), findsOneWidget);
        // Sem resposta, nada de total e nada de confirmar.
        expect(total(tester), isNull);
        expect(
          tester
              .widget<JButton>(find.widgetWithText(JButton, 'Confirmar data'))
              .onPressed,
          isNull,
        );

        await tester.ensureVisible(find.text('Sim, eu busco'));
        await tester.tap(find.text('Sim, eu busco'));
        await tester.pumpAndSettle();
        expect(total(tester), 'R\$ 2.242,20');
        expect(find.text('Sem frete'), findsOneWidget);

        await tester.ensureVisible(find.text('Não, quero uma transportadora'));
        await tester.tap(find.text('Não, quero uma transportadora'));
        await tester.pumpAndSettle();
        expect(total(tester), 'R\$ 2.422,20');
        expect(find.text('R\$ 180,00'), findsOneWidget);

        await tester.ensureVisible(find.text('Sim, eu busco'));
        await tester.tap(find.text('Sim, eu busco'));
        await tester.pumpAndSettle();
        await confirmar(tester);
        expect(servidor.de('POST compras/1/agendar').single.corpo, {
          'disponibilidadeId': 21,
          'tipoLogistica': 'retirada',
        });
        // O resumo da espera repete a escolha e o total do servidor.
        expect(find.text('Você busca com transporte próprio'), findsOneWidget);
        expect(find.text('R\$ 2.242,20'), findsOneWidget);
      },
    );

    testWidgets('"Não" manda terceirizada', (tester) async {
      await ateAJanela(tester, ['retirada', 'terceirizada']);
      await tester.ensureVisible(find.text('Não, quero uma transportadora'));
      await tester.tap(find.text('Não, quero uma transportadora'));
      await tester.pumpAndSettle();
      await confirmar(tester);
      expect(servidor.de('POST compras/1/agendar').single.corpo, {
        'disponibilidadeId': 21,
        'tipoLogistica': 'terceirizada',
      });
    });

    testWidgets('modo transportadora: sem pergunta, com o frete no total', (
      tester,
    ) async {
      await ateAJanela(tester, ['terceirizada']);
      expect(find.text('Você tem transporte próprio?'), findsNothing);
      expect(find.text('Como o material chega'), findsNothing);
      expect(
        find.text('Uma transportadora parceira faz o transporte.'),
        findsOneWidget,
      );
      expect(total(tester), 'R\$ 2.422,20');
      await confirmar(tester);
      expect(servidor.de('POST compras/1/agendar').single.corpo, {
        'disponibilidadeId': 21,
        'tipoLogistica': 'terceirizada',
      });
    });

    testWidgets('modo vendedor: sem pergunta, com o frete no total', (
      tester,
    ) async {
      await ateAJanela(tester, ['entrega_gerador']);
      expect(find.text('Você tem transporte próprio?'), findsNothing);
      expect(
        find.text('O vendedor entrega com transporte próprio.'),
        findsOneWidget,
      );
      expect(total(tester), 'R\$ 2.422,20');
      await confirmar(tester);
      expect(servidor.de('POST compras/1/agendar').single.corpo, {
        'disponibilidadeId': 21,
        'tipoLogistica': 'entrega_gerador',
      });
    });

    testWidgets('janela antiga (fora dos três modos) segue como era', (
      tester,
    ) async {
      await ateAJanela(tester, ['retirada', 'entrega_gerador']);
      expect(find.text('Você tem transporte próprio?'), findsNothing);
      expect(find.text('Como o material chega'), findsOneWidget);
      expect(find.text('Você busca com transporte próprio'), findsOneWidget);
      expect(
        find.text('O frete de R\$ 180,00 entra no total.'),
        findsOneWidget,
      );
      // Como antes, sem a conta prévia na escolha.
      expect(total(tester), isNull);
      await tester.ensureVisible(find.text('O vendedor entrega'));
      await tester.tap(find.text('O vendedor entrega'));
      await tester.pumpAndSettle();
      await confirmar(tester);
      expect(servidor.de('POST compras/1/agendar').single.corpo, {
        'disponibilidadeId': 21,
        'tipoLogistica': 'entrega_gerador',
      });
    });
  });

  group('enviar proposta', () {
    final aceitaProposta = oferta(
      id: 2,
      titulo: 'Filme stretch PEBD',
      preco: 96000,
      quantidade: 'Aprox. 800 kg',
      modelo: 'fixo_negociavel',
    );

    testWidgets('a máscara de reais, a diferença e o corpo enviado', (
      tester,
    ) async {
      await abrir(tester, [aceitaProposta]);
      await abrirCard(tester, 'Filme stretch PEBD');
      await tester.tap(find.text('Enviar proposta'));
      await tester.pumpAndSettle();

      expect(find.text('Anunciado'), findsOneWidget);
      // O botão só vale com valor maior que zero.
      await tester.enterText(find.byType(TextField).first, '82000');
      await tester.pumpAndSettle();
      expect(find.text('820,00'), findsOneWidget);
      expect(
        find.textContaining('(15%) em relação ao anunciado'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byType(TextField).last,
        'Retiramos no mesmo dia.',
      );
      await tester.tap(find.text('Enviar proposta').last);
      await tester.pumpAndSettle();

      final corpo =
          servidor.de('POST compras/2/proposta').single.corpo!
              as Map<String, dynamic>;
      // O MoneyCodec escreve os centavos em reais para o servidor.
      expect(corpo['valorProposto'], 820);
      expect(corpo['justificativa'], 'Retiramos no mesmo dia.');
      expect(find.text('Proposta enviada'), findsOneWidget);
    });

    testWidgets('erro do servidor aparece na folha e a pessoa pode corrigir', (
      tester,
    ) async {
      servidor.erro(
        'POST compras/2/proposta',
        'Limite de 3 rodadas de negociação atingido',
      );
      await abrir(tester, [aceitaProposta]);
      await abrirCard(tester, 'Filme stretch PEBD');
      await tester.tap(find.text('Enviar proposta'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '82000');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar proposta').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Limite de 3 rodadas de negociação atingido'),
        findsOneWidget,
      );
    });
  });

  testWidgets('oferta já reservada por outro comprador não deixa comprar', (
    tester,
  ) async {
    final json = ofertaJson(id: 5, titulo: 'Papelão OCC')..['compradorId'] = 9;
    await abrir(tester, [Oferta.fromJson(json)]);
    await abrirCard(tester, 'Papelão OCC');
    expect(
      find.text('Esta oferta já está em negociação com outro comprador.'),
      findsOneWidget,
    );
    expect(find.textContaining('Comprar por'), findsNothing);
    expect(find.text('Enviar proposta'), findsNothing);
  });
}
