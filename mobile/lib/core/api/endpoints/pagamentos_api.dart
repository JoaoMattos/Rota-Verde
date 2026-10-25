import '../api_client.dart';

/// Pagamento em custódia. Hoje o provedor é **simulado**: nenhum dinheiro se
/// move, e a API não aceita nem guarda número de cartão (não tem PCI-DSS).
class PagamentosApi {
  const PagamentosApi(this._client);
  final ApiClient _client;

  Future<dynamic> gerarPix(int coletaId) =>
      _client.post('pagamentos/$coletaId', body: {'meio': 'pix'});

  /// A cobrança mais recente da coleta, ou `null` quando ainda não há.
  Future<dynamic> statusPagamento(int coletaId) =>
      _client.get('pagamentos/$coletaId');

  /// Quem processa o dinheiro, os meios aceitos e o catálogo de cartões de
  /// teste. Rota pública.
  Future<dynamic> provedor() => _client.get('pagamentos/provedor');

  /// Abre a cobrança. [meio] é `pix`, `credito` ou `debito`; cartão exige um
  /// cenário de [cartaoTeste] do catálogo do provedor, nunca um número.
  Future<dynamic> criar(
    int coletaId, {
    required String meio,
    String? cartaoTeste,
    int? parcelas,
  }) => _client.post(
    'pagamentos/$coletaId',
    body: {
      'meio': meio,
      if (cartaoTeste != null) 'cartaoTeste': cartaoTeste,
      if (parcelas != null) 'parcelas': parcelas,
    },
  );

  /// Fecha o ciclo do Pix simulado. [resultado] é `aprovado` ou `recusado`.
  Future<dynamic> confirmarSimulado(
    int pagamentoId, {
    String resultado = 'aprovado',
  }) => _client.post(
    'pagamentos/$pagamentoId/confirmar-simulado',
    body: {'resultado': resultado},
  );

  /// Cancela uma cobrança que ainda aguarda pagamento (caminho para trocar de
  /// meio de pagamento).
  Future<dynamic> cancelar(int pagamentoId) =>
      _client.patch('pagamentos/$pagamentoId/cancelar');
}
