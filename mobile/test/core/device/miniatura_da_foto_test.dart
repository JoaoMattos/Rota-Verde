import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rota_verde/core/device/miniatura_da_foto.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';

import '../../support/dispositivos.dart';

/// Uma "foto" de verdade: degradê com ruído, para o JPEG não ficar
/// artificialmente pequeno.
Uint8List fotoDeCamera(int largura, int altura, {int semente = 7}) {
  final sorte = math.Random(semente);
  final imagem = img.Image(width: largura, height: altura);
  for (final p in imagem) {
    p
      ..r = (p.x * 255 ~/ largura + sorte.nextInt(60)).clamp(0, 255)
      ..g = (p.y * 255 ~/ altura + sorte.nextInt(60)).clamp(0, 255)
      ..b = sorte.nextInt(256);
  }
  return img.encodeJpg(imagem, quality: 85);
}

void main() {
  group('gerarMiniaturaJpeg', () {
    test(
      'foto de 1280 px vira JPEG de 320 px no lado maior, dentro do limite',
      () {
        final original = fotoDeCamera(1280, 960);
        final miniatura = gerarMiniaturaJpeg(original)!;

        final lida = img.decodeJpg(miniatura)!;
        expect(lida.width, ladoDaMiniatura);
        expect(lida.height, 240);
        expect(miniatura.length, lessThanOrEqualTo(limiteDaMiniaturaBytes));
        expect(miniatura.length, lessThan(original.length));
      },
    );

    test('foto em pé fica com 320 px de altura', () {
      final lida = img.decodeJpg(gerarMiniaturaJpeg(fotoDeCamera(600, 1200))!)!;
      expect(lida.height, ladoDaMiniatura);
      expect(lida.width, 160);
    });

    test('foto já pequena não é ampliada', () {
      final lida = img.decodeJpg(gerarMiniaturaJpeg(fotoDeCamera(100, 50))!)!;
      expect([lida.width, lida.height], [100, 50]);
    });

    test('a parte transparente de um PNG fica branca, não preta', () {
      final transparente = img.Image(width: 40, height: 40, numChannels: 4);
      img.fill(transparente, color: img.ColorRgba8(0, 0, 0, 0));
      final miniatura = gerarMiniaturaJpeg(img.encodePng(transparente))!;

      final pixel = img.decodeJpg(miniatura)!.getPixel(20, 20);
      expect(pixel.r, greaterThan(240));
      expect(pixel.g, greaterThan(240));
      expect(pixel.b, greaterThan(240));
    });

    test('a foto deitada pela orientação do EXIF sai de pé', () {
      final deitada = img.Image(width: 400, height: 200);
      deitada.exif.imageIfd.orientation = 6;
      final lida = img.decodeJpg(gerarMiniaturaJpeg(img.encodeJpg(deitada))!)!;
      expect(lida.width, lessThan(lida.height));
    });

    test('o que não é imagem não vira miniatura', () {
      expect(gerarMiniaturaJpeg(Uint8List.fromList([1, 2, 3, 4])), isNull);
    });
  });

  group('GeradorDeMiniaturaNoAparelho', () {
    const gerador = GeradorDeMiniaturaNoAparelho();

    test('devolve a miniatura como data URL JPEG', () async {
      final miniatura = await gerador.miniaturaDe(
        FotoEscolhida(bytes: pngMinimo, mime: 'image/png'),
      );
      expect(miniatura, startsWith('data:image/jpeg;base64,'));
      final bytes = base64Decode(miniatura!.split(',').last);
      expect(img.decodeJpg(bytes), isNotNull);
    });

    test('foto grande vai a um isolate e volta do mesmo jeito', () async {
      final original = fotoDeCamera(1280, 960);
      expect(original.length, greaterThan(64 * 1024));

      final miniatura = await gerador.miniaturaDe(
        FotoEscolhida(bytes: original),
      );

      final bytes = base64Decode(miniatura!.split(',').last);
      expect(img.decodeJpg(bytes)!.width, ladoDaMiniatura);
    });

    test('imagem ilegível dá nulo, sem erro', () async {
      expect(
        await gerador.miniaturaDe(FotoEscolhida(bytes: Uint8List(10))),
        isNull,
      );
    });
  });
}
