import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/config/env.dart';

void main() {
  group('Environment and AppConfig Tests', () {
    test('Environment parser maps values correctly', () {
      expect(Environment.fromString('dev'), Environment.dev);
      expect(Environment.fromString('DEV'), Environment.dev);
      expect(Environment.fromString('qas'), Environment.qas);
      expect(Environment.fromString('homolog'), Environment.qas);
      expect(Environment.fromString('prd'), Environment.prd);
      expect(Environment.fromString('prod'), Environment.prd);
      expect(Environment.fromString('unknown'), Environment.dev);
    });

    test('AppConfig default environment is dev', () {
      expect(AppConfig.currentEnvironment, Environment.dev);
      expect(AppConfig.isDev, isTrue);
      expect(AppConfig.isQas, isFalse);
      expect(AppConfig.isPrd, isFalse);
      expect(AppConfig.apiBaseUrl, contains('dev'));
    });
  });
}
