import '../api_client.dart';
import '../api_exceptions.dart';

class ColetasApi {
  const ColetasApi(this._client);
  final ApiClient _client;

  Future<dynamic> getColetas({
    String? status,
    int? geradorId,
    int page = 1,
    int limit = 20,
  }) => _client.get(
    'coletas',
    query: {
      'status': status,
      'gerador_id': geradorId,
      'page': page,
      'limit': limit,
    },
  );
  Future<dynamic> getColetaById(int id) => _client.get('coletas/$id');

  /// Janelas de data e hora ainda livres (`{ data: [...] }`).
  Future<dynamic> getDisponibilidades(int coletaId) =>
      _client.get('coletas/$coletaId/disponibilidades');

  /// Move o status de uma coleta (`PATCH /coletas/:id/status`). Pelo app só
  /// valem `start_transit` (o vendedor põe a carga na rua, depois do pagamento
  /// em custódia) e `cancel` (anúncio sem comprador): o resto é do fluxo de
  /// compra.
  ///
  /// [chaveUnica] é o código da ação (`Idempotency-Key`), o mesmo que a fila
  /// usará se a conexão cair no meio.
  Future<dynamic> alterarStatus(
    int id,
    String action, {
    String? motivo,
    String? chaveUnica,
  }) => _client.request(
    'PATCH',
    'coletas/$id/status',
    body: {'action': action, if (motivo != null) 'motivo': motivo},
    headers: chaveUnica == null ? null : {'Idempotency-Key': chaveUnica},
  );

  /// Valores monetários do corpo devem ser inteiros em centavos.
  Future<dynamic> createColeta(Map<String, dynamic> data) =>
      _client.post('coletas', body: data);

  /// Não confundir edição de conteúdo com PATCH /coletas/:id/status.
  Future<dynamic> updateColeta(int id, Map<String, dynamic> data) =>
      Future.error(
        const ApiException(
          'Edição de coletas ainda não está disponível no backend.',
        ),
      );
  Future<dynamic> deleteColeta(int id) => Future.error(
    const ApiException(
      'Exclusão de coletas ainda não está disponível no backend.',
    ),
  );
  Future<dynamic> getMinhasColetas({int page = 1, int limit = 20}) async {
    final user = await _client.get('users/me') as Map<String, dynamic>;
    return getColetas(geradorId: user['id'] as int, page: page, limit: limit);
  }
}
