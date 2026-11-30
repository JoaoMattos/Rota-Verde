import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/endpoints/rota_api.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/transporte/data/rota_do_dia.dart';
import 'package:rota_verde/features/transporte/presentation/rota_do_dia_controller.dart';

import '../../support/servidor_de_mentira.dart';
import '../../support/transporte_de_mentira.dart';

void main() {
  group('a rota lida', () {
    test('as paradas em ordem, com janela, carga, contato e distância', () {
      final rota = RotaDoDia.fromJson(
        rotaDoDia([
          paradaDoDia(2, tipo: 'entrega', fim: null, distancia: 3.25),
          paradaDoDia(1),
        ], dia: '2026-11-30'),
      );
      expect(rota.dia, DateTime(2026, 11, 30));
      expect(rota.fusoHorario, 'America/Sao_Paulo');
      expect([for (final p in rota.paradas) p.ordem], [1, 2]);
      final primeira = rota.paradas.first;
      expect(primeira.tipo, TipoDeParada.retirada);
      expect(primeira.papel, PapelNaParada.transportadora);
      expect(primeira.tipoLogistica, Modalidade.terceirizada);
      expect(primeira.chave, 'coleta-11-retirada');
      expect(primeira.horario, '09:00 às 11:00');
      expect(primeira.situacao, 'Agendada');
      expect(primeira.materiais, ['Aparas de PEAD']);
      expect(primeira.quantidade, 'Aprox. 1.200 kg');
      expect(primeira.contato!.papel, PapelNaParada.vendedor);
      expect(primeira.contato!.empresa, 'Plasmar Embalagens');
      expect(primeira.distanciaDaAnteriorKm, isNull);
      expect(rota.paradas.last.horario, 'A partir das 09:00');
      expect(rota.distanciaTotalKm, 3.25);
    });

    test('tolerante: parada ilegível fica de fora, as outras seguem', () {
      final rota = RotaDoDia.fromJson({
        'paradas': [
          {'ordem': 1, 'coletaId': 11, 'tipo': 'voo'},
          {'ordem': 2, 'tipo': 'retirada'},
          'texto',
          {
            'ordem': 3,
            'coletaId': 13,
            'tipo': 'entrega',
            'status': 'em_transito',
            'materiais': [
              {'descricao': 'Big bag de PP'},
              '  ',
            ],
            'contato': {'nome': '  '},
            'latitude': '-22.9',
          },
        ],
      }, pedido: DateTime(2026, 11, 30));
      expect(rota.paradas, hasLength(1));
      final p = rota.paradas.single;
      expect(p.chave, 'coleta-13-entrega');
      expect(p.emTransito, isTrue);
      expect(p.situacao, 'Em trânsito');
      expect(p.materiais, ['Big bag de PP']);
      // Contato sem nada vale como sem contato.
      expect(p.contato, isNull);
      expect(p.horario, isNull);
      expect(p.latitude, -22.9);
      // Sem `dia` na resposta, vale o que foi pedido.
      expect(rota.dia, DateTime(2026, 11, 30));
      expect(rota.distanciaTotalKm, isNull);
    });

    test('hoje é o de São Paulo, em qualquer fuso do aparelho', () {
      // 30/11 às 02:00 em UTC ainda é 29/11 em São Paulo.
      expect(
        hojeEmSaoPaulo(DateTime.utc(2026, 11, 30, 2)),
        DateTime(2026, 11, 29),
      );
      expect(
        hojeEmSaoPaulo(DateTime.utc(2026, 11, 30, 3)),
        DateTime(2026, 11, 30),
      );
    });

    test('o rótulo do dia e a data da API', () {
      final hoje = DateTime(2026, 11, 30);
      expect(rotuloDoDia(hoje, hoje), 'Hoje');
      expect(rotuloDoDia(DateTime(2026, 12, 1), hoje), 'Amanhã');
      expect(rotuloDoDia(DateTime(2026, 11, 29), hoje), 'Ontem');
      expect(rotuloDoDia(DateTime(2026, 12, 3), hoje), 'qui 03/12');
      expect(diaDaApi('2026-02-03'), DateTime(2026, 2, 3));
      expect(diaDaApi('03/02/2026'), isNull);
      expect(diaDaApi(null), isNull);
    });
  });

  group('o controlador', () {
    late ServidorDeMentira servidor;

    RotaDoDiaController criar() {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      final c = RotaDoDiaController(
        rota: RotaApi(cliente),
        // 30/11/2026, 10h em São Paulo.
        agora: () => DateTime.utc(2026, 11, 30, 13),
      );
      addTearDown(c.dispose);
      return c;
    }

    setUp(() {
      servidor = ServidorDeMentira()
        ..json(
          'GET rota/minha',
          rotaDoDia([paradaDoDia(1)], dia: '2026-11-30'),
        );
    });

    test('começa em hoje e pede a data certa', () async {
      final c = criar();
      expect(c.dia, DateTime(2026, 11, 30));
      expect(c.ehHoje, isTrue);
      expect(c.rotulo, 'Hoje');
      await c.carregar();
      expect(c.estado, EstadoDaLista.pronto);
      expect(c.paradas, hasLength(1));
      expect(servidor.de('GET rota/minha').single.consulta, {
        'dia': '2026-11-30',
      });
    });

    test('anda para trás e para a frente, e volta para hoje', () async {
      final c = criar();
      await c.carregar();
      await c.proximoDia();
      expect(c.rotulo, 'Amanhã');
      await c.diaAnterior();
      await c.diaAnterior();
      expect(c.rotulo, 'Ontem');
      await c.irPara(DateTime(2026, 12, 31, 18));
      expect(c.dia, DateTime(2026, 12, 31));
      await c.voltarParaHoje();
      expect(c.ehHoje, isTrue);
      expect(
        [for (final ch in servidor.de('GET rota/minha')) ch.consulta['dia']],
        [
          '2026-11-30',
          '2026-12-01',
          '2026-11-30',
          '2026-11-29',
          '2026-12-31',
          '2026-11-30',
        ],
      );
    });

    test('a resposta atrasada de um dia trocado é descartada', () async {
      final segurar = Completer<void>();
      servidor.rota('GET rota/minha', (req) async {
        final dia = req.url.queryParameters['dia']!;
        // A de hoje demora; a de amanhã chega antes.
        if (dia == '2026-11-30') await segurar.future;
        return jsonResposta(
          rotaDoDia([paradaDoDia(1, endereco: 'Endereço de $dia')], dia: dia),
        );
      });
      final c = criar();
      final hoje = c.carregar();
      await c.proximoDia();
      expect(c.paradas.single.endereco, 'Endereço de 2026-12-01');
      segurar.complete();
      await hoje;
      // Continua o dia escolhido.
      expect(c.dia, DateTime(2026, 12, 1));
      expect(c.paradas.single.endereco, 'Endereço de 2026-12-01');
    });

    test(
      'a falha mostra o motivo; a leitura silenciosa mantém o que havia',
      () async {
        final c = criar();
        await c.carregar();
        servidor.erro('GET rota/minha', 'caiu', status: 500);
        await c.carregar(silencioso: true);
        expect(c.estado, EstadoDaLista.pronto);
        expect(c.paradas, hasLength(1));

        await c.carregar();
        expect(c.estado, EstadoDaLista.erro);
        expect(c.erro, 'caiu');
      },
    );

    test('resposta que não é objeto vira erro, não quebra a tela', () async {
      servidor.rota('GET rota/minha', (_) => http.Response('[]', 200));
      final c = criar();
      await c.carregar();
      expect(c.estado, EstadoDaLista.erro);
      expect(c.erro, contains('rota do dia'));
    });
  });
}
