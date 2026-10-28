import '../api_client.dart';

/// As pessoas que a conta bloqueou (`/bloqueios`).
///
/// **O servidor ainda não tem estas rotas.** O app só as chama quando o
/// `GET /health` anuncia `recursos.bloqueio`; o contrato que o app espera está
/// em `docs/lojas/contrato-do-servidor.md`. Valores em reais não passam por
/// aqui, então nada é decodificado como dinheiro.
class BloqueiosApi {
  const BloqueiosApi(this._client);
  final ApiClient _client;

  /// `GET /bloqueios`: quem a conta bloqueou, `{ data: [{ usuarioId, nome,
  /// bloqueadoEm }] }`.
  Future<dynamic> listar() => _client.get('bloqueios', decodeMoney: false);

  /// `POST /bloqueios` `{ usuarioId, coletaId? }`. [coletaId] é só o contexto
  /// de onde a pessoa bloqueou (a conversa), para a equipe poder conferir.
  Future<void> bloquear(int usuarioId, {int? coletaId}) async {
    await _client.post(
      'bloqueios',
      body: {'usuarioId': usuarioId, 'coletaId': ?coletaId},
      decodeMoney: false,
    );
  }

  /// `DELETE /bloqueios/:usuarioId`.
  Future<void> desbloquear(int usuarioId) async {
    await _client.delete('bloqueios/$usuarioId');
  }
}
