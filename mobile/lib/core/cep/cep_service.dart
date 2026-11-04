import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// O que o serviço de CEP devolveu.
class CepResultado {
  const CepResultado({
    required this.cep,
    required this.logradouro,
    required this.bairro,
    required this.cidade,
    required this.uf,
    this.latitude,
    this.longitude,
  });

  final String cep;
  final String logradouro;
  final String bairro;
  final String cidade;
  final String uf;
  final double? latitude;
  final double? longitude;

  /// "Rua Barão de Jaguara, Centro, Campinas".
  String get endereco => [
    logradouro,
    bairro,
    cidade,
  ].where((parte) => parte.isNotEmpty).join(', ');
}

/// Consulta de CEP, a mesma que a web usa (AwesomeAPI), feita direto do
/// aparelho. Falha sem derrubar a tela: CEP que não existe devolve `null`, e o
/// formulário pede o endereço à mão (bug nº 15 da web: um CEP inexistente
/// deixava a tela em branco).
class CepService {
  CepService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static String? normalizar(String texto) {
    final digitos = texto.replaceAll(RegExp(r'\D'), '');
    return digitos.length == 8 ? digitos : null;
  }

  /// `null` quando o CEP é inválido, não existe ou o serviço está fora.
  Future<CepResultado?> buscar(String cep) async {
    final limpo = normalizar(cep);
    if (limpo == null) return null;
    try {
      final resposta = await _client
          .get(Uri.https('cep.awesomeapi.com.br', '/json/$limpo'))
          .timeout(const Duration(seconds: 8));
      if (resposta.statusCode != 200) return null;
      final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
      if (dados is! Map<String, dynamic>) return null;
      return CepResultado(
        cep: limpo,
        logradouro: (dados['address'] as String?)?.trim() ?? '',
        bairro: (dados['district'] as String?)?.trim() ?? '',
        cidade: (dados['city'] as String?)?.trim() ?? '',
        uf: (dados['state'] as String?)?.trim() ?? '',
        latitude: double.tryParse('${dados['lat']}'),
        longitude: double.tryParse('${dados['lng']}'),
      );
    } on TimeoutException {
      return null;
    } on http.ClientException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// "13015904" vira "13015-904".
  static String formatar(String texto) {
    final d = texto.replaceAll(RegExp(r'\D'), '');
    if (d.length <= 5) return d;
    return '${d.substring(0, 5)}-${d.substring(5, d.length.clamp(5, 8))}';
  }
}
