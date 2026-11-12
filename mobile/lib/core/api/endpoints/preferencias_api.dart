import '../api_client.dart';

class PreferenciasApi {
  const PreferenciasApi(this._client);
  final ApiClient _client;
  Future<dynamic> getPreferencias() => _client.get('preferencias');
  Future<dynamic> updatePreferencias(Map<String, dynamic> data) =>
      _client.patch('preferencias', body: data);
}
