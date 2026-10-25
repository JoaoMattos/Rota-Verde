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
    final data = await listar(coletaId) as List<dynamic>;
    return data
        .cast<Map<String, dynamic>>()
        .where((item) => item['tipo'] == tipo)
        .toList();
  }

  /// Os documentos de uma compra (NF-e e MTR), sem o conteúdo.
  Future<dynamic> listar(int coletaId) => _client.get('documentos/$coletaId');

  /// Quem emite os documentos e o aviso de simulação. Rota pública.
  Future<dynamic> provedor() => _client.get('documentos/provedor');

  /// O XML da NF-e ou o JSON do manifesto, embrulhado com o aviso.
  Future<dynamic> conteudo(int documentoId) =>
      _client.get('documentos/item/$documentoId');

  /// Tenta de novo o que falhou ou foi rejeitado (só comprador ou vendedor).
  Future<dynamic> reemitir(int coletaId) =>
      _client.post('documentos/$coletaId/reemitir');

  /// PDF autenticado; os bytes não passam pelo decodificador JSON.
  Future<Uint8List> downloadDocumento(int documentoId) =>
      _client.download('documentos/item/$documentoId/pdf');
}
