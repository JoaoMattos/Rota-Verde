import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';
import 'package:rota_verde/core/ui/fundo_do_mapa.dart';
import 'package:rota_verde/core/ui/projecao_mercator.dart';

import '../../support/dispositivos.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/vendas_de_mentira.dart';

Map<String, dynamic> sugestao() => {
  'valorSugerido': '180.00',
  'estimouPeso': false,
  'memoria': {
    'itens': [
      {
        'rotulo': 'Tarifa base',
        'detalhe': 'valor fixo por acionamento',
        'valor': '60.00',
      },
    ],
    'pesoTotalKg': 1200,
    'bruto': '174.24',
    'arredondamento': 'R\$ 174,24 arredondado para R\$ 180,00.',
    'origemDosParametros': 'Os parâmetros são arbitrados, não medidos.',
  },
};

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('GET compras/propostas-recebidas', {'data': []})
      ..json('POST frete/sugestao', sugestao())
      ..json('POST coletas', {'id': 77, 'status': 'disponivel'});
  });

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  /// O campo de texto do JTextField que tem este rótulo.
  Finder campo(String rotulo) => find.descendant(
    of: find.ancestor(of: find.text(rotulo), matching: find.byType(JTextField)),
    matching: find.byType(TextField),
  );

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> digitar(WidgetTester tester, String rotulo, String texto) async {
    await tester.ensureVisible(campo(rotulo));
    await tester.pumpAndSettle();
    await tester.enterText(campo(rotulo), texto);
    await tester.pumpAndSettle();
  }

  Future<void> abrirCadastro(WidgetTester tester) async {
    await abrirVender(tester, servidor, coletas: []);
    await tester.tap(find.byTooltip('Cadastrar resíduo'));
    await tester.pumpAndSettle();
  }

  Future<void> preencherInformacoes(WidgetTester tester) async {
    await tocar(tester, find.widgetWithText(JChip, 'Plástico'));
    await digitar(tester, 'Peso de plástico (kg) · opcional', '1200');
    await digitar(
      tester,
      'Quantidade aproximada *',
      'Aprox. 1.200 kg, 6 big bags',
    );
    // RF09: sem ao menos uma foto do resíduo o cadastro não passa daqui.
    await tocar(tester, botao('Galeria'));
    await digitar(tester, 'CEP *', '13015904');
    await digitar(tester, 'Número', '215');
  }

  /// O dia de hoje no calendário (qualquer dia de hoje em diante vale) e,
  /// com [quem], a escolha de "Quem faz o transporte?" (o primeiro horário
  /// não vem com nenhuma; os seguintes herdam a do anterior).
  Future<void> adicionarHorarioDeHoje(
    WidgetTester tester, {
    String? quem = 'O comprador',
  }) async {
    await tocar(tester, botao('Adicionar horário'));
    await tester.tap(find.text('${DateTime.now().day}').first);
    await tester.pumpAndSettle();
    if (quem != null) {
      await tocar(tester, find.widgetWithText(JOptionCard, quem));
    }
    await tester.tap(botao('Adicionar horário').last);
    await tester.pumpAndSettle();
  }

  Future<void> continuar(WidgetTester tester) async {
    await tester.tap(botao('Continuar'));
    await tester.pumpAndSettle();
  }

  group('o cadastro, etapa por etapa', () {
    testWidgets('começa pelas informações, com "1 de 5" e o botão do "+"', (
      tester,
    ) async {
      await abrirCadastro(tester);

      expect(find.text('Cadastrar resíduo'), findsOneWidget);
      expect(find.text('Informações'), findsOneWidget);
      expect(find.text('1 de 5'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
    });

    testWidgets('sem preencher nada, o servidor nem é chamado', (tester) async {
      await abrirCadastro(tester);
      await continuar(tester);

      expect(
        find.text('Selecione pelo menos um tipo de material.'),
        findsOneWidget,
      );
      expect(find.text('1 de 5'), findsOneWidget);
    });

    testWidgets('o CEP preenche o endereço e mostra que foi localizado', (
      tester,
    ) async {
      await abrirCadastro(tester);
      await digitar(tester, 'CEP *', '13015904');

      expect(
        find.text('Rua Barão de Jaguara, Cambuí, Campinas'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_circle_rounded), findsWidgets);
    });

    testWidgets('sem a chave do mapa, não oferece o ajuste no mapa', (
      tester,
    ) async {
      await abrirCadastro(tester);
      await digitar(tester, 'CEP *', '13015904');

      expect(find.text('Ajustar o local no mapa'), findsNothing);
    });

    testWidgets('com o mapa do Google, o CEP abre o ajuste do pino', (
      tester,
    ) async {
      final alvos = <CameraDoMapa>[];
      ValueChanged<CameraDoMapa>? mover;
      fundoDoMapaParaTeste = (context, alvo, aoMover) {
        alvos.add(alvo);
        mover = aoMover;
        return const ColoredBox(color: Color(0xFF334455));
      };
      addTearDown(() => fundoDoMapaParaTeste = null);

      await abrirCadastro(tester);
      // Antes do CEP não há ponto para abrir.
      expect(find.text('Ajustar o local no mapa'), findsNothing);

      await digitar(tester, 'CEP *', '13015904');
      expect(find.text('Ajustar o local no mapa'), findsOneWidget);

      await tocar(tester, find.text('Ajustar o local no mapa'));
      expect(alvos.last.latitude, -22.9056);
      expect(alvos.last.longitude, -47.0608);

      mover!(
        const CameraDoMapa(latitude: -22.9100, longitude: -47.0700, zoom: 18),
      );
      await tester.pump();
      await tester.tap(find.text('Confirmar este local'));
      await tester.pumpAndSettle();

      // De volta ao cadastro, a linha diz que o ponto foi ajustado.
      expect(find.text('Local ajustado no mapa'), findsOneWidget);
      expect(find.text('Ajustar o local no mapa'), findsNothing);
    });

    testWidgets('CEP que não existe deixa digitar o endereço', (tester) async {
      await abrirVender(
        tester,
        servidor,
        coletas: [],
        cep: cepDeMentira(encontra: false),
      );
      await tester.tap(find.byTooltip('Cadastrar resíduo'));
      await tester.pumpAndSettle();
      await digitar(tester, 'CEP *', '99999999');

      expect(find.textContaining('CEP não encontrado'), findsOneWidget);
      await digitar(tester, 'Endereço *', 'Rua das Flores, Centro');
      expect(find.text('Rua das Flores, Centro'), findsOneWidget);
    });

    testWidgets('o peso de cada material aparece ao escolher o material', (
      tester,
    ) async {
      await abrirCadastro(tester);
      expect(find.textContaining('Peso de plástico'), findsNothing);

      await tocar(tester, find.widgetWithText(JChip, 'Plástico'));
      expect(find.text('Peso de plástico (kg) · opcional'), findsOneWidget);

      await tocar(tester, find.widgetWithText(JChip, 'Plástico'));
      expect(find.textContaining('Peso de plástico'), findsNothing);
    });

    testWidgets('o preço pede a sugestão de frete ao servidor e deixa usá-la', (
      tester,
    ) async {
      await abrirCadastro(tester);
      await preencherInformacoes(tester);
      await continuar(tester);

      expect(find.text('1 de 5'), findsNothing);
      expect(find.text('2 de 5'), findsOneWidget);
      expect(find.text('Preço fixo'), findsOneWidget);
      // A sugestão vem do servidor, com os materiais, o CEP e a quantidade.
      expect(servidor.de('POST frete/sugestao').single.corpo, {
        'materiais': [
          {'categoria': 'plastico', 'quantidadeEstimadaKg': 1200},
        ],
        'cepOrigem': '13015904',
        'quantidadeEstimada': 'Aprox. 1.200 kg, 6 big bags',
      });
      expect(find.text('Sugestão do sistema: R\$ 180,00'), findsOneWidget);

      await tocar(tester, botao('Usar sugestão'));
      expect(find.text('180,00'), findsOneWidget);
    });

    testWidgets(
      '"Como foi calculado" mostra a memória e a advertência do servidor',
      (tester) async {
        await abrirCadastro(tester);
        await preencherInformacoes(tester);
        await continuar(tester);
        await tocar(tester, find.text('Como foi calculado'));

        expect(find.text('Tarifa base'), findsOneWidget);
        expect(find.text('R\$ 60,00'), findsOneWidget);
        expect(find.text('Soma antes de arredondar'), findsOneWidget);
        expect(
          find.text('Os parâmetros são arbitrados, não medidos.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'o valor por quilo aparece só como estimativa ao lado do preço',
      (tester) async {
        await abrirCadastro(tester);
        await preencherInformacoes(tester);
        await continuar(tester);
        await digitar(tester, 'Preço do lote (R\$) *', '222000');

        expect(find.text('2.220,00'), findsOneWidget);
        expect(find.textContaining('≈ R\$ 1,85 por kg'), findsOneWidget);
        expect(
          find.textContaining('Na compra vale só o preço do lote'),
          findsOneWidget,
        );
      },
    );

    testWidgets('só proposta esconde o campo do preço do lote', (tester) async {
      await abrirCadastro(tester);
      await preencherInformacoes(tester);
      await continuar(tester);
      await tocar(tester, find.text('Apenas aceitar propostas'));

      expect(find.text('Preço do lote (R\$) *'), findsNothing);
      expect(find.text('Preço do frete (R\$) *'), findsOneWidget);
    });

    testWidgets(
      'sem o preço do frete não passa, e o servidor de frete cair não trava',
      (tester) async {
        servidor.erro('POST frete/sugestao', 'Serviço de frete indisponível.');
        await abrirCadastro(tester);
        await preencherInformacoes(tester);
        await continuar(tester);

        expect(find.text('Serviço de frete indisponível.'), findsOneWidget);
        await digitar(tester, 'Preço do lote (R\$) *', '222000');
        await continuar(tester);
        expect(find.textContaining('Informe o preço do frete'), findsOneWidget);

        await digitar(tester, 'Preço do frete (R\$) *', '18000');
        await continuar(tester);
        expect(find.text('3 de 5'), findsOneWidget);
      },
    );

    testWidgets('voltar mantém o que foi digitado', (tester) async {
      await abrirCadastro(tester);
      await preencherInformacoes(tester);
      await continuar(tester);
      await tester.tap(find.text('Voltar'));
      await tester.pumpAndSettle();

      expect(find.text('1 de 5'), findsOneWidget);
      expect(find.text('Aprox. 1.200 kg, 6 big bags'), findsOneWidget);
      expect(find.text('215'), findsOneWidget);
    });

    testWidgets('a disponibilidade pede um horário e uma modalidade em cada', (
      tester,
    ) async {
      await abrirCadastro(tester);
      await preencherInformacoes(tester);
      await continuar(tester);
      await digitar(tester, 'Preço do lote (R\$) *', '222000');
      await digitar(tester, 'Preço do frete (R\$) *', '18000');
      await continuar(tester);

      await continuar(tester);
      expect(find.text('Adicione pelo menos um horário.'), findsOneWidget);

      // O primeiro horário não vem com escolha: sem dizer quem faz o
      // transporte, ele não entra.
      await tocar(tester, botao('Adicionar horário'));
      await tester.tap(find.text('${DateTime.now().day}').first);
      await tester.pumpAndSettle();
      expect(find.text('Quem faz o transporte?'), findsOneWidget);
      for (final opcao in [
        'Transportadora (terceiro)',
        'O comprador',
        'Eu, o vendedor',
      ]) {
        expect(find.widgetWithText(JOptionCard, opcao), findsOneWidget);
      }
      expect(find.text('Escolha quem faz o transporte.'), findsOneWidget);
      expect(
        tester.widget<JButton>(botao('Adicionar horário').last).onPressed,
        isNull,
      );
      await tocar(
        tester,
        find.widgetWithText(JOptionCard, 'Transportadora (terceiro)'),
      );
      await tester.tap(botao('Adicionar horário').last);
      await tester.pumpAndSettle();
      expect(find.text('09:00 às 11:00'), findsOneWidget);
      expect(find.text('Transportadora (terceiro)'), findsOneWidget);
      await continuar(tester);
      expect(find.text('4 de 5'), findsOneWidget);

      await tester.tap(find.text('Voltar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remover horário'));
      await tester.pumpAndSettle();
      expect(find.text('09:00 às 11:00'), findsNothing);
    });

    testWidgets(
      'o horário novo herda a escolha do anterior, e cada um pode trocar',
      (tester) async {
        await abrirCadastro(tester);
        await preencherInformacoes(tester);
        await continuar(tester);
        await digitar(tester, 'Preço do lote (R\$) *', '222000');
        await digitar(tester, 'Preço do frete (R\$) *', '18000');
        await continuar(tester);

        await adicionarHorarioDeHoje(tester, quem: 'Transportadora (terceiro)');
        // O segundo já abre com "Transportadora (terceiro)" marcada.
        await tocar(tester, botao('Adicionar horário'));
        await tester.tap(find.text('${DateTime.now().day}').first);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<JOptionCard>(
                find.widgetWithText(JOptionCard, 'Transportadora (terceiro)'),
              )
              .selected,
          isTrue,
        );
        expect(
          find.textContaining('A mesma escolha do horário anterior'),
          findsOneWidget,
        );
        await tester.tap(botao('Adicionar horário').last);
        await tester.pumpAndSettle();
        expect(find.text('Transportadora (terceiro)'), findsNWidgets(2));

        // Por horário (RF12): o segundo passa a ser entregue pelo vendedor.
        await tocar(tester, find.text('Quem faz o transporte').last);
        expect(find.text('Quem faz o transporte?'), findsOneWidget);
        await tocar(tester, find.widgetWithText(JOptionCard, 'Eu, o vendedor'));
        expect(find.text('Transportadora (terceiro)'), findsOneWidget);
        expect(find.text('Eu, o vendedor'), findsOneWidget);

        await continuar(tester);
        await continuar(tester);
        // A revisão mostra o modo de cada horário.
        expect(find.text('5 de 5'), findsOneWidget);
        expect(find.text('Transportadora (terceiro)'), findsOneWidget);
        expect(find.text('Eu, o vendedor'), findsOneWidget);

        await tester.tap(botao('Publicar resíduo'));
        await tester.pumpAndSettle();
        final corpo =
            servidor.de('POST coletas').single.corpo! as Map<String, dynamic>;
        expect(
          [
            for (final j in corpo['disponibilidades'] as List)
              (j as Map)['tiposLogistica'],
          ],
          [
            ['terceirizada'],
            ['entrega_gerador'],
          ],
        );
      },
    );

    testWidgets('com transportadora o frete precisa ser maior que zero; '
        '"Eu, o vendedor" aceita zero', (tester) async {
      await abrirCadastro(tester);
      await preencherInformacoes(tester);
      await continuar(tester);
      await digitar(tester, 'Preço do lote (R\$) *', '222000');
      await digitar(tester, 'Preço do frete (R\$) *', '0');
      await continuar(tester);
      expect(find.text('3 de 5'), findsOneWidget);

      await adicionarHorarioDeHoje(tester, quem: 'O comprador');
      // A tela já avisa, e não deixa seguir.
      expect(find.textContaining('O frete está em zero'), findsOneWidget);
      await continuar(tester);
      expect(find.text('3 de 5'), findsOneWidget);
      expect(find.textContaining('O frete está em zero'), findsWidgets);

      // Entregando ele mesmo, o vendedor pode não cobrar frete.
      await tocar(tester, find.text('Quem faz o transporte'));
      await tocar(tester, find.widgetWithText(JOptionCard, 'Eu, o vendedor'));
      expect(find.textContaining('O frete está em zero'), findsNothing);
      await continuar(tester);
      expect(find.text('4 de 5'), findsOneWidget);
    });
  });

  group('a foto do resíduo (RF09)', () {
    Future<void> ateAQuantidade(WidgetTester tester) async {
      await tocar(tester, find.widgetWithText(JChip, 'Plástico'));
      await digitar(tester, 'Quantidade aproximada *', 'Aprox. 50 kg');
    }

    testWidgets('sem foto não passa das informações, e diz por quê', (
      tester,
    ) async {
      await abrirCadastro(tester);
      await ateAQuantidade(tester);
      await digitar(tester, 'CEP *', '13015904');
      await continuar(tester);

      expect(find.text('1 de 5'), findsOneWidget);
      expect(
        find.textContaining('Adicione ao menos uma foto do resíduo'),
        findsOneWidget,
      );
      expect(servidor.de('POST frete/sugestao'), isEmpty);
    });

    testWidgets('a foto aparece como capa, e "Remover" a tira', (tester) async {
      final camera = fotoDeMentira();
      await abrirVender(tester, servidor, coletas: [], seletor: camera);
      await tester.tap(find.byTooltip('Cadastrar resíduo'));
      await tester.pumpAndSettle();
      await ateAQuantidade(tester);

      await tocar(tester, botao('Tirar foto'));
      expect(camera.pedidos, [OrigemDaFoto.camera]);
      expect(find.bySemanticsLabel('Foto 1 do resíduo'), findsOneWidget);
      expect(find.text('Capa'), findsOneWidget);
      // Com uma foto, o botão da câmera oferece outra.
      expect(botao('Tirar outra'), findsOneWidget);

      await tocar(tester, botao('Galeria'));
      expect(camera.pedidos.last, OrigemDaFoto.galeria);
      expect(find.bySemanticsLabel('Foto 2 do resíduo'), findsOneWidget);

      await tocar(tester, find.bySemanticsLabel('Remover a foto 1'));
      expect(find.bySemanticsLabel('Foto 2 do resíduo'), findsNothing);
      expect(find.bySemanticsLabel('Foto 1 do resíduo'), findsOneWidget);
    });

    testWidgets('permissão negada mostra o motivo e oferece os ajustes', (
      tester,
    ) async {
      await abrirVender(
        tester,
        servidor,
        coletas: [],
        seletor: SeletorDeMentira(
          erro: const FotoIndisponivel(
            'O aplicativo não tem permissão para a câmera. Libere nas '
            'configurações do aparelho.',
            permissaoNegada: true,
          ),
        ),
      );
      await tester.tap(find.byTooltip('Cadastrar resíduo'));
      await tester.pumpAndSettle();
      await ateAQuantidade(tester);
      await tocar(tester, botao('Tirar foto'));

      expect(
        find.textContaining('não tem permissão para a câmera'),
        findsOneWidget,
      );
      expect(find.text('Abrir os ajustes'), findsOneWidget);
      expect(find.bySemanticsLabel('Foto 1 do resíduo'), findsNothing);
    });

    testWidgets('a revisão conta as fotos', (tester) async {
      await abrirCadastro(tester);
      await preencherInformacoes(tester);
      await continuar(tester);
      await digitar(tester, 'Preço do lote (R\$) *', '222000');
      await tocar(tester, botao('Usar sugestão'));
      await continuar(tester);
      await adicionarHorarioDeHoje(tester, quem: 'O comprador');
      await continuar(tester);
      await continuar(tester);

      expect(find.text('5 de 5'), findsOneWidget);
      expect(find.text('1 foto'), findsOneWidget);
    });
  });

  group('publicar', () {
    Future<void> ateAConfirmacao(WidgetTester tester) async {
      await abrirCadastro(tester);
      await preencherInformacoes(tester);
      await continuar(tester);
      await digitar(tester, 'Preço do lote (R\$) *', '222000');
      await tocar(tester, botao('Usar sugestão'));
      await continuar(tester);
      await adicionarHorarioDeHoje(tester, quem: 'O comprador');
      await continuar(tester);
      // Pagamento: PIX já vem marcado; marca também o boleto.
      await tocar(tester, find.text('Boleto'));
      await continuar(tester);
    }

    testWidgets(
      'a revisão mostra tudo, com o valor por quilo só como estimativa',
      (tester) async {
        await ateAConfirmacao(tester);

        expect(find.text('5 de 5'), findsOneWidget);
        expect(find.text('Plástico'), findsOneWidget);
        expect(find.text('Aprox. 1.200 kg, 6 big bags'), findsOneWidget);
        expect(
          find.text('Rua Barão de Jaguara, Cambuí, Campinas, 215'),
          findsOneWidget,
        );
        expect(find.text('R\$ 2.220,00'), findsOneWidget);
        expect(find.text('≈ R\$ 1,85/kg'), findsOneWidget);
        expect(find.text('R\$ 180,00'), findsOneWidget);
        // Cada horário com quem faz o transporte nele.
        expect(find.text('O comprador'), findsOneWidget);
        expect(find.textContaining(', 09:00–11:00'), findsOneWidget);
        expect(find.text('PIX, Boleto'), findsOneWidget);
      },
    );

    testWidgets('"Alterar" leva de volta à etapa do bloco', (tester) async {
      await ateAConfirmacao(tester);
      await tester.tap(find.text('Alterar').first);
      await tester.pumpAndSettle();

      expect(find.text('1 de 5'), findsOneWidget);
    });

    testWidgets('publica no servidor e mostra "Resíduo cadastrado!"', (
      tester,
    ) async {
      await ateAConfirmacao(tester);
      await tester.tap(botao('Publicar resíduo'));
      await tester.pumpAndSettle();

      final corpo =
          servidor.de('POST coletas').single.corpo! as Map<String, dynamic>;
      expect(
        corpo['enderecoOrigem'],
        'Rua Barão de Jaguara, Cambuí, Campinas, 215',
      );
      expect(corpo['cepOrigem'], '13015-904');
      // A posição do serviço de CEP segue no anúncio, como na web: o servidor
      // não precisa adivinhar o ponto pelo endereço.
      expect(corpo['latOrigem'], -22.9056);
      expect(corpo['lngOrigem'], -47.0608);
      expect(corpo['modeloPreco'], 'fixo');
      // O cliente converte os centavos em reais na saída.
      expect(corpo['precoSugerido'], 2220);
      expect(corpo['precoFrete'], 180);
      expect(corpo['formasPagamento'], ['pix', 'boleto']);
      expect((corpo['materiais'] as List).single, {
        'categoria': 'plastico',
        'descricao': 'Plástico',
        'quantidadeEstimadaKg': 1200,
        // A foto vai como data URL, dentro do material (RF09).
        'fotos': [FotoEscolhida(bytes: pngMinimo, mime: 'image/png').dataUrl],
        // E a miniatura dela, feita no aparelho, na mesma posição: é o que a
        // lista do mapa mostra.
        'miniaturas': [startsWith('data:image/jpeg;base64,')],
      });
      final janela = (corpo['disponibilidades'] as List).single as Map;
      expect(janela['horaInicio'], '09:00');
      expect(janela['horaFim'], '11:00');
      // "O comprador": ele busca, ou pede uma transportadora.
      expect(janela['tiposLogistica'], ['retirada', 'terceirizada']);

      expect(find.text('Resíduo cadastrado!'), findsOneWidget);
      expect(
        find.text('Ele aparecerá no mapa para compradores.'),
        findsOneWidget,
      );
    });

    testWidgets('"Ver minhas coletas" volta à lista e a recarrega', (
      tester,
    ) async {
      await ateAConfirmacao(tester);
      await tester.tap(botao('Publicar resíduo'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Ver minhas coletas'));
      await tester.pumpAndSettle();

      expect(find.text('Resíduo cadastrado!'), findsNothing);
      expect(find.text('Vender'), findsWidgets);
      expect(servidor.de('GET coletas').length, greaterThanOrEqualTo(2));
    });

    testWidgets('"Cadastrar outro resíduo" recomeça do zero', (tester) async {
      await ateAConfirmacao(tester);
      await tester.tap(botao('Publicar resíduo'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Cadastrar outro resíduo'));
      await tester.pumpAndSettle();

      expect(find.text('1 de 5'), findsOneWidget);
      expect(find.text('Resíduo cadastrado!'), findsNothing);
      expect(find.textContaining('Peso de plástico'), findsNothing);
    });

    testWidgets('a recusa do servidor aparece e deixa tentar de novo', (
      tester,
    ) async {
      servidor.erro(
        'POST coletas',
        'informe ao menos uma janela de data e hora',
      );
      await ateAConfirmacao(tester);
      await tester.tap(botao('Publicar resíduo'));
      await tester.pumpAndSettle();

      expect(
        find.text('informe ao menos uma janela de data e hora'),
        findsOneWidget,
      );
      expect(find.text('Resíduo cadastrado!'), findsNothing);
      expect(botao('Publicar resíduo'), findsOneWidget);
    });
  });

  group('sair do cadastro', () {
    testWidgets('sem ter preenchido nada, sai direto', (tester) async {
      await abrirCadastro(tester);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Cadastrar resíduo'), findsNothing);
      expect(find.byTooltip('Cadastrar resíduo'), findsOneWidget);
    });

    testWidgets('com algo preenchido, pergunta antes de descartar', (
      tester,
    ) async {
      await abrirCadastro(tester);
      await tocar(tester, find.widgetWithText(JChip, 'Vidro'));
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Descartar o cadastro?'), findsOneWidget);
      await tester.tap(botao('Continuar cadastrando'));
      await tester.pumpAndSettle();
      expect(find.text('Cadastrar resíduo'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Descartar'));
      await tester.pumpAndSettle();
      expect(find.text('Cadastrar resíduo'), findsNothing);
      expect(servidor.de('POST coletas'), isEmpty);
    });
  });
}
