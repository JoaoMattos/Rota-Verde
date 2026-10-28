import '../api_client.dart';

class MateriaisApi {
  const MateriaisApi(this._client);
  final ApiClient _client;
  Future<dynamic> getMateriais() => _client.get('materiais/tipos');
}
