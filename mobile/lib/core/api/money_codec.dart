import 'api_exceptions.dart';

/// Adapta a representação do NestJS (reais) à do mobile (centavos).
/// Não calcula preços, comissões, totais nem arredonda valores do servidor.
class MoneyCodec {
  MoneyCodec._();

  static const fields = {
    'valorFretePropostos',
    'receitaTotal',
    'precoPorKg',
    'precoSugerido',
    'precoFinal',
    'precoFrete',
    'freteSugerido',
    'valorProposto',
    'valorFrete',
    'valorCompra',
    'valorMaterial',
    'valorTotal',
    'comissaoComprador',
    'comissaoVendedor',
    'comissaoTransporte',
    'totalPlataforma',
    'freteAbsorvidoVendedor',
    'freteCobrado',
    'fretePagoTerceiro',
    'totalComprador',
    'liquidoVendedor',
    'liquidoTransportadora',
    'valorAPagar',
    'taxaComprador',
    'valorSugerido',
  };

  // Separado para o teste de contrato verificar os serializers de memoria
  // sem aceitar estes nomes genéricos fora desse contexto.
  static const memoryFields = {
    'valor',
    'bruto',
    'piso',
    'multiplo',
    'tarifaBase',
    'custoPorKm',
    'custoPorKg',
  };

  static Object? decode(Object? value, {bool freightMemory = false}) =>
      _walk(value, encode: false, freightMemory: freightMemory);

  static Object? encode(Object? value) => _walk(value, encode: true);

  static Object? _walk(
    Object? value, {
    required bool encode,
    bool freightMemory = false,
  }) {
    if (value is List) {
      return value
          .map(
            (item) => _walk(item, encode: encode, freightMemory: freightMemory),
          )
          .toList();
    }
    if (value is Map<String, dynamic>) {
      return value.map((key, item) {
        final memory = freightMemory || key == 'memoria';
        final monetary =
            fields.contains(key) || (memory && memoryFields.contains(key));
        return MapEntry(
          key,
          item == null
              ? null
              : monetary
              ? (encode ? _reais(item) : _centavos(item))
              : _walk(item, encode: encode, freightMemory: memory),
        );
      });
    }
    return value;
  }

  static int _centavos(Object value) {
    final match = RegExp(
      r'^(-?)(\d+)(?:\.(\d{1,2})0*)?$',
    ).firstMatch(value.toString());
    if (match == null) {
      throw const ApiException('Valor monetário inválido recebido da API.');
    }
    final digits = '${match[2]}${(match[3] ?? '').padRight(2, '0')}';
    final amount = int.tryParse('${match[1]}$digits');
    if (amount == null || amount.abs() > 9007199254740991) {
      throw const ApiException('Valor monetário fora do limite suportado.');
    }
    return amount;
  }

  static num _reais(Object value) {
    if (value is! int || value.abs() > 9007199254740991) {
      throw const ApiException(
        'Informe valores monetários como inteiros em centavos.',
      );
    }
    final digits = value.abs().toString().padLeft(3, '0');
    return num.parse(
      '${value < 0 ? '-' : ''}${digits.substring(0, digits.length - 2)}.${digits.substring(digits.length - 2)}',
    );
  }
}
