import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/endpoints/mensagens_api.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import 'package:rota_verde/features/mensagens/presentation/conversa_controller.dart';

import '../../support/dispositivos.dart';
import '../../support/mensagens_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;
  late ConversaController c;

  ConversaController criar() {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final controller = ConversaController(
      coletaId: 11,
      usuarioId: usuarioDoChat.id,
      api: MensagensApi(cliente),
    );
    addTearDown(controller.dispose);
    return controller;
  }

  setUp(() {
    servidor = ServidorDeMentira()
      ..json(
        'GET mensagens/11',
        aberturaJson([
          eventoJson(1, 'compra_aceita', 'A compra foi aceita.'),
          mensagemJson(2, texto: 'Bom dia!'),
          mensagemJson(
            3,
            remetenteId: 9,
            nome: 'Coop',
            texto: 'Bom dia, tudo bem?',
          ),
        ]),
      )
      ..json('POST mensagens/11/lida', {
        'ultimaLeituraEm': '2026-10-25T12:10:00.000Z',
        'leitura': [
          reciboJson(
            2,
            'Plasmar Embalagens',
            ultimaLeituraEm: '2026-10-25T12:00:00.000Z',
          ),
        ],
      });
    c = criar();
  });

  group('abrir', () {
    test('lê a conversa e guarda o último id', () async {
      expect(c.estado, EstadoDaLista.carregando);
      await c.abrir();
      expect(c.estado, EstadoDaLista.pronto);
      expect(c.mensagens.map((m) => m.id), [1, 2, 3]);
      expect(c.recibos.single.nome, 'Plasmar Embalagens');
      expect(c.truncado, isFalse);
      expect(c.vazia, isFalse);
      expect(c.intervaloAtual, const Duration(seconds: 5));
    });

    test('o servidor avisa que a conversa passou do teto', () async {
      servidor.json(
        'GET mensagens/11',
        aberturaJson([mensagemJson(1, texto: 'a')], truncado: true),
      );
      await c.abrir();
      expect(c.truncado, isTrue);
    });

    test('conversa vazia é pronta e vazia', () async {
      servidor.json('GET mensagens/11', aberturaJson([]));
      await c.abrir();
      expect(c.estado, EstadoDaLista.pronto);
      expect(c.vazia, isTrue);
    });

    test('quem não é parte da coleta lê o motivo do servidor', () async {
      servidor.erro(
        'GET mensagens/11',
        'Apenas os participantes da coleta têm acesso a esta conversa',
        status: 403,
      );
      await c.abrir();
      expect(c.estado, EstadoDaLista.erro);
      expect(c.erro, contains('Apenas os participantes'));
    });

    test('tentar de novo reabre', () async {
      servidor.erro('GET mensagens/11', 'caiu', status: 500);
      await c.abrir();
      expect(c.estado, EstadoDaLista.erro);
      servidor.json(
        'GET mensagens/11',
        aberturaJson([mensagemJson(1, texto: 'a')]),
      );
      await c.abrir();
      expect(c.estado, EstadoDaLista.pronto);
    });
  });

  group('o polling (buscarNovas)', () {
    setUp(() async {
      await c.abrir();
      servidor.chamadas.clear();
    });

    test('pede só o que veio depois da última mensagem', () async {
      servidor.json('GET mensagens/11/novas', novasJson([], ultimoId: 3));
      await c.buscarNovas();
      expect(servidor.de('GET mensagens/11/novas').single.consulta, {
        'depoisDe': '3',
      });
    });

    test(
      'acrescenta as novas, atualiza os recibos e volta ao ritmo rápido',
      () async {
        servidor.json(
          'GET mensagens/11/novas',
          novasJson(
            [mensagemJson(4, texto: 'Pode vir às 9h')],
            ultimoId: 4,
            leitura: [
              reciboJson(
                2,
                'Plasmar Embalagens',
                ultimaLeituraEm: '2026-10-25T13:00:00.000Z',
              ),
            ],
          ),
        );
        await c.buscarNovas();
        expect(c.mensagens.map((m) => m.id), [1, 2, 3, 4]);
        expect(
          c.recibos.single.ultimaLeituraEm,
          DateTime.utc(2026, 10, 25, 13).toLocal(),
        );
        expect(c.intervaloAtual, const Duration(seconds: 5));
      },
    );

    test('não duplica a mensagem que já está na lista', () async {
      servidor.json(
        'GET mensagens/11/novas',
        novasJson([mensagemJson(3, texto: 'repetida')], ultimoId: 3),
      );
      await c.buscarNovas();
      expect(c.mensagens.map((m) => m.id), [1, 2, 3]);
    });

    test('o intervalo recua com a conversa parada e para no teto', () async {
      servidor.json('GET mensagens/11/novas', novasJson([], ultimoId: 3));
      final intervalos = <int>[];
      for (var i = 0; i < 6; i++) {
        await c.buscarNovas();
        intervalos.add(c.intervaloAtual.inSeconds);
      }
      // Dois ciclos vazios antes de recuar; depois 10, 20 e o teto de 30.
      expect(intervalos, [5, 10, 20, 30, 30, 30]);
    });

    test('mensagem nova volta ao ritmo rápido', () async {
      servidor.json('GET mensagens/11/novas', novasJson([], ultimoId: 3));
      for (var i = 0; i < 3; i++) {
        await c.buscarNovas();
      }
      expect(c.intervaloAtual.inSeconds, 20);
      servidor.json(
        'GET mensagens/11/novas',
        novasJson([mensagemJson(4, texto: 'oi')], ultimoId: 4),
      );
      await c.buscarNovas();
      expect(c.intervaloAtual.inSeconds, 5);
    });

    test('lote cheio: pede de novo na hora, sem esperar o intervalo', () async {
      var chamadas = 0;
      servidor.rota('GET mensagens/11/novas', (req) {
        chamadas++;
        final depois = int.parse(req.url.queryParameters['depoisDe']!);
        final corpo = depois < 5
            ? novasJson(
                [mensagemJson(4, texto: 'a'), mensagemJson(5, texto: 'b')],
                ultimoId: 5,
                completo: false,
              )
            : novasJson([mensagemJson(6, texto: 'c')], ultimoId: 6);
        return http.Response.bytes(
          utf8.encode(jsonEncode(corpo)),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await c.buscarNovas();
      expect(chamadas, 2);
      expect(c.mensagens.map((m) => m.id), [1, 2, 3, 4, 5, 6]);
    });

    test('falha em silêncio: nada de erro na tela', () async {
      servidor.erro('GET mensagens/11/novas', 'caiu', status: 500);
      await c.buscarNovas();
      expect(c.estado, EstadoDaLista.pronto);
      expect(c.erro, isNull);
      expect(c.mensagens, hasLength(3));
    });

    test(
      'mensagem de outra pessoa, com o app à frente, marca a leitura',
      () async {
        servidor.json(
          'GET mensagens/11/novas',
          novasJson([mensagemJson(4, texto: 'oi')], ultimoId: 4),
        );
        await c.buscarNovas();
        await pumpEventQueue();
        expect(servidor.de('POST mensagens/11/lida'), hasLength(1));
      },
    );

    test('mensagem minha não marca leitura', () async {
      servidor.json(
        'GET mensagens/11/novas',
        novasJson([
          mensagemJson(4, remetenteId: 9, texto: 'enviada de outro aparelho'),
        ], ultimoId: 4),
      );
      await c.buscarNovas();
      await pumpEventQueue();
      expect(servidor.de('POST mensagens/11/lida'), isEmpty);
    });

    test('em segundo plano não marca leitura', () async {
      c.pausar();
      servidor.json(
        'GET mensagens/11/novas',
        novasJson([mensagemJson(4, texto: 'oi')], ultimoId: 4),
      );
      await c.buscarNovas();
      await pumpEventQueue();
      expect(servidor.de('POST mensagens/11/lida'), isEmpty);
    });

    test(
      'pausar para o polling e retomar marca a leitura e busca já',
      () async {
        c.pausar();
        expect(c.pausado, isTrue);
        servidor.json(
          'GET mensagens/11/novas',
          novasJson([mensagemJson(4, texto: 'chegou')], ultimoId: 4),
        );
        c.retomar();
        await pumpEventQueue();
        expect(c.pausado, isFalse);
        expect(servidor.de('POST mensagens/11/lida'), isNotEmpty);
        expect(c.mensagens.map((m) => m.id), contains(4));
      },
    );
  });

  group('enviar', () {
    setUp(() async {
      await c.abrir();
      servidor.chamadas.clear();
    });

    test(
      'POST com o texto sem as pontas, e a mensagem entra na lista',
      () async {
        servidor.json(
          'POST mensagens/11',
          mensagemJson(
            4,
            remetenteId: 9,
            nome: 'Coop',
            texto: 'Posso retirar às 9h?',
          ),
        );
        final ok = await c.enviar('  Posso retirar às 9h?  ');
        expect(ok, isTrue);
        expect(servidor.de('POST mensagens/11').single.corpo, {
          'texto': 'Posso retirar às 9h?',
        });
        expect(c.mensagens.last.id, 4);
        expect(c.enviando, isFalse);
        expect(c.erroDeEnvio, isNull);
      },
    );

    test('mensagem vazia nem sai', () async {
      expect(await c.enviar('   '), isFalse);
      expect(servidor.de('POST mensagens/11'), isEmpty);
    });

    test('a falha do servidor fica, e nada se perde', () async {
      servidor.erro(
        'POST mensagens/11',
        'Escreva uma mensagem ou anexe uma imagem.',
      );
      final ok = await c.enviar('oi');
      expect(ok, isFalse);
      expect(c.erroDeEnvio, 'Escreva uma mensagem ou anexe uma imagem.');
      expect(c.mensagens, hasLength(3));
      c.limparErroDeEnvio();
      expect(c.erroDeEnvio, isNull);
    });

    test('a mensagem que o polling já trouxe não entra duas vezes', () async {
      servidor.json(
        'POST mensagens/11',
        mensagemJson(
          3,
          remetenteId: 9,
          nome: 'Coop',
          texto: 'Bom dia, tudo bem?',
        ),
      );
      await c.enviar('Bom dia, tudo bem?');
      expect(c.mensagens.where((m) => m.id == 3), hasLength(1));
    });
  });

  group('anexar uma foto', () {
    setUp(() async {
      await c.abrir();
      servidor.chamadas.clear();
    });

    test('aceita a imagem e a mostra como pendente', () async {
      c.anexar(FotoEscolhida(bytes: pngMinimo, mime: 'image/png'));
      expect(c.anexoPendente, isNotNull);
      expect(c.anexoPendente!.nome, 'foto.png');
      expect(c.erroDoAnexo, isNull);
    });

    test('jpeg vira foto.jpg', () async {
      c.anexar(FotoEscolhida(bytes: pngMinimo));
      expect(c.anexoPendente!.nome, 'foto.jpg');
      expect(c.anexoPendente!.tipo, 'image/jpeg');
    });

    test('tipo que o servidor não aceita', () async {
      c.anexar(FotoEscolhida(bytes: pngMinimo, mime: 'image/gif'));
      expect(c.anexoPendente, isNull);
      expect(c.erroDoAnexo, 'Escolha uma imagem JPEG, PNG ou WebP.');
    });

    test('foto grande demais, com o aviso do servidor', () async {
      c.anexar(FotoEscolhida(bytes: Uint8List(2 * 1024 * 1024 + 64)));
      expect(c.anexoPendente, isNull);
      expect(
        c.erroDoAnexo,
        'A imagem deve ter no máximo 2 MB. Reduza a resolução e tente novamente.',
      );
    });

    test('remover limpa a foto e o aviso', () async {
      c.anexar(FotoEscolhida(bytes: pngMinimo));
      c.removerAnexo();
      expect(c.anexoPendente, isNull);
      c.falhouAoEscolher('Sem permissão.');
      expect(c.erroDoAnexo, 'Sem permissão.');
      c.removerAnexo();
      expect(c.erroDoAnexo, isNull);
    });

    test('enviar com a foto manda o anexo e guarda a imagem na mão', () async {
      servidor.json(
        'POST mensagens/11',
        mensagemJson(
          4,
          remetenteId: 9,
          nome: 'Coop',
          anexoTipo: 'image/png',
          anexoNome: 'foto.png',
        ),
      );
      c.anexar(FotoEscolhida(bytes: pngMinimo, mime: 'image/png'));
      final ok = await c.enviar('');
      expect(ok, isTrue);
      final corpo = servidor.de('POST mensagens/11').single.corpo as Map;
      expect(corpo.containsKey('texto'), isFalse);
      expect((corpo['anexo'] as Map)['tipo'], 'image/png');
      expect((corpo['anexo'] as Map)['nome'], 'foto.png');
      expect(
        (corpo['anexo'] as Map)['conteudo'],
        'data:image/png;base64,${base64Encode(pngMinimo)}',
      );
      expect(c.anexoPendente, isNull);
      // Não precisa buscar de volta a imagem que acabou de enviar.
      expect(c.anexoDe(4)!.situacao, SituacaoDoAnexo.pronto);
      expect(servidor.de('GET mensagens/anexo/4'), isEmpty);
    });

    test('a foto fica pendente se o envio falha', () async {
      servidor.erro('POST mensagens/11', 'A imagem deve ter no máximo 2 MB.');
      c.anexar(FotoEscolhida(bytes: pngMinimo));
      await c.enviar('');
      expect(c.anexoPendente, isNotNull);
    });
  });

  group('imagens das mensagens', () {
    test('cada imagem é buscada uma vez, à parte da lista', () async {
      servidor
        ..json(
          'GET mensagens/11',
          aberturaJson([
            mensagemJson(2, anexoTipo: 'image/png', anexoNome: 'a.png'),
            mensagemJson(3, texto: 'sem foto'),
            mensagemJson(4, anexoTipo: 'image/png', anexoNome: 'b.png'),
          ]),
        )
        ..json('GET mensagens/anexo/2', anexoJson(nome: 'a.png'))
        ..json('GET mensagens/anexo/4', anexoJson(nome: 'b.png'));
      await c.abrir();
      await pumpEventQueue();
      expect(c.anexoDe(2)!.situacao, SituacaoDoAnexo.pronto);
      expect(c.anexoDe(2)!.anexo!.nome, 'a.png');
      expect(c.anexoDe(3), isNull);
      expect(c.anexoDe(4)!.situacao, SituacaoDoAnexo.pronto);
      expect(servidor.de('GET mensagens/anexo/2'), hasLength(1));
      expect(servidor.de('GET mensagens/anexo/4'), hasLength(1));
    });

    test('a imagem que falha pode ser pedida de novo', () async {
      servidor.json(
        'GET mensagens/11',
        aberturaJson([mensagemJson(2, anexoTipo: 'image/png')]),
      );
      servidor.erro('GET mensagens/anexo/2', 'caiu', status: 500);
      await c.abrir();
      await pumpEventQueue();
      expect(c.anexoDe(2)!.situacao, SituacaoDoAnexo.falhou);

      servidor.json('GET mensagens/anexo/2', anexoJson());
      c.recarregarAnexo(2);
      expect(c.anexoDe(2)!.situacao, SituacaoDoAnexo.carregando);
      await pumpEventQueue();
      expect(c.anexoDe(2)!.situacao, SituacaoDoAnexo.pronto);
    });

    test('conteúdo que não é imagem conta como falha', () async {
      servidor.json(
        'GET mensagens/11',
        aberturaJson([mensagemJson(2, anexoTipo: 'image/png')]),
      );
      servidor.json('GET mensagens/anexo/2', {
        'tipo': 'image/png',
        'nome': 'x',
        'conteudo': 'data:text/html;base64,AAAA',
      });
      await c.abrir();
      await pumpEventQueue();
      expect(c.anexoDe(2)!.situacao, SituacaoDoAnexo.falhou);
    });
  });

  group('buscar na conversa', () {
    setUp(() async {
      await c.abrir();
    });

    test('filtra as mensagens carregadas, sem diferenciar maiúsculas', () {
      c.buscar('  BOM DIA ');
      expect(c.buscando, isTrue);
      expect(c.termo, 'BOM DIA');
      expect(c.visiveis.map((m) => m.id), [2, 3]);
      c.buscar('tudo bem');
      expect(c.visiveis.map((m) => m.id), [3]);
    });

    test('sem achar nada, a lista é vazia (e a conversa não)', () {
      c.buscar('xyz');
      expect(c.visiveis, isEmpty);
      expect(c.vazia, isFalse);
    });

    test('limpar a busca devolve a conversa inteira', () {
      c.buscar('bom');
      c.buscar('');
      expect(c.buscando, isFalse);
      expect(c.visiveis, hasLength(3));
    });

    test('a busca procura também no texto das linhas do sistema', () {
      c.buscar('aceita');
      expect(c.visiveis.map((m) => m.id), [1]);
    });

    test('a busca não chama o servidor', () {
      servidor.chamadas.clear();
      c.buscar('bom');
      expect(servidor.chamadas, isEmpty);
    });
  });

  test('depois de descartado não busca, não notifica nem agenda', () async {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final descartado = ConversaController(
      coletaId: 11,
      usuarioId: usuarioDoChat.id,
      api: MensagensApi(cliente),
    );
    await descartado.abrir();
    descartado.dispose();
    servidor.chamadas.clear();
    await descartado.buscarNovas();
    descartado.pausar();
    expect(servidor.chamadas, isEmpty);
  });

  test('sem abrir, retomar não busca nada', () async {
    c.pausar();
    c.retomar();
    await pumpEventQueue();
    expect(servidor.chamadas, isEmpty);
  });
}
