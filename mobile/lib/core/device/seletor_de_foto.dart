import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// De onde a foto vem.
enum OrigemDaFoto { camera, galeria }

/// Uma foto escolhida, já reduzida, pronta para ir à API como texto.
///
/// A API guarda a foto como *data URL* dentro da coleta (não há provedor de
/// armazenamento ainda) e recusa mais de 2 MB por imagem.
class FotoEscolhida {
  const FotoEscolhida({required this.bytes, this.mime = 'image/jpeg'});

  final Uint8List bytes;
  final String mime;

  String get dataUrl => 'data:$mime;base64,${base64Encode(bytes)}';
}

/// Não deu para pegar a foto (permissão negada, câmera ocupada). [mensagem] é
/// para a pessoa ler.
class FotoIndisponivel implements Exception {
  const FotoIndisponivel(this.mensagem, {this.permissaoNegada = false});

  final String mensagem;

  /// A pessoa negou a permissão: só ela a liga de novo, nos ajustes do
  /// aparelho (a tela oferece abri-los, tela 12.5).
  final bool permissaoNegada;

  @override
  String toString() => mensagem;
}

/// Tira ou escolhe uma foto. Os testes entregam uma de mentira; no aparelho vale
/// [SeletorDeFotoDoAparelho].
abstract class SeletorDeFoto {
  /// A foto escolhida, ou `null` se a pessoa desistiu.
  Future<FotoEscolhida?> escolher(OrigemDaFoto origem);
}

/// A câmera e a galeria do aparelho, com a imagem reduzida na origem (lado
/// maior de 1280 px, qualidade 80): uma foto de celular de 8 MB vira umas
/// poucas centenas de KB e cabe no limite da API.
class SeletorDeFotoDoAparelho implements SeletorDeFoto {
  SeletorDeFotoDoAparelho({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<FotoEscolhida?> escolher(OrigemDaFoto origem) async {
    try {
      final arquivo = await _picker.pickImage(
        source: origem == OrigemDaFoto.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 80,
      );
      if (arquivo == null) return null;
      final mime = arquivo.mimeType ?? _mimeDoNome(arquivo.name);
      return FotoEscolhida(bytes: await arquivo.readAsBytes(), mime: mime);
    } on PlatformException catch (e) {
      final negada =
          e.code == 'camera_access_denied' || e.code == 'photo_access_denied';
      throw FotoIndisponivel(
        negada
            ? 'O aplicativo não tem permissão para a '
                  '${origem == OrigemDaFoto.camera ? 'câmera' : 'galeria'}. '
                  'Libere nas configurações do aparelho.'
            : 'Não foi possível abrir a '
                  '${origem == OrigemDaFoto.camera ? 'câmera' : 'galeria'}.',
        permissaoNegada: negada,
      );
    }
  }

  static String _mimeDoNome(String nome) {
    final n = nome.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}
