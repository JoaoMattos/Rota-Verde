import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/compras_api.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/features/compra/presentation/recebimento_controller.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';

import '../../support/dispositivos.dart';
import '../../support/ofertas.dart';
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

void main() {
  late ServidorDeMentira servidor;
  late SeletorDeMentira seletor;
  late Oferta compra;

  RecebimentoController criar() {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final c = RecebimentoController(
      oferta: compra,
      compras: ComprasApi(cliente),
      seletor: seletor,
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('PATCH compras/1/finalizar-entrega', {
        'message': 'Entrega finalizada',
      })
      ..json('GET compras/1/transacao', transacao());
    seletor = SeletorDeMentira(foto: FotoEscolhida(bytes: pngMinimo));
    compra = oferta(status: 'em_transito', compradorId: 1);
  });

  group('a foto', () {
    test('sem foto não dá para confirmar, e nada é enviado', () async {
      final c = criar();

      expect(c.podeConfirmar, isFalse);
      expect(await c.confirmar(), isFalse);
      expect(servidor.chamadas, isEmpty);
    });

    test('câmera e galeria devolvem a foto e liberam a confirmação', () async {
      final c = criar();
      await c.escolherFoto(OrigemDaFoto.camera);
      expect(c.foto, isNotNull);
      expect(c.podeConfirmar, isTrue);
      expect(seletor.pedidos, [OrigemDaFoto.camera]);

      await c.escolherFoto(OrigemDaFoto.galeria);
      expect(seletor.pedidos, [OrigemDaFoto.camera, OrigemDaFoto.galeria]);
    });

    test('desistir da escolha (null) mantém a foto que já estava', () async {
      final c = criar();
      await c.escolherFoto(OrigemDaFoto.camera);
      seletor.foto = null;
      await c.escolherFoto(OrigemDaFoto.galeria);

      expect(c.foto, isNotNull);
      expect(c.erro, isNull);
    });

    test(
      'foto acima de 2 MB é recusada aqui, antes de ir ao servidor',
      () async {
        seletor.foto = FotoEscolhida(bytes: Uint8List(2 * 1024 * 1024));
        final c = criar();
        await c.escolherFoto(OrigemDaFoto.galeria);

        expect(c.foto, isNull);
        expect(c.erro, contains('2 MB'));
      },
    );

    test('só a permissão negada pede os ajustes do aparelho', () async {
      seletor.erro = const FotoIndisponivel(
        'Sem permissão para a câmera.',
        permissaoNegada: true,
      );
      final c = criar();
      await c.escolherFoto(OrigemDaFoto.camera);
      expect(c.precisaDosAjustes, isTrue);

      // Outro erro depois (câmera ocupada) não herda o pedido.
      seletor.erro = const FotoIndisponivel('Não foi possível abrir a câmera.');
      await c.escolherFoto(OrigemDaFoto.camera);
      expect(c.erro, 'Não foi possível abrir a câmera.');
      expect(c.precisaDosAjustes, isFalse);

      // Uma foto boa limpa o erro.
      seletor
        ..erro = null
        ..foto = FotoEscolhida(bytes: pngMinimo);
      await c.escolherFoto(OrigemDaFoto.camera);
      expect(c.erro, isNull);
      expect(c.precisaDosAjustes, isFalse);
    });

    test('permissão negada mostra o motivo e não derruba nada', () async {
      seletor.erro = const FotoIndisponivel(
        'O aplicativo não tem permissão para a câmera.',
      );
      final c = criar();
      await c.escolherFoto(OrigemDaFoto.camera);

      expect(c.foto, isNull);
      expect(c.erro, 'O aplicativo não tem permissão para a câmera.');
      expect(c.lendoFoto, isFalse);
    });

    test('remover a foto volta a bloquear a confirmação', () async {
      final c = criar();
      await c.escolherFoto(OrigemDaFoto.camera);
      c.removerFoto();

      expect(c.podeConfirmar, isFalse);
    });
  });

  group('confirmar', () {
    test(
      'envia a foto como data URL, e peso e observações só se preenchidos',
      () async {
        final c = criar();
        await c.escolherFoto(OrigemDaFoto.camera);
        final ok = await c.confirmar(
          pesoTexto: '1.184',
          observacoes: '  Veio um saco rasgado.  ',
        );

        expect(ok, isTrue);
        expect(c.concluida, isTrue);
        final corpo =
            servidor.de('PATCH compras/1/finalizar-entrega').single.corpo!
                as Map<String, dynamic>;
        expect(corpo['quantidadeRealKg'], 1184);
        expect(corpo['observacoes'], 'Veio um saco rasgado.');
        final fotos = corpo['fotos'] as List;
        expect(fotos, hasLength(1));
        expect(fotos.single, startsWith('data:image/jpeg;base64,'));
      },
    );

    test('sem peso nem observações, só a foto vai', () async {
      final c = criar();
      await c.escolherFoto(OrigemDaFoto.camera);
      await c.confirmar();

      final corpo =
          servidor.de('PATCH compras/1/finalizar-entrega').single.corpo!
              as Map<String, dynamic>;
      expect(corpo.keys, ['fotos']);
    });

    test('peso que não é número barra o envio e explica', () async {
      final c = criar();
      await c.escolherFoto(OrigemDaFoto.camera);
      final ok = await c.confirmar(pesoTexto: 'uns mil');

      expect(ok, isFalse);
      expect(c.erro, contains('peso em kg'));
      expect(servidor.chamadas, isEmpty);
    });

    test(
      'depois de concluir, busca o fechamento do servidor sem recalcular',
      () async {
        final c = criar();
        await c.escolherFoto(OrigemDaFoto.camera);
        await c.confirmar();

        final t = c.transacao!;
        expect(t.valorCompraCentavos, 222000);
        expect(t.freteCobradoCentavos, 18000);
        expect(t.totalCompradorCentavos, 242220);
        expect(t.liquidoVendedorCentavos, 219780);
        expect(t.liquidoTransportadoraCentavos, 17820);
        expect(t.tipoLogistica, Modalidade.terceirizada);
      },
    );

    test('se o fechamento não vem, a compra continua concluída', () async {
      servidor.erro('GET compras/1/transacao', 'Em breve.', status: 404);
      final c = criar();
      await c.escolherFoto(OrigemDaFoto.camera);
      final ok = await c.confirmar();

      expect(ok, isTrue);
      expect(c.concluida, isTrue);
      expect(c.transacao, isNull);
    });

    test(
      'recusa do servidor (sem pagamento em custódia) mostra a mensagem',
      () async {
        servidor.erro(
          'PATCH compras/1/finalizar-entrega',
          'Confirme o pagamento antes do recebimento.',
        );
        final c = criar();
        await c.escolherFoto(OrigemDaFoto.camera);
        final ok = await c.confirmar();

        expect(ok, isFalse);
        expect(c.concluida, isFalse);
        expect(c.erro, 'Confirme o pagamento antes do recebimento.');
        expect(c.enviando, isFalse);
        // A foto fica: dá para tentar de novo sem tirar outra.
        expect(c.foto, isNotNull);
      },
    );
  });
}
