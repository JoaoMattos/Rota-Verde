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
        // Servidor que não manda o campo: vale o que chegou.
        expect(Oferta.fromJson(ofertaJson()).totalDeFotos, isNull);
      },
    );

    test('da lista: a miniatura é a capa da posição 0, e o caminho da foto '
        'inteira sai pela posição', () {
      final json = ofertaJson()..['totalDeFotos'] = 3;
      (json['materiais'] as List)[0]['fotos'] = ['data:image/jpeg;base64,MINI'];

      final o = Oferta.fromJson(json);
      expect(o.quantasFotos, 3);
      expect(o.miniaturaDa(0), 'data:image/jpeg;base64,MINI');
      expect(o.miniaturaDa(1), isNull);
      expect(o.caminhoDaFoto(0), '/coletas/1/fotos/0');
      expect(o.caminhoDaFoto(2), '/coletas/1/fotos/2');
    });

    test(
      'da leitura do card: {miniatura, url} por foto, alinhados pela posição',
      () {
        final json = ofertaJson()..['totalDeFotos'] = 3;
        (json['materiais'] as List)
          ..[0]['fotos'] = [
            {
              'miniatura': 'data:image/jpeg;base64,UM',
              'url': '/coletas/1/fotos/0',
            },
            {'miniatura': null, 'url': '/coletas/1/fotos/1'},
          ]
          ..add({
            'categoria': 'papel',
            'descricao': 'Papel',
            'fotos': [
              {
                'miniatura': 'data:image/jpeg;base64,TRES',
                'url': '/coletas/1/fotos/2',
              },
            ],
          });

        final o = Oferta.fromJson(json);
        // As capas que dá para mostrar já, sem a posição vazia.
        expect(o.fotos, [
          'data:image/jpeg;base64,UM',
          'data:image/jpeg;base64,TRES',
        ]);
        // Por posição, com o vazio no lugar dele.
        expect(o.miniaturas, [
          'data:image/jpeg;base64,UM',
          null,
          'data:image/jpeg;base64,TRES',
        ]);
        expect(o.caminhoDaFoto(1), '/coletas/1/fotos/1');
        expect(o.quantasFotos, 3);
        // O caminho relativo não vira capa: não dá para mostrá-lo sem a API.
        expect(o.fotos.any((f) => f.startsWith('/')), isFalse);
      },
    );

    test('sem o total do servidor, conta as fotos que vieram', () {
      final json = ofertaJson();
      (json['materiais'] as List)[0]['fotos'] = [
        {'miniatura': null, 'url': '/coletas/1/fotos/0'},
        {'miniatura': null, 'url': '/coletas/1/fotos/1'},
      ];

      final o = Oferta.fromJson(json);
      expect(o.fotos, isEmpty);
      expect(o.quantasFotos, 2);
    });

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
