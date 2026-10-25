import 'dart:io';

import 'package:flutter/services.dart';

bool _carregadas = false;

/// Carrega a Inter e a fonte de ícones do Material para os testes de tela.
///
/// Sem isto o teste desenha todo texto com a fonte "Ahem" (quadrados de 1 em
/// de largura), que é bem mais larga que a Inter e acusa estouro de linha que
/// não existe no aparelho, e desenha os ícones como quadrados. Com a fonte
/// certa, o teste mede o layout que a pessoa vai ver.
Future<void> cargarFontes() async {
  if (_carregadas) return;
  _carregadas = true;

  final inter = FontLoader('Inter')
    ..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'));
  await inter.load();

  final raiz = Platform.environment['FLUTTER_ROOT'];
  if (raiz != null) {
    final pasta = Directory('$raiz/bin/cache/artifacts/material_fonts');
    if (pasta.existsSync()) {
      // O nome do arquivo muda de caixa entre versões e sistemas.
      final arquivo = pasta.listSync().whereType<File>().where(
        (f) => f.path.toLowerCase().endsWith('materialicons-regular.otf'),
      );
      if (arquivo.isNotEmpty) {
        final icones = FontLoader('MaterialIcons')
          ..addFont(
            Future.value(
              ByteData.sublistView(arquivo.first.readAsBytesSync()),
            ),
          );
        await icones.load();
      }
    }
  }
}
