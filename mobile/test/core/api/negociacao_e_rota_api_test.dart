import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/coletas_api.dart';
import 'package:rota_verde/core/api/endpoints/compras_api.dart';
import 'package:rota_verde/core/api/endpoints/rota_api.dart';

import '../../support/servidor_de_mentira.dart';

/// O fio das rotas novas e alteradas de 30/11/2026: a contraproposta e as
/// rodadas (RF29), a prévia do fechamento por modalidade e a rota do dia
/// (RF40). Rota, método, corpo e a conversão de reais para centavos.
void main() {
  late ServidorDeMentira servidor;
  late ComprasApi compras;

  setUp(() {
    servidor = ServidorDeMentira();
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    compras = ComprasApi(cliente);
  });

  group('negociação (RF29)', () {
    test(
      'contrapropor manda o valor em reais, ligado à rodada anterior',
      () async {
        servidor.json('POST compras/7/proposta', {'id': 22, 'rodada': 2});
        await compras.contrapropor(
          7,
          negociacaoPaiId: 21,
          valorProposto: 90050,
          justificativa: 'Inclui a prensagem.',
        );
        expect(servidor.de('POST compras/7/proposta').single.corpo, {
          'valorProposto': 900.5,
          'justificativa': 'Inclui a prensagem.',
          'negociacaoPaiId': 21,
        });
      },
    );

    test('responder à rodada: aceitar e recusar pelo id dela', () async {
      servidor
        ..json('PATCH compras/negociacao/21/aceitar', {'message': 'ok'})
        ..json('PATCH compras/negociacao/21/recusar', {
          'message': 'ok',
          'podeReenviar': true,
          'rodadaAtual': 2,
          'maxRodadas': 5,
        });
      await compras.aceitarProposta(21);
      final recusa = await compras.recusarProposta(21) as Map;
      expect(servidor.de('PATCH compras/negociacao/21/aceitar'), hasLength(1));
      expect(recusa['maxRodadas'], 5);
    });

    test('as rodadas vêm em centavos, também a pendente', () async {
      servidor.json('GET compras/negociacao/21/rodadas', {
        'negociacaoId': 21,
        'coletaId': 7,
        'maxRodadas': 5,
        'rodadaAtual': 2,
        'rodadas': [
          {
            'id': 5,
            'rodada': 1,
            'valorProposto': '820.00',
            'papel': 'comprador',
          },
          {'id': 21, 'rodada': 2, 'valorProposto': 900, 'papel': 'vendedor'},
        ],
        'pendente': {'id': 21, 'rodada': 2, 'valorProposto': '900.00'},
        'podeResponder': true,
        'podeContrapropor': true,
      });
      final r = await compras.rodadas(21) as Map;
      expect(servidor.de('GET compras/negociacao/21/rodadas'), hasLength(1));
      expect(
        [for (final x in r['rodadas'] as List) (x as Map)['valorProposto']],
        [82000, 90000],
      );
      expect((r['pendente'] as Map)['valorProposto'], 90000);
      // Fora de dinheiro, nada muda.
      expect(r['maxRodadas'], 5);
    });

    test('as listas trazem a contraproposta em centavos e o limite', () async {
      servidor.json('GET compras/minhas-propostas', {
        'data': [
          {
            'id': 5,
            'valorProposto': '820.00',
            'contraproposta': {'id': 21, 'valorProposto': '900.00'},
          },
        ],
        'maxRodadas': 5,
      });
      final r = await compras.minhasPropostas() as Map;
      final item = (r['data'] as List).single as Map;
      expect(item['valorProposto'], 82000);
      expect((item['contraproposta'] as Map)['valorProposto'], 90000);
      expect(r['maxRodadas'], 5);
    });
  });

  test('a prévia do fechamento de GET /coletas chega em centavos', () async {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    servidor.json('GET coletas', {
      'data': [
        {
          'id': 1,
          'modosTransporte': ['comprador'],
          'previaFechamento': {
            'retirada': {
              'valorMaterial': '2220.00',
              'freteCobrado': '0.00',
              'comissaoComprador': '22.20',
              'totalComprador': '2242.20',
            },
          },
        },
      ],
    });
    final r = await ColetasApi(cliente).getColetas() as Map;
    final previa =
        (((r['data'] as List).single as Map)['previaFechamento']
                as Map)['retirada']
            as Map;
    expect(previa, {
      'valorMaterial': 222000,
      'freteCobrado': 0,
      'comissaoComprador': 2220,
      'totalComprador': 224220,
    });
  });

  group('a rota do dia (RF40)', () {
    late RotaApi rota;

    setUp(() {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      rota = RotaApi(cliente);
      servidor.json('GET rota/minha', {
        'dia': '2026-11-30',
        'total': 1,
        'paradas': [
          {'ordem': 1, 'distanciaDaAnteriorKm': 12.5, 'latitude': -22.9},
        ],
      });
    });

    test('pede o dia no formato AAAA-MM-DD', () async {
      await rota.minha(dia: DateTime(2026, 3, 7, 23, 59));
      expect(servidor.de('GET rota/minha').single.consulta, {
        'dia': '2026-03-07',
      });
    });

    test('sem dia, deixa o servidor decidir (hoje em São Paulo)', () async {
      final r = await rota.minha() as Map;
      expect(servidor.de('GET rota/minha').single.consulta, isEmpty);
      // Números que não são dinheiro passam como vieram.
      final parada = (r['paradas'] as List).single as Map;
      expect(parada['distanciaDaAnteriorKm'], 12.5);
      expect(parada['latitude'], -22.9);
    });
  });
}
