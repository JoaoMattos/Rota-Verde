import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/endpoints/transporte_api.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import 'package:rota_verde/features/transporte/data/frete.dart';
import 'package:rota_verde/features/transporte/presentation/fretes_controller.dart';

import '../../support/servidor_de_mentira.dart';
import '../../support/transporte_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;
  late FretesController c;

  FretesController criar() {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final controller = FretesController(
      usuarioId: usuarioTransportadora.id,
      transporte: TransporteApi(cliente),
    );
    addTearDown(controller.dispose);
    return controller;
  }

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('GET transporte/disponiveis', {
        'data': [
          propostaDeFrete(5),
          propostaDeFrete(
            6,
            coletaId: 2,
            modelo: 'negociavel',
            valorFrete: null,
            titulo: 'Papelão OCC',
          ),
        ],
      })
      ..json('GET transporte/minhas-propostas', {
        'data': [
          propostaDeFrete(
            7,
            minha: true,
            status: 'aceita',
            transportadoraId: 30,
            respondidaEm: '2026-10-25T11:00:00.000Z',
          ),
          propostaDeFrete(
            8,
            coletaId: 3,
            minha: true,
            modelo: 'negociavel',
            valorFrete: null,
            proposto: '120.00',
            transportadoraId: 30,
            criadoEm: '2026-10-25T12:00:00.000Z',
          ),
        ],
      });
    c = criar();
  });

  group('carregar', () {
    test('lê os cards abertos e as propostas, as mais novas primeiro', () async {
      expect(c.estado, EstadoDaLista.carregando);
      await c.carregar();
      expect(c.estado, EstadoDaLista.pronto);
      expect(c.disponiveis.map((f) => f.id), [5, 6]);
      expect(c.propostasCarregadas, isTrue);
      // A resposta (7) tem data de resposta de 11h; a proposta (8), de criação
      // às 12h: a mais nova vem antes.
      expect(c.propostas.map((f) => f.id), [8, 7]);
      expect(c.aguardandoComprador, 1);
    });

    test('estaDisponivel acompanha a última leitura', () async {
      await c.carregar();
      expect(c.estaDisponivel(5), isTrue);
      expect(c.estaDisponivel(99), isFalse);
    });

    test('cada lista tem o seu erro, e nenhum vira lista vazia', () async {
      servidor.erro(
        'GET transporte/disponiveis',
        'Servidor fora do ar.',
        status: 500,
      );
      await c.carregar();
      expect(c.estado, EstadoDaLista.erro);
      expect(c.erro, 'Servidor fora do ar.');
      expect(c.disponiveis, isEmpty);
      // A outra lista não foi afetada.
      expect(c.propostasCarregadas, isTrue);
      expect(c.erroPropostas, isNull);
    });

    test('quem não é transportadora lê a mensagem do servidor', () async {
      servidor
        ..erro(
          'GET transporte/disponiveis',
          'Esta operação exige um dos seguintes perfis: transportadora',
          status: 403,
        )
        ..erro(
          'GET transporte/minhas-propostas',
          'Esta operação exige um dos seguintes perfis: transportadora',
          status: 403,
        );
      await c.carregar();
      expect(c.erro, contains('perfis: transportadora'));
      expect(c.erroPropostas, contains('perfis: transportadora'));
      expect(c.propostasCarregadas, isFalse);
    });

    test(
      'a leitura silenciosa que falha mantém a lista que já estava',
      () async {
        await c.carregar();
        servidor
          ..erro('GET transporte/disponiveis', 'caiu', status: 500)
          ..erro('GET transporte/minhas-propostas', 'caiu', status: 500);
        await c.carregar(silencioso: true);
        expect(c.estado, EstadoDaLista.pronto);
        expect(c.erro, isNull);
        expect(c.disponiveis, hasLength(2));
        expect(c.propostas, hasLength(2));
      },
    );

    test('a leitura que não é silenciosa troca a lista pelo erro', () async {
      await c.carregar();
      servidor.erro('GET transporte/disponiveis', 'caiu', status: 500);
      await c.carregar();
      expect(c.estado, EstadoDaLista.erro);
      expect(c.disponiveis, isEmpty);
    });

    test('filtra as propostas', () async {
      await c.carregar();
      expect(c.propostasVisiveis, hasLength(2));
      c.escolherFiltro(FiltroDePropostas.aceitas);
      expect(c.propostasVisiveis.map((f) => f.id), [7]);
      c.escolherFiltro(FiltroDePropostas.aguardando);
      expect(c.propostasVisiveis.map((f) => f.id), [8]);
    });
  });

  group('aceitar', () {
    test('PATCH aceitar-fixo, sem corpo, e relê as listas', () async {
      servidor.json('PATCH transporte/5/aceitar-fixo', {
        'message': 'Transporte aceito com sucesso',
      });
      await c.carregar();
      servidor.chamadas.clear();
      // Depois do aceite o card some dos disponíveis.
      servidor.json('GET transporte/disponiveis', {
        'data': [propostaDeFrete(6, coletaId: 2, modelo: 'negociavel')],
      });

      final ok = await c.aceitar(c.disponiveis.first);

      expect(ok, isTrue);
      expect(servidor.de('PATCH transporte/5/aceitar-fixo'), hasLength(1));
      expect(
        servidor.de('PATCH transporte/5/aceitar-fixo').single.corpo,
        isNull,
      );
      expect(servidor.de('GET transporte/disponiveis'), hasLength(1));
      expect(servidor.de('GET transporte/minhas-propostas'), hasLength(1));
      expect(c.estaDisponivel(5), isFalse);
      expect(c.agindoEm, isNull);
      expect(c.erroDeAcao, isNull);
    });

    test('duas transportadoras no mesmo card: quem chega depois vê o motivo '
        'e a lista sem ele', () async {
      servidor.erro(
        'PATCH transporte/5/aceitar-fixo',
        'Esta proposta já foi respondida (status: aceita)',
      );
      await c.carregar();
      servidor.json('GET transporte/disponiveis', {
        'data': [propostaDeFrete(6, coletaId: 2, modelo: 'negociavel')],
      });

      final ok = await c.aceitar(c.disponiveis.first);

      expect(ok, isFalse);
      expect(c.erroDeAcao, contains('já foi respondida'));
      expect(c.agindoEm, isNull);
      expect(c.estaDisponivel(5), isFalse);
    });

    test('uma ação por vez', () async {
      final liberar = Completer<void>();
      servidor.rota('PATCH transporte/5/aceitar-fixo', (_) async {
        await liberar.future;
        return http.Response.bytes(
          utf8.encode('{"message":"ok"}'),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await c.carregar();
      final primeira = c.aceitar(c.disponiveis.first);
      await Future<void>.delayed(Duration.zero);
      expect(c.agindoEm, 5);
      // Com a primeira em curso, a segunda nem sai.
      expect(await c.aceitar(c.disponiveis.first), isFalse);
      liberar.complete();
      expect(await primeira, isTrue);
      expect(servidor.de('PATCH transporte/5/aceitar-fixo'), hasLength(1));
    });
  });

  group('propor', () {
    test(
      'POST proposta-preco com o valor em reais, o prazo e a observação',
      () async {
        servidor.json('POST transporte/6/proposta-preco', {
          'message': 'Proposta de frete enviada',
        });
        await c.carregar();

        final ok = await c.propor(
          c.disponiveis.last,
          valorCentavos: 12050,
          prazo: '2 dias úteis',
          observacoes: 'Caminhão baú.',
        );

        expect(ok, isTrue);
        expect(servidor.de('POST transporte/6/proposta-preco').single.corpo, {
          'valorFrete': 120.5,
          'prazoEstimado': '2 dias úteis',
          'observacoes': 'Caminhão baú.',
        });
      },
    );

    test('prazo e observação em branco não vão no corpo', () async {
      servidor.json('POST transporte/6/proposta-preco', {'message': 'ok'});
      await c.carregar();
      await c.propor(c.disponiveis.last, valorCentavos: 9900);
      expect(servidor.de('POST transporte/6/proposta-preco').single.corpo, {
        'valorFrete': 99,
      });
    });

    test('a falha do servidor fica em erroDeAcao', () async {
      servidor.erro(
        'POST transporte/6/proposta-preco',
        'Esta proposta tem preço fixo. Use o endpoint aceitar-fixo.',
      );
      await c.carregar();
      final ok = await c.propor(c.disponiveis.last, valorCentavos: 9900);
      expect(ok, isFalse);
      expect(c.erroDeAcao, contains('preço fixo'));
      c.limparErroDeAcao();
      expect(c.erroDeAcao, isNull);
    });
  });
}
