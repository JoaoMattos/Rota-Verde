import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/nav.dart';
import 'package:rota_verde/features/shell/models/modos.dart';

import '../../support/compras_de_mentira.dart';
import '../../support/dispositivos.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';

Map<String, dynamic> transacao() => {
  'valorCompra': '2220.00',
  'comissaoComprador': '22.20',
  'freteCobrado': '180.00',
  'totalComprador': '2422.20',
  'liquidoVendedor': '2197.80',
  'liquidoTransportadora': '178.20',
  'tipoLogistica': 'terceirizada',
};

Map<String, dynamic> documento(
  int id, {
  String tipo = 'nfe',
  String situacao = 'emitido',
  bool temConteudo = true,
  bool pendencias = false,
  String? motivo,
}) => {
  'id': id,
  'coletaId': 1,
  'tipo': tipo,
  'rotulo': tipo == 'nfe' ? 'NF-e' : 'MTR',
  'situacao': situacao,
  'simulado': true,
  'numero': tipo == 'nfe' ? '000214' : null,
  'serie': tipo == 'nfe' ? '1' : null,
  'chaveAcesso': tipo == 'nfe'
      ? '35261012345678000199550010000002141000021427'
      : null,
  'valorTotal': tipo == 'nfe' ? '2220.00' : null,
  'pendencias': pendencias ? ['cMun'] : <String>[],
  'motivoRecusa': motivo,
  'tentativa': 1,
  'temConteudo': temConteudo,
  'emitidoEm': '2026-10-22T16:20:00.000Z',
  'criadoEm': '2026-10-22T16:20:00.000Z',
};

Map<String, dynamic> propostaJson(
  int id, {
  String status = 'recusada',
  int rodada = 1,
  String coletaStatus = 'disponivel',
}) => {
  'id': id,
  'coletaId': 3,
  'valorProposto': '960.00',
  'status': status,
  'rodada': rodada,
  'coleta': {
    'id': 3,
    'status': coletaStatus,
    'modeloPreco': 'fixo_negociavel',
    'precoSugerido': '1050.00',
    'quantidadeEstimada': 'Aprox. 600 kg',
    'materiais': [
      {'categoria': 'plastico', 'descricao': 'Aparas de PEBD'},
    ],
    'gerador': {'nomeCompleto': 'EcoPack Indústria'},
  },
};

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;
  late SeletorDeMentira seletor;
  late CompartilhadorDeMentira compartilhador;
  late AjustesDeMentira ajustes;

  Future<void> abrir(
    WidgetTester tester,
    List<Map<String, dynamic>>? coletas, {
    void Function(AbaId, int)? definirSelo,
  }) => abrirMinhasCompras(
    tester,
    servidor,
    coletas,
    seletor: seletor,
    compartilhador: compartilhador,
    ajustes: ajustes,
    definirSelo: definirSelo,
  );

  setUp(() {
    seletor = SeletorDeMentira(foto: FotoEscolhida(bytes: pngMinimo));
    compartilhador = CompartilhadorDeMentira();
    ajustes = AjustesDeMentira();
    servidor = ServidorDeMentira()
      ..json('GET compras/minhas-propostas', {'data': []})
      ..json('GET pagamentos/provedor', {
        'nome': 'simulado',
        'simulado': true,
        'aviso': 'Nenhum pagamento real é processado.',
        'meios': ['pix'],
        'parcelasMaximas': 1,
        'cartoesTeste': <Object>[],
      });
  });

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  /// A tarja SIMULADO no cabeçalho da folha de cima (o detalhe da compra, por
  /// baixo, tem a sua própria, a do pagamento).
  Finder tarjaDaFolha() => find.descendant(
    of: find.byType(JSheetHeader).last,
    matching: find.text('SIMULADO'),
  );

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

  group('confirmar o recebimento', () {
    setUp(() {
      servidor
        ..json('PATCH compras/1/finalizar-entrega', {
          'message': 'Entrega finalizada',
        })
        ..json('GET compras/1/transacao', transacao());
    });

    Future<void> abrirEmTransito(WidgetTester tester) => abrir(tester, [
      coleta(
        1,
        status: 'em_transito',
        titulo: 'Lote um',
        logistica: 'terceirizada',
      ),
    ]);

    testWidgets(
      'foto, peso e confirmação soltam o pagamento e mostram o fechamento',
      (tester) async {
        await abrirEmTransito(tester);

        await tester.tap(botao('Confirmar recebimento'));
        await tester.pumpAndSettle();
        expect(find.text('Foto do material'), findsOneWidget);
        // Sem foto, não dá para confirmar.
        expect(opacidade(tester, find.text('Confirmar e concluir')), 0.4);

        await tester.tap(botao('Tirar foto'));
        await tester.pumpAndSettle();
        expect(seletor.pedidos, [OrigemDaFoto.camera]);
        expect(find.byType(Image), findsOneWidget);
        expect(opacidade(tester, find.text('Confirmar e concluir')), 1);

        await tester.enterText(find.byType(TextField).first, '1.184');
        await tocar(tester, botao('Confirmar e concluir'));
        // Soltar o dinheiro pede confirmação, e nada vai ao servidor antes dela.
        expect(find.text('Confirmar o recebimento?'), findsOneWidget);
        expect(servidor.de('PATCH compras/1/finalizar-entrega'), isEmpty);

        await tester.tap(botao('Confirmar e concluir').last);
        await tester.pumpAndSettle();

        final corpo =
            servidor.de('PATCH compras/1/finalizar-entrega').single.corpo!
                as Map<String, dynamic>;
        expect(corpo['quantidadeRealKg'], 1184);
        expect((corpo['fotos'] as List).single, startsWith('data:image/'));

        // Compra concluída: o fechamento é o do servidor, linha por linha.
        expect(find.text('Compra concluída'), findsOneWidget);
        expect(find.text('R\$ 2.422,20'), findsOneWidget);
        expect(find.text('R\$ 2.197,80'), findsOneWidget);
        expect(find.text('R\$ 178,20'), findsOneWidget);

        await tester.tap(botao('Ver minhas compras'));
        await tester.pumpAndSettle();
        expect(find.text('Compra concluída'), findsNothing);
        // A lista é recarregada: a compra mudou no servidor.
        expect(servidor.de('GET coletas').length, greaterThanOrEqualTo(2));
      },
    );

    testWidgets('"Voltar" na pergunta não confirma nada', (tester) async {
      await abrirEmTransito(tester);
      await tester.tap(botao('Confirmar recebimento'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Galeria'));
      await tester.pumpAndSettle();
      expect(seletor.pedidos, [OrigemDaFoto.galeria]);

      await tocar(tester, botao('Confirmar e concluir'));
      await tester.tap(botao('Voltar'));
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH compras/1/finalizar-entrega'), isEmpty);
      expect(find.text('Confirmar o recebimento?'), findsNothing);
    });

    testWidgets('permissão da câmera negada leva aos ajustes do aparelho', (
      tester,
    ) async {
      seletor.erro = const FotoIndisponivel(
        'O aplicativo não tem permissão para a câmera. Libere nas '
        'configurações do aparelho.',
        permissaoNegada: true,
      );
      await abrirEmTransito(tester);
      await tester.tap(botao('Confirmar recebimento'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Tirar foto'));
      await tester.pumpAndSettle();

      expect(ajustes.aberturas, 0, reason: 'só abre quando a pessoa pede');
      await tocar(tester, find.text('Abrir os ajustes'));
      expect(ajustes.aberturas, 1);
    });

    testWidgets('câmera ocupada não oferece os ajustes: não adianta', (
      tester,
    ) async {
      seletor.erro = const FotoIndisponivel('Não foi possível abrir a câmera.');
      await abrirEmTransito(tester);
      await tester.tap(botao('Confirmar recebimento'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Tirar foto'));
      await tester.pumpAndSettle();

      expect(find.text('Não foi possível abrir a câmera.'), findsOneWidget);
      expect(find.text('Abrir os ajustes'), findsNothing);
    });

    testWidgets('permissão da câmera negada explica e deixa usar a galeria', (
      tester,
    ) async {
      seletor.erro = const FotoIndisponivel(
        'O aplicativo não tem permissão para a câmera. Libere nas '
        'configurações do aparelho.',
      );
      await abrirEmTransito(tester);
      await tester.tap(botao('Confirmar recebimento'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Tirar foto'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('não tem permissão para a câmera'),
        findsOneWidget,
      );
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('o servidor recusar mostra o motivo e guarda a foto', (
      tester,
    ) async {
      servidor.erro(
        'PATCH compras/1/finalizar-entrega',
        'Confirme o pagamento antes do recebimento.',
      );
      await abrirEmTransito(tester);
      await tester.tap(botao('Confirmar recebimento'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Tirar foto'));
      await tester.pumpAndSettle();
      await tocar(tester, botao('Confirmar e concluir'));
      await tester.tap(botao('Confirmar e concluir').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Confirme o pagamento antes do recebimento.'),
        findsOneWidget,
      );
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Compra concluída'), findsNothing);
    });

    testWidgets(
      'o detalhe da compra em trânsito também confirma o recebimento',
      (tester) async {
        await abrirEmTransito(tester);
        await tester.tap(find.text('Lote um'));
        await tester.pumpAndSettle();

        // O detalhe é a folha de cima: o botão dele vem depois do card.
        await tester.tap(botao('Confirmar recebimento').last);
        await tester.pumpAndSettle();

        expect(find.text('Foto do material'), findsOneWidget);
      },
    );
  });

  group('documentos da compra', () {
    setUp(() {
      servidor
        ..json('GET pagamentos/1', cobranca(1, situacao: 'liberado'))
        ..json('GET documentos/provedor', {
          'provedor': 'simulado',
          'nome': 'Emissor simulado',
          'simulado': true,
          'aviso': 'Nenhum documento tem valor fiscal.',
        })
        ..json('GET documentos/1', [
          documento(
            12,
            tipo: 'mtr',
            situacao: 'falhou',
            temConteudo: false,
            motivo: 'Órgão fora do ar.',
          ),
          documento(11, pendencias: true),
        ])
        ..json('GET documentos/item/11', {
          'id': 11,
          'tipo': 'nfe',
          'contentType': 'application/xml',
          'nomeArquivo': '3526-nfe.xml',
          'simulado': true,
          'aviso': 'Simulada.',
          'conteudo': '<NFe><vNF>2220.00</vNF></NFe>',
        })
        ..rota(
          'GET documentos/item/11/pdf',
          (_) => http.Response.bytes(
            Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
            200,
          ),
        )
        ..json('POST documentos/1/reemitir', {'message': 'Reemitido.'});
    });

    Future<void> abrirDocumentos(WidgetTester tester) async {
      await abrir(tester, [
        coleta(
          1,
          status: 'finalizada',
          titulo: 'Lote um',
          logistica: 'terceirizada',
        ),
      ]);
      await tester.tap(find.text('Lote um'));
      await tester.pumpAndSettle();
      // A compra concluída consulta a cobrança ao abrir o detalhe (a lista só
      // consulta as que estão na etapa de pagamento).
      expect(find.text('Liberado ao vendedor'), findsOneWidget);
      await tocar(tester, find.text('Documentos'));
    }

    testWidgets(
      'mostra o aviso do servidor, cada documento e a tarja SIMULADO',
      (tester) async {
        await abrirDocumentos(tester);

        expect(find.text('Documentos simulados'), findsOneWidget);
        expect(find.text('Nenhum documento tem valor fiscal.'), findsOneWidget);
        expect(find.text('Nota Fiscal Eletrônica (NF-e)'), findsOneWidget);
        expect(find.text('Número 000214 · série 1'), findsOneWidget);
        expect(find.text('Emitido'), findsOneWidget);
        expect(
          find.text('3526 1012 3456 7800 0199 5500 1000 0002 1410 0002 1427'),
          findsOneWidget,
        );
        expect(
          find.textContaining('dados de cadastro incompletos'),
          findsOneWidget,
        );
        expect(
          find.text('Manifesto de Transporte de Resíduos (MTR)'),
          findsOneWidget,
        );
        expect(find.text('Falha na emissão'), findsOneWidget);
        expect(find.text('Órgão fora do ar.'), findsOneWidget);
        expect(tarjaDaFolha(), findsOneWidget);
      },
    );

    testWidgets('Baixar PDF entrega o arquivo à folha de compartilhamento', (
      tester,
    ) async {
      await abrirDocumentos(tester);
      await tester.tap(botao('Baixar PDF'));
      await tester.pumpAndSettle();

      final arq = compartilhador.enviados.single;
      expect(arq.nome, 'nfe-simulada-11.pdf');
      expect(arq.mime, 'application/pdf');
      expect(arq.bytes, [0x25, 0x50, 0x44, 0x46]);
    });

    testWidgets(
      'Ver abre o arquivo com a marca de simulação e compartilha o XML',
      (tester) async {
        await abrirDocumentos(tester);
        await tester.tap(botao('Ver'));
        await tester.pumpAndSettle();

        expect(find.text('NF-e'), findsOneWidget);
        expect(find.textContaining('<vNF>2220.00</vNF>'), findsOneWidget);
        expect(
          find.text('Documento de exemplo, sem valor fiscal.'),
          findsOneWidget,
        );

        await tester.tap(botao('Compartilhar XML'));
        await tester.pumpAndSettle();
        expect(compartilhador.enviados.single.nome, '3526-nfe.xml');
        expect(compartilhador.enviados.single.mime, 'application/xml');
      },
    );

    testWidgets('o que falhou se emite de novo, e a lista é recarregada', (
      tester,
    ) async {
      await abrirDocumentos(tester);
      await tester.tap(botao('Tentar emitir de novo'));
      await tester.pumpAndSettle();

      expect(servidor.de('POST documentos/1/reemitir'), hasLength(1));
      expect(servidor.de('GET documentos/1').length, greaterThanOrEqualTo(2));
    });

    testWidgets('quando o emissor for real, a tarja e a faixa somem sozinhas', (
      tester,
    ) async {
      servidor.json('GET documentos/provedor', {
        'nome': 'SEFAZ',
        'simulado': false,
        'aviso': '',
      });
      await abrirDocumentos(tester);

      expect(tarjaDaFolha(), findsNothing);
      expect(find.text('Documentos simulados'), findsNothing);
    });

    testWidgets('compra ainda sem pagamento não oferece documentos', (
      tester,
    ) async {
      servidor.json('GET pagamentos/2', null);
      await abrir(tester, [
        coleta(
          2,
          status: 'agendada',
          titulo: 'Lote dois',
          logistica: 'retirada',
        ),
      ]);
      await tester.tap(find.text('Lote dois'));
      await tester.pumpAndSettle();

      expect(find.text('Documentos'), findsNothing);
    });
  });

  group('nova rodada de proposta', () {
    setUp(() {
      servidor.json('POST compras/3/proposta', {'id': 99, 'rodada': 3});
    });

    Future<void> abrirPropostas(WidgetTester tester, Object proposta) async {
      servidor.json('GET compras/minhas-propostas', {
        'data': [proposta],
      });
      await abrir(tester, []);
      await tester.tap(find.text('Propostas enviadas'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'recusada: mostra a rodada e deixa enviar outra ligada à anterior',
      (tester) async {
        await abrirPropostas(tester, propostaJson(5, rodada: 2));

        expect(find.text('Rodada'), findsOneWidget);
        expect(find.text('2 de 5'), findsOneWidget);
        expect(
          find.text('O vendedor recusou este valor. Você pode propor outro.'),
          findsOneWidget,
        );

        await tester.tap(botao('Enviar nova proposta'));
        await tester.pumpAndSettle();
        expect(find.text('Nova proposta'), findsOneWidget);

        await tester.enterText(find.byType(TextField).first, '90000');
        await tester.pumpAndSettle();
        await tester.tap(botao('Enviar proposta'));
        await tester.pumpAndSettle();

        expect(servidor.de('POST compras/3/proposta').single.corpo, {
          'valorProposto': 900,
          'negociacaoPaiId': 5,
        });
        // A lista de propostas é recarregada com a nova rodada.
        expect(
          servidor.de('GET compras/minhas-propostas').length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    testWidgets(
      'proposta pendente ou de anúncio já fechado não oferece outra',
      (tester) async {
        servidor.json('GET compras/minhas-propostas', {
          'data': [
            propostaJson(5, status: 'pendente'),
            propostaJson(6, coletaStatus: 'agendada'),
            propostaJson(7, rodada: 5),
          ],
        });
        await abrir(tester, []);
        await tester.tap(find.text('Propostas enviadas · 1'));
        await tester.pumpAndSettle();

        expect(botao('Enviar nova proposta'), findsNothing);
      },
    );

    testWidgets('limite de rodadas do servidor aparece na própria folha', (
      tester,
    ) async {
      servidor.erro(
        'POST compras/3/proposta',
        'Limite de 5 rodadas de negociação atingido',
      );
      await abrirPropostas(tester, propostaJson(5, rodada: 4));
      await tester.tap(botao('Enviar nova proposta'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '90000');
      await tester.pumpAndSettle();
      await tester.tap(botao('Enviar proposta'));
      await tester.pumpAndSettle();

      expect(
        find.text('Limite de 5 rodadas de negociação atingido'),
        findsOneWidget,
      );
    });
  });

  group('selo de pendências da aba', () {
    testWidgets('conta as compras que pedem ação da pessoa', (tester) async {
      servidor
        ..json('GET pagamentos/2', null)
        ..json('GET pagamentos/3', cobranca(3, situacao: 'em_custodia'));
      final selos = <(AbaId, int)>[];
      await abrir(tester, [
        // Escolher data, pagar e confirmar recebimento pedem ação.
        coleta(1, status: 'negociando', titulo: 'Lote um'),
        coleta(
          2,
          status: 'agendada',
          titulo: 'Lote dois',
          logistica: 'retirada',
        ),
        coleta(
          4,
          status: 'em_transito',
          titulo: 'Lote quatro',
          logistica: 'retirada',
        ),
        // Esperar o vendedor e já pago não pedem nada.
        coleta(
          5,
          status: 'negociando',
          titulo: 'Lote cinco',
          agendadaPara: '2026-10-29T09:00:00.000Z',
        ),
        coleta(
          3,
          status: 'agendada',
          titulo: 'Lote três',
          logistica: 'terceirizada',
        ),
      ], definirSelo: (aba, n) => selos.add((aba, n)));

      expect(selos.last, (AbaId.comprar, 3));
    });

    testWidgets('sem nada a fazer, nenhum selo é publicado', (tester) async {
      final selos = <(AbaId, int)>[];
      await abrir(tester, [
        coleta(5, status: 'finalizada', titulo: 'Lote cinco'),
      ], definirSelo: (aba, n) => selos.add((aba, n)));

      expect(selos, isEmpty);
    });
  });
}
