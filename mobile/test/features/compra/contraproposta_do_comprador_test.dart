import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/lists.dart';
import 'package:rota_verde/features/shell/models/modos.dart';

import '../../support/compras_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/vendas_de_mentira.dart' show historicoJson, rodadaJson;

/// RF23 do lado de quem compra: a contraproposta do vendedor dentro da
/// proposta, com aceitar (que leva à escolha da data), recusar e responder com
/// outro valor; e o histórico das rodadas. E, na mesma aba, a escolha de quem
/// transporta depois do aceite, quando o anúncio está num modo novo.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// A proposta 5 da pessoa no anúncio 3, com a contraproposta 21 do vendedor.
  Map<String, dynamic> proposta({
    String status = 'contra_proposta',
    int rodada = 1,
    Map<String, dynamic>? contraproposta,
  }) => {
    'id': 5,
    'coletaId': 3,
    'valorProposto': '820.00',
    'status': status,
    'rodada': rodada,
    'contraproposta': contraproposta,
    'coleta': {
      'id': 3,
      'status': 'negociando',
      'modeloPreco': 'fixo_negociavel',
      'precoSugerido': '960.00',
      'quantidadeEstimada': 'Aprox. 800 kg',
      'materiais': [
        {'categoria': 'plastico', 'descricao': 'Filme stretch PEBD'},
      ],
      'gerador': {'id': 2, 'nomeCompleto': 'Plasmar Embalagens'},
    },
  };

  Future<void> abrirPropostas(
    WidgetTester tester,
    Map<String, dynamic> p, {
    // `null` deixa a rota de coletas que o teste registrou.
    List<Map<String, dynamic>>? coletas = const [],
    void Function(AbaId aba, int quantidade)? definirSelo,
  }) async {
    servidor.json('GET compras/minhas-propostas', {
      'data': [p],
      'maxRodadas': 5,
    });
    await abrirMinhasCompras(
      tester,
      servidor,
      coletas,
      definirSelo: definirSelo,
    );
    await tester.tap(find.textContaining('Propostas enviadas'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    servidor = ServidorDeMentira()
      ..json(
        'GET compras/negociacao/21/rodadas',
        historicoJson(
          [
            rodadaJson(
              21,
              rodada: 2,
              valor: '900.00',
              papel: 'vendedor',
              nome: 'Plasmar Embalagens',
              justificativa: 'Inclui a prensagem.',
            ),
            rodadaJson(
              5,
              rodada: 1,
              valor: '820.00',
              status: 'contra_proposta',
              papel: 'comprador',
              nome: 'Ana Souza',
            ),
          ],
          negociacaoId: 21,
          coletaId: 3,
          pendente: rodadaJson(21, papel: 'vendedor'),
          podeResponder: true,
          podeContrapropor: true,
        ),
      );
  });

  group('a contraproposta do vendedor', () {
    testWidgets('o card mostra o valor sugerido e pede a resposta', (
      tester,
    ) async {
      final selos = <(AbaId, int)>[];
      await abrirPropostas(
        tester,
        proposta(
          contraproposta: rodadaJson(21, justificativa: 'Inclui a prensagem.'),
        ),
        definirSelo: (aba, n) => selos.add((aba, n)),
      );

      expect(find.text('Propostas enviadas · 1'), findsOneWidget);
      expect(find.text('Você propôs'), findsOneWidget);
      expect(find.text('O vendedor sugeriu'), findsOneWidget);
      expect(find.text('R\$ 900,00'), findsOneWidget);
      expect(find.textContaining('Responda até'), findsOneWidget);
      expect(botao('Responder ao vendedor'), findsOneWidget);
      // A contraproposta pede uma ação da pessoa: entra no selo da aba.
      expect(selos.last, (AbaId.comprar, 1));
    });

    testWidgets('aceitar leva à escolha da data, como no aceite do vendedor', (
      tester,
    ) async {
      var aceita = false;
      servidor
        ..rota(
          'GET coletas',
          (_) => jsonResposta({
            'data': [
              if (aceita) coleta(3, status: 'negociando', titulo: 'PEBD'),
            ],
          }),
        )
        ..rota('PATCH compras/negociacao/21/aceitar', (_) {
          aceita = true;
          return jsonResposta({
            'message': 'Contraproposta aceita',
            'coleta': {'id': 3, 'status': 'negociando'},
            'expiraEm': '2099-01-01T00:00:00.000Z',
            'propostasEncerradas': 0,
          });
        })
        ..json('GET coletas/3/disponibilidades', {
          'data': [
            {
              'id': 31,
              'dia': '2026-12-03T00:00:00.000Z',
              'horaInicio': '1970-01-01T09:00:00.000Z',
              'horaFim': '1970-01-01T11:00:00.000Z',
              'tiposLogistica': ['terceirizada'],
              'reservado': false,
            },
          ],
        });
      await abrirPropostas(
        tester,
        proposta(contraproposta: rodadaJson(21)),
        coletas: null,
      );

      await tocar(tester, botao('Responder ao vendedor'));
      expect(find.text('Contraproposta de R\$ 900,00'), findsOneWidget);
      // O histórico em ordem: a pessoa primeiro, o vendedor depois.
      expect(find.text('Histórico da negociação'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Você')).dy,
        lessThan(
          tester.getTopLeft(find.text('Vendedor · Plasmar Embalagens')).dy,
        ),
      );

      await tocar(tester, botao('Aceitar R\$ 900,00'));
      expect(find.text('Aceitar a contraproposta?'), findsOneWidget);
      expect(servidor.de('PATCH compras/negociacao/21/aceitar'), isEmpty);
      await tocar(tester, botao('Aceitar contraproposta'));

      expect(servidor.de('PATCH compras/negociacao/21/aceitar'), hasLength(1));
      // A compra já é da pessoa: a escolha da data abre sozinha, sem
      // reservar de novo.
      expect(find.text('Data e horário'), findsOneWidget);
      expect(servidor.de('POST compras/3/aceitar'), isEmpty);
      expect(servidor.de('GET coletas/3/disponibilidades'), hasLength(1));
    });

    testWidgets('recusar avisa o vendedor e relê as propostas', (tester) async {
      servidor.json('PATCH compras/negociacao/21/recusar', {
        'message': 'Contraproposta recusada',
        'podeReenviar': false,
        'rodadaAtual': 2,
        'maxRodadas': 5,
      });
      await abrirPropostas(tester, proposta(contraproposta: rodadaJson(21)));
      final leituras = servidor.de('GET compras/minhas-propostas').length;

      await tocar(tester, botao('Responder ao vendedor'));
      await tocar(tester, botao('Recusar'));
      expect(find.text('Recusar a contraproposta?'), findsOneWidget);
      await tocar(tester, botao('Recusar contraproposta'));

      expect(servidor.de('PATCH compras/negociacao/21/recusar'), hasLength(1));
      expect(find.text('Contraproposta recusada'), findsOneWidget);
      expect(
        servidor.de('GET compras/minhas-propostas').length,
        greaterThan(leituras),
      );
    });

    testWidgets('nova proposta responde à contraproposta, na rodada seguinte', (
      tester,
    ) async {
      servidor.json('POST compras/3/proposta', {'id': 40, 'rodada': 3});
      await abrirPropostas(tester, proposta(contraproposta: rodadaJson(21)));

      await tocar(tester, botao('Responder ao vendedor'));
      await tocar(tester, botao('Nova proposta'));
      expect(find.text('Sugestão do vendedor'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '85000');
      await tester.pumpAndSettle();
      await tocar(tester, botao('Enviar proposta'));

      expect(servidor.de('POST compras/3/proposta').single.corpo, {
        'valorProposto': 850,
        'negociacaoPaiId': 21,
      });
      expect(find.text('Proposta enviada'), findsOneWidget);
      expect(find.text('Contraproposta de R\$ 900,00'), findsNothing);
    });

    testWidgets('na quinta rodada não há nova proposta', (tester) async {
      await abrirPropostas(
        tester,
        proposta(rodada: 4, contraproposta: rodadaJson(21, rodada: 5)),
      );
      await tocar(tester, botao('Responder ao vendedor'));

      expect(botao('Aceitar R\$ 900,00'), findsOneWidget);
      expect(botao('Recusar'), findsOneWidget);
      expect(botao('Nova proposta'), findsNothing);
      expect(find.textContaining('última rodada'), findsOneWidget);
    });

    testWidgets('contraproposta já respondida só informa', (tester) async {
      await abrirPropostas(
        tester,
        proposta(contraproposta: rodadaJson(21, status: 'contra_proposta')),
      );
      expect(botao('Responder ao vendedor'), findsNothing);
      expect(
        find.text('Você respondeu à contraproposta com outro valor.'),
        findsOneWidget,
      );
      // Nada pede a pessoa: a aba interna não conta esta proposta.
      expect(find.text('Propostas enviadas'), findsOneWidget);
    });

    testWidgets('a recusa do servidor aparece na folha da negociação', (
      tester,
    ) async {
      servidor.erro(
        'PATCH compras/negociacao/21/aceitar',
        'Esta proposta já foi respondida.',
      );
      await abrirPropostas(tester, proposta(contraproposta: rodadaJson(21)));
      await tocar(tester, botao('Responder ao vendedor'));
      await tocar(tester, botao('Aceitar R\$ 900,00'));
      await tocar(tester, botao('Aceitar contraproposta'));

      expect(find.text('Esta proposta já foi respondida.'), findsOneWidget);
      expect(find.text('Data e horário'), findsNothing);
    });
  });

  group('quem transporta, depois do aceite', () {
    setUp(() {
      servidor
        ..json('GET compras/minhas-propostas', {'data': []})
        ..json('GET pagamentos/3', null)
        ..json('GET pagamentos/provedor', {
          'nome': 'simulado',
          'simulado': true,
          'meios': ['pix'],
        })
        ..json('PATCH compras/3/logistica', resumo());
    });

    Map<String, dynamic> agendada(List<String> modos, List<String> tipos) => {
      ...coleta(3, status: 'agendada', titulo: 'Lote três'),
      'modalidadesEntrega': tipos,
      'modosTransporte': modos,
      'previaFechamento': {
        'retirada': {
          'valorMaterial': 2220,
          'freteCobrado': 0,
          'comissaoComprador': 22.2,
          'totalComprador': 2242.2,
        },
        'terceirizada': {
          'valorMaterial': 2220,
          'freteCobrado': 180,
          'comissaoComprador': 22.2,
          'totalComprador': 2422.2,
        },
        'entrega_gerador': {
          'valorMaterial': 2220,
          'freteCobrado': 180,
          'comissaoComprador': 22.2,
          'totalComprador': 2422.2,
        },
      },
    };

    String? total(WidgetTester tester) {
      final linha = find.ancestor(
        of: find.text('Total'),
        matching: find.byType(JRow),
      );
      if (linha.evaluate().isEmpty) return null;
      return tester
          .widgetList<Text>(
            find.descendant(of: linha.first, matching: find.byType(Text)),
          )
          .last
          .data;
    }

    testWidgets('modo do comprador: a pergunta, o total e a modalidade', (
      tester,
    ) async {
      await abrirMinhasCompras(tester, servidor, [
        agendada(['comprador'], ['retirada', 'terceirizada']),
      ]);
      await tocar(tester, botao('Escolher entrega'));

      expect(find.text('Você tem transporte próprio?'), findsOneWidget);
      expect(total(tester), isNull);
      await tocar(tester, find.text('Não, quero uma transportadora'));
      expect(total(tester), 'R\$ 2.422,20');
      await tocar(tester, find.text('Sim, eu busco'));
      expect(total(tester), 'R\$ 2.242,20');

      await tocar(tester, botao('Confirmar e ir para o pagamento'));
      expect(servidor.de('PATCH compras/3/logistica').first.corpo, {
        'tipoLogistica': 'retirada',
      });
    });

    testWidgets('modo transportadora: já vem marcada, sem pergunta', (
      tester,
    ) async {
      await abrirMinhasCompras(tester, servidor, [
        agendada(['terceiro'], ['terceirizada']),
      ]);
      await tocar(tester, botao('Escolher entrega'));

      expect(find.text('Você tem transporte próprio?'), findsNothing);
      expect(
        find.text('Uma transportadora parceira faz o transporte.'),
        findsOneWidget,
      );
      expect(total(tester), 'R\$ 2.422,20');
      await tocar(tester, botao('Confirmar e ir para o pagamento'));
      expect(servidor.de('PATCH compras/3/logistica').first.corpo, {
        'tipoLogistica': 'terceirizada',
      });
      // O pagamento diz quem transporta.
      expect(
        find.text('Uma transportadora parceira faz o transporte.'),
        findsOneWidget,
      );
    });

    testWidgets('janelas em modos diferentes ficam com a escolha de antes', (
      tester,
    ) async {
      await abrirMinhasCompras(tester, servidor, [
        agendada(['terceiro', 'comprador'], ['retirada', 'terceirizada']),
      ]);
      await tocar(tester, botao('Escolher entrega'));

      expect(find.text('Você tem transporte próprio?'), findsNothing);
      expect(find.text('Você busca com transporte próprio'), findsOneWidget);
      expect(find.text('O vendedor não oferece esta forma.'), findsOneWidget);
    });
  });
}
