import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';

import '../support/capturas.dart';
import '../support/fontes.dart';
import '../support/servidor_de_mentira.dart';
import '../support/vendas_de_mentira.dart';

/// Capturas do módulo Vender: minhas coletas, detalhe, propostas recebidas,
/// decidir proposta, compra a aceitar e iniciar entrega (telas 6.10 a 6.16).
/// Pulado sem `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  Map<String, dynamic> detalhe(
    Map<String, dynamic> base, {
    String? transportadora,
  }) => {
    ...base,
    'comprador': {
      'id': 9,
      'nomeCompleto': 'Coop. Recicla Norte',
      'cidade': 'Sumaré',
      'estado': 'SP',
    },
    'transportadora': transportadora == null
        ? null
        : {'id': 30, 'nomeCompleto': transportadora},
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

  final negociando = anuncio(
    1,
    status: 'negociando',
    titulo: 'Filme stretch PEBD',
    quantidade: 'Aprox. 800 kg',
    preco: 960,
    modelo: 'fixo_negociavel',
    atualizadoEm: '2026-10-25T15:00:00.000Z',
  );
  final aceitar = anuncio(
    4,
    status: 'negociando',
    titulo: 'Aparas de PEAD',
    comprador: 9,
    agendadaPara: '2026-10-29T09:00:00.000Z',
    logistica: 'terceirizada',
    expiraEm: '2099-10-31T12:00:00.000Z',
    atualizadoEm: '2026-10-25T14:00:00.000Z',
  );
  final paga = anuncio(
    5,
    status: 'agendada',
    titulo: 'Papelão OCC',
    comprador: 9,
    logistica: 'terceirizada',
    quantidade: 'Aprox. 2.400 kg',
    preco: 1152,
    atualizadoEm: '2026-10-25T13:00:00.000Z',
  );
  final livre = anuncio(
    6,
    status: 'disponivel',
    titulo: 'Big bag de PP',
    quantidade: 'Aprox. 450 kg',
    preco: 380,
    atualizadoEm: '2026-10-25T12:00:00.000Z',
  );

  Future<ServidorDeMentira> preparar(
    WidgetTester tester, {
    required bool escuro,
  }) async {
    tester.platformDispatcher.platformBrightnessTestValue = escuro
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final servidor = ServidorDeMentira()
      ..json('GET pagamentos/5', custodiaDa(5))
      ..json('GET coletas/1', detalhe(negociando))
      ..json('GET coletas/4', detalhe(aceitar))
      ..json(
        'GET coletas/5',
        detalhe(paga, transportadora: 'TransLog Express'),
      );
    await abrirVender(
      tester,
      servidor,
      coletas: [negociando, aceitar, paga, livre],
      propostas: [
        propostaRecebida(10),
        propostaRecebida(
          11,
          proponente: 'Vale Verde Papéis',
          valor: '880.00',
          justificativa: null,
        ),
        propostaRecebida(12, status: 'recusada', proponente: 'Eco Plast'),
      ],
    );
    return servidor;
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  for (final escuro in [false, true]) {
    final s = escuro ? 'escuro' : 'claro';
    testWidgets('lista e detalhes $s', (tester) async {
      await preparar(tester, escuro: escuro);
      await foto(tester, '6.10-minhas-coletas-$s');

      await tester.tap(find.text('Aparas de PEAD'));
      await foto(tester, '6.15-compra-a-aceitar-$s');
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Papelão OCC'));
      await tester.tap(find.text('Papelão OCC'));
      await foto(tester, '6.16-iniciar-entrega-$s');
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Big bag de PP'));
      await tester.tap(find.text('Big bag de PP'));
      await foto(tester, '6.11-detalhe-disponivel-$s');
    }, skip: pular != null);

    testWidgets('propostas $s', (tester) async {
      await preparar(tester, escuro: escuro);
      await tester.tap(find.textContaining('Propostas'));
      await foto(tester, '6.12-propostas-recebidas-$s');

      await tester.tap(botao('Responder à proposta').first);
      await foto(tester, '6.13-decidir-proposta-$s');

      await tester.tap(botao('Contrapropor'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '90000');
      await foto(tester, '6.14-contrapropor-$s');
    }, skip: pular != null);

    testWidgets('negociação em rodadas $s', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = escuro
          ? Brightness.dark
          : Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final servidor = ServidorDeMentira()
        ..json(
          'GET compras/negociacao/10/rodadas',
          historicoJson([
            rodadaJson(
              10,
              rodada: 1,
              valor: '820.00',
              status: 'contra_proposta',
              papel: 'comprador',
              nome: 'Coop. Recicla Norte',
            ),
            rodadaJson(
              21,
              valor: '900.00',
              papel: 'vendedor',
              nome: 'Plasmar Embalagens',
              justificativa: 'Inclui a prensagem.',
            ),
          ], pendente: rodadaJson(21, papel: 'vendedor')),
        );
      await abrirVender(
        tester,
        servidor,
        coletas: [negociando],
        propostas: [
          propostaRecebida(
            10,
            status: 'contra_proposta',
            contraproposta: rodadaJson(21, valor: '900.00'),
          ),
        ],
      );
      await tester.tap(find.textContaining('Propostas'));
      await foto(tester, '6.12-aguardando-o-comprador-$s');
      await tester.tap(find.text('Coop. Recicla Norte'));
      await foto(tester, '6.13-historico-das-rodadas-$s');
    }, skip: pular != null);
  }
}
