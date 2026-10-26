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
  });
}
