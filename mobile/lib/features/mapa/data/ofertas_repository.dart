import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/coletas_api.dart';
import 'oferta.dart';

/// Lê as ofertas do servidor. Só traduz a resposta de `GET /coletas`; nenhuma
/// regra de negócio mora aqui.
class OfertasRepository {
  const OfertasRepository(this._api);

  final ColetasApi _api;

  /// As ofertas que aparecem no mapa (disponíveis e em negociação).
  ///
  /// Uma linha que o aplicativo não consegue ler (campo fora do formato) é
  /// pulada em vez de derrubar a lista toda.
  Future<List<Oferta>> listar({int limite = 100}) async {
    final resposta = await _api.getColetas(limit: limite);
    final lista = switch (resposta) {
      {'data': final List<dynamic> dados} => dados,
      final List<dynamic> dados => dados,
      _ => throw const ApiException('Resposta inesperada da lista de ofertas.'),
    };
    final ofertas = <Oferta>[];
    for (final item in lista) {
      if (item is! Map) continue;
      try {
        final oferta = Oferta.fromJson(item.cast<String, dynamic>());
        if (oferta.noMapa) ofertas.add(oferta);
      } on Object {
        // Linha ilegível: segue com as outras.
      }
    }
    return ofertas;
  }
}
