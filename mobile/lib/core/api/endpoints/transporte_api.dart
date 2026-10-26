import '../api_client.dart';
import '../api_exceptions.dart';

/// O frete terceirizado, do lado de quem transporta (`/transporte/*`).
///
/// O servidor cria o card de transporte quando o pagamento do comprador entra
/// em custódia. A transportadora o aceita (preço fixo) ou propõe um valor
/// (leilão, que o comprador decide). O backend atual **não** tem rotas de
/// rastreamento: início e fim de rota e posição seguem indisponíveis.
class TransporteApi {
  const TransporteApi(this._client);

  final ApiClient _client;

  /// Os cards abertos: `{ data: [...] }`. Não traz os que a própria pessoa
  /// pediu como solicitante.
  Future<dynamic> disponiveis() => _client.get('transporte/disponiveis');

  /// As propostas da transportadora, de qualquer estado: `{ data: [...] }`.
  Future<dynamic> minhasPropostas() =>
      _client.get('transporte/minhas-propostas');

  /// Aceita um card de preço fixo; o transporte passa a ser da pessoa.
  Future<dynamic> aceitarFixo(int propostaId) =>
      _client.patch('transporte/$propostaId/aceitar-fixo');

  /// Propõe um valor num card de leilão; o comprador decide. [valorFrete] em
  /// centavos.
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

  Future<dynamic> iniciarRota(int coletaId) => _unavailable();
  Future<dynamic> finalizarRota(int coletaId) => _unavailable();
  Future<dynamic> enviarPosicao(
    int coletaId, {
    required double latitude,
    required double longitude,
  }) => _unavailable();

  Future<dynamic> _unavailable() => Future.error(
    const ApiException(
      'Rastreamento de rotas ainda não está disponível no backend.',
    ),
  );
}
