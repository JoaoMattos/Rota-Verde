import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/conexao/conexao_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/servidor_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;
  late ConexaoController conexao;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    servidor = ServidorDeMentira();
    final cliente = servidor.cliente();
    conexao = ConexaoController(
      client: cliente,
      intervaloDaSonda: const Duration(days: 1),
      agora: () => DateTime.utc(2026, 10, 26, 13),
    );
    cliente.aoFalharRede = conexao.registrarFalhaDeRede;
    cliente.aoResponder = conexao.registrarContato;
    addTearDown(() {
      conexao.dispose();
      cliente.close();
    });
  });

  group('sem conexão = o servidor não respondeu', () {
    test('uma requisição que não chega marca "sem conexão"', () async {
      servidor.rota('GET coisa', (_) => throw http.ClientException('sem rede'));
      final cliente = servidor.cliente()
        ..aoFalharRede = conexao.registrarFalhaDeRede
        ..aoResponder = conexao.registrarContato;
      addTearDown(cliente.close);

      await expectLater(cliente.get('coisa'), throwsA(anything));

      expect(conexao.semConexao, isTrue);
      expect(conexao.semConexaoDesde, DateTime.utc(2026, 10, 26, 13));
    });

    test(
      'qualquer resposta, até um erro 4xx, prova que o servidor está de pé',
      () async {
        conexao.registrarFalhaDeRede();
        expect(conexao.semConexao, isTrue);

        servidor.erro('GET coisa', 'não existe', status: 404);
        final cliente = servidor.cliente()
          ..aoFalharRede = conexao.registrarFalhaDeRede
          ..aoResponder = conexao.registrarContato;
        addTearDown(cliente.close);
        await expectLater(cliente.get('coisa'), throwsA(anything));

        expect(conexao.semConexao, isFalse);
        expect(conexao.semConexaoDesde, isNull);
        expect(conexao.ultimoContato, DateTime.utc(2026, 10, 26, 13));
      },
    );

    test('avisa quem espera (a fila) quando o servidor volta', () async {
      var voltou = 0;
      conexao.aoVoltar = () => voltou++;

      conexao.registrarContato();
      expect(voltou, 0, reason: 'não estava fora do ar');

      conexao.registrarFalhaDeRede();
      conexao.registrarFalhaDeRede();
      conexao.registrarContato();
      conexao.registrarContato();
      expect(voltou, 1);
    });

    test('só notifica quando o estado muda', () async {
      var n = 0;
      conexao.addListener(() => n++);
      conexao.registrarFalhaDeRede();
      conexao.registrarFalhaDeRede();
      expect(n, 1);
      conexao.registrarContato();
      conexao.registrarContato();
      expect(n, 2);
    });
  });

  group('sonda e recursos do servidor', () {
    test(
      'sondar lê o que o servidor sabe fazer e guarda no aparelho',
      () async {
        servidor.json('GET health', {
          'status': 'ok',
          'recursos': {'idempotencia': true},
        });
        expect(conexao.servidorAceitaChaveUnica, isNull);
        expect(conexao.podeEnfileirarMensagem, isFalse);

        await conexao.sondar();

        expect(conexao.servidorAceitaChaveUnica, isTrue);
        expect(conexao.podeEnfileirarMensagem, isTrue);
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getBool('recursos.idempotencia|https://example.test/api'),
          isTrue,
        );
      },
    );

    test('servidor antigo (sem "recursos") não aceita a chave única', () async {
      servidor.json('GET health', {'status': 'ok'});
      await conexao.sondar();
      expect(conexao.servidorAceitaChaveUnica, isFalse);
      expect(conexao.podeEnfileirarMensagem, isFalse);
    });

    test(
      'o último valor lido vale mesmo sem conexão, depois de reabrir o app',
      () async {
        SharedPreferences.setMockInitialValues({
          'recursos.idempotencia|https://example.test/api': true,
        });
        servidor.rota(
          'GET health',
          (_) => throw http.ClientException('sem rede'),
        );
        final cliente = servidor.cliente();
        final novo = ConexaoController(
          client: cliente,
          intervaloDaSonda: const Duration(days: 1),
        );
        cliente.aoFalharRede = novo.registrarFalhaDeRede;
        addTearDown(() {
          novo.dispose();
          cliente.close();
        });

        await novo.iniciar();
        await pumpEventQueue();

        expect(novo.semConexao, isTrue);
        expect(novo.servidorAceitaChaveUnica, isTrue);
      },
    );

    test(
      'quando o health responde que o recurso sumiu, o valor muda',
      () async {
        servidor.json('GET health', {
          'recursos': {'idempotencia': true},
        });
        await conexao.sondar();
        expect(conexao.servidorAceitaChaveUnica, isTrue);

        servidor.json('GET health', {
          'recursos': {'idempotencia': false},
        });
        await conexao.sondar();
        expect(conexao.servidorAceitaChaveUnica, isFalse);
      },
    );

    test('a sonda só roda sozinha depois de iniciar', () async {
      // Sem `iniciar`, uma tela solta não ganha um relógio que ninguém desliga.
      conexao.registrarFalhaDeRede();
      await pumpEventQueue();
      expect(conexao.semConexao, isTrue);
      conexao.parar();
    });

    test('a exclusão de conta só vale quando o servidor a anuncia', () async {
      expect(conexao.servidorExcluiConta, isFalse);

      servidor.json('GET health', {'status': 'ok'});
      await conexao.sondar();
      expect(conexao.servidorExcluiConta, isFalse);

      servidor.json('GET health', {
        'recursos': {'exclusaoDeConta': true},
      });
      await conexao.sondar();
      expect(conexao.servidorExcluiConta, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool('recursos.exclusaoDeConta|https://example.test/api'),
        isTrue,
      );
    });
  });

  group('versão mínima do aplicativo', () {
    ConexaoController comVersao(String versao) {
      final cliente = servidor.cliente();
      final c = ConexaoController(
        client: cliente,
        intervaloDaSonda: const Duration(days: 1),
        versaoDoApp: versao,
      );
      cliente.aoFalharRede = c.registrarFalhaDeRede;
      addTearDown(() {
        c.dispose();
        cliente.close();
      });
      return c;
    }

    void minima(Object? versao) => servidor.json('GET health', {
      'status': 'ok',
      'app': {'versaoMinima': versao},
    });

    test('versão do app abaixo da mínima pede a atualização', () async {
      minima('1.2.0');
      final c = comVersao('1.1.9');
      expect(c.atualizacaoNecessaria, isFalse, reason: 'antes de saber');

      await c.sondar();

      expect(c.versaoMinimaDoApp, '1.2.0');
      expect(c.atualizacaoNecessaria, isTrue);
    });

    test('igual ou acima da mínima segue normal', () async {
      minima('1.2.0');
      for (final v in ['1.2.0', '1.2.1', '1.10.0', '2.0.0', '1.2.0+45']) {
        final c = comVersao(v);
        await c.sondar();
        expect(c.atualizacaoNecessaria, isFalse, reason: v);
      }
    });

    test('compara número a número, não como texto', () async {
      minima('1.10.0');
      final c = comVersao('1.9.0');
      await c.sondar();
      expect(c.atualizacaoNecessaria, isTrue);
    });

    test('servidor que não informa a mínima nunca trava o app', () async {
      servidor.json('GET health', {'status': 'ok'});
      final c = comVersao('0.0.1');
      await c.sondar();
      expect(c.versaoMinimaDoApp, isNull);
      expect(c.atualizacaoNecessaria, isFalse);
    });

    test('mínima que não é versão é ignorada', () async {
      for (final lixo in ['abc', '', '1..2', 7, null, '1.x']) {
        minima(lixo);
        final c = comVersao('0.0.1');
        await c.sondar();
        expect(c.versaoMinimaDoApp, isNull, reason: '$lixo');
        expect(c.atualizacaoNecessaria, isFalse, reason: '$lixo');
      }
    });

    test('a mínima some do health e o aviso some junto', () async {
      minima('9.0.0');
      final c = comVersao('1.0.0');
      await c.sondar();
      expect(c.atualizacaoNecessaria, isTrue);

      servidor.json('GET health', {'status': 'ok'});
      await c.sondar();
      expect(c.atualizacaoNecessaria, isFalse);
    });

    test('a última mínima lida vale sem conexão, ao reabrir o app', () async {
      SharedPreferences.setMockInitialValues({
        'app.versaoMinima|https://example.test/api': '3.0.0',
      });
      servidor.rota(
        'GET health',
        (_) => throw http.ClientException('sem rede'),
      );
      final c = comVersao('1.0.0');

      await c.iniciar();
      await pumpEventQueue();

      expect(c.semConexao, isTrue);
      expect(c.atualizacaoNecessaria, isTrue);
      c.parar();
    });

    test('avisa os ouvintes quando a mínima muda', () async {
      minima('2.0.0');
      final c = comVersao('1.0.0');
      var n = 0;
      c.addListener(() => n++);

      await c.sondar();
      expect(n, 1);
      await c.sondar();
      expect(n, 1, reason: 'nada mudou');
    });
  });
}
