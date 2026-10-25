import 'dart:convert';
import 'dart:typed_data';

import 'package:rota_verde/core/device/compartilhador.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';

/// Um PNG de 1 × 1 pixel: pequeno, e uma imagem de verdade (a tela a decodifica).
final Uint8List pngMinimo = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGA'
  'hKmMIQAAAABJRU5ErkJggg==',
);

/// Câmera e galeria de mentira: devolve [foto] (ou lança [erro]) e guarda de
/// onde a pessoa pediu.
class SeletorDeMentira implements SeletorDeFoto {
  SeletorDeMentira({this.foto, this.erro});

  FotoEscolhida? foto;
  Object? erro;
  final List<OrigemDaFoto> pedidos = [];

  @override
  Future<FotoEscolhida?> escolher(OrigemDaFoto origem) async {
    pedidos.add(origem);
    if (erro != null) throw erro!;
    return foto;
  }
}

/// Um arquivo que a folha de compartilhamento receberia.
class ArquivoCompartilhado {
  const ArquivoCompartilhado(this.bytes, this.nome, this.mime, this.texto);

  final Uint8List bytes;
  final String nome;
  final String mime;
  final String? texto;
}

/// Folha de compartilhamento de mentira: guarda o que seria compartilhado.
class CompartilhadorDeMentira implements Compartilhador {
  final List<ArquivoCompartilhado> enviados = [];
  Object? erro;

  @override
  Future<void> arquivo({
    required Uint8List bytes,
    required String nome,
    required String mime,
    String? texto,
  }) async {
    if (erro != null) throw erro!;
    enviados.add(ArquivoCompartilhado(bytes, nome, mime, texto));
  }
}
