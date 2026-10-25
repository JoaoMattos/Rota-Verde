import '../api_client.dart';
import '../api_exceptions.dart';

class ComprasApi {
  const ComprasApi(this._client);
  final ApiClient _client;

  /// Compra pelo preço anunciado: a coleta passa a `negociando`, com o
  /// comprador gravado e o prazo de 30 minutos para escolher a data.
  Future<dynamic> aceitarPrecoFixo(int coletaId) =>
      _client.post('compras/$coletaId/aceitar');

  /// Escolhe a janela de data e hora e, junto, como o material sai. O vendedor
  /// tem 48 h para aceitar a compra.
  Future<dynamic> agendar(
    int coletaId, {
    required int disponibilidadeId,
    String? tipoLogistica,
  }) => _client.post(
    'compras/$coletaId/agendar',
    body: {
      'disponibilidadeId': disponibilidadeId,
      if (tipoLogistica != null) 'tipoLogistica': tipoLogistica,
    },
  );

  /// Desfaz a compra enquanto o vendedor não aceitou: a oferta volta ao mapa.
  Future<dynamic> desistir(int coletaId) =>
      _client.patch('compras/$coletaId/desistir');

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
