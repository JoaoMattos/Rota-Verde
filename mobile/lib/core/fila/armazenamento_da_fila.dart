import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Onde a fila de ações fica guardada: um arquivo **por conta**, para a fila de
/// uma pessoa nunca ser lida nem enviada por outra. Os testes entregam um de
/// mentira.
///
/// Arquivo, e não `shared_preferences`: uma ação pode levar uma foto de alguns
/// megabytes, e as preferências são lidas inteiras na abertura do aplicativo.
abstract class ArmazenamentoDaFila {
  /// O conteúdo guardado desta conta, ou `null` se não há.
  Future<String?> ler(int usuarioId);

  /// Grava o conteúdo desta conta. **Lança** se não conseguir: quem enfileira
  /// precisa saber que não ficou guardado.
  Future<void> gravar(int usuarioId, String conteudo);

  /// Apaga o que há desta conta.
  Future<void> apagar(int usuarioId);
}

/// A fila em arquivos na pasta privada do aplicativo.
class ArmazenamentoEmArquivo implements ArmazenamentoDaFila {
  ArmazenamentoEmArquivo({Future<Directory> Function()? pasta})
    : _pasta = pasta ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _pasta;

  Future<File> _arquivo(int usuarioId) async {
    final pasta = await _pasta();
    return File('${pasta.path}${Platform.pathSeparator}fila_$usuarioId.json');
  }

  @override
  Future<String?> ler(int usuarioId) async {
    final arquivo = await _arquivo(usuarioId);
    if (!await arquivo.exists()) return null;
    return arquivo.readAsString();
  }

  @override
  Future<void> gravar(int usuarioId, String conteudo) async {
    final arquivo = await _arquivo(usuarioId);
    await arquivo.parent.create(recursive: true);
    // Grava num arquivo ao lado e troca: se o aplicativo for encerrado no meio,
    // fica o arquivo antigo inteiro, nunca um pela metade.
    final provisorio = File('${arquivo.path}.novo');
    await provisorio.writeAsString(conteudo, flush: true);
    await provisorio.rename(arquivo.path);
  }

  @override
  Future<void> apagar(int usuarioId) async {
    final arquivo = await _arquivo(usuarioId);
    if (await arquivo.exists()) await arquivo.delete();
    final provisorio = File('${arquivo.path}.novo');
    if (await provisorio.exists()) await provisorio.delete();
  }
}
