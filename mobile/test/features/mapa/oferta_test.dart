import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';

import '../../support/ofertas.dart';

void main() {
  group('Oferta.fromJson', () {
    test('lê preço em centavos, modelo, vendedor e modalidades', () {
      final o = oferta();
      expect(o.id, 1);
      expect(o.precoCentavos, 222000);
      expect(o.freteCentavos, 18000);
      expect(o.modeloPreco, ModeloPreco.fixo);
      expect(o.titulo, 'Aparas de PEAD');
      expect(o.geradorNome, 'Plasmar Embalagens');
      expect(o.lugar, 'Campinas, SP');
      expect(o.regiao, 'Cambuí');
      expect(o.modalidades, [Modalidade.retirada, Modalidade.terceirizada]);
      expect(o.noMapa, isTrue);
    });

    test('o preço final vale mais que o sugerido', () {
      final json = ofertaJson()..['precoFinal'] = 200000;
      expect(Oferta.fromJson(json).precoCentavos, 200000);
    });

    test(
      'a foto do anúncio vem dos materiais, em lista, texto JSON ou objeto',
      () {
        const data = 'data:image/png;base64,AAAA';
        final json = ofertaJson();
        (json['materiais'] as List)
          ..[0]['fotos'] = ['https://x.test/a.jpg', 'ftp://x.test/b.jpg', 42]
          ..add({
            'categoria': 'papel',
            'descricao': 'Papel',
            'fotos': '[{"url": "$data"}, {"src": "https://x.test/c.png"}, {}]',
          })
          ..add({
            'categoria': 'vidro',
            'descricao': 'Vidro',
            'fotos': 'quebrado',
          });

        expect(Oferta.fromJson(json).fotos, [
          'https://x.test/a.jpg',
          data,
          'https://x.test/c.png',
        ]);
      },
    );

    test(
      'coleta.fotos é a prova de recebimento e não vira foto do anúncio',
      () {
        final json = ofertaJson()..['fotos'] = ['data:image/jpeg;base64,BBBB'];

        expect(Oferta.fromJson(json).fotos, isEmpty);
      },
    );

    test(
      'na lista vem só a primeira foto, e o total do anúncio vem ao lado',
      () {
        final json = ofertaJson()..['totalDeFotos'] = 3;
        (json['materiais'] as List)[0]['fotos'] = [
          'data:image/jpeg;base64,AAAA',
        ];

        final o = Oferta.fromJson(json);
        expect(o.fotos, ['data:image/jpeg;base64,AAAA']);
        expect(o.totalDeFotos, 3);
        // Na leitura do card o campo não vem: vale o que chegou.
        expect(Oferta.fromJson(ofertaJson()).totalDeFotos, isNull);
      },
    );

    test('só proposta não tem preço', () {
      final o = oferta(modelo: 'negociavel', preco: null);
      expect(o.modeloPreco, ModeloPreco.negociavel);
      expect(o.modeloPreco.temPreco, isFalse);
      expect(o.modeloPreco.aceitaProposta, isTrue);
      expect(o.textoPorKg, isNull);
    });

    test('categoria e modalidade desconhecidas não derrubam a leitura', () {
      final o = Oferta.fromJson(
        ofertaJson(categoria: 'qualquer', modalidades: ['voo']),
      );
      expect(o.categoriaPrincipal.label, 'Outro');
      expect(o.modalidades, isEmpty);
    });

    test('status que não aparecem no mapa', () {
      expect(oferta(status: 'agendada').noMapa, isFalse);
      expect(oferta(status: 'finalizada').noMapa, isFalse);
      expect(oferta(status: 'negociando').noMapa, isTrue);
    });
  });

  group('valor por quilo estimado', () {
    test('sai da quantidade escrita', () {
      expect(oferta().textoPorKg, '≈ R\$ 1,85/kg');
      expect(
        oferta(preco: 96000, quantidade: 'Aprox. 800 kg').textoPorKg,
        '≈ R\$ 1,20/kg',
      );
    });

    test('o peso numérico dos materiais vale mais que o texto', () {
      // Texto diz 1.200 kg; o peso por material diz 1.000 kg.
      final o = oferta(pesoKg: 1000);
      expect(o.textoPorKg, '≈ R\$ 2,22/kg');
    });

    test('quantidade sem peso legível não mostra estimativa', () {
      expect(oferta(quantidade: '2 sacolas').textoPorKg, isNull);
      expect(oferta(quantidade: '5 sacos de 10 kg').textoPorKg, isNull);
      expect(oferta(quantidade: null).textoPorKg, isNull);
    });
  });

  group('distância', () {
    test('Campinas a Sumaré passa de 15 km e não chega a 30', () {
      final o = oferta(lat: -22.9056, lng: -47.0608);
      final km = o.distanciaKm(-22.8219, -47.2669)!;
      expect(km, inInclusiveRange(15, 30));
    });

    test('sem ponto de referência, sem distância', () {
      expect(oferta().distanciaKm(null, null), isNull);
    });

    test('o mesmo ponto fica a zero', () {
      final o = oferta();
      expect(o.distanciaKm(o.latitude, o.longitude), closeTo(0, 0.001));
    });
  });
}
