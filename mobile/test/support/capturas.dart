import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// Pasta onde as capturas de tela são gravadas, ou `null` quando a variável de
/// ambiente `CAPTURAS` não está definida (o caso normal: os testes de captura
/// são pulados e nada é gravado no repositório).
///
/// Para ver as telas desenhadas pelo Flutter, sem emulador:
///
/// ```bash
/// CAPTURAS=/pasta/qualquer flutter test test/capturas
/// ```
final String? pastaDeCapturas = Platform.environment['CAPTURAS'];

/// Troca o comparador de imagens de referência por um que **grava** o PNG em
/// [pastaDeCapturas] e sempre passa. Só para olhar a tela, não para provar nada.
void usarGravadorDeCapturas() {
  final pasta = pastaDeCapturas;
  if (pasta == null) return;
  goldenFileComparator = _Gravador(Directory(pasta));
}

class _Gravador extends GoldenFileComparator {
  _Gravador(this.pasta);

  final Directory pasta;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    await update(golden, imageBytes);
    return true;
  }

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) async {
    final arquivo = File('${pasta.path}/${golden.pathSegments.last}');
    await arquivo.create(recursive: true);
    await arquivo.writeAsBytes(imageBytes);
  }
}
