import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_verde/core/api/endpoints/coletas_api.dart';
import 'package:rota_verde/core/api/endpoints/frete_api.dart';
import 'package:rota_verde/core/cep/cep_service.dart';
import 'package:rota_verde/core/device/miniatura_da_foto.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/ui/material_visual.dart';
import 'package:rota_verde/features/mapa/data/modo_de_transporte.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/vender/data/cadastro.dart';
import 'package:rota_verde/features/vender/presentation/cadastro_controller.dart';

import '../../support/dispositivos.dart';
import '../../support/servidor_de_mentira.dart';

/// O que o AwesomeAPI devolve para 13015-904.
String cepJson() => jsonEncode({
  'cep': '13015904',
  'address': 'Rua Barão de Jaguara',
  'district': 'Cambuí',
  'city': 'Campinas',
  'state': 'SP',
  'lat': '-22.9056',
  'lng': '-47.0608',
});

Map<String, dynamic> sugestao({bool estimou = false, String? aviso}) => {
  'valorSugerido': '180.00',
  'estimouPeso': estimou,
  if (aviso != null) 'aviso': aviso,
  'memoria': {
    'itens': [
      {
        'rotulo': 'Tarifa base',
        'detalhe': 'valor fixo por acionamento',
        'valor': '60.00',
      },
      {
        'rotulo': 'Deslocamento',
        'detalhe': 'R\$ 2,20 por km × 12 km',
        'valor': '26.40',
      },
    ],
    'pesoTotalKg': 1200,
    'bruto': '174.24',
    'arredondamento': 'R\$ 174,24 arredondado para R\$ 180,00.',
    'origemDosParametros': 'Os parâmetros são arbitrados, não medidos.',
  },
};

/// A foto que a câmera de mentira devolve, como vai ao servidor.
final fotoPng = FotoEscolhida(bytes: pngMinimo, mime: 'image/png').dataUrl;

void main() {
  late ServidorDeMentira servidor;
  late List<String> consultasDeCep;
  final hoje = DateTime(2026, 10, 25, 12);

  CadastroDeResiduoController criar({
    String? cepInicial,
    String? enderecoInicial,
    String? numeroInicial,
    http.Response Function(http.Request)? cep,
    SeletorDeFoto? seletor,
    GeradorDeMiniatura? miniaturas,
  }) {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final c = CadastroDeResiduoController(
      coletas: ColetasApi(cliente),
      frete: FreteApi(cliente),
      cepService: CepService(
        client: MockClient((r) async {
          consultasDeCep.add(r.url.path);
          // UTF-8 como o serviço de verdade: `http.Response` com texto usaria
          // latin1 e estragaria os acentos.
          return (cep ??
              (_) => http.Response.bytes(
                utf8.encode(cepJson()),
                200,
                headers: const {
                  'content-type': 'application/json; charset=utf-8',
                },
              ))(r);
        }),
      ),
      seletor: seletor ?? fotoDeMentira(),
      miniaturas: miniaturas,
      agora: () => hoje,
      cepInicial: cepInicial,
      enderecoInicial: enderecoInicial,
      numeroInicial: numeroInicial,
    );
    addTearDown(c.dispose);
    return c;
  }

  /// Preenche tudo o que as cinco etapas pedem, para testar a publicação.
  Future<void> preencher(CadastroDeResiduoController c) async {
    c.alternarMaterial(MaterialCat.plastico);
    c.definirPeso(MaterialCat.plastico, '1.200');
    c.definirQuantidade('Aprox. 1.200 kg, 6 big bags');
    // RF09: a foto do resíduo é obrigatória.
    await c.escolherFoto(OrigemDaFoto.galeria);
    c.definirObservacoes('Material limpo.');
    c.definirEndereco('Rua Barão de Jaguara, Cambuí, Campinas');
    c.definirNumero('215');
    c.definirCep('13015904');
    c.definirPreco(222000);
    c.definirFrete(18000);
    c.adicionarJanela(
      JanelaDoCadastro(
        dia: DateTime(2026, 10, 29),
        inicio: 9 * 60,
        fim: 11 * 60,
        modo: ModoDeTransporte.comprador,
      ),
    );
  }

  setUp(() {
    consultasDeCep = [];
    servidor = ServidorDeMentira()
      ..json('POST frete/sugestao', sugestao())
      ..json('POST coletas', {'id': 77, 'status': 'disponivel'});
  });

  group('validação por etapa', () {
    test(
      'informações pedem material, quantidade, foto, CEP e endereço',
      () async {
        final c = criar();
        expect(
          c.problemaDa(EtapaDoCadastro.informacoes),
          contains('tipo de material'),
        );

        c.alternarMaterial(MaterialCat.plastico);
        expect(
          c.problemaDa(EtapaDoCadastro.informacoes),
          'Informe a quantidade aproximada.',
        );

        c.definirQuantidade('Aprox. 1.200 kg');
        expect(
          c.problemaDa(EtapaDoCadastro.informacoes),
          contains('Adicione ao menos uma foto do resíduo'),
        );

        await c.escolherFoto(OrigemDaFoto.camera);
        expect(c.problemaDa(EtapaDoCadastro.informacoes), contains('CEP'));

        c.definirCep('13015-904');
        expect(
          c.problemaDa(EtapaDoCadastro.informacoes),
          'Informe o endereço.',
        );
      },
    );

    test('peso que não é número barra a etapa e diz de qual material', () {
      final c = criar();
      c.alternarMaterial(MaterialCat.papel);
      c.definirPeso(MaterialCat.papel, 'muito');
      expect(
        c.problemaDa(EtapaDoCadastro.informacoes),
        contains('peso de papel'),
      );
    });

    test('preço fixo pede o preço do lote; só proposta, não', () {
      final c = criar();
      c.definirFrete(18000);
      expect(c.problemaDa(EtapaDoCadastro.preco), 'Informe o preço do lote.');

      c.escolherModelo(ModeloPreco.negociavel);
      expect(c.problemaDa(EtapaDoCadastro.preco), isNull);
    });

    test('o frete é obrigatório, mas zero é um valor válido', () {
      final c = criar();
      c.escolherModelo(ModeloPreco.negociavel);
      expect(c.problemaDa(EtapaDoCadastro.preco), contains('preço do frete'));

      c.definirFrete(0);
      expect(c.problemaDa(EtapaDoCadastro.preco), isNull);
    });

    test('disponibilidade pede ao menos um horário, cada um com um modo', () {
      final c = criar();
      expect(
        c.problemaDa(EtapaDoCadastro.disponibilidade),
        'Adicione pelo menos um horário.',
      );

      c.adicionarJanela(
        JanelaDoCadastro(
          dia: DateTime(2026, 10, 29),
          inicio: 540,
          fim: 660,
          modo: ModoDeTransporte.vendedor,
        ),
      );
      expect(c.problemaDa(EtapaDoCadastro.disponibilidade), isNull);
    });

    group('quem faz o transporte', () {
      JanelaDoCadastro janela(ModoDeTransporte modo, {int dia = 29}) =>
          JanelaDoCadastro(
            dia: DateTime(2026, 10, dia),
            inicio: 540,
            fim: 660,
            modo: modo,
          );

      test('o horário novo começa com a escolha do anterior', () {
        final c = criar();
        expect(c.modoParaNovaJanela, isNull);

        c.adicionarJanela(janela(ModoDeTransporte.terceiro));
        expect(c.modoParaNovaJanela, ModoDeTransporte.terceiro);

        // Trocar o modo de um horário já adicionado também conta como a
        // última escolha.
        c.escolherModo(0, ModoDeTransporte.vendedor);
        expect(c.janelas.single.modo, ModoDeTransporte.vendedor);
        expect(c.modoParaNovaJanela, ModoDeTransporte.vendedor);

        c.recomecar();
        expect(c.modoParaNovaJanela, isNull);
      });

      test(
        'cada modo vai ao servidor como a lista exata de tiposLogistica',
        () {
          expect(
            janela(ModoDeTransporte.terceiro).paraEnvio()['tiposLogistica'],
            ['terceirizada'],
          );
          expect(
            janela(ModoDeTransporte.comprador).paraEnvio()['tiposLogistica'],
            ['retirada', 'terceirizada'],
          );
          expect(
            janela(ModoDeTransporte.vendedor).paraEnvio()['tiposLogistica'],
            ['entrega_gerador'],
          );
        },
      );

      test('frete zero só vale quando é o vendedor quem entrega', () {
        final c = criar();
        c.escolherModelo(ModeloPreco.negociavel);
        c.definirFrete(0);
        c.adicionarJanela(janela(ModoDeTransporte.vendedor));
        expect(c.freteObrigatorio, isFalse);
        expect(c.problemaDa(EtapaDoCadastro.disponibilidade), isNull);
        expect(c.problemaDa(EtapaDoCadastro.preco), isNull);

        // Um horário com transportadora (terceiro ou comprador) passa a
        // exigir frete: o problema aparece no horário e, para quem volta, no
        // preço.
        for (final modo in [
          ModoDeTransporte.terceiro,
          ModoDeTransporte.comprador,
        ]) {
          c.escolherModo(0, modo);
          expect(c.freteZeroComTransportadora, isTrue);
          expect(
            c.problemaDa(EtapaDoCadastro.disponibilidade),
            contains('frete está em zero'),
          );
          expect(
            c.problemaDa(EtapaDoCadastro.preco),
            contains('maior que zero'),
          );
        }

        c.definirFrete(1);
        expect(c.problemaDa(EtapaDoCadastro.disponibilidade), isNull);
        expect(c.problemaDa(EtapaDoCadastro.preco), isNull);
      });

      test(
        'publicar com frete zero e transportadora não chama o servidor',
        () async {
          final c = criar();
          await preencher(c);
          c.definirFrete(0);
          expect(await c.publicar(), isFalse);
          expect(c.erro, contains('maior que zero'));
          expect(servidor.de('POST coletas'), isEmpty);
        },
      );

      test(
        'os modos oferecidos saem na ordem terceiro, comprador, vendedor',
        () {
          final c = criar();
          c.adicionarJanela(janela(ModoDeTransporte.vendedor));
          c.adicionarJanela(janela(ModoDeTransporte.terceiro, dia: 30));
          c.adicionarJanela(janela(ModoDeTransporte.vendedor, dia: 31));
          expect(c.modosOferecidos, [
            ModoDeTransporte.terceiro,
            ModoDeTransporte.vendedor,
          ]);
        },
      );
    });

    test('pagamento começa com PIX e exige ao menos uma forma', () {
      final c = criar();
      expect(c.formas, {FormaDePagamento.pix});
      c.alternarForma(FormaDePagamento.pix);
      expect(
        c.problemaDa(EtapaDoCadastro.pagamento),
        contains('forma de pagamento'),
      );
    });
  });

  group('navegação', () {
    test('não avança com a etapa incompleta, e mostra o motivo', () {
      final c = criar();
      expect(c.avancar(), isFalse);
      expect(c.etapa, EtapaDoCadastro.informacoes);
      expect(c.erro, contains('tipo de material'));
    });

    test('avança etapa por etapa até a confirmação', () async {
      final c = criar();
      await preencher(c);
      for (final esperada in [
        EtapaDoCadastro.preco,
        EtapaDoCadastro.disponibilidade,
        EtapaDoCadastro.pagamento,
        EtapaDoCadastro.confirmar,
      ]) {
        expect(c.avancar(), isTrue);
        expect(c.etapa, esperada);
      }
      expect(c.avancar(), isFalse);
    });

    test('voltar e irPara só andam para trás', () async {
      final c = criar();
      await preencher(c);
      c.avancar();
      c.avancar();
      expect(c.etapa, EtapaDoCadastro.disponibilidade);

      c.irPara(EtapaDoCadastro.pagamento);
      expect(c.etapa, EtapaDoCadastro.disponibilidade);
      c.irPara(EtapaDoCadastro.informacoes);
      expect(c.etapa, EtapaDoCadastro.informacoes);
      expect(c.voltar(), isFalse);
    });

    test('só marca alteração quando a pessoa mexeu em algo', () {
      final c = criar();
      expect(c.temAlteracao, isFalse);
      c.alternarMaterial(MaterialCat.vidro);
      expect(c.temAlteracao, isTrue);
    });
  });

  group('CEP', () {
    test('com os 8 dígitos consulta e preenche o endereço', () async {
      final c = criar();
      c.definirCep('13015904');
      await pumpEventQueue();

      expect(c.cep, '13015-904');
      expect(c.cepLocalizado, isTrue);
      expect(c.endereco, 'Rua Barão de Jaguara, Cambuí, Campinas');
      expect(c.buscandoCep, isFalse);
      expect(consultasDeCep, ['/json/13015904']);
    });

    test('CEP pela metade não consulta nada', () {
      final c = criar();
      c.definirCep('13015');
      expect(consultasDeCep, isEmpty);
      expect(c.cepLocalizado, isFalse);
    });

    test('CEP que não existe pede o endereço à mão, sem travar', () async {
      final c = criar(cep: (_) => http.Response('{}', 404));
      c.definirCep('99999999');
      await pumpEventQueue();

      expect(c.cepLocalizado, isFalse);
      expect(c.erroCep, contains('Digite o endereço'));
      expect(c.buscandoCep, isFalse);
    });

    test('o CEP do perfil sem endereço é consultado ao abrir', () async {
      final c = criar(cepInicial: '13015904');
      await pumpEventQueue();

      expect(c.cepLocalizado, isTrue);
      expect(c.endereco, contains('Barão de Jaguara'));
    });

    test('endereço do perfil já preenchido não é sobrescrito', () async {
      final c = criar(
        cepInicial: '13015904',
        enderecoInicial: 'Meu endereço',
        numeroInicial: '10',
      );
      await pumpEventQueue();

      expect(c.endereco, 'Meu endereço');
      expect(c.numero, '10');
      // A consulta acontece (é ela que dá a posição), mas só para isso.
      expect(consultasDeCep, hasLength(1));
      expect(c.cepLocalizado, isTrue);
      expect(c.temLocal, isTrue);
    });

    test('CEP do perfil que o serviço não conhece não acusa erro', () async {
      final c = criar(
        cepInicial: '13015904',
        enderecoInicial: 'Meu endereço',
        cep: (_) => http.Response('{}', 404),
      );
      await pumpEventQueue();

      expect(c.erroCep, isNull);
      expect(c.endereco, 'Meu endereço');
      expect(c.temLocal, isFalse);
    });
  });

  group('a posição do material (latOrigem e lngOrigem)', () {
    test('a posição do CEP segue no anúncio, como na web', () async {
      final c = criar();
      c.definirCep('13015904');
      await pumpEventQueue();

      expect(c.temLocal, isTrue);
      expect(c.localAjustado, isFalse);
      final corpo = c.corpo();
      expect(corpo['latOrigem'], -22.9056);
      expect(corpo['lngOrigem'], -47.0608);
    });

    test(
      'sem posição, o corpo não leva nada e o servidor procura o endereço',
      () async {
        final c = criar(cep: (_) => http.Response('{}', 404));
        c.definirCep('13015904');
        await pumpEventQueue();

        expect(c.temLocal, isFalse);
        final corpo = c.corpo();
        expect(corpo.containsKey('latOrigem'), isFalse);
        expect(corpo.containsKey('lngOrigem'), isFalse);
      },
    );

    test('o serviço de CEP que devolve 0,0 não vira posição', () async {
      final c = criar(
        cep: (_) => http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'address': 'Rua X',
              'district': 'Y',
              'city': 'Z',
              'state': 'MG',
              'lat': '0',
              'lng': '0',
            }),
          ),
          200,
        ),
      );
      c.definirCep('13015904');
      await pumpEventQueue();

      expect(c.cepLocalizado, isTrue);
      expect(c.temLocal, isFalse);
    });

    test('coordenada fora do planeta não vira posição', () async {
      final c = criar(
        cep: (_) => http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'address': 'Rua X',
              'city': 'Z',
              'state': 'MG',
              'lat': '123',
              'lng': '-47',
            }),
          ),
          200,
        ),
      );
      c.definirCep('13015904');
      await pumpEventQueue();

      expect(c.temLocal, isFalse);
    });

    test('o pino que a pessoa ajustou vale mais que o do CEP', () async {
      final c = criar();
      c.definirCep('13015904');
      await pumpEventQueue();

      c.definirLocal(-22.9100, -47.0700);

      expect(c.localAjustado, isTrue);
      final corpo = c.corpo();
      expect(corpo['latOrigem'], -22.91);
      expect(corpo['lngOrigem'], -47.07);
    });

    test('trocar o CEP descarta o pino de antes', () async {
      final c = criar();
      c.definirCep('13015904');
      await pumpEventQueue();
      c.definirLocal(-22.9100, -47.0700);

      c.definirCep('13015000');
      // Antes de a nova consulta voltar, não há posição nenhuma.
      expect(c.temLocal, isFalse);
      expect(c.localAjustado, isFalse);

      await pumpEventQueue();
      // A consulta nova traz a posição do CEP novo.
      expect(c.temLocal, isTrue);
      expect(c.localAjustado, isFalse);
    });

    test('uma consulta que chega depois do ajuste não o desfaz', () async {
      final c = criar();
      c.definirCep('13015904');
      c.definirLocal(-22.9100, -47.0700);
      await pumpEventQueue();

      expect(c.latitude, -22.91);
      expect(c.longitude, -47.07);
      expect(c.localAjustado, isTrue);
    });
  });

  group('sugestão de frete (a conta é do servidor)', () {
    test('manda os materiais com peso, o CEP e a quantidade', () async {
      final c = criar();
      c.alternarMaterial(MaterialCat.plastico);
      c.alternarMaterial(MaterialCat.papel);
      c.definirPeso(MaterialCat.plastico, '1.200');
      c.definirQuantidade('Aprox. 1.200 kg');
      c.definirCep('13015-904');
      await c.buscarSugestao();

      expect(servidor.de('POST frete/sugestao').single.corpo, {
        'materiais': [
          {'categoria': 'plastico', 'quantidadeEstimadaKg': 1200},
          {'categoria': 'papel'},
        ],
        'cepOrigem': '13015904',
        'quantidadeEstimada': 'Aprox. 1.200 kg',
      });
    });

    test('guarda o valor e a memória de cálculo em centavos', () async {
      final c = criar();
      c.alternarMaterial(MaterialCat.plastico);
      await c.buscarSugestao();

      final s = c.sugestao!;
      expect(s.valorCentavos, 18000);
      expect(s.itens.map((i) => i.rotulo), ['Tarifa base', 'Deslocamento']);
      expect(s.itens.first.valorCentavos, 6000);
      expect(s.brutoCentavos, 17424);
      expect(s.origemDosParametros, contains('arbitrados'));
      expect(s.estimouPeso, isFalse);
    });

    test(
      'usar a sugestão preenche o frete, que a pessoa ainda pode mudar',
      () async {
        final c = criar();
        c.alternarMaterial(MaterialCat.plastico);
        await c.buscarSugestao();
        c.usarSugestao();
        expect(c.freteCentavos, 18000);

        c.definirFrete(15000);
        expect(c.freteCentavos, 15000);
      },
    );

    test('sem material não pede nada ao servidor', () async {
      final c = criar();
      await c.buscarSugestao();

      expect(servidor.de('POST frete/sugestao'), isEmpty);
    });

    test('falha do serviço vira aviso e deixa digitar o frete', () async {
      servidor.erro(
        'POST frete/sugestao',
        'Serviço de frete indisponível.',
        status: 400,
      );
      final c = criar();
      c.alternarMaterial(MaterialCat.plastico);
      await c.buscarSugestao();

      expect(c.sugestao, isNull);
      expect(c.erroSugestao, 'Serviço de frete indisponível.');
      expect(c.buscandoSugestao, isFalse);
    });

    test(
      'quando o peso foi estimado, o aviso do servidor chega à tela',
      () async {
        servidor.json(
          'POST frete/sugestao',
          sugestao(estimou: true, aviso: 'Peso padrão usado.'),
        );
        final c = criar();
        c.alternarMaterial(MaterialCat.plastico);
        await c.buscarSugestao();

        expect(c.sugestao!.estimouPeso, isTrue);
        expect(c.sugestao!.aviso, 'Peso padrão usado.');
      },
    );
  });

  group('valor por quilo (só estimativa)', () {
    test(
      'usa a soma dos pesos digitados quando todos os materiais têm peso',
      () {
        final c = criar();
        c.alternarMaterial(MaterialCat.plastico);
        c.alternarMaterial(MaterialCat.papel);
        c.definirPeso(MaterialCat.plastico, '1.000');
        c.definirPeso(MaterialCat.papel, '200');
        c.definirPreco(222000);

        expect(c.textoPorKg, '≈ R\$ 1,85/kg');
      },
    );

    test('sem peso em todos, lê da quantidade aproximada, se for segura', () {
      final c = criar();
      c.alternarMaterial(MaterialCat.plastico);
      c.definirQuantidade('Aprox. 1.200 kg');
      c.definirPreco(222000);
      expect(c.textoPorKg, '≈ R\$ 1,85/kg');

      c.definirQuantidade('5 sacos de 10 kg');
      expect(c.textoPorKg, isNull);
    });

    test('só proposta não tem preço, logo não tem valor por quilo', () {
      final c = criar();
      c.alternarMaterial(MaterialCat.plastico);
      c.definirQuantidade('Aprox. 1.200 kg');
      c.definirPreco(222000);
      c.escolherModelo(ModeloPreco.negociavel);

      expect(c.textoPorKg, isNull);
    });
  });

  group('publicar', () {
    test(
      'o corpo leva centavos, o CEP formatado e as janelas no formato do servidor',
      () async {
        final c = criar();
        await preencher(c);
        c.alternarForma(FormaDePagamento.transferencia);

        expect(c.corpo(), {
          'enderecoOrigem': 'Rua Barão de Jaguara, Cambuí, Campinas, 215',
          'cepOrigem': '13015-904',
          'modeloPreco': 'fixo',
          'precoSugerido': 222000,
          'precoFrete': 18000,
          'quantidadeEstimada': 'Aprox. 1.200 kg, 6 big bags',
          'observacoes': 'Material limpo.',
          'formasPagamento': ['pix', 'transferencia'],
          'materiais': [
            {
              'categoria': 'plastico',
              'descricao': 'Plástico',
              'quantidadeEstimadaKg': 1200,
              'fotos': [fotoPng],
              // A miniatura feita no aparelho, na mesma posição da foto.
              'miniaturas': [startsWith('data:image/jpeg;base64,')],
            },
          ],
          'disponibilidades': [
            {
              'dia': '2026-10-29',
              'horaInicio': '09:00',
              'horaFim': '11:00',
              'tiposLogistica': ['retirada', 'terceirizada'],
            },
          ],
        });
      },
    );

    test('só proposta vai sem preço, e sem observação vai nulo', () async {
      final c = criar();
      await preencher(c);
      c.definirObservacoes('   ');
      c.escolherModelo(ModeloPreco.negociavel);

      final corpo = c.corpo();
      expect(corpo['precoSugerido'], isNull);
      expect(corpo['modeloPreco'], 'negociavel');
      expect(corpo['observacoes'], isNull);
    });

    test('publica no servidor e guarda o id', () async {
      final c = criar();
      await preencher(c);
      final ok = await c.publicar();

      expect(ok, isTrue);
      expect(c.publicado, isTrue);
      expect(c.idPublicado, 77);
      final enviado =
          servidor.de('POST coletas').single.corpo! as Map<String, dynamic>;
      // O cliente converte os centavos em reais na saída: R$ 2.220,00 e R$ 180,00.
      expect(enviado['precoSugerido'], 2220);
      expect(enviado['precoFrete'], 180);
    });

    test('com algo faltando nem chama o servidor', () async {
      final c = criar();
      final ok = await c.publicar();

      expect(ok, isFalse);
      expect(c.erro, isNotNull);
      expect(servidor.de('POST coletas'), isEmpty);
    });

    test('a recusa do servidor aparece e deixa tentar de novo', () async {
      servidor.erro(
        'POST coletas',
        'informe ao menos uma janela de data e hora',
      );
      final c = criar();
      await preencher(c);
      final ok = await c.publicar();

      expect(ok, isFalse);
      expect(c.publicado, isFalse);
      expect(c.erro, 'informe ao menos uma janela de data e hora');
      expect(c.publicando, isFalse);
    });

    test('recomeçar zera o anúncio e mantém o endereço', () async {
      final c = criar();
      await preencher(c);
      await c.publicar();
      c.recomecar();

      expect(c.publicado, isFalse);
      expect(c.materiais, isEmpty);
      expect(c.janelas, isEmpty);
      expect(c.etapa, EtapaDoCadastro.informacoes);
      expect(c.formas, {FormaDePagamento.pix});
      expect(c.endereco, isNotEmpty);
      expect(c.cep, '13015-904');
    });

    test('as modalidades oferecidas são a união das janelas', () {
      final c = criar();
      c.adicionarJanela(
        JanelaDoCadastro(
          dia: DateTime(2026, 10, 29),
          inicio: 540,
          fim: 660,
          modo: ModoDeTransporte.vendedor,
        ),
      );
      c.adicionarJanela(
        JanelaDoCadastro(
          dia: DateTime(2026, 10, 30),
          inicio: 840,
          fim: 960,
          modo: ModoDeTransporte.terceiro,
        ),
      );

      expect(c.modalidadesOferecidas, [
        Modalidade.entregaGerador,
        Modalidade.terceirizada,
      ]);
    });
  });

  group('a foto do resíduo (RF09)', () {
    test(
      'começa sem foto, e a foto escolhida entra reduzida pelo seletor',
      () async {
        final camera = fotoDeMentira();
        final c = criar(seletor: camera);
        expect(c.fotos, isEmpty);
        expect(c.temAlteracao, isFalse);

        await c.escolherFoto(OrigemDaFoto.camera);

        expect(camera.pedidos, [OrigemDaFoto.camera]);
        expect(c.fotos.single.dataUrl, fotoPng);
        expect(c.temAlteracao, isTrue);
        expect(c.lendoFoto, isFalse);
      },
    );

    test('publicar sem foto nem chama o servidor', () async {
      final c = criar();
      await preencher(c);
      c.removerFoto(0);

      expect(await c.publicar(), isFalse);
      expect(c.erro, contains('Adicione ao menos uma foto do resíduo'));
      expect(servidor.de('POST coletas'), isEmpty);
    });

    test(
      'as fotos vão no primeiro material; a sugestão de frete não leva imagem',
      () async {
        final c = criar();
        await preencher(c);
        c.alternarMaterial(MaterialCat.vidro);
        await c.escolherFoto(OrigemDaFoto.galeria);

        final materiais = c.corpo()['materiais']! as List;
        expect((materiais[0] as Map)['fotos'], [fotoPng, fotoPng]);
        expect((materiais[1] as Map).containsKey('fotos'), isFalse);

        await c.buscarSugestao();
        expect(
          jsonEncode(servidor.de('POST frete/sugestao').last.corpo),
          isNot(contains('data:image')),
        );
      },
    );

    test('aceita até cinco fotos e avisa na sexta', () async {
      final camera = fotoDeMentira();
      final c = criar(seletor: camera);
      for (var i = 0; i < CadastroDeResiduoController.maximoDeFotos; i++) {
        await c.escolherFoto(OrigemDaFoto.galeria);
      }
      expect(c.fotos, hasLength(5));
      expect(c.cabeFoto, isFalse);

      await c.escolherFoto(OrigemDaFoto.galeria);
      expect(c.fotos, hasLength(5));
      expect(c.erroDaFoto, contains('até 5 fotos'));
      // A sexta nem abre a câmera.
      expect(camera.pedidos, hasLength(5));

      c.removerFoto(4);
      expect(c.cabeFoto, isTrue);
      expect(c.erroDaFoto, isNull);
    });

    test('foto acima de 2 MB é recusada com o motivo', () async {
      final c = criar(
        seletor: SeletorDeMentira(
          foto: FotoEscolhida(
            bytes: Uint8List(CadastroDeResiduoController.limiteDaFoto),
          ),
        ),
      );
      await c.escolherFoto(OrigemDaFoto.camera);

      expect(c.fotos, isEmpty);
      expect(c.erroDaFoto, contains('passa de 2 MB'));
    });

    test('desistir da câmera não muda nada', () async {
      final c = criar(seletor: SeletorDeMentira());
      await c.escolherFoto(OrigemDaFoto.camera);

      expect(c.fotos, isEmpty);
      expect(c.erroDaFoto, isNull);
    });

    test('permissão negada vira aviso com o caminho dos ajustes', () async {
      final c = criar(
        seletor: SeletorDeMentira(
          erro: const FotoIndisponivel(
            'O aplicativo não tem permissão para a câmera.',
            permissaoNegada: true,
          ),
        ),
      );
      await c.escolherFoto(OrigemDaFoto.camera);

      expect(c.erroDaFoto, 'O aplicativo não tem permissão para a câmera.');
      expect(c.precisaDosAjustes, isTrue);
    });

    test('recomeçar tira as fotos do anúncio anterior', () async {
      final c = criar();
      await preencher(c);
      await c.publicar();
      c.recomecar();

      expect(c.fotos, isEmpty);
      expect(c.miniaturas, isEmpty);
    });
  });

  group('a miniatura de cada foto (a capa leve da lista do mapa)', () {
    test('cada foto vai com a sua miniatura, na mesma ordem', () async {
      final gerador = MiniaturasDeMentira(['data:image/jpeg;base64,UM', null]);
      final c = criar(miniaturas: gerador);
      await preencher(c);
      await c.escolherFoto(OrigemDaFoto.galeria);

      final material = (c.corpo()['materiais']! as List)[0] as Map;
      expect(material['fotos'], [fotoPng, fotoPng]);
      // A segunda não saiu: a foto vai do mesmo jeito, com nulo no lugar.
      expect(material['miniaturas'], ['data:image/jpeg;base64,UM', null]);
      expect(gerador.pedidas, 2);
    });

    test('remover uma foto tira a miniatura dela junto', () async {
      final c = criar(
        miniaturas: MiniaturasDeMentira([
          'data:image/jpeg;base64,UM',
          'data:image/jpeg;base64,DOIS',
        ]),
      );
      await c.escolherFoto(OrigemDaFoto.galeria);
      await c.escolherFoto(OrigemDaFoto.galeria);
      c.removerFoto(0);

      expect(c.fotos, hasLength(1));
      expect(c.miniaturas, ['data:image/jpeg;base64,DOIS']);
    });

    test('a foto recusada (acima de 2 MB) nem pede miniatura', () async {
      final gerador = MiniaturasDeMentira(['data:image/jpeg;base64,UM']);
      final c = criar(
        seletor: SeletorDeMentira(
          foto: FotoEscolhida(
            bytes: Uint8List(CadastroDeResiduoController.limiteDaFoto),
          ),
        ),
        miniaturas: gerador,
      );
      await c.escolherFoto(OrigemDaFoto.camera);

      expect(gerador.pedidas, 0);
      expect(c.miniaturas, isEmpty);
    });

    test(
      'sem gerador de mentira, a miniatura sai do próprio aparelho',
      () async {
        final c = criar();
        await c.escolherFoto(OrigemDaFoto.galeria);

        expect(c.miniaturas.single, startsWith('data:image/jpeg;base64,'));
      },
    );
  });
}

/// O gerador de miniatura de mentira: devolve as [respostas] na ordem e conta
/// quantas vezes foi chamado.
class MiniaturasDeMentira implements GeradorDeMiniatura {
  MiniaturasDeMentira(this.respostas);

  final List<String?> respostas;
  int pedidas = 0;

  @override
  Future<String?> miniaturaDe(FotoEscolhida foto) async {
    final resposta = pedidas < respostas.length ? respostas[pedidas] : null;
    pedidas += 1;
    return resposta;
  }
}
