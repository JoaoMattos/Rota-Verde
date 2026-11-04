import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/fila/acao_na_fila.dart';
import 'package:rota_verde/core/fila/fila_de_acoes.dart';

import '../../support/fila_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;
  late MontagemDaFila m;
  late FilaDeAcoes fila;

  setUp(() {
    servidor = ServidorDeMentira();
    m = MontagemDaFila.criar(servidor);
    fila = m.fila;
    addTearDown(m.encerrar);
  });

  Future<AcaoNaFila> mensagem(String texto, {int coleta = 12}) =>
      fila.enfileirar(
        tipo: TipoDeAcao.mensagem,
        coletaId: coleta,
        titulo: 'Mensagem',
        detalhe: 'Plasmar · "$texto"',
        metodo: 'POST',
        caminho: 'mensagens/$coleta',
        corpo: {'texto': texto},
      );

  Future<AcaoNaFila> confirmar({int coleta = 7}) => fila.enfileirar(
    tipo: TipoDeAcao.confirmarRecebimento,
    coletaId: coleta,
    titulo: 'Confirmar recebimento',
    detalhe: 'Lote um · com foto',
    metodo: 'PATCH',
    caminho: 'compras/$coleta/finalizar-entrega',
    corpo: {
      'fotos': ['data:image/jpeg;base64,AAAA'],
    },
  );

  Future<AcaoNaFila> iniciar({int coleta = 9}) => fila.enfileirar(
    tipo: TipoDeAcao.iniciarViagem,
    coletaId: coleta,
    titulo: 'Iniciar viagem',
    detalhe: 'Aparas',
    metodo: 'PATCH',
    caminho: 'coletas/$coleta/status',
    corpo: {'action': 'start_transit'},
  );

  void semConexao(String rota) =>
      servidor.rota(rota, (_) => throw http.ClientException('sem rede'));

  group('guardar', () {
    test('a ação ganha um código único e é gravada no aparelho', () async {
      m.conexao.registrarFalhaDeRede();
      await fila.abrir(1);
      final a = await mensagem('oi');

      expect(a.id, matches(RegExp(r'^[A-Za-z0-9_-]{16,64}$')));
      expect(a.estado, EstadoDaAcao.naFila);
      expect(fila.acoes, [a]);
      final gravado = AcaoNaFila.decodificar(m.armazenamento.arquivos[1]);
      expect(gravado.single.id, a.id);
      expect(gravado.single.corpo, {'texto': 'oi'});
    });

    test('o código real é longo e não se repete', () async {
      final ids = <String>{};
      final real = FilaDeAcoes(
        client: m.cliente,
        armazenamento: m.armazenamento,
        conexao: m.conexao,
      );
      addTearDown(real.dispose);
      await real.abrir(1);
      m.conexao.registrarFalhaDeRede();
      for (var i = 0; i < 200; i++) {
        final a = await real.enfileirar(
          tipo: TipoDeAcao.mensagem,
          coletaId: 1,
          titulo: 't',
          detalhe: 'd',
          metodo: 'POST',
          caminho: 'mensagens/1',
        );
        expect(a.id, matches(RegExp(r'^[A-Za-z0-9_-]{16,64}$')));
        ids.add(a.id);
      }
      expect(ids, hasLength(200));
    });

    test(
      'confirmar e iniciar valem uma vez por coleta; mensagem não',
      () async {
        await fila.abrir(1);
        m.conexao.registrarFalhaDeRede();

        final c1 = await confirmar();
        final c2 = await confirmar();
        expect(c2.id, c1.id);
        final i1 = await iniciar();
        final i2 = await iniciar();
        expect(i2.id, i1.id);
        await mensagem('a');
        await mensagem('a');

        expect(fila.acoes, hasLength(4));
        expect(fila.temPendente(7, TipoDeAcao.confirmarRecebimento), isTrue);
        expect(fila.temPendente(8, TipoDeAcao.confirmarRecebimento), isFalse);
      },
    );

    test(
      'se o disco falha, não promete: lança e a fila fica como estava',
      () async {
        await fila.abrir(1);
        await mensagem('antes');
        m.armazenamento.falharAoGravar = true;

        await expectLater(mensagem('depois'), throwsA(isA<FilaIndisponivel>()));

        expect(fila.acoes.map((a) => a.detalhe), ['Plasmar · "antes"']);
      },
    );

    test('sem conta aberta, não guarda', () async {
      await expectLater(mensagem('oi'), throwsA(isA<FilaIndisponivel>()));
    });
  });

  group('enviar', () {
    test('envia a requisição guardada com o código da ação', () async {
      servidor.json('POST mensagens/12', {'id': 5}, status: 201);
      await fila.abrir(1);
      final a = await mensagem('oi');
      await fila.enviarAgora();

      final chamadas = servidor.de('POST mensagens/12').toList();
      expect(chamadas, hasLength(1));
      expect(chamadas.single.corpo, {'texto': 'oi'});
      expect(fila.acoes, isEmpty);
      // O arquivo também ficou vazio.
      expect(AcaoNaFila.decodificar(m.armazenamento.arquivos[1]), isEmpty);
      expect(a.id, isNotEmpty);
    });

    test('o cabeçalho Idempotency-Key é o código da ação', () async {
      String? visto;
      servidor.rota('POST mensagens/12', (r) {
        visto = r.headers['Idempotency-Key'];
        return jsonResposta({'id': 1}, status: 201);
      });
      await fila.abrir(1);
      final a = await mensagem('oi');
      await fila.enviarAgora();
      expect(visto, a.id);
    });

    test('manda na ordem, uma de cada vez, e avisa cada conclusão', () async {
      final ordem = <String>[];
      var emVoo = 0;
      var maximoEmVoo = 0;
      Future<http.Response> atender(String nome) async {
        emVoo++;
        if (emVoo > maximoEmVoo) maximoEmVoo = emVoo;
        ordem.add(nome);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        emVoo--;
        return jsonResposta({'ok': true});
      }

      servidor
        ..rota('POST mensagens/12', (_) => atender('mensagem'))
        ..rota('PATCH compras/7/finalizar-entrega', (_) => atender('receber'))
        ..rota('PATCH coletas/9/status', (_) => atender('iniciar'));
      final concluidas = <String>[];
      final sub = fila.concluidas.listen((a) => concluidas.add(a.titulo));
      addTearDown(sub.cancel);

      await fila.abrir(1);
      m.conexao.registrarFalhaDeRede();
      await mensagem('a');
      await confirmar();
      await iniciar();
      m.conexao.registrarContato();
      // A conexão voltou e a fila já começou a enviar; esperar o mesmo envio.
      await fila.enviarAgora();
      // Os avisos de conclusão chegam por um fluxo: deixa o último chegar.
      await pumpEventQueue();

      expect(ordem, ['mensagem', 'receber', 'iniciar']);
      expect(maximoEmVoo, 1);
      expect(concluidas, [
        'Mensagem',
        'Confirmar recebimento',
        'Iniciar viagem',
      ]);
      expect(fila.acoes, isEmpty);
    });

    test(
      'duas chamadas ao mesmo tempo não mandam a mesma ação duas vezes',
      () async {
        servidor.json('POST mensagens/12', {'id': 1}, status: 201);
        await fila.abrir(1);
        await mensagem('oi');

        await Future.wait([fila.enviarAgora(), fila.enviarAgora()]);

        expect(servidor.de('POST mensagens/12'), hasLength(1));
      },
    );
  });

  group('sem conexão', () {
    test(
      'fica na fila, sem gastar tentativa e marcando "sem conexão"',
      () async {
        semConexao('POST mensagens/12');
        await fila.abrir(1);
        final a = await mensagem('oi');
        await fila.enviarAgora();

        final atual = fila.acoes.single;
        expect(atual.id, a.id);
        expect(atual.estado, EstadoDaAcao.naFila);
        expect(atual.incerta, isTrue);
        expect(atual.tentativas, 0);
        expect(m.conexao.semConexao, isTrue);
      },
    );

    test(
      'com o servidor fora do ar, não tenta de novo até a conexão voltar',
      () async {
        semConexao('POST mensagens/12');
        await fila.abrir(1);
        await mensagem('oi');
        await fila.enviarAgora();
        final antes = servidor.de('POST mensagens/12').length;

        await fila.enviarAgora();
        await fila.enviarAgora();

        expect(servidor.de('POST mensagens/12').length, antes);
      },
    );

    test(
      'quando o servidor volta a responder, envia sozinha com o MESMO código',
      () async {
        final codigos = <String?>[];
        var noAr = false;
        servidor
          ..rota('POST mensagens/12', (r) {
            codigos.add(r.headers['Idempotency-Key']);
            if (!noAr) throw http.ClientException('sem rede');
            return jsonResposta({'id': 1}, status: 201);
          })
          ..json('GET health', {'status': 'ok'});
        await fila.abrir(1);
        final a = await mensagem('oi');
        await fila.enviarAgora();
        expect(fila.acoes, hasLength(1));

        noAr = true;
        await m.conexao.sondar();
        await pumpEventQueue(times: 100);

        expect(codigos, [a.id, a.id]);
        expect(fila.acoes, isEmpty);
        expect(m.conexao.semConexao, isFalse);
      },
    );

    test(
      'a conexão cai DEPOIS de o servidor executar: o reenvio não duplica',
      () async {
        final idempotente =
            ServidorIdempotenteDeMentira(servidor, 'POST mensagens/12')
              ..ligar()
              ..perdasDeResposta = 1;
        servidor.json('GET health', {'status': 'ok'});
        await fila.abrir(1);
        await mensagem('oi');

        await fila.enviarAgora();
        // A resposta se perdeu: a ação segue na fila, e o servidor já executou.
        expect(fila.acoes, hasLength(1));
        expect(idempotente.execucoes, 1);

        await m.conexao.sondar();
        await pumpEventQueue(times: 100);

        expect(idempotente.execucoes, 1, reason: 'executou uma vez só');
        expect(fila.acoes, isEmpty);
      },
    );
  });

  group('o servidor recusa', () {
    test('a ação vira "falhou" com o motivo, e as outras seguem', () async {
      servidor
        ..erro('POST mensagens/12', 'A imagem deve ter no máximo 2 MB.')
        ..json('PATCH coletas/9/status', {'ok': true});
      await fila.abrir(1);
      await mensagem('com imagem');
      await iniciar();
      await fila.enviarAgora();

      expect(fila.falhas.single.motivo, 'A imagem deve ter no máximo 2 MB.');
      expect(fila.acoes, hasLength(1));
      expect(servidor.de('PATCH coletas/9/status'), hasLength(1));
    });

    test('uma falha não é reenviada sozinha, só com "Tentar"', () async {
      servidor.erro('POST mensagens/12', 'recusada');
      await fila.abrir(1);
      final a = await mensagem('oi');
      await fila.enviarAgora();
      await fila.enviarAgora();
      expect(servidor.de('POST mensagens/12'), hasLength(1));

      servidor.json('POST mensagens/12', {'id': 1}, status: 201);
      await fila.tentarDeNovo(a.id);

      expect(servidor.de('POST mensagens/12'), hasLength(2));
      expect(fila.acoes, isEmpty);
    });

    test('descartar tira a ação e o arquivo a acompanha', () async {
      servidor.erro('POST mensagens/12', 'recusada');
      await fila.abrir(1);
      final a = await mensagem('oi');
      await fila.enviarAgora();

      await fila.descartar(a.id);

      expect(fila.acoes, isEmpty);
      expect(AcaoNaFila.decodificar(m.armazenamento.arquivos[1]), isEmpty);
    });

    test('erro 500 espera e tenta de novo; depois de cinco, desiste', () async {
      servidor.erro('POST mensagens/12', 'caiu', status: 500);
      await fila.abrir(1);
      await mensagem('oi');
      // A primeira tentativa sai ao guardar a ação; as outras vêm em seguida.
      await fila.enviarAgora();
      expect(fila.acoes.single.estado, EstadoDaAcao.naFila);

      for (var i = 0; i < 3; i++) {
        await fila.enviarAgora();
        expect(fila.acoes.single.estado, EstadoDaAcao.naFila);
      }
      await fila.enviarAgora();

      expect(fila.falhas.single.motivo, contains('Tente de novo mais tarde'));
    });

    test('"a original ainda está em andamento" espera, não acusa erro', () async {
      servidor.erro(
        'POST mensagens/12',
        'A requisição original ainda está em andamento. Tente de novo em instantes.',
        status: 409,
      );
      await fila.abrir(1);
      await mensagem('oi');
      await fila.enviarAgora();

      expect(fila.acoes.single.estado, EstadoDaAcao.naFila);
      expect(fila.falhas, isEmpty);
    });

    test('sessão expirada (401) mantém a ação na fila', () async {
      servidor.erro('POST mensagens/12', 'expirou', status: 401);
      await fila.abrir(1);
      await mensagem('oi');
      await fila.enviarAgora();

      expect(fila.acoes.single.estado, EstadoDaAcao.naFila);
    });
  });

  group('recusa depois de uma tentativa incerta', () {
    test('recebimento já concluído no servidor vale como concluído', () async {
      servidor
        ..rota(
          'PATCH compras/7/finalizar-entrega',
          (_) => throw http.ClientException('sem rede'),
        )
        ..json('GET health', {'status': 'ok'});
      await fila.abrir(1);
      await confirmar();
      await fila.enviarAgora();
      expect(fila.acoes.single.incerta, isTrue);

      // Na volta, o servidor (sem chave única) recusa repetir, porque a
      // primeira tentativa tinha chegado: a coleta já está finalizada.
      servidor
        ..erro(
          'PATCH compras/7/finalizar-entrega',
          'Não é possível finalizar entrega no status atual (finalizada)',
        )
        ..json('GET coletas/7', {'id': 7, 'status': 'finalizada'});
      await m.conexao.sondar();
      await pumpEventQueue(times: 100);

      expect(fila.acoes, isEmpty);
    });

    test('se a coleta NÃO está concluída, a recusa é verdadeira', () async {
      servidor
        ..rota(
          'PATCH compras/7/finalizar-entrega',
          (_) => throw http.ClientException('sem rede'),
        )
        ..json('GET health', {'status': 'ok'});
      await fila.abrir(1);
      await confirmar();
      await fila.enviarAgora();

      servidor
        ..erro('PATCH compras/7/finalizar-entrega', 'Pagamento não confirmado.')
        ..json('GET coletas/7', {'id': 7, 'status': 'em_transito'});
      await m.conexao.sondar();
      await pumpEventQueue(times: 100);

      expect(fila.falhas.single.motivo, 'Pagamento não confirmado.');
    });

    test(
      'sem conseguir conferir, a ação espera em vez de acusar erro',
      () async {
        servidor.rota(
          'PATCH coletas/9/status',
          (_) => throw http.ClientException('sem rede'),
        );
        await fila.abrir(1);
        await iniciar();
        await fila.enviarAgora();

        servidor
          ..erro('PATCH coletas/9/status', 'Já está em trânsito.')
          ..rota(
            'GET coletas/9',
            (_) => throw http.ClientException('sem rede'),
          );
        m.conexao.registrarContato();
        await pumpEventQueue(times: 100);

        expect(fila.falhas, isEmpty);
        expect(fila.acoes.single.estado, EstadoDaAcao.naFila);
      },
    );

    test(
      'a recusa de uma ação que NÃO é incerta nem confere a coleta',
      () async {
        servidor.erro(
          'PATCH compras/7/finalizar-entrega',
          'Pagamento pendente.',
        );
        await fila.abrir(1);
        await confirmar();
        await fila.enviarAgora();

        expect(servidor.de('GET coletas/7'), isEmpty);
        expect(fila.falhas.single.motivo, 'Pagamento pendente.');
      },
    );
  });

  group('guardado no aparelho', () {
    test('quem reabre o app encontra a fila, na ordem', () async {
      m.conexao.registrarFalhaDeRede();
      await fila.abrir(1);
      await mensagem('primeira');
      await mensagem('segunda');

      final segunda = MontagemDaFila.criar(
        servidor,
        armazenamento: m.armazenamento,
      );
      addTearDown(segunda.encerrar);
      segunda.conexao.registrarFalhaDeRede();
      await segunda.fila.abrir(1);

      expect(segunda.fila.acoes.map((a) => a.detalhe), [
        'Plasmar · "primeira"',
        'Plasmar · "segunda"',
      ]);
    });

    test(
      'a ação que estava "enviando" volta incerta (pode ter chegado)',
      () async {
        m.conexao.registrarFalhaDeRede();
        await fila.abrir(1);
        final a = await mensagem('oi');
        // O app foi encerrado no meio do envio.
        m.armazenamento.arquivos[1] = AcaoNaFila.codificar([
          a.copiarCom(estado: EstadoDaAcao.enviando),
        ]);

        final outra = MontagemDaFila.criar(
          servidor,
          armazenamento: m.armazenamento,
        );
        addTearDown(outra.encerrar);
        outra.conexao.registrarFalhaDeRede();
        await outra.fila.abrir(1);

        expect(outra.fila.acoes.single.estado, EstadoDaAcao.naFila);
        expect(outra.fila.acoes.single.incerta, isTrue);
        expect(outra.fila.acoes.single.id, a.id);
      },
    );

    test(
      'a fila é por conta: a de outra pessoa nunca é lida nem enviada',
      () async {
        servidor.json('POST mensagens/12', {'id': 1}, status: 201);
        m.armazenamento.arquivos[2] = AcaoNaFila.codificar([
          AcaoNaFila(
            id: 'a' * 20,
            usuarioId: 2,
            tipo: TipoDeAcao.mensagem,
            coletaId: 12,
            titulo: 'Mensagem',
            detalhe: 'da outra pessoa',
            metodo: 'POST',
            caminho: 'mensagens/12',
            corpo: const {'texto': 'segredo'},
            criadaEm: DateTime.utc(2026, 10, 26),
          ),
        ]);

        await fila.abrir(1);
        await fila.enviarAgora();

        expect(fila.acoes, isEmpty);
        expect(servidor.chamadas, isEmpty);
        // E o arquivo dela continua lá.
        expect(m.armazenamento.arquivos[2], isNotNull);
      },
    );

    test(
      'um arquivo de outra conta com o id trocado também é ignorado',
      () async {
        // Defesa: mesmo que um arquivo traga ações de outra conta, só valem as
        // da conta aberta.
        m.armazenamento.arquivos[1] = AcaoNaFila.codificar([
          AcaoNaFila(
            id: 'b' * 20,
            usuarioId: 99,
            tipo: TipoDeAcao.mensagem,
            coletaId: 12,
            titulo: 'Mensagem',
            detalhe: '',
            metodo: 'POST',
            caminho: 'mensagens/12',
            corpo: const {'texto': 'x'},
            criadaEm: DateTime.utc(2026, 10, 26),
          ),
        ]);
        await fila.abrir(1);
        expect(fila.acoes, isEmpty);
      },
    );

    test('arquivo estragado não trava: o que não se lê é ignorado', () async {
      m.armazenamento.arquivos[1] = '{ isso não é json';
      await fila.abrir(1);
      expect(fila.acoes, isEmpty);

      m.armazenamento.arquivos[1] =
          '{"versao":1,"acoes":[1,"x",{"id":"só isso"}]}';
      final outra = MontagemDaFila.criar(
        servidor,
        armazenamento: m.armazenamento,
      );
      addTearDown(outra.encerrar);
      await outra.fila.abrir(1);
      expect(outra.fila.acoes, isEmpty);
    });

    test('fechar (sessão expirou) solta a memória e deixa o arquivo', () async {
      m.conexao.registrarFalhaDeRede();
      await fila.abrir(1);
      await mensagem('oi');

      fila.fechar();

      expect(fila.acoes, isEmpty);
      expect(AcaoNaFila.decodificar(m.armazenamento.arquivos[1]), hasLength(1));
      // Quem volta com a mesma conta retoma.
      await fila.abrir(1);
      expect(fila.acoes, hasLength(1));
    });

    test('sair da conta descarta a fila e o arquivo', () async {
      m.conexao.registrarFalhaDeRede();
      await fila.abrir(1);
      await mensagem('oi');

      await fila.descartarTudo();
      await pumpEventQueue();

      expect(fila.acoes, isEmpty);
      expect(m.armazenamento.arquivos.containsKey(1), isFalse);
      expect(m.armazenamento.apagados, [1]);
      expect(fila.usuarioId, isNull);
    });

    test(
      'trocar de conta abre a fila da nova e deixa a antiga no arquivo',
      () async {
        m.conexao.registrarFalhaDeRede();
        await fila.abrir(1);
        await mensagem('da um');

        await fila.abrir(2);

        expect(fila.acoes, isEmpty);
        expect(fila.usuarioId, 2);
        expect(m.armazenamento.arquivos.containsKey(1), isTrue);
      },
    );
  });

  group('AcaoNaFila', () {
    test('vai e volta do JSON sem perder nada', () {
      final a = AcaoNaFila(
        id: 'c' * 20,
        usuarioId: 3,
        tipo: TipoDeAcao.confirmarRecebimento,
        coletaId: 5,
        titulo: 'Confirmar recebimento',
        detalhe: 'Lote · com foto',
        metodo: 'PATCH',
        caminho: 'compras/5/finalizar-entrega',
        corpo: const {
          'quantidadeRealKg': 1184.5,
          'fotos': ['data:image/png;base64,AAA'],
        },
        criadaEm: DateTime.utc(2026, 10, 26, 13, 5),
        estado: EstadoDaAcao.falhou,
        tentativas: 2,
        incerta: true,
        motivo: 'recusada',
      );
      final b = AcaoNaFila.decodificar(AcaoNaFila.codificar([a])).single;

      expect(b.id, a.id);
      expect(b.usuarioId, 3);
      expect(b.tipo, TipoDeAcao.confirmarRecebimento);
      expect(b.coletaId, 5);
      expect(b.titulo, a.titulo);
      expect(b.detalhe, a.detalhe);
      expect(b.metodo, 'PATCH');
      expect(b.caminho, a.caminho);
      expect(b.corpo, a.corpo);
      expect(b.criadaEm.toUtc(), a.criadaEm);
      expect(b.estado, EstadoDaAcao.falhou);
      expect(b.tentativas, 2);
      expect(b.incerta, isTrue);
      expect(b.motivo, 'recusada');
    });

    test('tipo desconhecido não vira um tipo por palpite', () {
      expect(TipoDeAcao.doCodigo('pagar'), isNull);
      expect(TipoDeAcao.doCodigo(null), isNull);
      expect(EstadoDaAcao.doCodigo('qualquer'), isNull);
    });
  });
}
