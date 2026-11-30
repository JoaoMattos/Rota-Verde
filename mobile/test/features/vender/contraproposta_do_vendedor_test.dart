import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';

import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/vendas_de_mentira.dart';

/// RF29 do lado de quem vende: contrapropor, a contraproposta aninhada na
/// proposta do comprador e o histórico das rodadas.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
  });

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  final negociando = anuncio(
    1,
    status: 'negociando',
    titulo: 'Filme stretch PEBD',
    preco: 960,
    quantidade: 'Aprox. 800 kg',
  );

  Future<void> abrirPropostas(
    WidgetTester tester,
    List<Map<String, dynamic>> propostas,
  ) async {
    await abrirVender(
      tester,
      servidor,
      coletas: [negociando],
      propostas: propostas,
    );
    await tester.tap(find.textContaining('Propostas'));
    await tester.pumpAndSettle();
  }

  group('contrapropor', () {
    testWidgets('manda outro valor ligado à proposta do comprador', (
      tester,
    ) async {
      servidor.json('POST compras/1/proposta', {
        'id': 21,
        'rodada': 2,
        'status': 'pendente',
      });
      await abrirPropostas(tester, [propostaRecebida(10)]);
      await tocar(tester, botao('Responder à proposta'));

      // Os três caminhos, lado a lado.
      expect(botao('Aceitar proposta'), findsOneWidget);
      expect(botao('Contrapropor'), findsOneWidget);
      expect(botao('Recusar'), findsOneWidget);

      await tocar(tester, botao('Contrapropor'));
      expect(find.text('Contrapropor'), findsWidgets);
      // A folha mostra o que está sendo respondido.
      expect(find.text('Proposta do comprador'), findsOneWidget);
      expect(find.text('R\$ 820,00'), findsWidgets);

      await tester.enterText(find.byType(TextField).first, '90000');
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).last,
        'O lote foi prensado.',
      );
      await tocar(tester, botao('Enviar contraproposta'));

      expect(servidor.de('POST compras/1/proposta').single.corpo, {
        'valorProposto': 900,
        'justificativa': 'O lote foi prensado.',
        'negociacaoPaiId': 10,
      });
      expect(find.text('Contraproposta enviada'), findsOneWidget);
      // As duas folhas fecharam e a lista foi relida.
      expect(botao('Enviar contraproposta'), findsNothing);
      expect(
        servidor.de('GET compras/propostas-recebidas').length,
        greaterThanOrEqualTo(2),
      );
    });

    testWidgets('a recusa do servidor aparece na folha do valor', (
      tester,
    ) async {
      servidor.erro(
        'POST compras/1/proposta',
        'Limite de 5 rodadas de negociação atingido. Na última rodada só é '
            'possível aceitar ou recusar.',
      );
      await abrirPropostas(tester, [propostaRecebida(10, rodada: 3)]);
      servidor.json(
        'GET compras/negociacao/10/rodadas',
        historicoJson([rodadaJson(10, rodada: 3)]),
      );
      await tocar(tester, botao('Responder à proposta'));
      await tocar(tester, botao('Contrapropor'));
      await tester.enterText(find.byType(TextField).first, '90000');
      await tester.pumpAndSettle();
      await tocar(tester, botao('Enviar contraproposta'));

      expect(
        find.textContaining('Limite de 5 rodadas de negociação atingido'),
        findsWidgets,
      );
      expect(botao('Enviar contraproposta'), findsOneWidget);
    });

    testWidgets('na quinta rodada o botão some: só aceitar ou recusar', (
      tester,
    ) async {
      servidor.json(
        'GET compras/negociacao/30/rodadas',
        historicoJson([rodadaJson(30, rodada: 5)], negociacaoId: 30),
      );
      await abrirPropostas(tester, [propostaRecebida(30, rodada: 5)]);
      await tocar(tester, botao('Responder à proposta'));

      expect(botao('Aceitar proposta'), findsOneWidget);
      expect(botao('Recusar'), findsOneWidget);
      expect(botao('Contrapropor'), findsNothing);
      expect(find.textContaining('última rodada'), findsOneWidget);
      expect(find.text('5 de 5'), findsWidgets);
    });

    testWidgets('com o histórico lido, a palavra do servidor vale mais', (
      tester,
    ) async {
      servidor.json(
        'GET compras/negociacao/10/rodadas',
        historicoJson(
          [rodadaJson(10, rodada: 2, papel: 'comprador')],
          pendente: rodadaJson(10, rodada: 2, papel: 'comprador'),
          podeResponder: true,
          podeContrapropor: false,
        ),
      );
      await abrirPropostas(tester, [propostaRecebida(10, rodada: 2)]);
      await tocar(tester, botao('Responder à proposta'));

      expect(botao('Aceitar proposta'), findsOneWidget);
      expect(botao('Contrapropor'), findsNothing);
    });

    testWidgets('o limite que a lista traz vale no lugar do do app', (
      tester,
    ) async {
      servidor
        ..json(
          'GET compras/negociacao/10/rodadas',
          historicoJson([rodadaJson(10, rodada: 3)]),
        )
        ..json('GET compras/propostas-recebidas', {
          'data': [propostaRecebida(10, rodada: 3)],
          'maxRodadas': 3,
        });
      await abrirVender(tester, servidor, coletas: [negociando]);
      await tester.tap(find.textContaining('Propostas'));
      await tester.pumpAndSettle();
      await tocar(tester, botao('Responder à proposta'));

      expect(botao('Contrapropor'), findsNothing);
      expect(find.text('3 de 3'), findsWidgets);
    });
  });

  group('a contraproposta na lista', () {
    testWidgets('esperando o comprador, vai para a sua própria seção', (
      tester,
    ) async {
      await abrirPropostas(tester, [
        propostaRecebida(
          10,
          status: 'contra_proposta',
          contraproposta: rodadaJson(21, valor: '900.00'),
        ),
      ]);

      expect(find.text('AGUARDANDO O COMPRADOR'), findsOneWidget);
      expect(find.text('AGUARDANDO SUA RESPOSTA'), findsNothing);
      expect(find.text('Você sugeriu'), findsOneWidget);
      expect(find.text('R\$ 900,00'), findsOneWidget);
      expect(find.textContaining('Aguardando o comprador até'), findsOneWidget);
      // Não pede nada do vendedor: sem botão de responder nem selo.
      expect(botao('Responder à proposta'), findsNothing);
      expect(find.text('Propostas'), findsOneWidget);
    });

    testWidgets('respondida pelo comprador, vai para o histórico', (
      tester,
    ) async {
      await abrirPropostas(tester, [
        propostaRecebida(
          10,
          status: 'contra_proposta',
          contraproposta: rodadaJson(21, status: 'recusada'),
        ),
      ]);
      expect(find.text('HISTÓRICO'), findsOneWidget);
      expect(find.text('O comprador recusou'), findsOneWidget);
    });

    testWidgets('a folha mostra o histórico das rodadas em ordem', (
      tester,
    ) async {
      // A rota devolve fora de ordem; a tela ordena pela rodada.
      servidor.json(
        'GET compras/negociacao/10/rodadas',
        historicoJson([
          rodadaJson(
            21,
            rodada: 2,
            valor: '900.00',
            papel: 'vendedor',
            nome: 'Plasmar Embalagens',
          ),
          rodadaJson(
            10,
            rodada: 1,
            valor: '820.00',
            status: 'contra_proposta',
            papel: 'comprador',
            nome: 'Coop. Recicla Norte',
          ),
        ], pendente: rodadaJson(21, papel: 'vendedor')),
      );
      await abrirPropostas(tester, [
        propostaRecebida(
          10,
          status: 'contra_proposta',
          contraproposta: rodadaJson(21),
        ),
      ]);
      await tocar(tester, find.text('Coop. Recicla Norte'));

      expect(servidor.de('GET compras/negociacao/10/rodadas'), hasLength(1));
      expect(find.text('Histórico da negociação'), findsOneWidget);
      expect(
        find.text('Você respondeu esta proposta com outro valor.'),
        findsOneWidget,
      );
      final primeira = tester.getTopLeft(
        find.text('Comprador · Coop. Recicla Norte'),
      );
      final segunda = tester.getTopLeft(find.text('Você'));
      expect(primeira.dy, lessThan(segunda.dy));
      expect(find.text('Respondida com outra proposta'), findsOneWidget);
      expect(find.text('Aguardando resposta'), findsOneWidget);
      expect(find.text('Rodada 1 de 5'), findsOneWidget);
      expect(find.text('Rodada 2 de 5'), findsOneWidget);
      // Sem nada a responder, sem botões.
      expect(botao('Contrapropor'), findsNothing);
    });

    testWidgets('sem o histórico, a folha diz que ele não está disponível', (
      tester,
    ) async {
      servidor.erro(
        'GET compras/negociacao/10/rodadas',
        'Sem acesso',
        status: 403,
      );
      await abrirPropostas(tester, [propostaRecebida(10, rodada: 2)]);
      await tocar(tester, botao('Responder à proposta'));
      expect(find.text('Histórico indisponível'), findsOneWidget);
      // A decisão continua de pé.
      expect(botao('Aceitar proposta'), findsOneWidget);
    });

    testWidgets('primeira rodada sem resposta não pede o histórico', (
      tester,
    ) async {
      await abrirPropostas(tester, [propostaRecebida(10)]);
      await tocar(tester, botao('Responder à proposta'));
      expect(servidor.de('GET compras/negociacao/10/rodadas'), isEmpty);
      expect(find.text('Histórico da negociação'), findsNothing);
    });
  });
}
