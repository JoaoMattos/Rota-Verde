import '../api_client.dart';

class FreteApi {
  const FreteApi(this._client);
  final ApiClient _client;

  /// O cálculo é executado exclusivamente pelo servidor.
  ///
  /// [quantidadeEstimada] é o texto de "Quantidade aproximada" como a pessoa o
  /// escreveu: quando traz peso, o servidor o usa nos materiais sem peso
  /// próprio, em vez do peso padrão.
  Future<dynamic> calcularFrete({
    required List<Map<String, dynamic>> materiais,
    String? cepOrigem,
    String? quantidadeEstimada,
  }) => _client.post(
    'frete/sugestao',
    body: {
      'materiais': materiais,
      if (cepOrigem != null) 'cepOrigem': cepOrigem,
      if (quantidadeEstimada != null) 'quantidadeEstimada': quantidadeEstimada,
    },
  );
  Future<dynamic> getFretesDisponiveis() =>
      _client.get('transporte/disponiveis');

  /// [valorFrete] em centavos.
  Future<dynamic> proporFrete(
    int propostaId, {
    required int valorFrete,
    String? prazoEstimado,
    String? observacoes,
  }) => _client.post(
    'transporte/$propostaId/proposta-preco',
    body: {
      'valorFrete': valorFrete,
      if (prazoEstimado != null) 'prazoEstimado': prazoEstimado,
      if (observacoes != null) 'observacoes': observacoes,
    },
  );
}
