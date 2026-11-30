import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_screen.dart';

import '../support/app_harness.dart';
import '../support/capturas.dart';
import '../support/fontes.dart';
import '../support/ofertas.dart';
import '../support/servidor_de_mentira.dart';

/// Capturas de Minhas compras e das etapas depois do aceite (telas 4.8, 4.9,
/// 4.11 a 4.15, 5.1 a 5.3, 5.6 e 5.7). Pulado sem `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  const usuario = User(
    id: 1,
    nomeCompleto: 'Ana Souza',
    email: 'ana@example.test',
    roles: [UserRole.comprador],
  );

  Map<String, dynamic> coleta(
    int id, {
    required String status,
    required String titulo,
    String vendedor = 'Plasmar Embalagens',
    String? logistica,
    String? agendadaPara,
    String? motivo,
  }) => ofertaJson(
    id: id,
    titulo: titulo,
    geradorNome: vendedor,
    status: status,
    preco: 2220,
    frete: 180,
    compradorId: 1,
    tipoLogistica: logistica,
    agendadaPara: agendadaPara,
    motivoCancelamento: motivo,
    atualizadoEm: '2026-10-25T${10 + id}:00:00.000Z',
  );

  Map<String, dynamic> cobranca(
    String situacao, {
    String meio = 'pix',
    String? motivo,
  }) => {
    'id': 73,
    'coletaId': 3,
    'situacao': situacao,
    'meio': meio,
    'simulado': true,
    'valorMaterial': '2220.00',
    'valorFrete': '180.00',
    'comissaoComprador': '22.20',
    'valorTotal': '2422.20',
    if (meio == 'pix')
      'pixCopiaECola':
          'SIMULACAO-00020126580014br.gov.bcb.pix0136a1f2-4c9e-4d77-8d1b-'
          '77e0c5b9d2a15204000053039865406242220',
    if (meio != 'pix') 'cartaoBandeira': 'Visa',
    if (meio != 'pix') 'cartaoFinal': '4242',
    if (meio == 'credito') 'cartaoParcelas': 3,
    if (motivo != null) 'motivoRecusa': motivo,
  };

  Future<ServidorDeMentira> abrir(
    WidgetTester tester, {
    required bool escuro,
    List<Map<String, dynamic>>? coletas,
    Object? propostas,
  }) async {
    usarTelaDeCelular(tester);
    tester.platformDispatcher.platformBrightnessTestValue = escuro
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final servidor = ServidorDeMentira()
      ..json('GET coletas', {
        'data':
            coletas ??
            [
              coleta(
                1,
                status: 'em_transito',
                titulo: 'Filme stretch PEBD',
                logistica: 'terceirizada',
              ),
              coleta(
                3,
                status: 'agendada',
                titulo: 'Aparas de PEAD',
                logistica: 'terceirizada',
              ),
              coleta(
                4,
                status: 'agendada',
                titulo: 'Papelão OCC',
                vendedor: 'Vale Verde Papéis',
                logistica: 'terceirizada',
              ),
              coleta(
                5,
                status: 'negociando',
                titulo: 'Sucata de alumínio',
                vendedor: 'Metalúrgica Sul',
                agendadaPara: '2026-10-29T09:00:00.000Z',
              ),
              coleta(6, status: 'negociando', titulo: 'Vidro incolor'),
            ],
      })
      ..json('GET compras/minhas-propostas', {'data': propostas ?? []})
      ..json('GET pagamentos/3', cobranca('em_custodia'))
      ..json('GET pagamentos/4', null)
      ..json('PATCH compras/4/logistica', {
        'resumoFinanceiro': {
          'valorMaterial': '2220.00',
          'freteCobrado': '180.00',
          'comissaoComprador': '22.20',
          'totalComprador': '2422.20',
        },
      })
      ..json('GET pagamentos/provedor', {
        'nome': 'simulado',
        'simulado': true,
        'aviso':
            'Nenhum pagamento real é processado e nenhum dinheiro é '
            'movimentado.',
        'meios': ['pix', 'credito', 'debito'],
        'parcelasMaximas': 3,
        'cartoesTeste': [
          {
            'id': 'aprovado',
            'rotulo': 'Aprovado',
            'descricao': 'A cobrança passa',
          },
          {
            'id': 'recusado_saldo',
            'rotulo': 'Recusado por saldo',
            'descricao': 'O provedor recusa a cobrança',
          },
          {
            'id': 'sem_resposta',
            'rotulo': 'Sem resposta',
            'descricao': 'O provedor não responde',
          },
        ],
      })
      ..json('POST pagamentos/4', cobranca('aguardando'))
      ..json(
        'POST pagamentos/73/confirmar-simulado',
        cobranca('recusado', motivo: 'Saldo insuficiente.'),
      );
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    await tester.pumpWidget(
      h.appCom(
        // O shell dá o Scaffold à aba; sem ele o texto ganha sublinhado.
        const Scaffold(
          body: MinhasComprasScreen(usuario: usuario, atualizarACada: null),
        ),
        servicos: AppServices(client: cliente, auth: h.auth, theme: h.theme),
      ),
    );
    await tester.pumpAndSettle();
    return servidor;
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  for (final escuro in [false, true]) {
    final s = escuro ? 'escuro' : 'claro';
    testWidgets('lista e detalhes $s', (tester) async {
      await abrir(tester, escuro: escuro);
      await foto(tester, '5.1-minhas-compras-$s');

      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();
      await foto(tester, '5.2-detalhe-em-custodia-$s');
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sucata de alumínio'));
      await tester.pumpAndSettle();
      await foto(tester, '4.9-aguardando-vendedor-$s');
    }, skip: pular != null);

    testWidgets('pagamento $s', (tester) async {
      await abrir(tester, escuro: escuro);
      await tester.tap(botao('Pagar'));
      await tester.pumpAndSettle();
      await foto(tester, '4.11-pagamento-meio-$s');

      await tocar(tester, find.text('Cartão de crédito'));
      await tocar(tester, find.text('Aprovado'));
      await tocar(tester, find.widgetWithText(JChip, '3x'));
      await foto(tester, '4.13-pagamento-cartao-$s');

      await tocar(tester, find.text('Pix'));
      await tester.tap(botao('Gerar código Pix'));
      await tester.pumpAndSettle();
      await foto(tester, '4.12-pagamento-pix-$s');

      await tester.tap(botao('Simular pagamento recusado'));
      await tester.pumpAndSettle();
      await foto(tester, '4.15-pagamento-recusado-$s');
    }, skip: pular != null);
  }

  testWidgets('entrega, propostas, vazio e cancelada', (tester) async {
    final servidor = await abrir(
      tester,
      escuro: false,
      coletas: [
        coleta(
          4,
          status: 'agendada',
          titulo: 'Papelão OCC',
          vendedor: 'Vale Verde Papéis',
        ),
        coleta(
          8,
          status: 'cancelada',
          titulo: 'Vidro incolor',
          motivo: 'O vendedor não aceitou dentro de 48 h.',
        ),
      ],
      propostas: [
        {
          'id': 5,
          'coletaId': 3,
          'valorProposto': '960.00',
          'status': 'contra_proposta',
          'rodada': 1,
          // A contraproposta do vendedor, ainda esperando a resposta (RF29).
          'contraproposta': {
            'id': 21,
            'rodada': 2,
            'valorProposto': '1010.00',
            'justificativa': 'O lote já vai prensado.',
            'status': 'pendente',
            'expiraEm': '2099-01-01T15:00:00.000Z',
          },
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
        {
          'id': 6,
          'coletaId': 9,
          'valorProposto': '820.00',
          'status': 'pendente',
          'rodada': 1,
          'coleta': {
            'id': 9,
            'precoSugerido': '900.00',
            'quantidadeEstimada': 'Aprox. 800 kg',
            'materiais': [
              {'categoria': 'plastico', 'descricao': 'Filme stretch PEBD'},
            ],
            'gerador': {'nomeCompleto': 'Plasmar Embalagens'},
          },
        },
        {
          'id': 7,
          'coletaId': 10,
          'valorProposto': '1152.00',
          'status': 'aceita',
          'rodada': 1,
          'coleta': {
            'id': 10,
            'precoSugerido': '1200.00',
            'quantidadeEstimada': 'Aprox. 2.400 kg',
            'materiais': [
              {'categoria': 'papelao', 'descricao': 'Papelão OCC'},
            ],
            'gerador': {'nomeCompleto': 'Vale Verde Papéis'},
          },
        },
      ],
    );
    await tester.tap(botao('Escolher entrega'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transportadora'));
    await foto(tester, '4.8-como-o-material-chega');
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Vidro incolor'));
    await tester.pumpAndSettle();
    await foto(tester, '5.7-compra-cancelada');
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Propostas enviadas · 2'));
    await tester.pumpAndSettle();
    await foto(tester, '5.3-propostas-enviadas');

    servidor.json('GET compras/negociacao/21/rodadas', {
      'negociacaoId': 21,
      'coletaId': 3,
      'maxRodadas': 5,
      'rodadas': [
        {
          'id': 5,
          'rodada': 1,
          'papel': 'comprador',
          'valorProposto': '960.00',
          'status': 'contra_proposta',
        },
        {
          'id': 21,
          'rodada': 2,
          'papel': 'vendedor',
          'proponente': {'id': 2, 'nomeCompleto': 'EcoPack Indústria'},
          'valorProposto': '1010.00',
          'justificativa': 'O lote já vai prensado.',
          'status': 'pendente',
        },
      ],
      'pendente': {'id': 21, 'rodada': 2, 'valorProposto': '1010.00'},
      'podeResponder': true,
      'podeContrapropor': true,
    });
    await tester.tap(botao('Responder ao vendedor'));
    await tester.pumpAndSettle();
    await foto(tester, '5.4-contraproposta-do-vendedor');
  }, skip: pular != null);

  testWidgets('nenhuma compra', (tester) async {
    await abrir(tester, escuro: false, coletas: []);
    await foto(tester, '5.6-nenhuma-compra');
  }, skip: pular != null);
}
