import '../api_client.dart';

class MensagensApi {
  const MensagensApi(this._client);
  final ApiClient _client;
  Future<dynamic> getMensagens(int coletaId, {String? q}) =>
      _client.get('mensagens/$coletaId', query: {'q': q});
  Future<dynamic> enviarMensagem(
    int coletaId, {
    String? texto,
    Map<String, dynamic>? anexo,
  }) => _client.post(
    'mensagens/$coletaId',
    body: {
      if (texto != null) 'texto': texto,
      if (anexo != null) 'anexo': anexo,
    },
  );
}
