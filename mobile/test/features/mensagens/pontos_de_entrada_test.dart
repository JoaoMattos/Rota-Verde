import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/mensagens/data/conversa.dart';

import '../../support/compras_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/mensagens_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/transporte_de_mentira.dart';
import '../../support/vendas_de_mentira.dart';

/// De onde se chega à conversa: o detalhe da compra, o do anúncio, a viagem da
/// rota e o "frete aceito". Em todos, a conversa é a da coleta, e só aparece
/// para quem ainda é parte dela.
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

  /// A conversa aberta: o campo de escrever e o clipe estão na tela.
  void esperaConversa() {
    expect(find.byTooltip('Anexar imagem'), findsOneWidget);
    expect(find.byTooltip('Enviar'), findsOneWidget);
  }

  group('Comprar', () {
    Future<void> abrirDetalhe(WidgetTester tester, String status) async {
      servidor
        ..json('GET pagamentos/1', cobranca(1, situacao: 'em_custodia'))
        ..json('GET mensagens/1', aberturaJson([]));
      await abrirMinhasCompras(tester, servidor, [
        coleta(
          1,
          status: status,
          titulo: 'Lote um',
          logistica: status == 'cancelada' ? null : 'terceirizada',
          agendadaPara: '2026-10-29T09:00:00.000Z',
        ),
      ]);
      await tocar(tester, find.text('Lote um'));
    }

    testWidgets('"Conversar com o vendedor" abre a conversa da coleta', (
      tester,
    ) async {
      await abrirDetalhe(tester, 'agendada');
      await tocar(tester, find.text('Conversar com o vendedor'));

      expect(servidor.de('GET mensagens/1'), hasLength(1));
      esperaConversa();
      // Quem compra começa com as frases do comprador.
      expect(
        find.text(PapelNaConversa.comprador.sugestoes.first),
        findsOneWidget,
      );
      await desmontar(tester);
    });

    testWidgets('compra desfeita não oferece a conversa', (tester) async {
      await abrirDetalhe(tester, 'cancelada');
      expect(find.text('Conversar com o vendedor'), findsNothing);
    });
  });

  group('Vender', () {
    Future<void> abrirDetalhe(
      WidgetTester tester, {
      required int? comprador,
      String status = 'agendada',
    }) async {
      servidor
        ..json('GET pagamentos/5', custodiaDa(5))
        ..json('GET mensagens/5', aberturaJson([]));
      await abrirVender(
        tester,
        servidor,
        coletas: [
          anuncio(
            5,
            status: status,
            titulo: 'Papelão OCC',
            comprador: comprador,
            logistica: comprador == null ? null : 'terceirizada',
          ),
        ],
        propostas: [],
      );
      await tocar(tester, find.text('Papelão OCC'));
    }

    testWidgets('"Conversar com o comprador" abre a conversa da coleta', (
      tester,
    ) async {
      await abrirDetalhe(tester, comprador: 9);
      await tocar(tester, find.text('Conversar com o comprador'));

      expect(servidor.de('GET mensagens/5'), hasLength(1));
      esperaConversa();
      expect(
        find.text(PapelNaConversa.gerador.sugestoes.first),
        findsOneWidget,
      );
      await desmontar(tester);
    });

    testWidgets('anúncio sem comprador não tem com quem conversar', (
      tester,
    ) async {
      await abrirDetalhe(tester, comprador: null, status: 'disponivel');
      expect(find.text('Conversar com o comprador'), findsNothing);
    });
  });

  group('Rota', () {
    Map<String, dynamic> aceita(String coletaStatus) => propostaDeFrete(
      1,
      coletaId: 11,
      minha: true,
      status: 'aceita',
      transportadoraId: 30,
      coletaStatus: coletaStatus,
      respondidaEm: '2026-10-25T11:00:00.000Z',
    );

    testWidgets('"Conversar com o vendedor" abre a conversa da coleta', (
      tester,
    ) async {
      servidor
        ..json('GET pagamentos/11', custodiaDa(11))
        ..json('GET coletas/11', coletaDaViagem(11))
        ..json('GET mensagens/11', aberturaJson([]));
      await abrirRota(tester, servidor, propostas: [aceita('agendada')]);
      await tocar(tester, find.text('Aparas de PEAD'));
      await tocar(tester, find.text('Conversar com o vendedor'));

      expect(servidor.de('GET mensagens/11'), hasLength(1));
      esperaConversa();
      expect(
        find.text(PapelNaConversa.transportadora.sugestoes.first),
        findsOneWidget,
      );
      await desmontar(tester);
    });

    testWidgets('frete sem efeito (a coleta voltou ao mapa) não tem conversa', (
      tester,
    ) async {
      servidor.json('GET coletas/11', coletaDaViagem(11, status: 'disponivel'));
      await abrirRota(tester, servidor, propostas: [aceita('disponivel')]);
      await tocar(tester, find.text('Aparas de PEAD'));
      expect(find.text('Conversar com o vendedor'), findsNothing);
    });
  });

  group('Fretes', () {
    testWidgets(
      'depois de aceitar, "Combinar com o vendedor" abre a conversa',
      (tester) async {
        servidor
          ..json('PATCH transporte/5/aceitar-fixo', {'message': 'ok'})
          ..json('GET mensagens/11', aberturaJson([]));
        await abrirFretes(
          tester,
          servidor,
          disponiveis: [propostaDeFrete(5, coletaId: 11)],
          propostas: [],
        );
        await tocar(tester, botao('Ver e aceitar'));
        await tocar(tester, botao('Aceitar frete por R\$ 180,00'));
        servidor.json('GET transporte/disponiveis', {'data': []});
        await tocar(tester, botao('Aceitar frete'));
        expect(find.text('Frete aceito'), findsOneWidget);

        await tocar(tester, botao('Combinar com o vendedor'));

        expect(servidor.de('GET mensagens/11'), hasLength(1));
        esperaConversa();
        await desmontar(tester);
      },
    );
  });

  testWidgets('a conversa volta para onde estava', (tester) async {
    servidor
      ..json('GET pagamentos/1', cobranca(1, situacao: 'em_custodia'))
      ..json('GET mensagens/1', aberturaJson([]));
    await abrirMinhasCompras(tester, servidor, [
      coleta(
        1,
        status: 'agendada',
        titulo: 'Lote um',
        logistica: 'terceirizada',
        agendadaPara: '2026-10-29T09:00:00.000Z',
      ),
    ]);
    await tocar(tester, find.text('Lote um'));
    await tocar(tester, find.text('Conversar com o vendedor'));
    esperaConversa();

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    // De volta ao detalhe da compra, ainda aberto.
    expect(find.text('Conversar com o vendedor'), findsOneWidget);
    expect(find.byTooltip('Anexar imagem'), findsNothing);
  });
}
