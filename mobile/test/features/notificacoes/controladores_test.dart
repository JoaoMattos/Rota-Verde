import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/notificacoes_api.dart';
import 'package:rota_verde/core/api/endpoints/preferencias_api.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import 'package:rota_verde/features/notificacoes/data/aviso.dart';
import 'package:rota_verde/features/notificacoes/presentation/avisos_controller.dart';
import 'package:rota_verde/features/notificacoes/presentation/preferencias_de_avisos_controller.dart';

import '../../support/notificacoes_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
  });

  group('a central de avisos', () {
    late List<List<Aviso>> chegadas;

    AvisosController criar({Duration? aCada}) {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      chegadas = [];
      final c = AvisosController(
        api: NotificacoesApi(cliente),
        agora: () => agoraDosAvisos,
        aCada: aCada,
        aoChegar: chegadas.add,
      );
      addTearDown(c.dispose);
      return c;
    }

    test('lê os avisos e o número de não lidos do servidor', () async {
      servidor.json(
        'GET notificacoes',
        listaDeAvisosJson([
          avisoJson(1, 'compra_aceita', coletaId: 3),
          avisoJson(2, 'mensagem_chat', lida: true),
        ], naoLidas: 7),
      );
      final c = criar();
      await c.carregar();

      expect(c.estado, EstadoDaLista.pronto);
      expect(c.avisos.map((a) => a.id), [1, 2]);
      // O número é o do servidor: são os de todos os avisos, não só dos 50.
      expect(c.naoLidas, 7);
      expect(c.atualizadoEm, agoraDosAvisos);
      expect(c.comLimite, isFalse);
    });

    test('a primeira leitura não vira banner: só o que chega depois', () async {
      servidor.json(
        'GET notificacoes',
        listaDeAvisosJson([avisoJson(1, 'compra_aceita')]),
      );
      final c = criar();
      await c.carregar();
      expect(chegadas, isEmpty);

      servidor.json(
        'GET notificacoes',
        listaDeAvisosJson([
          avisoJson(3, 'pagamento_confirmado', minutosAtras: 1),
          avisoJson(2, 'mensagem_chat', minutosAtras: 2),
          avisoJson(1, 'compra_aceita'),
        ]),
      );
      await c.carregar(silencioso: true);

      expect(chegadas, hasLength(1));
      // Do mais antigo para o mais novo; o aviso que já existia não repete.
      expect(chegadas.single.map((a) => a.id), [2, 3]);

      await c.carregar(silencioso: true);
      expect(chegadas, hasLength(1));
    });

    test('aviso novo que já chega lido não vira banner', () async {
      servidor.json('GET notificacoes', listaDeAvisosJson([]));
      final c = criar();
      await c.carregar();
      servidor.json(
        'GET notificacoes',
        listaDeAvisosJson([avisoJson(1, 'lembrete', lida: true)]),
      );
      await c.carregar(silencioso: true);

      expect(chegadas, isEmpty);
    });

    test('marcar lidas mostra na hora e manda um PATCH só', () async {
      servidor
        ..json(
          'GET notificacoes',
          listaDeAvisosJson([
            avisoJson(1, 'compra_aceita'),
            avisoJson(2, 'mensagem_chat'),
          ]),
        )
        ..json('PATCH notificacoes/mark-read', {'count': 2});
      final c = criar();
      await c.carregar();

      expect(await c.marcarLidas(), isTrue);

      expect(c.naoLidas, 0);
      expect(c.avisos.every((a) => a.lida), isTrue);
      expect(servidor.de('PATCH notificacoes/mark-read'), hasLength(1));
      // Sem nada a marcar, nem chama o servidor.
      expect(await c.marcarLidas(), isFalse);
      expect(servidor.de('PATCH notificacoes/mark-read'), hasLength(1));
    });

    test('se o servidor recusa, volta ao que era e diz por quê', () async {
      servidor
        ..json(
          'GET notificacoes',
          listaDeAvisosJson([avisoJson(1, 'compra_aceita')]),
        )
        ..erro('PATCH notificacoes/mark-read', 'Fora do ar.', status: 500);
      final c = criar();
      await c.carregar();

      expect(await c.marcarLidas(), isFalse);

      expect(c.naoLidas, 1);
      expect(c.avisos.single.lida, isFalse);
      expect(c.erroDeAcao, 'Fora do ar.');
      expect(c.marcando, isFalse);
    });

    test(
      'erro na primeira leitura é erro; depois, a leitura que falha cala',
      () async {
        servidor.erro('GET notificacoes', 'Sem conexão.', status: 500);
        final c = criar();
        await c.carregar();
        expect(c.estado, EstadoDaLista.erro);
        expect(c.erro, 'Sem conexão.');

        servidor.json(
          'GET notificacoes',
          listaDeAvisosJson([avisoJson(1, 'compra_aceita')]),
        );
        await c.carregar();
        expect(c.estado, EstadoDaLista.pronto);

        servidor.erro('GET notificacoes', 'Instável.', status: 500);
        await c.carregar(silencioso: true);
        expect(c.estado, EstadoDaLista.pronto);
        expect(c.avisos, hasLength(1));
      },
    );

    test(
      'resposta que não é a lista de avisos é erro, não tela vazia',
      () async {
        servidor.json('GET notificacoes', {'qualquer': 'coisa'});
        final c = criar();
        await c.carregar();

        expect(c.estado, EstadoDaLista.erro);
      },
    );

    test('a lista cheia diz que é o limite do servidor', () async {
      servidor.json(
        'GET notificacoes',
        listaDeAvisosJson([
          for (var i = 1; i <= 50; i++) avisoJson(i, 'lembrete', lida: true),
        ]),
      );
      final c = criar();
      await c.carregar();

      expect(c.comLimite, isTrue);
    });

    testWidgets(
      'consulta de tempos em tempos enquanto está à frente, e só então',
      (tester) async {
        servidor.json('GET notificacoes', listaDeAvisosJson([]));
        final c = criar(aCada: const Duration(seconds: 20));

        c.retomar();
        await tester.pump();
        expect(servidor.de('GET notificacoes'), hasLength(1));

        await tester.pump(const Duration(seconds: 20));
        expect(servidor.de('GET notificacoes'), hasLength(2));

        // Em segundo plano, para.
        c.pausar();
        await tester.pump(const Duration(seconds: 60));
        expect(servidor.de('GET notificacoes'), hasLength(2));

        // Ao voltar, lê na hora.
        c.retomar();
        await tester.pump();
        expect(servidor.de('GET notificacoes'), hasLength(3));
        c.pausar();
      },
    );
  });

  group('as preferências de aviso', () {
    PreferenciasDeAvisosController criar() {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      final c = PreferenciasDeAvisosController(PreferenciasApi(cliente));
      addTearDown(c.dispose);
      return c;
    }

    test('lê o catálogo do servidor', () async {
      servidor.json('GET preferencias', preferenciasJson());
      final c = criar();
      await c.carregar();

      expect(c.estado, EstadoDaLista.pronto);
      expect(c.categorias, hasLength(6));
      expect(c.categorias.last.podeDesligar, isFalse);
    });

    test(
      'desligar manda só a categoria que mudou e guarda a resposta',
      () async {
        servidor
          ..json('GET preferencias', preferenciasJson())
          ..json(
            'PATCH preferencias',
            preferenciasJson(desligadas: {'mensagem'}),
          );
        final c = criar();
        await c.carregar();

        expect(await c.alternar('mensagem', false), isTrue);

        final chamada = servidor.de('PATCH preferencias').single;
        expect(chamada.corpo, {
          'notificacoes': {'mensagem': false},
        });
        expect(
          c.categorias.firstWhere((x) => x.chave == 'mensagem').ligada,
          isFalse,
        );
        expect(c.salvando('mensagem'), isFalse);
      },
    );

    test('mostra o novo valor antes de o servidor responder', () async {
      servidor.json('GET preferencias', preferenciasJson());
      final c = criar();
      await c.carregar();
      servidor.rota('PATCH preferencias', (_) async {
        // Enquanto o servidor "pensa", a tela já mostra o valor novo.
        expect(
          c.categorias.firstWhere((x) => x.chave == 'pagamento').ligada,
          isFalse,
        );
        expect(c.salvando('pagamento'), isTrue);
        return jsonResposta(preferenciasJson(desligadas: {'pagamento'}));
      });

      await c.alternar('pagamento', false);
    });

    test('se o servidor recusa, o interruptor volta e diz por quê', () async {
      servidor
        ..json('GET preferencias', preferenciasJson())
        ..erro('PATCH preferencias', 'Não deu.', status: 400);
      final c = criar();
      await c.carregar();

      expect(await c.alternar('documento', false), isFalse);

      expect(
        c.categorias.firstWhere((x) => x.chave == 'documento').ligada,
        isTrue,
      );
      expect(c.erroDeAcao, 'Não deu.');
      expect(c.salvando('documento'), isFalse);
    });

    test('segurança e sistema nem chega a pedir para desligar', () async {
      servidor.json('GET preferencias', preferenciasJson());
      final c = criar();
      await c.carregar();

      expect(await c.alternar('sistema', false), isFalse);

      expect(servidor.de('PATCH preferencias'), isEmpty);
      expect(c.categorias.last.ligada, isTrue);
    });

    test(
      'categoria que não existe, ou já no valor pedido, não manda nada',
      () async {
        servidor.json('GET preferencias', preferenciasJson());
        final c = criar();
        await c.carregar();

        expect(await c.alternar('inexistente', false), isFalse);
        expect(await c.alternar('negocio', true), isTrue);
        expect(servidor.de('PATCH preferencias'), isEmpty);
      },
    );

    test('erro ao carregar vira estado de erro com a mensagem', () async {
      servidor.erro('GET preferencias', 'Sem sessão.', status: 401);
      final c = criar();
      await c.carregar();

      expect(c.estado, EstadoDaLista.erro);
      expect(c.erro, 'Sem sessão.');
    });
  });
}
