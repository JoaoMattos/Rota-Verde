import '../api_client.dart';
import '../api_exceptions.dart';

class ComprasApi {
  const ComprasApi(this._client);
  final ApiClient _client;

  /// [valorProposto] em centavos; nenhuma taxa é calculada no mobile.
  Future<dynamic> criarProposta(
    int coletaId, {
    required int valorProposto,
    String? justificativa,
    int? negociacaoPaiId,
  }) => _client.post(
    'compras/$coletaId/proposta',
    body: {
      'valorProposto': valorProposto,
      if (justificativa != null) 'justificativa': justificativa,
      if (negociacaoPaiId != null) 'negociacaoPaiId': negociacaoPaiId,
    },
  );
  Future<dynamic> aceitarProposta(int negociacaoId) =>
      _client.patch('compras/negociacao/$negociacaoId/aceitar');
  Future<dynamic> recusarProposta(int negociacaoId) =>
      _client.patch('compras/negociacao/$negociacaoId/recusar');
  Future<dynamic> contrapropor(
    int coletaId, {
    required int negociacaoPaiId,
    required int valorProposto,
    String? justificativa,
  }) => criarProposta(
    coletaId,
    valorProposto: valorProposto,
    justificativa: justificativa,
    negociacaoPaiId: negociacaoPaiId,
  );

  /// Minhas propostas não equivale a minhas compras concluídas/diretas.
  Future<dynamic> getMinhasCompras() => Future.error(
    const ApiException(
      'Listagem de minhas compras ainda não está disponível no backend.',
    ),
  );
  Future<dynamic> finalizarCompra(
    int coletaId, {
    double? quantidadeRealKg,
    String? observacoes,
    List<String>? fotos,
  }) => _client.patch(
    'compras/$coletaId/finalizar-entrega',
    body: {
      if (quantidadeRealKg != null) 'quantidadeRealKg': quantidadeRealKg,
      if (observacoes != null) 'observacoes': observacoes,
      if (fotos != null) 'fotos': fotos,
    },
  );
}
