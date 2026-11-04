import '../api_client.dart';

/// A posição da carga em trânsito (`/posicao/:coletaId`).
///
/// Quem leva a carga envia e para; o comprador (e a própria transportadora)
/// consulta. O servidor guarda **só a última posição** de cada coleta, sem
/// histórico, e a apaga quando a carga sai de trânsito.
class PosicaoApi {
  const PosicaoApi(this._client);
  final ApiClient _client;

  /// Manda a posição de agora. [consentimento] é a versão do texto que a
  /// pessoa aceitou: o servidor recusa o envio sem ela. Responde
  /// `{ gravada }`: `false` quando o envio chegou cedo demais depois do
  /// anterior (não é erro).
  Future<dynamic> enviar(
    int coletaId, {
    required double latitude,
    required double longitude,
    required String consentimento,
    double? precisaoM,
    DateTime? registradaEm,
  }) => _client.request(
    'PUT',
    'posicao/$coletaId',
    body: {
      'latitude': latitude,
      'longitude': longitude,
      'consentimento': consentimento,
      if (precisaoM != null) 'precisaoM': precisaoM,
      if (registradaEm != null)
        'registradaEm': registradaEm.toUtc().toIso8601String(),
    },
  );

  /// A posição que o comprador vê: `{ compartilhando, latitude, longitude,
  /// precisaoM, registradaEm, atualizadoEm, desatualizada }`. Sem
  /// compartilhamento, só `{ compartilhando: false }`.
  Future<dynamic> consultar(int coletaId) => _client.get('posicao/$coletaId');

  /// Para de compartilhar: o servidor apaga a posição guardada. Pode ser
  /// repetido sem erro.
  Future<dynamic> parar(int coletaId) => _client.delete('posicao/$coletaId');
}
