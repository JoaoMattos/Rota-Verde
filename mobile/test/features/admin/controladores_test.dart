import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/api_exceptions.dart';
import 'package:rota_verde/core/api/endpoints/admin_api.dart';
import 'package:rota_verde/features/admin/data/logs.dart';
import 'package:rota_verde/features/admin/data/pagina.dart';
import 'package:rota_verde/features/admin/data/pedidos.dart';
import 'package:rota_verde/features/admin/presentation/acoes_da_conta_controller.dart';
import 'package:rota_verde/features/admin/presentation/consulta_admin.dart';
import 'package:rota_verde/features/admin/presentation/documentos_do_pedido_admin.dart';
import 'package:rota_verde/features/admin/presentation/exportacao_admin.dart';
import 'package:rota_verde/features/admin/presentation/processos_controller.dart';

import '../../support/admin_de_mentira.dart';
import '../../support/dispositivos.dart';
import '../../support/servidor_de_mentira.dart';

class _Falha extends ApiException {
  const _Falha(super.message, int status) : super(statusCode: status);
}

void main() {
  group('uma leitura única do painel', () {
    late List<Object?> respostas;
    late int chamadas;

    ConsultaAdmin<int> consulta({
      Future<dynamic> Function()? buscar,
      DateTime Function()? agora,
    }) => ConsultaAdmin<int>(
      buscar:
          buscar ??
          () async {
            chamadas++;
            final r = respostas.removeAt(0);
            if (r is Exception) throw r;
            return r;
          },
      ler: (j) => (j as Map)['n'] as int,
      agora: agora ?? () => DateTime(2026, 10, 26, 15),
    );

    setUp(() {
      respostas = [];
      chamadas = 0;
    });

    test('carrega, guarda os dados e a hora da leitura', () async {
      respostas = [
        {'n': 7},
      ];
      final c = consulta();
      expect(c.estado, EstadoDaConsulta.carregando);
      await c.carregar();
      expect(c.estado, EstadoDaConsulta.pronto);
      expect(c.dados, 7);
      expect(c.atualizadoEm, DateTime(2026, 10, 26, 15));
      expect(c.erro, isNull);
      c.dispose();
    });

    test(
      'falha sem nada para mostrar vira erro, com a mensagem do servidor',
      () async {
        respostas = [const ApiException('Banco fora do ar.', statusCode: 500)];
        final c = consulta();
        await c.carregar();
        expect(c.estado, EstadoDaConsulta.erro);
        expect(c.erro, 'Banco fora do ar.');
        expect(c.dados, isNull);
        c.dispose();
      },
    );

    test('erro que não é da API usa a mensagem padrão', () async {
      respostas = [Exception('x')];
      final c = consulta();
      await c.carregar();
      expect(c.erro, 'Não foi possível carregar. Tente novamente.');
      c.dispose();
    });

    test(
      '403: sem acesso, e nenhum dado de administração fica na memória',
      () async {
        respostas = [
          {'n': 1},
          const _Falha('Acesso restrito a administradores.', 403),
        ];
        final c = consulta();
        await c.carregar();
        expect(c.dados, 1);
        await c.carregar();
        expect(c.estado, EstadoDaConsulta.semAcesso);
        expect(c.semAcesso, isTrue);
        expect(c.dados, isNull);
        expect(c.erro, 'Acesso restrito a administradores.');
        c.dispose();
      },
    );

    test('sem acesso, a atualização automática não insiste', () async {
      respostas = [const _Falha('Não.', 403)];
      final c = consulta();
      await c.carregar();
      await c.carregar(silencioso: true);
      expect(chamadas, 1);
      c.dispose();
    });

    test('quem ganhou o acesso depois pode tentar de novo', () async {
      respostas = [
        const _Falha('Não.', 403),
        {'n': 3},
      ];
      final c = consulta();
      await c.carregar();
      await c.carregar();
      expect(c.estado, EstadoDaConsulta.pronto);
      expect(c.dados, 3);
      c.dispose();
    });

    test('atualização silenciosa que falha mantém os dados e avisa', () async {
      respostas = [
        {'n': 1},
        const ApiException('Sem sinal.'),
        {'n': 2},
      ];
      final c = consulta();
      await c.carregar();
      await c.carregar(silencioso: true);
      expect(c.estado, EstadoDaConsulta.pronto);
      expect(c.dados, 1);
      expect(c.erroDaAtualizacao, 'Sem sinal.');
      expect(c.erro, isNull);
      await c.carregar(silencioso: true);
      expect(c.dados, 2);
      expect(c.erroDaAtualizacao, isNull);
      c.dispose();
    });

    test(
      'a atualização silenciosa não troca a tela por "carregando"',
      () async {
        respostas = [
          {'n': 1},
          {'n': 2},
        ];
        final c = consulta();
        await c.carregar();
        final estados = <EstadoDaConsulta>[];
        c.addListener(() => estados.add(c.estado));
        await c.carregar(silencioso: true);
        expect(estados, isNotEmpty);
        expect(estados, everyElement(EstadoDaConsulta.pronto));
        expect(c.dados, 2);
        c.dispose();
      },
    );

    test('formato inesperado vira erro de formato, não exceção', () async {
      respostas = [
        {'outra': 'coisa'},
      ];
      final c = ConsultaAdmin<int>(
        buscar: () async => respostas.removeAt(0),
        ler: (j) => (j as Map)['n'] as int,
      );
      await c.carregar();
      expect(c.estado, EstadoDaConsulta.erro);
      expect(c.erro, contains('formato que o aplicativo não entende'));
      c.dispose();
    });

    test('resposta atrasada de uma leitura antiga não vence a nova', () async {
      final primeira = Completer<dynamic>();
      final segunda = Completer<dynamic>();
      final filas = [primeira, segunda];
      final c = ConsultaAdmin<int>(
        buscar: () => filas.removeAt(0).future,
        ler: (j) => (j as Map)['n'] as int,
      );
      final a = c.carregar();
      final b = c.carregar();
      segunda.complete({'n': 2});
      await b;
      primeira.complete({'n': 1});
      await a;
      expect(c.dados, 2);
      c.dispose();
    });

    test('descartar no meio da leitura não notifica nem quebra', () async {
      final saida = Completer<dynamic>();
      final c = ConsultaAdmin<int>(
        buscar: () => saida.future,
        ler: (j) => (j as Map)['n'] as int,
      );
      final lendo = c.carregar();
      c.dispose();
      saida.complete({'n': 1});
      await lendo;
      expect(c.dados, isNull);
    });
  });

  group('uma lista paginada do painel', () {
    late List<Map<String, Object?>> pedidosFeitos;
    late List<Object> respostas;

    ListaAdminController<PedidoResumo> lista({
      Map<String, Object?> filtros = const {'busca': 'plasmar'},
    }) => ListaAdminController<PedidoResumo>(
      buscar: (f) async {
        pedidosFeitos.add(f);
        final r = respostas.removeAt(0);
        if (r is Exception) throw r;
        return r;
      },
      ler: (j) => PaginaAdmin.fromJson(j, PedidoResumo.fromJson),
      filtros: filtros,
      tamanho: 2,
      agora: () => DateTime(2026, 10, 26, 15),
    );

    setUp(() {
      pedidosFeitos = [];
      respostas = [];
    });

    test('a primeira página leva os filtros, a página 1 e o tamanho', () async {
      respostas = [
        pedidosJson([pedidoJson(1), pedidoJson(2)], total: 3),
      ];
      final c = lista();
      await c.carregar();
      expect(pedidosFeitos.single, {
        'busca': 'plasmar',
        'pagina': 1,
        'tamanho': 2,
      });
      expect(c.estado, EstadoDaConsulta.pronto);
      expect(c.itens, hasLength(2));
      expect(c.total, 3);
      expect(c.temMais, isTrue);
      expect(c.fichas['aguardando_pagamento'], 2);
      expect(c.atualizadoEm, DateTime(2026, 10, 26, 15));
      c.dispose();
    });

    test('carregar mais acrescenta a próxima página e para no fim', () async {
      respostas = [
        pedidosJson([pedidoJson(1), pedidoJson(2)], total: 3),
        pedidosJson([pedidoJson(3)], total: 3, pagina: 2),
      ];
      final c = lista();
      await c.carregar();
      await c.carregarMais();
      expect(pedidosFeitos.last['pagina'], 2);
      expect(c.itens.map((p) => p.id), [1, 2, 3]);
      expect(c.temMais, isFalse);
      await c.carregarMais();
      expect(pedidosFeitos, hasLength(2), reason: 'não há mais o que pedir');
      c.dispose();
    });

    test('aplicar filtros volta à primeira página', () async {
      respostas = [
        pedidosJson([pedidoJson(1), pedidoJson(2)], total: 3),
        pedidosJson([pedidoJson(3)], total: 1),
      ];
      final c = lista();
      await c.carregar();
      await c.aplicar({'status': 'concluido'});
      expect(pedidosFeitos.last, {
        'status': 'concluido',
        'pagina': 1,
        'tamanho': 2,
      });
      expect(c.itens.map((p) => p.id), [3]);
      expect(c.filtros, {'status': 'concluido'});
      c.dispose();
    });

    test(
      'a atualização automática só relê enquanto é a primeira página',
      () async {
        respostas = [
          pedidosJson([pedidoJson(1), pedidoJson(2)], total: 3),
          pedidosJson([pedidoJson(1), pedidoJson(2)], total: 4),
          pedidosJson([pedidoJson(3)], total: 4, pagina: 2),
        ];
        final c = lista();
        await c.carregar();
        await c.atualizarSeguro();
        expect(pedidosFeitos, hasLength(2));
        expect(c.total, 4);
        await c.carregarMais();
        expect(pedidosFeitos, hasLength(3));
        await c.atualizarSeguro();
        expect(
          pedidosFeitos,
          hasLength(3),
          reason: 'já desceu da primeira página',
        );
        c.dispose();
      },
    );

    test('falha ao carregar mais não perde o que já estava na tela', () async {
      respostas = [
        pedidosJson([pedidoJson(1), pedidoJson(2)], total: 3),
        const ApiException('Sem sinal.'),
      ];
      final c = lista();
      await c.carregar();
      await c.carregarMais();
      expect(c.itens, hasLength(2));
      expect(c.estado, EstadoDaConsulta.pronto);
      expect(c.erroAoCarregarMais, 'Sem sinal.');
      expect(c.carregandoMais, isFalse);
      c.dispose();
    });

    test('403 ao carregar mais esvazia a lista: sem acesso', () async {
      respostas = [
        pedidosJson([pedidoJson(1), pedidoJson(2)], total: 3),
        const _Falha('Acesso restrito.', 403),
      ];
      final c = lista();
      await c.carregar();
      await c.carregarMais();
      expect(c.semAcesso, isTrue);
      expect(c.itens, isEmpty);
      c.dispose();
    });

    test('falha na atualização automática mantém a lista e avisa', () async {
      respostas = [
        pedidosJson([pedidoJson(1)]),
        const ApiException('Sem sinal.'),
      ];
      final c = lista();
      await c.carregar();
      await c.atualizarSeguro();
      expect(c.itens, hasLength(1));
      expect(c.erroDaAtualizacao, 'Sem sinal.');
      expect(c.estado, EstadoDaConsulta.pronto);
      c.dispose();
    });

    test(
      'falha na primeira leitura é erro, e tentar de novo funciona',
      () async {
        respostas = [
          const ApiException('Banco fora.', statusCode: 500),
          pedidosJson([pedidoJson(1)]),
        ];
        final c = lista();
        await c.carregar();
        expect(c.estado, EstadoDaConsulta.erro);
        expect(c.erro, 'Banco fora.');
        await c.carregar();
        expect(c.estado, EstadoDaConsulta.pronto);
        expect(c.itens, hasLength(1));
        c.dispose();
      },
    );

    test(
      'tabela que não existe: indisponível, e sem "carregar mais"',
      () async {
        respostas = [
          pedidosJson(
            [],
            disponivel: false,
            motivo: 'Falta a migração.',
            total: 9,
          ),
        ];
        final c = lista();
        await c.carregar();
        expect(c.disponivel, isFalse);
        expect(c.motivo, 'Falta a migração.');
        expect(c.temMais, isFalse);
        c.dispose();
      },
    );

    test('resposta de uma busca antiga não sobrescreve a nova', () async {
      final velha = Completer<dynamic>();
      final nova = Completer<dynamic>();
      final filas = [velha, nova];
      final c = ListaAdminController<PedidoResumo>(
        buscar: (f) => filas.removeAt(0).future,
        ler: (j) => PaginaAdmin.fromJson(j, PedidoResumo.fromJson),
      );
      final a = c.carregar();
      final b = c.aplicar({'busca': 'novo'});
      nova.complete(pedidosJson([pedidoJson(2)]));
      await b;
      velha.complete(pedidosJson([pedidoJson(1)]));
      await a;
      expect(c.itens.single.id, 2);
      c.dispose();
    });
  });

  group('a linha do tempo dos processos', () {
    late List<Map<String, Object?>> pedidosFeitos;
    late List<Object> respostas;

    ProcessosController processos() => ProcessosController(
      buscar: (f) async {
        pedidosFeitos.add(f);
        final r = respostas.removeAt(0);
        if (r is Exception) throw r;
        return r;
      },
      filtros: {'processos': 'pagamento'},
      limite: 2,
    );

    setUp(() {
      pedidosFeitos = [];
      respostas = [];
    });

    test('a página seguinte pede "ate" = o instante do último item', () async {
      respostas = [
        processosJson([
          eventoDeProcessoJson('a'),
          eventoDeProcessoJson('b'),
        ], proximoAte: '2026-10-26T13:00:00.000Z'),
        processosJson([eventoDeProcessoJson('b'), eventoDeProcessoJson('c')]),
      ];
      final c = processos();
      await c.carregar();
      expect(pedidosFeitos.first, {'processos': 'pagamento', 'limite': 2});
      expect(c.temMais, isTrue);
      await c.carregarMais();
      expect(pedidosFeitos.last['ate'], '2026-10-26T13:00:00.000Z');
      expect(c.itens.map((e) => e.chave), [
        'a',
        'b',
        'c',
      ], reason: 'sem repetir o b');
      expect(c.temMais, isFalse);
      c.dispose();
    });

    test('aplicar filtros recomeça do mais recente', () async {
      respostas = [
        processosJson([
          eventoDeProcessoJson('a'),
        ], proximoAte: '2026-10-26T13:00:00.000Z'),
        processosJson([eventoDeProcessoJson('z')]),
      ];
      final c = processos();
      await c.carregar();
      await c.aplicar({'processos': 'entrega'});
      expect(pedidosFeitos.last.containsKey('ate'), isFalse);
      expect(c.itens.map((e) => e.chave), ['z']);
      c.dispose();
    });

    test('403 é sem acesso; falha ao carregar mais mantém a lista', () async {
      respostas = [
        processosJson([
          eventoDeProcessoJson('a'),
        ], proximoAte: '2026-10-26T13:00:00.000Z'),
        const ApiException('Sem sinal.'),
      ];
      final c = processos();
      await c.carregar();
      await c.carregarMais();
      expect(c.itens, hasLength(1));
      expect(c.erroAoCarregarMais, 'Sem sinal.');
      c.dispose();

      respostas = [const _Falha('Não.', 403)];
      final d = processos();
      await d.carregar();
      expect(d.semAcesso, isTrue);
      expect(d.itens, isEmpty);
      d.dispose();
    });

    test('a atualização automática não relê depois de descer', () async {
      respostas = [
        processosJson([
          eventoDeProcessoJson('a'),
        ], proximoAte: '2026-10-26T13:00:00.000Z'),
        processosJson([eventoDeProcessoJson('b')]),
      ];
      final c = processos();
      await c.carregar();
      await c.carregarMais();
      await c.atualizarSeguro();
      expect(pedidosFeitos, hasLength(2));
      c.dispose();
    });
  });

  group('as ações sobre a conta', () {
    late ServidorDeMentira servidor;
    late AcoesDaContaController c;

    setUp(() {
      servidor = ServidorDeMentira();
      c = AcoesDaContaController(api: AdminApi(servidor.cliente()), contaId: 2);
    });
    tearDown(() => c.dispose());

    test('suspender manda o motivo sem espaços nas pontas', () async {
      servidor.json('PATCH admin/contas/2/situacao', {
        'id': 2,
        'ativo': false,
        'alterado': true,
      });
      final deu = await c.suspender('  documentos falsos  ');
      expect(deu, isTrue);
      final chamada = servidor.de('PATCH admin/contas/2/situacao').single;
      expect(chamada.corpo, {'ativo': false, 'motivo': 'documentos falsos'});
      expect(c.resultado, contains('Conta suspensa'));
      expect(c.erro, isNull);
    });

    test('reativar não manda motivo', () async {
      servidor.json('PATCH admin/contas/2/situacao', {
        'id': 2,
        'ativo': true,
        'alterado': true,
      });
      expect(await c.reativar(), isTrue);
      expect(servidor.de('PATCH admin/contas/2/situacao').single.corpo, {
        'ativo': true,
      });
      expect(c.resultado, 'Conta reativada.');
    });

    test('salvar papéis manda a lista; o motivo só quando há', () async {
      servidor.json('PATCH admin/contas/2/papeis', {
        'id': 2,
        'papeis': ['gerador'],
        'alterado': true,
      });
      expect(
        await c.salvarPapeis(['gerador'], mensagem: 'Papéis atualizados.'),
        isTrue,
      );
      expect(servidor.de('PATCH admin/contas/2/papeis').single.corpo, {
        'papeis': ['gerador'],
      });
      expect(
        await c.salvarPapeis(
          ['gerador', 'admin'],
          motivo: '  vai acompanhar os testes ',
          mensagem: 'Acesso concedido.',
        ),
        isTrue,
      );
      expect(servidor.de('PATCH admin/contas/2/papeis').last.corpo, {
        'papeis': ['gerador', 'admin'],
        'motivo': 'vai acompanhar os testes',
      });
      expect(c.resultado, 'Acesso concedido.');
    });

    test('motivo em branco não vai no corpo', () async {
      servidor.json('PATCH admin/contas/2/papeis', {'alterado': true});
      await c.salvarPapeis(['gerador'], motivo: '   ', mensagem: 'ok');
      expect(servidor.de('PATCH admin/contas/2/papeis').single.corpo, {
        'papeis': ['gerador'],
      });
    });

    test(
      'o servidor recusa e a mensagem dele chega à tela, sem mudar nada',
      () async {
        servidor.erro(
          'PATCH admin/contas/2/papeis',
          'Esta é a única conta de administrador ativa.',
        );
        final deu = await c.salvarPapeis(
          ['gerador'],
          motivo: 'fim dos testes',
          mensagem: 'Acesso retirado.',
        );
        expect(deu, isFalse);
        expect(c.erro, 'Esta é a única conta de administrador ativa.');
        expect(c.resultado, isNull);
        expect(c.enviando, isNull);
      },
    );

    test(
      'o aviso some quando a pessoa volta a mexer, e um novo envio limpa o erro',
      () async {
        servidor.erro(
          'PATCH admin/contas/2/situacao',
          'Você não pode suspender a própria conta.',
          status: 403,
        );
        await c.suspender('motivo de sobra');
        expect(c.erro, isNotNull);
        c.esquecerAviso();
        expect(c.erro, isNull);
        servidor.json('PATCH admin/contas/2/situacao', {'alterado': true});
        expect(await c.suspender('motivo de sobra'), isTrue);
        expect(c.erro, isNull);
      },
    );

    test('um segundo toque durante o envio não manda duas vezes', () async {
      final saida = Completer<http.Response>();
      servidor.rota('PATCH admin/contas/2/situacao', (_) => saida.future);
      final primeira = c.suspender('motivo de sobra');
      await Future<void>.delayed(Duration.zero);
      expect(c.ocupado, isTrue);
      expect(c.enviando, 'situacao');
      expect(await c.suspender('motivo de sobra'), isFalse);
      saida.complete(http.Response('{"alterado":true}', 200));
      expect(await primeira, isTrue);
      expect(servidor.de('PATCH admin/contas/2/situacao'), hasLength(1));
    });
  });

  group('a exportação em CSV', () {
    late ServidorDeMentira servidor;
    late CompartilhadorDeMentira folha;

    ExportacaoAdmin exportacao() => ExportacaoAdmin(
      api: AdminApi(servidor.cliente()),
      compartilhador: folha,
      recurso: 'pedidos',
      nomeBase: 'pedidos',
      agora: () => DateTime(2026, 10, 5, 15),
    );

    setUp(() {
      servidor = ServidorDeMentira();
      folha = CompartilhadorDeMentira();
    });

    test(
      'baixa com os filtros da tela e entrega à folha de compartilhamento',
      () async {
        servidor.rota(
          'GET admin/pedidos/exportar',
          (_) => http.Response.bytes(
            utf8.encode('numero;status\nPED-000012;ok'),
            200,
          ),
        );
        final e = exportacao();
        final deu = await e.exportar({
          'busca': 'plasmar',
          'status': '',
          'logistica': null,
          'x': false,
        });
        expect(deu, isTrue);
        final chamada = servidor.de('GET admin/pedidos/exportar').single;
        expect(chamada.consulta, {
          'busca': 'plasmar',
        }, reason: 'vazios não vão na URL');
        final arquivo = folha.enviados.single;
        expect(arquivo.nome, 'pedidos-2026-10-05.csv');
        expect(arquivo.mime, 'text/csv');
        expect(utf8.decode(arquivo.bytes), contains('PED-000012'));
        expect(e.exportando, isFalse);
        expect(e.erro, isNull);
        e.dispose();
      },
    );

    test(
      'o servidor recusa: nada é compartilhado, e a mensagem aparece',
      () async {
        servidor.erro(
          'GET admin/pedidos/exportar',
          'Acesso restrito.',
          status: 403,
        );
        final e = exportacao();
        expect(await e.exportar({}), isFalse);
        expect(e.erro, 'Acesso restrito.');
        expect(folha.enviados, isEmpty);
        e.dispose();
      },
    );

    test('a folha do sistema falha: erro genérico', () async {
      servidor.rota(
        'GET admin/pedidos/exportar',
        (_) => http.Response('a', 200),
      );
      folha.erro = Exception('cancelado');
      final e = exportacao();
      expect(await e.exportar({}), isFalse);
      expect(e.erro, 'Não foi possível exportar. Tente novamente.');
      e.dispose();
    });

    test('exportar duas vezes ao mesmo tempo baixa uma só', () async {
      final saida = Completer<http.Response>();
      servidor.rota('GET admin/pedidos/exportar', (_) => saida.future);
      final e = exportacao();
      final primeira = e.exportar({});
      await Future<void>.delayed(Duration.zero);
      expect(e.exportando, isTrue);
      expect(await e.exportar({}), isFalse);
      saida.complete(http.Response('a', 200));
      expect(await primeira, isTrue);
      expect(servidor.de('GET admin/pedidos/exportar'), hasLength(1));
      e.dispose();
    });

    test('o nome do arquivo leva o dia', () {
      final e = exportacao();
      expect(e.nomeDoArquivo, 'pedidos-2026-10-05.csv');
      e.dispose();
    });
  });

  group('baixar documento do pedido', () {
    late ServidorDeMentira servidor;
    late CompartilhadorDeMentira folha;
    late DocumentosDoPedidoAdmin docs;

    setUp(() {
      servidor = ServidorDeMentira();
      folha = CompartilhadorDeMentira();
      docs = DocumentosDoPedidoAdmin(
        api: AdminApi(servidor.cliente()),
        compartilhador: folha,
        pedidoId: 12,
        numeroDoPedido: 'PED-000012',
      );
    });
    tearDown(() => docs.dispose());

    test(
      'o PDF sai pela folha de compartilhamento, com o nome dizendo "simulada"',
      () async {
        servidor.rota(
          'GET admin/pedidos/12/documentos/31/pdf',
          (_) => http.Response.bytes([37, 80, 68, 70], 200),
        );
        expect(await docs.compartilhar('pdf:31:nfe:s'), isTrue);
        final a = folha.enviados.single;
        expect(a.nome, 'ped-000012-nfe-simulada-31.pdf');
        expect(a.mime, 'application/pdf');
        expect(a.bytes, [37, 80, 68, 70]);
        expect(a.texto, 'Documento simulado, sem valor fiscal.');
        expect(docs.compartilhando, isNull);
      },
    );

    test(
      'o XML usa o nome e o tipo que o servidor mandou, e leva o aviso',
      () async {
        servidor.json('GET admin/pedidos/12/documentos/31', {
          'conteudo': '<NFe>ç</NFe>',
          'nomeArquivo': 'nfe-000123.xml',
          'contentType': 'application/xml; charset=utf-8',
          'simulado': true,
          'aviso': 'Documento simulado.',
        });
        expect(await docs.compartilhar('arquivo:31:nfe:s'), isTrue);
        final a = folha.enviados.single;
        expect(a.nome, 'nfe-000123.xml');
        expect(a.mime, 'application/xml');
        expect(utf8.decode(a.bytes), '<NFe>ç</NFe>');
        expect(a.texto, 'Documento simulado.');
      },
    );

    test('documento real não leva aviso de simulação', () async {
      servidor.rota(
        'GET admin/pedidos/12/documentos/5/pdf',
        (_) => http.Response.bytes([1], 200),
      );
      await docs.compartilhar('pdf:5:nfe:r');
      expect(folha.enviados.single.texto, isNull);
      expect(folha.enviados.single.nome, 'ped-000012-nfe-5.pdf');
    });

    test(
      'sem conteúdo ou recusado: erro na tela, nada compartilhado',
      () async {
        servidor.json('GET admin/pedidos/12/documentos/32', {'conteudo': ''});
        expect(await docs.compartilhar('arquivo:32:mtr:s'), isFalse);
        expect(docs.erro, 'O documento não tem conteúdo para baixar.');
        servidor.erro(
          'GET admin/pedidos/12/documentos/33/pdf',
          'Documento de outra compra.',
          status: 404,
        );
        expect(await docs.compartilhar('pdf:33:mtr:s'), isFalse);
        expect(docs.erro, 'Documento de outra compra.');
        expect(folha.enviados, isEmpty);
      },
    );

    test('chave estranha não chama o servidor', () async {
      expect(await docs.compartilhar('logs'), isFalse);
      expect(
        servidor.chamadas.where((c) => c.caminho.startsWith('admin')),
        isEmpty,
      );
    });
  });

  test('o registro de chamadas é lido do mesmo jeito em todas as páginas', () {
    // Sanidade do contrato: o `registro` de uma lista de logs é opcional.
    expect(RegistroDeLog.de(null), isNull);
    expect(RegistroDeLog.de({'ativo': false})!.ativo, isFalse);
  });
}
