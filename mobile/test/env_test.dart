import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/config/env.dart';

void main() {
  group('Environment.fromString', () {
    test('aceita os nomes e os apelidos', () {
      expect(Environment.fromString('dev'), Environment.dev);
      expect(Environment.fromString('DEV'), Environment.dev);
      expect(Environment.fromString('  dev  '), Environment.dev);
      expect(Environment.fromString('desenvolvimento'), Environment.dev);
      expect(Environment.fromString('qas'), Environment.qas);
      expect(Environment.fromString('homolog'), Environment.qas);
      expect(Environment.fromString('homologacao'), Environment.qas);
      expect(Environment.fromString('prd'), Environment.prd);
      expect(Environment.fromString('prod'), Environment.prd);
      expect(Environment.fromString('producao'), Environment.prd);
    });

    test('RECUSA o que nao reconhece, em vez de cair no padrao', () {
      // Antes, qualquer valor desconhecido virava `dev` em silencio. Um
      // `--dart-define=ENV=prdd` compilaria apontando para desenvolvimento
      // sem uma linha de aviso, e quem pediu producao so descobriria depois.
      expect(() => Environment.fromString('prdd'), throwsArgumentError);
      expect(() => Environment.fromString(''), throwsArgumentError);
      expect(() => Environment.fromString('producaoo'), throwsArgumentError);
    });
  });

  group('AppConfig', () {
    test('sem --dart-define, o ambiente e dev', () {
      expect(AppConfig.currentEnvironment, Environment.dev);
      expect(AppConfig.isDev, isTrue);
      expect(AppConfig.isQas, isFalse);
      expect(AppConfig.isPrd, isFalse);
      expect(AppConfig.environmentTag, 'DEV');
    });

    test('validar() nao reclama da configuracao padrao', () {
      expect(AppConfig.validar, returnsNormally);
    });

    test('aponta para a API real do projeto', () {
      // O endereco anterior era `dev.rotaverde.com.br`, que nao resolve, e a
      // variante de producao apontava para `rotaverde.com.br`, que resolve
      // para 177.104.164.21 — servidor de outra pessoa. O endereco certo e o
      // mesmo que `frontend/js/api.js` usa.
      expect(AppConfig.apiBaseUrl, 'https://rota-verde-api.onrender.com/api');
      expect(AppConfig.apiBaseUrl, isNot(contains('rotaverde.com.br')));
      expect(AppConfig.apiUrlFoiSobrescrita, isFalse);
    });
  });

  test('HOJE os tres ambientes usam a MESMA API, e isto guarda esse fato', () {
    // Nao e engano: `frontend/js/api.js` tem o endereco fixo em todas as
    // branches, entao dev, qas e prd conversam com o mesmo backend e o mesmo
    // banco. Confirmado na nota `Branches e Ambientes`, em 18/09/2026.
    //
    // QUANDO ISSO MUDAR — um servico por ambiente na Render, uma
    // DATABASE_URL por servico — este teste e o lugar de registrar a
    // separacao: troque a afirmacao unica pelos tres enderecos reais.
    // Falhar aqui e o aviso de que o mapa em `env.dart` precisa acompanhar,
    // e nao um incomodo a silenciar.
    const esperado = 'https://rota-verde-api.onrender.com/api';
    expect(AppConfig.apiBaseUrl, esperado);
  });
}
