import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/ui/buttons.dart';

import '../support/capturas.dart';
import '../support/compras_de_mentira.dart';
import '../support/dispositivos.dart';
import '../support/fontes.dart';
import '../support/servidor_de_mentira.dart';

/// Capturas do recebimento com foto, da compra concluída, dos documentos e da
/// nova rodada de proposta (telas 4.18, 4.19, 5.3, 5.4 e 5.5). Pulado sem
/// `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  Map<String, dynamic> documento(
    int id, {
    String tipo = 'nfe',
    String situacao = 'emitido',
    bool temConteudo = true,
    String? motivo,
  }) => {
    'id': id,
    'coletaId': 1,
    'tipo': tipo,
    'situacao': situacao,
    'simulado': true,
    'numero': tipo == 'nfe' ? '000214' : null,
    'serie': tipo == 'nfe' ? '1' : null,
    'chaveAcesso': tipo == 'nfe'
        ? '35261012345678000199550010000002141000021427'
        : null,
    'codigoBarras': tipo == 'mtr' ? '2610000214100002142700021427' : null,
    'valorTotal': tipo == 'nfe' ? '2220.00' : null,
    'pendencias': tipo == 'nfe' ? ['cMun'] : <String>[],
    'motivoRecusa': motivo,
    'tentativa': 1,
    'temConteudo': temConteudo,
    'emitidoEm': '2026-10-22T16:20:00.000Z',
    'criadoEm': '2026-10-22T16:20:00.000Z',
  };

  Future<ServidorDeMentira> preparar(
    WidgetTester tester, {
    required bool escuro,
    required List<Map<String, dynamic>> coletas,
    Object? propostas,
  }) async {
    tester.platformDispatcher.platformBrightnessTestValue = escuro
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final servidor = ServidorDeMentira()
      ..json('GET compras/minhas-propostas', {'data': propostas ?? []})
      ..json('PATCH compras/1/finalizar-entrega', {'message': 'ok'})
      ..json('GET compras/1/transacao', {
        'valorCompra': '2220.00',
        'comissaoComprador': '22.20',
        'freteCobrado': '180.00',
        'totalComprador': '2422.20',
        'liquidoVendedor': '2197.80',
        'liquidoTransportadora': '178.20',
        'tipoLogistica': 'terceirizada',
      })
      ..json('GET pagamentos/1', cobranca(1, situacao: 'liberado'))
      ..json('GET documentos/provedor', {
        'nome': 'Emissor simulado',
        'simulado': true,
        'aviso':
            'Nenhum destes documentos é NF-e autorizada nem MTR registrado: '
            'servem para testar o fluxo.',
      })
      ..json('GET documentos/1', [
        documento(11),
        documento(
          12,
          tipo: 'mtr',
          situacao: 'falhou',
          temConteudo: false,
          motivo: 'O órgão não respondeu. Tente de novo em instantes.',
        ),
      ])
      ..json('GET documentos/item/11', {
        'id': 11,
        'tipo': 'nfe',
        'contentType': 'application/xml',
        'nomeArquivo': '3526-nfe.xml',
        'simulado': true,
        'aviso': 'Documento simulado, sem valor fiscal.',
        'conteudo':
            '<?xml version="1.0" encoding="UTF-8"?>\n<NFe>\n  <infNFe Id="NFe35261012345678000199550010000002141000021427">\n'
            '    <emit><xNome>Plasmar Embalagens Ltda.</xNome></emit>\n'
            '    <det nItem="1"><prod><xProd>Aparas de PEAD</xProd><vProd>2220.00</vProd></prod></det>\n'
            '    <total><ICMSTot><vNF>2220.00</vNF></ICMSTot></total>\n  </infNFe>\n</NFe>',
      })
      ..rota(
        'GET documentos/item/11/pdf',
        (_) => http.Response.bytes(Uint8List.fromList([1]), 200),
      );
    await abrirMinhasCompras(
      tester,
      servidor,
      coletas,
      seletor: SeletorDeMentira(foto: FotoEscolhida(bytes: pngMinimo)),
      compartilhador: CompartilhadorDeMentira(),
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
    testWidgets('recebimento e compra concluída $s', (tester) async {
      await preparar(
        tester,
        escuro: escuro,
        coletas: [
          coleta(
            1,
            status: 'em_transito',
            titulo: 'Aparas de PEAD',
            logistica: 'terceirizada',
          ),
        ],
      );
      await tester.tap(botao('Confirmar recebimento'));
      await foto(tester, '4.18-recebimento-sem-foto-$s');
      await tester.tap(botao('Tirar foto'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '1.184');
      await foto(tester, '4.18-recebimento-com-foto-$s');
      await tester.ensureVisible(botao('Confirmar e concluir'));
      await tester.tap(botao('Confirmar e concluir'));
      await foto(tester, '4.18-confirmar-pergunta-$s');
      await tester.tap(botao('Confirmar e concluir').last);
      await foto(tester, '4.19-compra-concluida-$s');
    }, skip: pular != null);

    testWidgets('documentos $s', (tester) async {
      await preparar(
        tester,
        escuro: escuro,
        coletas: [
          coleta(
            1,
            status: 'finalizada',
            titulo: 'Aparas de PEAD',
            logistica: 'terceirizada',
          ),
        ],
      );
      await tester.tap(find.text('Aparas de PEAD'));
      await foto(tester, '5.2-detalhe-concluida-$s');
      await tester.ensureVisible(find.text('Documentos'));
      await tester.tap(find.text('Documentos'));
      await foto(tester, '5.4-documentos-$s');
      await tester.tap(botao('Ver'));
      await foto(tester, '5.5-visualizador-$s');
    }, skip: pular != null);
  }

  testWidgets('proposta recusada com nova rodada', (tester) async {
    await preparar(
      tester,
      escuro: false,
      coletas: [],
      propostas: [
        {
          'id': 5,
          'coletaId': 3,
          'valorProposto': '960.00',
          'status': 'recusada',
          'rodada': 2,
          'coleta': {
            'id': 3,
            'status': 'disponivel',
            'modeloPreco': 'fixo_negociavel',
            'precoSugerido': '1050.00',
            'quantidadeEstimada': 'Aprox. 600 kg',
            'materiais': [
              {'categoria': 'plastico', 'descricao': 'Aparas de PEBD'},
            ],
            'gerador': {'nomeCompleto': 'EcoPack Indústria'},
          },
        },
      ],
    );
    await tester.tap(find.text('Propostas enviadas'));
    await foto(tester, '5.3-proposta-recusada-nova-rodada');
    await tester.tap(botao('Enviar nova proposta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '90000');
    await foto(tester, '4.3-nova-proposta');
  }, skip: pular != null);
}
