import '../api_client.dart';

/// O cadastro da própria pessoa (`/users/me`).
class UsuariosApi {
  const UsuariosApi(this._client);
  final ApiClient _client;

  /// A conta inteira, sem a senha: dados, endereço, sobre, certificados.
  Future<dynamic> meuPerfil() => _client.get('users/me');

  /// O que qualquer pessoa pode ver de uma conta (`GET /users/:id/profile`):
  /// nome, cidade, sobre, certificados, empresa e avaliações. Sem e-mail,
  /// CEP, número nem documentos.
  Future<dynamic> perfilPublico(int id) => _client.get('users/$id/profile');

  /// Grava só os campos de [dados]. A rota aceita o corpo livre e o servidor
  /// ignora, de propósito, `email`, `roles`, `empresaId` e o estado
  /// administrativo; o que o app manda são só colunas que a pessoa edita.
  /// Devolve a conta atualizada.
  Future<dynamic> atualizarPerfil(Map<String, Object?> dados) =>
      _client.patch('users/me', body: dados);

  /// Exclui a conta de quem está logado (`DELETE /users/me`, corpo `{senha}`).
  /// A rota pede a senha de novo para que uma sessão esquecida aberta não apague
  /// a conta. **Senha errada tem de voltar como 403, nunca 401**: o app lê 401
  /// como sessão vencida e desloga. O app só chama isto quando o servidor anuncia
  /// `recursos.exclusaoDeConta` no `GET /health`.
  Future<void> excluirConta(String senha) async {
    await _client.request('DELETE', 'users/me', body: {'senha': senha});
  }

  /// Os dados da própria conta (`GET /users/me/dados`), como o servidor os
  /// guarda, para a pessoa levar uma cópia (LGPD, art. 18). Sem decodificar
  /// dinheiro: é um retrato, não um cálculo. O app só chama isto quando o
  /// servidor anuncia `recursos.exportacaoDeDados` no `GET /health`.
  Future<dynamic> exportarMeusDados() =>
      _client.get('users/me/dados', decodeMoney: false);
}
