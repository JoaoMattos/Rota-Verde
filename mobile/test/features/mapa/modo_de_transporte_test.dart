import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/money_codec.dart';
import 'package:rota_verde/features/compra/data/janela.dart';
import 'package:rota_verde/features/mapa/data/modo_de_transporte.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';

import '../../support/ofertas.dart';

const r = Modalidade.retirada;
const e = Modalidade.entregaGerador;
const t = Modalidade.terceirizada;

void main() {
  group('os três modos', () {
    test('cada modo é uma combinação exata, na ordem do servidor', () {
      expect(ModoDeTransporte.terceiro.tiposLogistica, ['terceirizada']);
      expect(ModoDeTransporte.comprador.tiposLogistica, [
        'retirada',
        'terceirizada',
      ]);
      expect(ModoDeTransporte.vendedor.tiposLogistica, ['entrega_gerador']);
    });

    test('só terceiro e comprador passam por transportadora', () {
      expect(ModoDeTransporte.terceiro.envolveTransportadora, isTrue);
      expect(ModoDeTransporte.comprador.envolveTransportadora, isTrue);
      expect(ModoDeTransporte.vendedor.envolveTransportadora, isFalse);
    });

    test('o código da API', () {
      expect(ModoDeTransporte.doCodigo('terceiro'), ModoDeTransporte.terceiro);
      expect(
        ModoDeTransporte.doCodigo('comprador'),
        ModoDeTransporte.comprador,
      );
      expect(ModoDeTransporte.doCodigo('vendedor'), ModoDeTransporte.vendedor);
      expect(ModoDeTransporte.doCodigo('drone'), isNull);
      expect(ModoDeTransporte.doCodigo(null), isNull);
    });

    test('exato reconhece só as três combinações, em qualquer ordem', () {
      expect(ModoDeTransporte.exato([t]), ModoDeTransporte.terceiro);
      expect(ModoDeTransporte.exato([t, r]), ModoDeTransporte.comprador);
      expect(ModoDeTransporte.exato([r, t, t]), ModoDeTransporte.comprador);
      expect(ModoDeTransporte.exato([e]), ModoDeTransporte.vendedor);
      expect(ModoDeTransporte.exato([r]), isNull);
      expect(ModoDeTransporte.exato([r, e]), isNull);
      expect(ModoDeTransporte.exato([r, e, t]), isNull);
      expect(ModoDeTransporte.exato([]), isNull);
    });
  });

  group('o modo mais próximo (Jaccard, a mesma regra da API e da web)', () {
    test('as três combinações dão o próprio modo', () {
      expect(ModoDeTransporte.maisProximo([t]), ModoDeTransporte.terceiro);
      expect(ModoDeTransporte.maisProximo([r, t]), ModoDeTransporte.comprador);
      expect(ModoDeTransporte.maisProximo([e]), ModoDeTransporte.vendedor);
    });

    test('as combinações antigas', () {
      // {r}: comprador 1/2; terceiro e vendedor 0.
      expect(ModoDeTransporte.maisProximo([r]), ModoDeTransporte.comprador);
      // {r,e,t}: comprador 2/3; terceiro e vendedor 1/3.
      expect(
        ModoDeTransporte.maisProximo([r, e, t]),
        ModoDeTransporte.comprador,
      );
      // {r,e}: vendedor 1/2; comprador 1/3; terceiro 0.
      expect(ModoDeTransporte.maisProximo([r, e]), ModoDeTransporte.vendedor);
      // {e,t}: terceiro e vendedor 1/2 (empate: vale a ordem); comprador 1/3.
      expect(ModoDeTransporte.maisProximo([e, t]), ModoDeTransporte.terceiro);
    });

    test('vazio não tem modo', () {
      expect(ModoDeTransporte.maisProximo(const []), isNull);
    });
  });

  group('a janela', () {
    Janela janela(Object? tipos) => Janela.fromJson({
      'id': 1,
      'dia': '2026-10-29T00:00:00.000Z',
      'horaInicio': '1970-01-01T09:00:00.000Z',
      'horaFim': '1970-01-01T11:00:00.000Z',
      'tiposLogistica': tipos,
    });

    test('nos modos novos tem modo; a antiga não', () {
      expect(janela(['terceirizada']).modo, ModoDeTransporte.terceiro);
      expect(
        janela('["retirada","terceirizada"]').modo,
        ModoDeTransporte.comprador,
      );
      expect(janela(['entrega_gerador']).modo, ModoDeTransporte.vendedor);
      expect(janela(['retirada']).modo, isNull);
      expect(janela(null).modo, isNull);
    });
  });

  group('a oferta', () {
    Oferta ler(Map<String, Object?> extra, {List<String>? modalidades}) =>
        Oferta.fromJson(
          MoneyCodec.decode({
                ...ofertaJson(
                  modalidades: modalidades ?? const ['terceirizada'],
                ),
                ...extra,
              })!
              as Map<String, dynamic>,
        );

    test('lê os modos sem repetir, na ordem terceiro, comprador, vendedor', () {
      final o = ler({
        'modosTransporte': ['vendedor', 'drone', 'terceiro', 'vendedor', 3],
      });
      expect(o.modosTransporte, [
        ModoDeTransporte.terceiro,
        ModoDeTransporte.vendedor,
      ]);
      expect(ler({}).modosTransporte, isEmpty);
      expect(ler({'modosTransporte': 'terceiro'}).modosTransporte, isEmpty);
    });

    test('a prévia do fechamento chega em centavos, por modalidade', () {
      final o = ler({
        'previaFechamento': {
          'retirada': {
            'valorMaterial': 2220,
            'freteCobrado': 0,
            'comissaoComprador': 22.2,
            'totalComprador': 2242.2,
          },
          'terceirizada': {
            'valorMaterial': '2220.00',
            'freteCobrado': '180.00',
            'comissaoComprador': '22.20',
            'totalComprador': '2422.20',
          },
          // Modalidade que o app não conhece fica de fora.
          'drone': {'totalComprador': 1},
        },
      });
      expect(o.previaFechamento!.keys, {r, t});
      expect(o.previaDe(r)!.totalCompradorCentavos, 224220);
      expect(o.previaDe(r)!.freteCobradoCentavos, 0);
      expect(o.previaDe(t)!.freteCobradoCentavos, 18000);
      expect(o.previaDe(t)!.totalCompradorCentavos, 242220);
      expect(o.previaDe(e), isNull);
      expect(o.previaDe(null), isNull);
    });

    test('sem prévia (só proposta, ou servidor de antes) é nulo', () {
      expect(ler({'previaFechamento': null}).previaFechamento, isNull);
      expect(ler({}).previaFechamento, isNull);
      expect(ler({'previaFechamento': 'x'}).previaFechamento, isNull);
      // Uma conta que não chegou em centavos (o codec não a conhecia) não
      // derruba a leitura: só ela fica de fora.
      final o = Oferta.fromJson({
        ...ofertaJson(),
        'previaFechamento': {
          'retirada': {'totalComprador': '22.5'},
          'terceirizada': {'totalComprador': 100},
        },
      });
      expect(o.previaFechamento!.keys, {t});
    });

    test('modo único: um modo só e a união exata dele', () {
      expect(
        ler(
          {
            'modosTransporte': ['comprador'],
          },
          modalidades: ['retirada', 'terceirizada'],
        ).modoUnico,
        ModoDeTransporte.comprador,
      );
      expect(
        ler({
          'modosTransporte': ['terceiro'],
        }).modoUnico,
        ModoDeTransporte.terceiro,
      );
      // Janelas em modos diferentes: não dá para saber qual ficou reservada.
      expect(
        ler(
          {
            'modosTransporte': ['terceiro', 'comprador'],
          },
          modalidades: ['retirada', 'terceirizada'],
        ).modoUnico,
        isNull,
      );
      // Janela antiga ['retirada'], que o servidor aproxima de comprador.
      expect(
        ler(
          {
            'modosTransporte': ['comprador'],
          },
          modalidades: ['retirada'],
        ).modoUnico,
        isNull,
      );
      expect(ler({}).modoUnico, isNull);
    });
  });
}
