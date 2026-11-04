import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';
import 'package:rota_verde/features/shell/models/modos.dart';

import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/vendas_de_mentira.dart';

/// O que `GET /coletas/:id` devolve a mais que a lista: comprador e janelas.
Map<String, dynamic> detalhe(
  Map<String, dynamic> base, {
  bool comComprador = true,
}) => {
  ...base,
  'comprador': comComprador
      ? {
          'id': 9,
          'nomeCompleto': 'Coop. Recicla Norte',
          'cidade': 'Sumaré',
          'estado': 'SP',
        }
      : null,
  'transportadora': null,
  'disponibilidades': [
    {
      'id': 11,
      'dia': '2026-10-29T00:00:00.000Z',
      'horaInicio': '1970-01-01T09:00:00.000Z',
      'horaFim': '1970-01-01T11:00:00.000Z',
      'tiposLogistica': ['retirada', 'terceirizada'],
      'reservado': true,
    },
    {
      'id': 12,
      'dia': '2026-10-30T00:00:00.000Z',
      'horaInicio': '1970-01-01T14:00:00.000Z',
      'horaFim': '1970-01-01T16:00:00.000Z',
      'tiposLogistica': ['terceirizada'],
      'reservado': false,
    },
  ],
};

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('GET compras/propostas-recebidas', {'data': []});
  });

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  double opacidade(WidgetTester tester, Finder f) => tester
      .widget<Opacity>(
        find.ancestor(of: f, matching: find.byType(Opacity)).first,
      )
      .opacity;

  final aceitar = anuncio(
    4,
    status: 'negociando',
    titulo: 'Aparas de PEAD',
    comprador: 9,
    agendadaPara: '2026-10-29T09:00:00.000Z',
    logistica: 'terceirizada',
    expiraEm: '2026-10-31T12:00:00.000Z',
  );

  group('a lista de coletas', () {
    testWidgets(
      'o preço é o do lote, com o valor por quilo só como estimativa',
      (tester) async {
        await abrirVender(
          tester,
          servidor,
          coletas: [
            anuncio(
              1,
              status: 'disponivel',
              titulo: 'Big bag de PP',
              quantidade: 'Aprox. 450 kg',
              preco: 380,
            ),
            anuncio(
              7,
              status: 'negociando',
              titulo: 'Sucata',
              preco: null,
              modelo: 'negociavel',
            ),
          ],
        );

        expect(find.text('Disponível'), findsOneWidget);
        expect(find.text('Visível no mapa.'), findsOneWidget);
        expect(find.text('R\$ 380,00'), findsOneWidget);
        expect(find.text('≈ R\$ 0,84/kg'), findsOneWidget);
        // Sem preço (só proposta), nenhum valor é inventado.
        expect(find.text('A negociar'), findsOneWidget);
      },
    );

    testWidgets('cada card diz a etapa e oferece a ação daquele momento', (
      tester,
    ) async {
      servidor.json('GET pagamentos/5', custodiaDa(5));
      await abrirVender(
        tester,
        servidor,
        coletas: [
          aceitar,
          anuncio(
            5,
            status: 'agendada',
            titulo: 'Papelão OCC',
            comprador: 9,
            logistica: 'retirada',
          ),
        ],
      );

      expect(find.text('Compra a aceitar'), findsOneWidget);
      expect(botao('Responder à compra'), findsOneWidget);
      expect(find.text('Pronta para sair'), findsOneWidget);
      expect(botao('Iniciar entrega'), findsOneWidget);
    });

    testWidgets(
      'agendada sem pagamento mostra "aguardando pagamento", sem ação',
      (tester) async {
        servidor.json('GET pagamentos/6', null);
        await abrirVender(
          tester,
          servidor,
          coletas: [
            anuncio(
              6,
              status: 'agendada',
              titulo: 'Vidro incolor',
              comprador: 9,
              logistica: 'retirada',
            ),
          ],
        );

        expect(find.text('Aguardando pagamento'), findsOneWidget);
        expect(botao('Iniciar entrega'), findsNothing);
      },
    );

    testWidgets('sem anúncios, o vazio diz o que acontece aqui', (
      tester,
    ) async {
      await abrirVender(tester, servidor, coletas: []);

      expect(find.text('Nenhuma coleta cadastrada'), findsOneWidget);
    });

    testWidgets('o filtro esconde as outras etapas', (tester) async {
      await abrirVender(
        tester,
        servidor,
        coletas: [
          anuncio(1, status: 'disponivel', titulo: 'Lote um'),
          anuncio(2, status: 'negociando', titulo: 'Lote dois'),
        ],
      );
      await tester.tap(find.widgetWithText(JChip, 'Negociando'));
      await tester.pumpAndSettle();

      expect(find.text('Lote dois'), findsOneWidget);
      expect(find.text('Lote um'), findsNothing);
    });

    testWidgets('erro de rede mostra o motivo e tenta de novo', (tester) async {
      servidor.erro('GET coletas', 'Sessão expirada.', status: 403);
      await abrirVender(tester, servidor);

      expect(find.text('Sessão expirada.'), findsOneWidget);
      servidor.json('GET coletas', {
        'data': [anuncio(1, status: 'disponivel', titulo: 'Voltou')],
      });
      await tester.tap(botao('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Voltou'), findsOneWidget);
    });
  });

  group('o detalhe do anúncio', () {
    testWidgets('mostra comprador, horários publicados e o resumo', (
      tester,
    ) async {
      servidor.json('GET coletas/4', detalhe(aceitar));
      await abrirVender(tester, servidor, coletas: [aceitar]);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();

      expect(find.text('Coop. Recicla Norte'), findsOneWidget);
      expect(find.text('Sumaré, SP'), findsOneWidget);
      expect(find.text('Fixo'), findsOneWidget);
      expect(find.text('qui 29/10 · 09:00'), findsOneWidget);
      // O que o vendedor publicou, com o que já foi reservado.
      expect(find.text('Horários publicados'), findsOneWidget);
      expect(find.text('Reservado'), findsOneWidget);
      expect(find.text('Livre'), findsOneWidget);
      expect(find.text('Transportadora'), findsWidgets);
    });

    testWidgets('sem o detalhe do servidor, a folha mostra o que a lista deu', (
      tester,
    ) async {
      await abrirVender(tester, servidor, coletas: [aceitar]);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();

      // A folha de cima e o card de baixo dizem a mesma etapa.
      expect(find.text('Compra a aceitar'), findsWidgets);
      expect(find.text('Horários publicados'), findsNothing);
    });

    testWidgets('aceitar a compra pede confirmação e chama a rota certa', (
      tester,
    ) async {
      servidor
        ..json('GET coletas/4', detalhe(aceitar))
        ..json('PATCH compras/4/responder-compra', {'message': 'ok'});
      await abrirVender(tester, servidor, coletas: [aceitar]);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();

      await tocar(tester, botao('Aceitar a compra'));
      expect(find.text('Aceitar a compra?'), findsOneWidget);
      expect(servidor.de('PATCH compras/4/responder-compra'), isEmpty);

      await tester.tap(botao('Aceitar a compra').last);
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH compras/4/responder-compra').single.corpo, {
        'aceitar': true,
      });
      // A folha se fecha e a lista é recarregada.
      expect(find.text('Horários publicados'), findsNothing);
      expect(servidor.de('GET coletas').length, greaterThanOrEqualTo(2));
    });

    testWidgets('recusar a compra devolve o anúncio ao mapa', (tester) async {
      servidor
        ..json('GET coletas/4', detalhe(aceitar))
        ..json('PATCH compras/4/responder-compra', {'message': 'ok'});
      await abrirVender(tester, servidor, coletas: [aceitar]);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();

      await tocar(tester, botao('Recusar a compra'));
      expect(find.text('Recusar a compra?'), findsOneWidget);
      await tester.tap(botao('Recusar a compra').last);
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH compras/4/responder-compra').single.corpo, {
        'aceitar': false,
      });
    });

    testWidgets('"Voltar" na pergunta não chama o servidor', (tester) async {
      servidor.json('GET coletas/4', detalhe(aceitar));
      await abrirVender(tester, servidor, coletas: [aceitar]);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();
      await tocar(tester, botao('Aceitar a compra'));
      await tester.tap(botao('Voltar'));
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH compras/4/responder-compra'), isEmpty);
    });

    testWidgets('iniciar a entrega só liga com o valor em custódia', (
      tester,
    ) async {
      final paga = anuncio(
        5,
        status: 'agendada',
        titulo: 'Paga',
        comprador: 9,
        logistica: 'terceirizada',
      );
      final nao = anuncio(
        6,
        status: 'agendada',
        titulo: 'Não paga',
        comprador: 9,
        logistica: 'terceirizada',
      );
      servidor
        ..json('GET pagamentos/5', custodiaDa(5))
        ..json('GET pagamentos/6', null)
        ..json('GET coletas/5', detalhe(paga))
        ..json('GET coletas/6', detalhe(nao))
        ..json('PATCH coletas/5/status', {'status': 'em_transito'});
      await abrirVender(tester, servidor, coletas: [paga, nao]);

      // Sem pagamento: o botão está desligado e a folha explica.
      await tester.tap(find.text('Não paga'));
      await tester.pumpAndSettle();
      expect(opacidade(tester, find.text('Iniciar entrega').last), 0.4);
      expect(find.textContaining('Sem pagamento em custódia'), findsOneWidget);
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();

      // Pago e em custódia: liga, e pede confirmação antes de pôr a carga na rua.
      await tester.tap(find.text('Paga'));
      await tester.pumpAndSettle();
      expect(opacidade(tester, find.text('Iniciar entrega').last), 1);
      await tocar(tester, botao('Iniciar entrega').last);
      expect(find.text('Iniciar a entrega?'), findsOneWidget);
      await tester.tap(botao('Iniciar entrega').last);
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH coletas/5/status').single.corpo, {
        'action': 'start_transit',
      });
    });

    testWidgets('o servidor recusar a entrega mostra o motivo na folha', (
      tester,
    ) async {
      final paga = anuncio(
        5,
        status: 'agendada',
        titulo: 'Paga',
        comprador: 9,
        logistica: 'terceirizada',
      );
      servidor
        ..json('GET pagamentos/5', custodiaDa(5))
        ..json('GET coletas/5', detalhe(paga))
        ..erro(
          'PATCH coletas/5/status',
          'A entrega só começa depois que o comprador paga.',
        );
      await abrirVender(tester, servidor, coletas: [paga]);
      await tester.tap(find.text('Paga'));
      await tester.pumpAndSettle();
      await tocar(tester, botao('Iniciar entrega').last);
      await tester.tap(botao('Iniciar entrega').last);
      await tester.pumpAndSettle();

      expect(
        find.text('A entrega só começa depois que o comprador paga.'),
        findsOneWidget,
      );
    });

    testWidgets('só anúncio sem comprador pode ser cancelado por aqui', (
      tester,
    ) async {
      final livre = anuncio(1, status: 'disponivel', titulo: 'Livre');
      servidor
        ..json('GET coletas/1', detalhe(livre, comComprador: false))
        ..json('GET coletas/4', detalhe(aceitar))
        ..json('PATCH coletas/1/status', {'status': 'cancelada'});
      await abrirVender(tester, servidor, coletas: [livre, aceitar]);

      // Com comprador: o caminho é recusar a compra, que acerta o dinheiro.
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();
      expect(botao('Cancelar anúncio'), findsNothing);
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Livre'));
      await tester.pumpAndSettle();
      await tocar(tester, botao('Cancelar anúncio'));
      expect(find.text('Cancelar o anúncio?'), findsOneWidget);
      await tester.tap(botao('Cancelar anúncio').last);
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH coletas/1/status').single.corpo, {
        'action': 'cancel',
      });
    });
  });

  group('propostas recebidas', () {
    final negociando = anuncio(
      1,
      status: 'negociando',
      titulo: 'Filme stretch PEBD',
      preco: 960,
      quantidade: 'Aprox. 800 kg',
    );

    Future<void> abrirPropostas(
      WidgetTester tester,
      List<Map<String, dynamic>> propostas, {
      List<Map<String, dynamic>>? coletas,
    }) async {
      await abrirVender(
        tester,
        servidor,
        coletas: coletas ?? [negociando],
        propostas: propostas,
      );
      await tester.tap(find.textContaining('Propostas'));
      await tester.pumpAndSettle();
    }

    testWidgets('separa o que espera resposta, o andamento e o histórico', (
      tester,
    ) async {
      servidor.json('GET pagamentos/5', custodiaDa(5));
      await abrirPropostas(
        tester,
        [
          propostaRecebida(10),
          propostaRecebida(
            11,
            status: 'recusada',
            proponente: 'Vale Verde Papéis',
          ),
        ],
        coletas: [
          negociando,
          aceitar,
          anuncio(
            5,
            status: 'agendada',
            titulo: 'Papelão OCC',
            comprador: 9,
            logistica: 'retirada',
          ),
        ],
      );

      expect(find.text('AGUARDANDO SUA RESPOSTA'), findsOneWidget);
      expect(find.text('Compra a aceitar'), findsOneWidget);
      expect(find.text('EM ANDAMENTO'), findsOneWidget);
      expect(find.text('Papelão OCC'), findsOneWidget);
      expect(find.text('HISTÓRICO'), findsOneWidget);
      expect(find.text('Vale Verde Papéis'), findsOneWidget);
      expect(find.text('Recusada'), findsOneWidget);
      // O selo da aba conta o que espera resposta (a compra e a proposta).
      expect(find.text('Propostas · 2'), findsOneWidget);
    });

    testWidgets('a decisão mostra o valor contra o anunciado e a diferença', (
      tester,
    ) async {
      await abrirPropostas(tester, [propostaRecebida(10)]);
      await tester.tap(botao('Responder à proposta'));
      await tester.pumpAndSettle();

      expect(find.text('Proposta de R\$ 820,00'), findsOneWidget);
      // O anunciado vem da lista de anúncios (a rota de propostas não o traz);
      // a folha de cima e o card de baixo o mostram.
      expect(find.text('R\$ 960,00'), findsWidgets);
      expect(find.text('−R\$ 140,00 (15%)'), findsOneWidget);
      expect(
        find.text('Retiramos no mesmo dia e pagamos à vista.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('recusa automaticamente as demais propostas'),
        findsOneWidget,
      );
    });

    testWidgets('aceitar a proposta avisa o efeito e só então chama a rota', (
      tester,
    ) async {
      servidor.json('PATCH compras/negociacao/10/aceitar', {'message': 'ok'});
      await abrirPropostas(tester, [propostaRecebida(10)]);
      await tester.tap(botao('Responder à proposta'));
      await tester.pumpAndSettle();

      await tocar(tester, botao('Aceitar proposta'));
      expect(find.text('Aceitar esta proposta?'), findsOneWidget);
      expect(
        find.textContaining('As demais propostas pendentes'),
        findsOneWidget,
      );
      expect(servidor.de('PATCH compras/negociacao/10/aceitar'), isEmpty);

      await tester.tap(botao('Aceitar proposta').last);
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH compras/negociacao/10/aceitar'), hasLength(1));
      expect(
        servidor.de('GET compras/propostas-recebidas').length,
        greaterThanOrEqualTo(2),
      );
    });

    testWidgets('recusar a proposta chama a rota de recusa', (tester) async {
      servidor.json('PATCH compras/negociacao/10/recusar', {'message': 'ok'});
      await abrirPropostas(tester, [propostaRecebida(10)]);
      await tester.tap(botao('Responder à proposta'));
      await tester.pumpAndSettle();

      await tocar(tester, botao('Recusar'));
      expect(find.text('Recusar esta proposta?'), findsOneWidget);
      await tester.tap(botao('Recusar proposta').last);
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH compras/negociacao/10/recusar'), hasLength(1));
    });

    testWidgets('proposta vencida não tem botões e explica', (tester) async {
      await abrirPropostas(tester, [
        propostaRecebida(10, expiraEm: '2020-01-01T00:00:00.000Z'),
      ]);

      // Vencida vai para o histórico, como expirada.
      expect(find.text('Expirada'), findsOneWidget);
      expect(botao('Responder à proposta'), findsNothing);
      await tester.tap(find.text('Coop. Recicla Norte'));
      await tester.pumpAndSettle();
      expect(find.textContaining('passou do prazo'), findsOneWidget);
      expect(botao('Aceitar proposta'), findsNothing);
    });

    testWidgets('sem nada recebido, o vazio explica', (tester) async {
      await abrirPropostas(tester, [], coletas: []);

      expect(find.text('Nenhuma proposta recebida'), findsOneWidget);
    });

    testWidgets('a recusa do servidor aparece na folha da proposta', (
      tester,
    ) async {
      servidor.erro(
        'PATCH compras/negociacao/10/aceitar',
        'Esta proposta expirou',
      );
      await abrirPropostas(tester, [propostaRecebida(10)]);
      await tester.tap(botao('Responder à proposta'));
      await tester.pumpAndSettle();
      await tocar(tester, botao('Aceitar proposta'));
      await tester.tap(botao('Aceitar proposta').last);
      await tester.pumpAndSettle();

      expect(find.text('Esta proposta expirou'), findsOneWidget);
    });
  });

  group('o selo da aba', () {
    testWidgets('conta propostas em aberto, compras a aceitar e entregas', (
      tester,
    ) async {
      servidor.json('GET pagamentos/5', custodiaDa(5));
      final selos = <int>[];
      await abrirVender(
        tester,
        servidor,
        coletas: [
          anuncio(1, status: 'negociando', titulo: 'Filme'),
          aceitar,
          anuncio(
            5,
            status: 'agendada',
            titulo: 'Papelão',
            comprador: 9,
            logistica: 'retirada',
          ),
        ],
        propostas: [propostaRecebida(10)],
        definirSelo: (aba, n) {
          expect(aba, AbaId.vender);
          selos.add(n);
        },
      );

      // 1 proposta + 1 compra a aceitar + 1 entrega a iniciar.
      expect(selos.last, 3);
    });

    testWidgets('sem pendência, nenhum selo é publicado', (tester) async {
      final selos = <int>[];
      await abrirVender(
        tester,
        servidor,
        coletas: [anuncio(1, status: 'finalizada', titulo: 'Feito')],
        definirSelo: (_, n) => selos.add(n),
      );

      expect(selos, isEmpty);
    });
  });
}
