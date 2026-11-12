import '../api_exceptions.dart';

/// O backend atual só expõe propostas de transporte, sem rotas de rastreamento.
class TransporteApi {
  const TransporteApi();

  Future<dynamic> iniciarRota(int coletaId) => _unavailable();
  Future<dynamic> finalizarRota(int coletaId) => _unavailable();
  Future<dynamic> enviarPosicao(
    int coletaId, {
    required double latitude,
    required double longitude,
  }) => _unavailable();

  Future<dynamic> _unavailable() => Future.error(
    const ApiException(
      'Rastreamento de rotas ainda não está disponível no backend.',
    ),
  );
}
