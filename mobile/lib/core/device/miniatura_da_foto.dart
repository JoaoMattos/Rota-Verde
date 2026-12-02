import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'seletor_de_foto.dart';

/// Faz a MINIATURA de uma foto do anúncio: o que a lista do mapa mostra.
///
/// Desde 02/12/2026 a lista do servidor não traz mais a foto inteira — com 50
/// pessoas ao mesmo tempo, a foto de centenas de KB em cada card levava a lista
/// a 8 s. O app manda, junto de cada foto, uma miniatura de uns 30 KB (lado
/// maior de 320 px, JPEG); a foto inteira só é baixada quando alguém abre a
/// oferta. A web faz o mesmo com o canvas do navegador.
///
/// Os testes entregam uma de mentira; no aparelho vale
/// [GeradorDeMiniaturaNoAparelho].
abstract class GeradorDeMiniatura {
  /// A miniatura como *data URL* JPEG, ou `null` se não deu para fazê-la — a
  /// foto é publicada do mesmo jeito, e o card mostra o ícone do material.
  Future<String?> miniaturaDe(FotoEscolhida foto);
}

/// A miniatura feita no próprio aparelho, com o pacote `image` — que o app já
/// carregava (é dele que o `pdf` lê as imagens), então nada novo entra no
/// aplicativo.
class GeradorDeMiniaturaNoAparelho implements GeradorDeMiniatura {
  const GeradorDeMiniaturaNoAparelho();

  /// Até este tamanho a conta é feita ali mesmo; acima, num isolate, para a
  /// tela não engasgar decodificando uma foto de 1280 px em Dart puro.
  static const _semIsolateAte = 64 * 1024;

  @override
  Future<String?> miniaturaDe(FotoEscolhida foto) async {
    try {
      final jpeg = foto.bytes.length <= _semIsolateAte
          ? gerarMiniaturaJpeg(foto.bytes)
          : await compute(gerarMiniaturaJpeg, foto.bytes);
      return jpeg == null
          ? null
          : 'data:image/jpeg;base64,${base64Encode(jpeg)}';
    } on Object {
      return null;
    }
  }
}

/// Lado maior da miniatura, em pixels.
const ladoDaMiniatura = 320;

/// O tamanho que a miniatura mira (a lista leva uma por card).
const alvoDaMiniaturaBytes = 30 * 1024;

/// Acima disto o servidor recusa a miniatura (60 KB).
const limiteDaMiniaturaBytes = 60 * 1024;

/// As qualidades tentadas, da melhor para a menor, até caber no alvo.
const _qualidades = [60, 45, 30];

/// A miniatura JPEG de [original] (JPEG, PNG ou WebP), ou `null` se a imagem
/// não pôde ser lida ou nem a menor qualidade cabe no limite do servidor.
///
/// Função solta, e não método, para poder ir a um isolate com `compute`.
Uint8List? gerarMiniaturaJpeg(Uint8List original) {
  final lida = img.decodeImage(original);
  if (lida == null) return null;

  // A foto da câmera pode vir deitada com a orientação só anotada no EXIF:
  // a miniatura sai já de pé, como a foto aparece na tela.
  var imagem = img.bakeOrientation(lida);

  final maior = math.max(imagem.width, imagem.height);
  if (maior > ladoDaMiniatura) {
    imagem = imagem.width >= imagem.height
        ? img.copyResize(
            imagem,
            width: ladoDaMiniatura,
            interpolation: img.Interpolation.average,
          )
        : img.copyResize(
            imagem,
            height: ladoDaMiniatura,
            interpolation: img.Interpolation.average,
          );
  }

  // JPEG não tem transparência: sem o fundo branco, a parte transparente de
  // um PNG sairia preta (a web faz o mesmo no canvas).
  if (imagem.hasAlpha) {
    final fundo = img.Image(width: imagem.width, height: imagem.height);
    img.fill(fundo, color: img.ColorRgb8(255, 255, 255));
    imagem = img.compositeImage(fundo, imagem);
  }

  Uint8List? melhor;
  for (final qualidade in _qualidades) {
    melhor = img.encodeJpg(imagem, quality: qualidade);
    if (melhor.length <= alvoDaMiniaturaBytes) break;
  }
  return melhor != null && melhor.length <= limiteDaMiniaturaBytes
      ? melhor
      : null;
}
