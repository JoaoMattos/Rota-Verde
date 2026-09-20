import '../api_client.dart';

class NotificacoesApi {
  const NotificacoesApi(this._client);
  final ApiClient _client;
  Future<dynamic> getNotificacoes() => _client.get('notificacoes');

  /// O contrato atual marca todas as notificações do usuário como lidas.
  Future<dynamic> marcarComoLida() => _client.patch('notificacoes/mark-read');
}
