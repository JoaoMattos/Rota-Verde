import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_screen.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/navegacao_do_shell.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/ofertas.dart';
import '../../support/servidor_de_mentira.dart';

/// Coleta no formato do servidor (valores em reais, como o `MoneyCodec` espera).
Map<String, dynamic> coleta(
  int id, {
  required String status,
  required String titulo,
  String? logistica,
  String? agendadaPara,
  int? comprador = 1,
}) => ofertaJson(
  id: id,
  titulo: titulo,
  status: status,
  preco: 2220,
  frete: 180,
  compradorId: comprador,
  tipoLogistica: logistica,
  agendadaPara: agendadaPara,
  atualizadoEm: '2026-10-25T${10 + id}:00:00.000Z',
);

Map<String, dynamic> resumo() => {
  'resumoFinanceiro': {
    'valorMaterial': '2220.00',
    'freteCobrado': '180.00',
    'comissaoComprador': '22.20',
    'totalComprador': '2422.20',
  },
  'valorAPagar': '2422.20',
  'proximaEtapa': 'pagamento',
};

Map<String, dynamic> cobranca(
  int coletaId, {
  String situacao = 'aguardando',
  String meio = 'pix',
  String? motivo,
}) => {
  'id': 70 + coletaId,
  'coletaId': coletaId,
  'situacao': situacao,
  'meio': meio,
  'simulado': true,
  'valorMaterial': '2220.00',
  'valorFrete': '180.00',
  'comissaoComprador': '22.20',
  'valorTotal': '2422.20',
  if (meio == 'pix') 'pixCopiaECola': 'SIMULACAO-00020126580014br.gov.bcb.pix',
  if (motivo != null) 'motivoRecusa': motivo,
};

void main() {
  setUpAll(cargarFontes);

  const usuario = User(
    id: 1,
    nomeCompleto: 'Ana Souza',
    email: 'ana@example.test',
    roles: [UserRole.comprador],
  );

  late ServidorDeMentira servidor;

  /// As abas que a tela pediu ao shell (o "Ver o mapa" dos vazios).
  List<AbaId> abasPedidas = [];

  Future<void> abrir(
    WidgetTester tester,
    List<Map<String, dynamic>> coletas,
  ) async {
    servidor.json('GET coletas', {'data': coletas});
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final servicos = AppServices(client: cliente, auth: h.auth, theme: h.theme);
    await tester.pumpWidget(
      h.appCom(
        NavegacaoDoShell(
          irPara: abasPedidas.add,
          child: const Scaffold(
            body: MinhasComprasScreen(usuario: usuario, atualizarACada: null),
          ),
        ),
        servicos: servicos,
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    abasPedidas = [];
    servidor = ServidorDeMentira()
      ..json('GET compras/minhas-propostas', {'data': []})
      ..json('GET pagamentos/provedor', {
        'nome': 'simulado',
        'simulado': true,
        'aviso': 'Nenhum pagamento real é processado.',
        'meios': ['pix', 'credito', 'debito'],
        'parcelasMaximas': 3,
        'cartoesTeste': [
          {
            'id': 'aprovado',
            'rotulo': 'Aprovado',
            'descricao': 'A cobrança passa',
          },
        ],
      });
  });

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  /// Toca num item que pode estar fora da área visível de uma lista rolável.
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

  group('a lista', () {
    testWidgets('cada card diz a etapa e oferece a ação daquele momento', (
      tester,
    ) async {
      servidor
        ..json('GET pagamentos/4', cobranca(4, situacao: 'em_custodia'))
        ..json('GET pagamentos/5', null);
      await abrir(tester, [
        coleta(1, status: 'negociando', titulo: 'Lote um'),
        coleta(
          2,
          status: 'negociando',
          titulo: 'Lote dois',
          agendadaPara: '2026-10-29T09:00:00.000Z',
        ),
        coleta(
          4,
          status: 'agendada',
          titulo: 'Lote quatro',
          logistica: 'terceirizada',
        ),
        coleta(
          5,
          status: 'agendada',
          titulo: 'Lote cinco',
          logistica: 'retirada',
        ),
      ]);

      expect(find.text('Lote um'), findsOneWidget);
      expect(botao('Escolher data'), findsOneWidget);
      expect(find.text('Aguardando vendedor'), findsOneWidget);
      // Paga e em custódia: selo próprio e nenhum botão de pagar.
      expect(find.text('Em custódia'), findsOneWidget);
      expect(
        find.text('Pago e em custódia. Aguardando o transporte.'),
        findsOneWidget,
      );
      expect(botao('Pagar'), findsOneWidget);
      // O preço mostrado é o do lote, nunca uma conta de frete e taxa.
      expect(find.text('R\$ 2.220,00'), findsNWidgets(4));
      expect(find.text('valor do lote'), findsNWidgets(4));
    });

    testWidgets('sem compras, o vazio diz o que fazer', (tester) async {
      await abrir(tester, []);

      expect(find.text('Nenhuma compra encontrada'), findsOneWidget);
      expect(
        find.text('Acesse o mapa para comprar resíduos disponíveis.'),
        findsOneWidget,
      );
    });

    testWidgets('"Ver o mapa" do vazio leva à aba do mapa', (tester) async {
      await abrir(tester, []);

      await tester.tap(botao('Ver o mapa'));
      await tester.pumpAndSettle();

      expect(abasPedidas, [AbaId.mapa]);
    });

    testWidgets('coletas de outras pessoas não aparecem', (tester) async {
      await abrir(tester, [
        coleta(1, status: 'negociando', titulo: 'É minha'),
        coleta(2, status: 'negociando', titulo: 'É de outra', comprador: 9),
        coleta(
          3,
          status: 'disponivel',
          titulo: 'Sem comprador',
          comprador: null,
        ),
      ]);

      expect(find.text('É minha'), findsOneWidget);
      expect(find.text('É de outra'), findsNothing);
      expect(find.text('Sem comprador'), findsNothing);
    });

    testWidgets('o filtro esconde as outras etapas', (tester) async {
      await abrir(tester, [
        coleta(1, status: 'negociando', titulo: 'Lote um'),
        coleta(
          2,
          status: 'em_transito',
          titulo: 'Lote dois',
          logistica: 'retirada',
        ),
      ]);

      await tester.tap(find.widgetWithText(JChip, 'Em trânsito'));
      await tester.pumpAndSettle();
      expect(find.text('Lote dois'), findsOneWidget);
      expect(find.text('Lote um'), findsNothing);

      await tocar(tester, find.widgetWithText(JChip, 'Finalizadas'));
      expect(find.text('Nenhuma compra neste filtro'), findsOneWidget);
    });

    testWidgets('erro de rede mostra o motivo e tenta de novo', (tester) async {
      servidor.erro('GET coletas', 'Sessão expirada.', status: 403);
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      await tester.pumpWidget(
        h.appCom(
          const MinhasComprasScreen(usuario: usuario, atualizarACada: null),
          servicos: AppServices(client: cliente, auth: h.auth, theme: h.theme),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Não foi possível carregar'), findsOneWidget);
      expect(find.text('Sessão expirada.'), findsOneWidget);

      servidor.json('GET coletas', {
        'data': [coleta(1, status: 'negociando', titulo: 'Voltou')],
      });
      await tester.tap(botao('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Voltou'), findsOneWidget);
    });
  });

  group('propostas enviadas', () {
    testWidgets('mostram o estado, o valor proposto e o anunciado', (
      tester,
    ) async {
      servidor.json('GET compras/minhas-propostas', {
        'data': [
          {
            'id': 5,
            'coletaId': 3,
            'valorProposto': '960.00',
            'status': 'contra_proposta',
            'rodada': 1,
            'coleta': {
              'id': 3,
              'precoSugerido': '1050.00',
              'quantidadeEstimada': 'Aprox. 600 kg',
              'materiais': [
                {'categoria': 'plastico', 'descricao': 'Aparas de PEBD'},
              ],
              'gerador': {'nomeCompleto': 'EcoPack Indústria'},
            },
          },
        ],
      });
      await abrir(tester, []);

      await tester.tap(find.text('Propostas enviadas · 1'));
      await tester.pumpAndSettle();

      expect(find.text('Aparas de PEBD'), findsOneWidget);
      expect(find.text('Contraproposta'), findsOneWidget);
      expect(find.text('R\$ 960,00'), findsOneWidget);
      expect(find.text('R\$ 1.050,00'), findsOneWidget);
      expect(find.text('O vendedor sugeriu outro valor.'), findsOneWidget);
    });

    testWidgets('sem propostas, o vazio explica', (tester) async {
      await abrir(tester, []);
      await tester.tap(find.text('Propostas enviadas'));
      await tester.pumpAndSettle();

      expect(find.text('Nenhuma proposta enviada'), findsOneWidget);
    });
  });

  group('o detalhe', () {
    testWidgets('aguardando o vendedor: linha do tempo, coleta e desistência', (
      tester,
    ) async {
      servidor.json('PATCH compras/2/desistir', {
        'message': 'Compra cancelada.',
      });
      await abrir(tester, [
        coleta(
          2,
          status: 'negociando',
          titulo: 'Lote dois',
          agendadaPara: '2026-10-29T09:00:00.000Z',
        ),
      ]);

      await tester.tap(find.text('Lote dois'));
      await tester.pumpAndSettle();

      expect(find.text('Preço fechado'), findsOneWidget);
      expect(find.text('Data escolhida'), findsOneWidget);
      // A hora é a que o vendedor digitou, sem deslocar pelo fuso do aparelho.
      expect(find.text('qui 29/10 · 09:00'), findsNWidgets(2));
      expect(find.text('Vendedor aceitou a compra'), findsOneWidget);

      await tester.tap(botao('Desistir da compra'));
      await tester.pumpAndSettle();
      expect(find.text('Desistir da compra?'), findsOneWidget);
      expect(servidor.de('PATCH compras/2/desistir'), isEmpty);

      await tester.tap(botao('Desistir da compra').last);
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH compras/2/desistir'), hasLength(1));
      // Desfeita a compra, a lista é recarregada.
      expect(servidor.de('GET coletas').length, greaterThanOrEqualTo(2));
    });

    testWidgets('manter a compra não chama o servidor', (tester) async {
      await abrir(tester, [
        coleta(
          2,
          status: 'negociando',
          titulo: 'Lote dois',
          agendadaPara: '2026-10-29T09:00:00.000Z',
        ),
      ]);
      await tester.tap(find.text('Lote dois'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Desistir da compra'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Manter a compra'));
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH compras/2/desistir'), isEmpty);
      expect(find.text('Desistir da compra?'), findsNothing);
    });

    testWidgets('compra cancelada mostra o motivo e nenhuma ação de pagar', (
      tester,
    ) async {
      final c = coleta(3, status: 'cancelada', titulo: 'Lote três');
      c['motivoCancelamento'] = 'O vendedor não aceitou em 48 h.';
      await abrir(tester, [c]);

      await tester.tap(find.text('Lote três'));
      await tester.pumpAndSettle();

      expect(find.text('O vendedor não aceitou em 48 h.'), findsNWidgets(3));
      expect(find.text('Compra cancelada'), findsOneWidget);
      expect(botao('Pagar'), findsNothing);

      // O detalhe da compra desfeita leva de volta ao mapa e se fecha.
      await tester.tap(botao('Ver o mapa'));
      await tester.pumpAndSettle();
      expect(abasPedidas, [AbaId.mapa]);
      expect(find.text('Compra cancelada'), findsNothing);
    });

    testWidgets('retomar "escolher data" não reserva a oferta de novo', (
      tester,
    ) async {
      servidor.json('GET coletas/1/disponibilidades', {
        'data': [
          {
            'id': 11,
            'dia': '2026-10-29T00:00:00.000Z',
            'horaInicio': '1970-01-01T09:00:00.000Z',
            'horaFim': '1970-01-01T11:00:00.000Z',
            'tiposLogistica': ['retirada'],
            'reservado': false,
          },
        ],
      });
      await abrir(tester, [coleta(1, status: 'negociando', titulo: 'Lote um')]);

      await tester.tap(botao('Escolher data'));
      await tester.pumpAndSettle();

      expect(find.text('Data e horário'), findsOneWidget);
      expect(find.text('09:00 às 11:00'), findsOneWidget);
      expect(servidor.de('POST compras/1/aceitar'), isEmpty);
      expect(servidor.de('GET coletas/1/disponibilidades'), hasLength(1));
    });
  });

  group('entrega e pagamento', () {
    setUp(() {
      servidor
        ..json('PATCH compras/3/logistica', resumo())
        ..json('GET pagamentos/3', null);
    });

    Future<void> ateOPagamento(WidgetTester tester) async {
      await abrir(tester, [coleta(3, status: 'agendada', titulo: 'Lote três')]);
      await tester.tap(botao('Escolher entrega'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transportadora'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Confirmar e ir para o pagamento'));
      await tester.pumpAndSettle();
    }

    testWidgets('escolher a entrega grava no servidor e abre o pagamento', (
      tester,
    ) async {
      await ateOPagamento(tester);

      expect(servidor.de('PATCH compras/3/logistica').first.corpo, {
        'tipoLogistica': 'terceirizada',
      });
      expect(find.text('Pagamento da compra'), findsOneWidget);
      // A conta é a do servidor, linha por linha.
      expect(find.text('R\$ 2.220,00'), findsWidgets);
      expect(find.text('R\$ 180,00'), findsOneWidget);
      expect(find.text('R\$ 22,20'), findsOneWidget);
      expect(find.text('Total a pagar'), findsOneWidget);
      expect(find.text('R\$ 2.422,20'), findsOneWidget);
      // A tarja nunca some.
      expect(find.text('SIMULADO'), findsOneWidget);
    });

    testWidgets('modalidade que o vendedor não oferece fica desligada', (
      tester,
    ) async {
      await abrir(tester, [coleta(3, status: 'agendada', titulo: 'Lote três')]);
      await tester.tap(botao('Escolher entrega'));
      await tester.pumpAndSettle();

      expect(find.text('O vendedor não oferece esta forma.'), findsOneWidget);
      // Sem escolher nada, não dá para confirmar.
      expect(
        opacidade(tester, find.text('Confirmar e ir para o pagamento')),
        0.4,
      );
    });

    testWidgets('Pix: código, copiar e confirmar levam à custódia', (
      tester,
    ) async {
      servidor
        ..json('POST pagamentos/3', cobranca(3))
        ..json(
          'POST pagamentos/73/confirmar-simulado',
          cobranca(3, situacao: 'em_custodia'),
        );
      await ateOPagamento(tester);

      await tester.tap(botao('Gerar código Pix'));
      await tester.pumpAndSettle();
      expect(servidor.de('POST pagamentos/3').single.corpo, {'meio': 'pix'});
      expect(find.text('Pague com Pix'), findsOneWidget);
      expect(find.textContaining('SIMULACAO-0002'), findsOneWidget);
      expect(find.text('SIMULADO'), findsOneWidget);

      await tester.tap(botao('Confirmar pagamento (simulação)'));
      await tester.pumpAndSettle();
      expect(
        servidor.de('POST pagamentos/73/confirmar-simulado').single.corpo,
        {'resultado': 'aprovado'},
      );
      expect(find.text('Pagamento confirmado'), findsOneWidget);
      expect(find.text('quando você confirmar o recebimento'), findsOneWidget);
      expect(find.text('SIMULADO'), findsOneWidget);

      await tester.tap(botao('Acompanhar a compra'));
      await tester.pumpAndSettle();
      expect(find.text('Pagamento confirmado'), findsNothing);
    });

    testWidgets('Pix recusado deixa tentar outro meio, sem perder a tarja', (
      tester,
    ) async {
      servidor
        ..json('POST pagamentos/3', cobranca(3))
        ..json(
          'POST pagamentos/73/confirmar-simulado',
          cobranca(3, situacao: 'recusado', motivo: 'Saldo insuficiente.'),
        );
      await ateOPagamento(tester);
      await tester.tap(botao('Gerar código Pix'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Simular pagamento recusado'));
      await tester.pumpAndSettle();

      expect(find.text('Pagamento recusado'), findsOneWidget);
      expect(find.text('Saldo insuficiente.'), findsOneWidget);
      expect(find.text('SIMULADO'), findsOneWidget);

      await tester.tap(botao('Tentar outro meio'));
      await tester.pumpAndSettle();
      expect(find.text('Como quer pagar?'), findsOneWidget);
    });

    testWidgets(
      'cartão: só paga com o cenário de teste e sem campo de número',
      (tester) async {
        servidor.json(
          'POST pagamentos/3',
          cobranca(3, situacao: 'em_custodia', meio: 'credito'),
        );
        await ateOPagamento(tester);

        await tester.tap(find.text('Cartão de crédito'));
        await tester.pumpAndSettle();
        // Nenhum campo de texto: a API não aceita nem guarda número de cartão.
        expect(find.byType(TextField), findsNothing);
        expect(find.text('Cartão de teste'), findsOneWidget);
        expect(opacidade(tester, find.text('Pagar R\$ 2.422,20')), 0.4);

        await tocar(tester, find.text('Aprovado'));
        await tocar(tester, find.widgetWithText(JChip, '3x'));
        expect(opacidade(tester, find.text('Pagar R\$ 2.422,20')), 1);

        await tester.tap(botao('Pagar R\$ 2.422,20'));
        await tester.pumpAndSettle();
        expect(servidor.de('POST pagamentos/3').single.corpo, {
          'meio': 'credito',
          'cartaoTeste': 'aprovado',
          'parcelas': 3,
        });
        expect(find.text('Pagamento confirmado'), findsOneWidget);
      },
    );

    testWidgets('já pago: abrir "Pagar" mostra a custódia, não cobra de novo', (
      tester,
    ) async {
      servidor.json('GET pagamentos/3', cobranca(3, situacao: 'em_custodia'));
      await abrir(tester, [
        coleta(
          3,
          status: 'agendada',
          titulo: 'Lote três',
          logistica: 'terceirizada',
        ),
      ]);

      // O card já sabe que está pago: não há botão de pagar.
      expect(botao('Pagar'), findsNothing);
      expect(find.text('Em custódia'), findsOneWidget);
      expect(servidor.de('POST pagamentos/3'), isEmpty);
    });
  });
}
