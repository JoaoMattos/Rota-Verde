import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/endpoints/documentos_api.dart';
import 'package:rota_verde/features/compra/data/documento.dart';
import 'package:rota_verde/features/compra/presentation/documentos_controller.dart';
import 'package:rota_verde/features/compra/presentation/documentos_sheet.dart'
    show emBlocos;
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;

import '../../support/dispositivos.dart';
import '../../support/servidor_de_mentira.dart';

Map<String, dynamic> doc(
  int id, {
  String tipo = 'nfe',
  String situacao = 'emitido',
  bool temConteudo = true,
  List<String> pendencias = const [],
  String? motivo,
}) => {
  'id': id,
  'coletaId': 1,
  'tipo': tipo,
  'rotulo': tipo == 'nfe' ? 'NF-e' : 'MTR',
  'situacao': situacao,
  'simulado': true,
  'aviso': 'Documento simulado.',
  'numero': '000214',
  'serie': '1',
  'chaveAcesso': '35261012345678000199550010000002141000021427',
  'codigoBarras': null,
  'valorTotal': '2220.00',
  'pendencias': pendencias,
  'motivoRecusa': motivo,
  'tentativa': 1,
  'temConteudo': temConteudo,
  'emitidoEm': '2026-10-22T16:20:00.000Z',
  'criadoEm': '2026-10-22T16:20:00.000Z',
};

void main() {
  late ServidorDeMentira servidor;
  late CompartilhadorDeMentira compartilhador;

  DocumentosController criar() {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final c = DocumentosController(
      coletaId: 1,
      api: DocumentosApi(cliente),
      compartilhador: compartilhador,
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    compartilhador = CompartilhadorDeMentira();
    servidor = ServidorDeMentira()
      ..json('GET documentos/provedor', {
        'provedor': 'simulado',
        'nome': 'Emissor simulado',
        'simulado': true,
        'aviso': 'Nenhum documento tem valor fiscal.',
      })
      ..json('GET documentos/1', [
        doc(
          12,
          tipo: 'mtr',
          situacao: 'falhou',
          temConteudo: false,
          motivo: 'Órgão fora do ar.',
        ),
        doc(11, pendencias: ['cMun']),
      ]);
  });

  group('lista', () {
    test('lê situação, valor e chave; pendências viram só um aviso', () async {
      final c = criar();
      await c.carregar();

      expect(c.estado, EstadoDaLista.pronto);
      final nfe = c.documentos.firstWhere((d) => d.tipo == TipoDeDocumento.nfe);
      expect(nfe.situacao, SituacaoDoDocumento.emitido);
      expect(nfe.valorTotalCentavos, 222000);
      expect(nfe.numero, '000214');
      expect(nfe.temPendencias, isTrue);
      expect(nfe.temConteudo, isTrue);
      expect(c.temReemitivel, isTrue);
    });

    test('o aviso de simulação é o do servidor', () async {
      final c = criar();
      await c.carregar();

      expect(c.provedor!.aviso, 'Nenhum documento tem valor fiscal.');
      expect(c.simulado, isTrue);
    });

    test('sem resposta do provedor, a tarja de simulação continua', () async {
      // A primeira chamada é o ping que acorda o servidor; só a segunda é a
      // consulta do provedor, e é ela que falha.
      var chamadas = 0;
      servidor.rota(
        'GET documentos/provedor',
        (_) => chamadas++ == 0
            ? http.Response('{}', 200)
            : http.Response('{"message":"Fora do ar."}', 404),
      );
      final c = criar();
      await c.carregar();

      expect(c.provedor, isNull);
      expect(c.simulado, isTrue);
      expect(c.estado, EstadoDaLista.pronto);
    });

    test('quando o emissor for real, a tarja some sozinha', () async {
      servidor.json('GET documentos/provedor', {
        'nome': 'SEFAZ',
        'simulado': false,
        'aviso': '',
      });
      final c = criar();
      await c.carregar();

      expect(c.simulado, isFalse);
    });

    test('erro ao listar mostra a mensagem', () async {
      servidor.erro(
        'GET documentos/1',
        'Você não participa desta compra.',
        status: 403,
      );
      final c = criar();
      await c.carregar();

      expect(c.estado, EstadoDaLista.erro);
      expect(c.erro, 'Você não participa desta compra.');
    });
  });

  group('reemitir', () {
    test('manda emitir de novo e recarrega a lista', () async {
      servidor.json('POST documentos/1/reemitir', {'message': 'Reemitido.'});
      final c = criar();
      await c.carregar();
      await c.reemitir();

      expect(servidor.de('POST documentos/1/reemitir'), hasLength(1));
      expect(servidor.de('GET documentos/1'), hasLength(2));
      expect(c.reemitindo, isFalse);
      expect(c.erroDeAcao, isNull);
    });

    test('recusa do servidor aparece sem trocar a lista por erro', () async {
      servidor.erro(
        'POST documentos/1/reemitir',
        'Esta compra não tem pagamento confirmado.',
      );
      final c = criar();
      await c.carregar();
      await c.reemitir();

      expect(c.erroDeAcao, 'Esta compra não tem pagamento confirmado.');
      expect(c.estado, EstadoDaLista.pronto);
      expect(c.reemitindo, isFalse);
    });
  });

  group('compartilhar', () {
    test(
      'PDF: baixa os bytes e entrega à folha com nome de simulado',
      () async {
        servidor.rota(
          'GET documentos/item/11/pdf',
          (_) => http.Response.bytes(
            Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
            200,
            headers: const {'content-type': 'application/pdf'},
          ),
        );
        final c = criar();
        await c.carregar();
        final nfe = c.documentos.firstWhere((d) => d.id == 11);
        await c.compartilharPdf(nfe);

        final arq = compartilhador.enviados.single;
        expect(arq.nome, 'nfe-simulada-11.pdf');
        expect(arq.mime, 'application/pdf');
        expect(arq.bytes, [0x25, 0x50, 0x44, 0x46]);
        expect(arq.texto, contains('sem valor fiscal'));
        expect(c.compartilhando, isNull);
      },
    );

    test(
      'arquivo: o XML vem do servidor com o nome e o tipo que ele deu',
      () async {
        servidor.json('GET documentos/item/11', {
          'id': 11,
          'tipo': 'nfe',
          'contentType': 'application/xml',
          'nomeArquivo': '3526-nfe.xml',
          'simulado': true,
          'aviso': 'Simulada.',
          'conteudo': '<NFe><vNF>2220.00</vNF></NFe>',
        });
        final c = criar();
        await c.carregar();
        await c.compartilharArquivo(c.documentos.firstWhere((d) => d.id == 11));

        final arq = compartilhador.enviados.single;
        expect(arq.nome, '3526-nfe.xml');
        expect(arq.mime, 'application/xml');
        expect(utf8.decode(arq.bytes), '<NFe><vNF>2220.00</vNF></NFe>');
      },
    );

    test('falha ao baixar vira mensagem, e nada é compartilhado', () async {
      servidor.erro(
        'GET documentos/item/11/pdf',
        'Documento não encontrado.',
        status: 404,
      );
      final c = criar();
      await c.carregar();
      await c.compartilharPdf(c.documentos.firstWhere((d) => d.id == 11));

      expect(c.erroDeAcao, 'Documento não encontrado.');
      expect(compartilhador.enviados, isEmpty);
      expect(c.compartilhando, isNull);
    });
  });

  test('a chave de acesso se lê em blocos de quatro', () {
    expect(
      emBlocos('35261012345678000199550010000002141000021427'),
      '3526 1012 3456 7800 0199 5500 1000 0002 1410 0002 1427',
    );
    expect(emBlocos(''), '');
    expect(emBlocos('12 34 5'), '1234 5');
  });
}
