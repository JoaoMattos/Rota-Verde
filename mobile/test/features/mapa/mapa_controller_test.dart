import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/api_exceptions.dart';
import 'package:rota_verde/core/ui/material_visual.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/mapa/presentation/mapa_controller.dart';

import '../../support/ofertas.dart';

void main() {
  // Campinas, centro: o ponto de referência da pessoa.
  const lat = -22.9056;
  const lng = -47.0608;

  final pead = oferta(id: 1, lat: -22.9056, lng: -47.0608);
  final papelao = oferta(
    id: 2,
    titulo: 'Papelão OCC',
    categoria: 'papelao',
    preco: 115200,
    quantidade: 'Aprox. 1.800 kg',
    // Sumaré: mais longe que Campinas.
    lat: -22.8219,
    lng: -47.2669,
    geradorId: 3,
    geradorNome: 'Vale Verde Papéis',
    modalidades: ['retirada'],
    endereco: 'Av. das Indústrias, 90, Sumaré',
  );
  final bigbag = oferta(
    id: 3,
    titulo: 'Big bag de PP',
    preco: 38000,
    quantidade: 'Aprox. 450 kg',
    lat: -22.90561,
    lng: -47.06082,
    modalidades: ['entrega_gerador'],
  );
  final semPeso = oferta(
    id: 4,
    titulo: 'Sucata mista',
    categoria: 'metal',
    quantidade: '2 caçambas',
    lat: -22.95,
    lng: -47.1,
    geradorId: 4,
    geradorNome: 'Metalúrgica Norte',
    endereco: 'Rua do Aço, 10, Vila Industrial',
  );

  MapaController novo(List<Oferta> lista, {bool comPonto = true}) {
    final c = MapaController(
      RepositorioDeMentira(lista),
      latitude: comPonto ? lat : null,
      longitude: comPonto ? lng : null,
    );
    addTearDown(c.dispose);
    return c;
  }

  group('carregar', () {
    test('começa carregando e termina pronto', () async {
      final c = novo([pead]);
      expect(c.estado, EstadoDoMapa.carregando);
      await c.carregar();
      expect(c.estado, EstadoDoMapa.pronto);
      expect(c.todas, [pead]);
    });

    test('erro da API vira estado de erro com a mensagem', () async {
      final c = MapaController(
        RepositorioDeMentira(const [], erro: const ApiException('Fora do ar')),
      );
      addTearDown(c.dispose);
      await c.carregar();
      expect(c.estado, EstadoDoMapa.erro);
      expect(c.erro, 'Fora do ar');
    });

    test('erro inesperado também não derruba a tela', () async {
      final c = MapaController(
        RepositorioDeMentira(const [], erro: StateError('x')),
      );
      addTearDown(c.dispose);
      await c.carregar();
      expect(c.estado, EstadoDoMapa.erro);
      expect(c.erro, contains('Tente novamente'));
    });

    test('tentar de novo depois do erro funciona', () async {
      final repo = RepositorioDeMentira(const [], erro: StateError('x'));
      final c = MapaController(repo);
      addTearDown(c.dispose);
      await c.carregar();
      repo.erro = null;
      repo.ofertas = [pead];
      await c.carregar();
      expect(c.estado, EstadoDoMapa.pronto);
      expect(c.todas.length, 1);
    });
  });

  group('ordem e distância', () {
    test('com ponto de referência, da mais perto para a mais longe', () async {
      final c = novo([papelao, semPeso, pead]);
      await c.carregar();
      expect(c.visiveis.map((o) => o.id), [1, 4, 2]);
    });

    test('sem ponto de referência, mantém a ordem do servidor', () async {
      final c = novo([papelao, pead], comPonto: false);
      await c.carregar();
      expect(c.visiveis.map((o) => o.id), [2, 1]);
      expect(c.distanciaDe(pead), isNull);
    });
  });

  group('filtros', () {
    Future<MapaController> comTodas() async {
      final c = novo([pead, papelao, bigbag, semPeso]);
      await c.carregar();
      return c;
    }

    test('por material', () async {
      final c = await comTodas();
      c.aplicar(const FiltrosDoMapa(materiais: {MaterialCat.papelao}));
      expect(c.visiveis.map((o) => o.id), [2]);
      expect(c.filtros.ativos, 1);
    });

    test('por região (o último trecho do endereço)', () async {
      final c = await comTodas();
      c.aplicar(const FiltrosDoMapa(regiao: 'Sumaré'));
      expect(c.visiveis.map((o) => o.id), [2]);
      expect(c.regioes, ['Cambuí', 'Sumaré', 'Vila Industrial']);
    });

    test('por faixa de quantidade, em kg', () async {
      final c = await comTodas();
      c.aplicar(
        const FiltrosDoMapa(quantidadeMinKg: 500, quantidadeMaxKg: 1500),
      );
      // 1.200 kg entra; 1.800 e 450 saem. "2 caçambas" não tem peso e fica.
      expect(c.visiveis.map((o) => o.id).toSet(), {1, 4});
    });

    test('por como o material sai', () async {
      final c = await comTodas();
      c.aplicar(const FiltrosDoMapa(modalidades: {Modalidade.entregaGerador}));
      expect(c.visiveis.map((o) => o.id), [3]);
    });

    test('filtros se somam e a contagem do botão acompanha', () async {
      final c = await comTodas();
      const f = FiltrosDoMapa(
        materiais: {MaterialCat.plastico},
        modalidades: {Modalidade.retirada},
      );
      expect(c.quantasCom(f), 1);
      expect(f.ativos, 2);
      c.aplicar(f);
      expect(c.visiveis.map((o) => o.id), [1]);
      c.limparFiltros();
      expect(c.visiveis.length, 4);
      expect(c.filtros.vazio, isTrue);
    });
  });

  group('bolhas', () {
    test('ofertas no mesmo lugar viram um pino só', () async {
      final c = novo([pead, bigbag, papelao]);
      await c.carregar();
      final grupos = c.grupos;
      expect(grupos.length, 2);
      final bolha = grupos.firstWhere((g) => !g.unica);
      expect(bolha.ofertas.map((o) => o.id).toSet(), {1, 3});
    });
  });

  group('busca', () {
    Future<MapaController> comTodas() async {
      final c = novo([pead, papelao, bigbag, semPeso]);
      await c.carregar();
      return c;
    }

    test(
      'acha material, empresa e oferta ao mesmo tempo, sem acento',
      () async {
        final c = await comTodas();
        final r = c.resultadoDaBusca('plast');
        expect(r.materiais.map((e) => e.$1), [MaterialCat.plastico]);
        expect(r.materiais.single.$2, 2);
        expect(r.ofertas.map((o) => o.id).toSet(), {1, 3});

        final e = c.resultadoDaBusca('vale verde');
        expect(e.empresas.single.single.id, 2);

        final papel = c.resultadoDaBusca('papelao');
        expect(papel.ofertas.single.id, 2);
      },
    );

    test('texto vazio ou sem resultado', () async {
      final c = await comTodas();
      expect(c.resultadoDaBusca('   ').vazio, isTrue);
      expect(c.resultadoDaBusca('xyzxyz').vazio, isTrue);
    });
  });
}
