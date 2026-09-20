import 'dart:typed_data';

import '../api_client.dart';

class DocumentosApi {
  const DocumentosApi(this._client);
  final ApiClient _client;

  /// Lista todas as emissões do tipo, preservando situação e avisos de simulação.
  Future<List<Map<String, dynamic>>> getNfe(int coletaId) =>
      _byType(coletaId, 'nfe');
  Future<List<Map<String, dynamic>>> getMtr(int coletaId) =>
      _byType(coletaId, 'mtr');
  Future<List<Map<String, dynamic>>> _byType(int coletaId, String tipo) async {
    final data = await _client.get('documentos/$coletaId') as List<dynamic>;
    return data
        .cast<Map<String, dynamic>>()
        .where((item) => item['tipo'] == tipo)
        .toList();
  }

  /// PDF autenticado; os bytes não passam pelo decodificador JSON.
  Future<Uint8List> downloadDocumento(int documentoId) =>
      _client.download('documentos/item/$documentoId/pdf');
}
