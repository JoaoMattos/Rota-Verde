import 'dart:convert';
import 'dart:typed_data';

import '../../../core/api/api_exceptions.dart';

/// O arquivo com os dados da conta que a pessoa leva (exportação, LGPD art. 18).
///
/// O app não interpreta o conteúdo: guarda o que o servidor mandou, com recuo
/// para ser lido por uma pessoa, e dá ao arquivo um nome com o dia.
class ArquivoDeDados {
  const ArquivoDeDados({required this.nome, required this.bytes});

  final String nome;
  final Uint8List bytes;

  static const mime = 'application/json';

  /// `rota-verde-meus-dados-2026-10-28.json` com o conteúdo de [resposta].
  /// Lança [ApiException] se a resposta não for um objeto nem uma lista JSON.
  factory ArquivoDeDados.deResposta(Object? resposta, DateTime agora) {
    if (resposta is! Map && resposta is! List) {
      throw const ApiException('Resposta inesperada dos dados da conta.');
    }
    final dia =
        '${agora.year}-${agora.month.toString().padLeft(2, '0')}-'
        '${agora.day.toString().padLeft(2, '0')}';
    final texto = const JsonEncoder.withIndent('  ').convert(resposta);
    return ArquivoDeDados(
      nome: 'rota-verde-meus-dados-$dia.json',
      bytes: Uint8List.fromList(utf8.encode(texto)),
    );
  }
}
