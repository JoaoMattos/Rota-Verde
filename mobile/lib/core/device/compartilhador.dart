import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Entrega um arquivo à folha de compartilhamento do sistema (salvar em
/// Arquivos, mandar por e-mail ou WhatsApp). Os testes entregam um de mentira.
abstract class Compartilhador {
  Future<void> arquivo({
    required Uint8List bytes,
    required String nome,
    required String mime,
    String? texto,
  });
}

/// A folha de compartilhamento do aparelho (`share_plus`).
class CompartilhadorDoSistema implements Compartilhador {
  const CompartilhadorDoSistema();

  @override
  Future<void> arquivo({
    required Uint8List bytes,
    required String nome,
    required String mime,
    String? texto,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mime, name: nome)],
        fileNameOverrides: [nome],
        text: texto,
      ),
    );
  }
}
