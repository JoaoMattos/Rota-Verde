import '../api_client.dart';

/// O cadastro da própria pessoa (`/users/me`).
class UsuariosApi {
  const UsuariosApi(this._client);
  final ApiClient _client;

  /// A conta inteira, sem a senha: dados, endereço, sobre, certificados.
  Future<dynamic> meuPerfil() => _client.get('users/me');

  /// Grava só os campos de [dados]. A rota aceita o corpo livre e o servidor
  /// ignora, de propósito, `email`, `roles`, `empresaId` e o estado
  /// administrativo; o que o app manda são só colunas que a pessoa edita.
  /// Devolve a conta atualizada.
  Future<dynamic> atualizarPerfil(Map<String, Object?> dados) =>
      _client.patch('users/me', body: dados);
}
