import '../api_client.dart';

class PagamentosApi {
  const PagamentosApi(this._client);
  final ApiClient _client;
  Future<dynamic> gerarPix(int coletaId) =>
      _client.post('pagamentos/$coletaId', body: {'meio': 'pix'});
  Future<dynamic> statusPagamento(int coletaId) =>
      _client.get('pagamentos/$coletaId');
}
