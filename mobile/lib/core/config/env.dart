/// Configurações de ambiente para o aplicativo Rota Verde Mobile.
///
/// Permite alternar entre ambientes (dev, qas, prd) via `--dart-define`
/// sem necessidade de alterar o código-fonte.
///
/// Exemplo de execução:
/// ```bash
/// flutter run --dart-define=ENV=dev
/// flutter run --dart-define=ENV=qas
/// flutter run --dart-define=ENV=prd
/// ```
enum Environment {
  dev,
  qas,
  prd;

  static Environment fromString(String value) {
    switch (value.toLowerCase().trim()) {
      case 'qas':
      case 'homolog':
      case 'homologacao':
        return Environment.qas;
      case 'prd':
      case 'prod':
      case 'producao':
        return Environment.prd;
      case 'dev':
      default:
        return Environment.dev;
    }
  }
}

class AppConfig {
  AppConfig._();

  /// Ambiente ativo lido do compilador (--dart-define=ENV=...)
  static const String _rawEnv = String.fromEnvironment('ENV', defaultValue: 'dev');

  /// URL da API customizada opcional (--dart-define=API_URL=...)
  static const String _customApiUrl = String.fromEnvironment('API_URL');

  /// Ambiente tipado atual
  static final Environment currentEnvironment = Environment.fromString(_rawEnv);

  /// Nome amigável do ambiente atual
  static String get environmentName {
    switch (currentEnvironment) {
      case Environment.dev:
        return 'Desenvolvimento (DEV)';
      case Environment.qas:
        return 'Homologação (QAS)';
      case Environment.prd:
        return 'Produção (PRD)';
    }
  }

  /// Retorna a URL base da API para o ambiente ativo
  static String get apiBaseUrl {
    if (_customApiUrl.isNotEmpty) {
      return _customApiUrl;
    }

    switch (currentEnvironment) {
      case Environment.dev:
        // HostGator DEV / backend local
        return 'https://dev.rotaverde.com.br/api';
      case Environment.qas:
        return 'https://qas.rotaverde.com.br/api';
      case Environment.prd:
        return 'https://rotaverde.com.br/api';
    }
  }

  /// Indica se está em ambiente de desenvolvimento
  static bool get isDev => currentEnvironment == Environment.dev;

  /// Indica se está em ambiente de homologação
  static bool get isQas => currentEnvironment == Environment.qas;

  /// Indica se está em ambiente de produção
  static bool get isPrd => currentEnvironment == Environment.prd;
}
