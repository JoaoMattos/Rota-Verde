import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';

import '../support/capturas.dart';
import '../support/fontes.dart';
import '../support/servidor_de_mentira.dart';
import '../support/vendas_de_mentira.dart';

/// Capturas do cadastro de resíduo (telas 6.1 a 6.9). Pulado sem `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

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

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  for (final escuro in [false, true]) {
    final s = escuro ? 'escuro' : 'claro';
    testWidgets('cadastro $s', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = escuro
          ? Brightness.dark
          : Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final servidor = ServidorDeMentira()
        ..json('POST frete/sugestao', {
          'valorSugerido': '180.00',
          'estimouPeso': false,
          'memoria': {
            'itens': [
              {
                'rotulo': 'Tarifa base',
                'detalhe': 'valor fixo por acionamento, independente da carga',
                'valor': '60.00',
              },
              {
                'rotulo': 'Deslocamento',
                'detalhe': 'R\$ 2,20 por km × 12 km de raio fixo',
                'valor': '26.40',
              },
              {
                'rotulo': 'Manuseio por peso',
                'detalhe': 'R\$ 0,06 por kg × 1.200 kg × fator 1,1',
                'valor': '79.20',
              },
            ],
            'pesoTotalKg': 1200,
            'bruto': '165.60',
            'arredondamento':
                'R\$ 165,60 arredondado para o múltiplo de R\$ 5,00 mais '
                'próximo: R\$ 165,00.',
            'origemDosParametros':
                'Tarifa base, custo por km e fatores são parâmetros de produto '
                'com valor inicial arbitrado, não medições de mercado.',
          },
        })
        ..json('POST coletas', {'id': 77})
        ..json('GET compras/propostas-recebidas', {'data': []});
      await abrirVender(tester, servidor, coletas: []);
      await tester.tap(find.byTooltip('Cadastrar resíduo'));
      await tester.pumpAndSettle();

      await tocar(tester, find.widgetWithText(JChip, 'Plástico'));
      await tocar(tester, find.widgetWithText(JChip, 'Papelão'));
      await digitar(tester, 'Peso de plástico (kg) · opcional', '1200');
      await digitar(
        tester,
        'Quantidade aproximada *',
        'Aprox. 1.200 kg, 6 big bags',
      );
      await digitar(
        tester,
        'Observações · opcional',
        'Material limpo, separado por tipo.',
      );
      await digitar(tester, 'CEP *', '13015904');
      await digitar(tester, 'Número', '215');
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 2000),
      );
      await foto(tester, '6.1-cadastrar-informacoes-$s');
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -2000),
      );
      await foto(tester, '6.2-cadastrar-endereco-$s');

      await tester.tap(botao('Continuar'));
      await tester.pumpAndSettle();
      await digitar(tester, 'Preço do lote (R\$) *', '222000');
      await foto(tester, '6.4-cadastrar-preco-$s');
      await tester.tap(find.text('Como foi calculado'));
      await foto(tester, '6.5-como-foi-calculado-$s');
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();
      await tocar(tester, botao('Usar sugestão'));
      await tester.tap(botao('Continuar'));
      await tester.pumpAndSettle();

      await tocar(tester, botao('Adicionar horário'));
      await tester.tap(find.text('${DateTime.now().day}').first);
      await tester.pumpAndSettle();
      // "Quem faz o transporte?": o modo do comprador (busca ou pede uma
      // transportadora).
      await tocar(tester, find.widgetWithText(JOptionCard, 'O comprador'));
      await foto(tester, '6.6-novo-horario-$s');
      await tester.tap(botao('Adicionar horário').last);
      await tester.pumpAndSettle();
      await foto(tester, '6.6-cadastrar-disponibilidade-$s');
      await tester.tap(botao('Continuar'));
      await tester.pumpAndSettle();

      await tocar(tester, find.text('Boleto'));
      await foto(tester, '6.7-cadastrar-pagamento-$s');
      await tester.tap(botao('Continuar'));
      await tester.pumpAndSettle();
      await foto(tester, '6.8-cadastrar-confirmar-$s');

      await tester.tap(botao('Publicar resíduo'));
      await foto(tester, '6.9-residuo-cadastrado-$s');
    }, skip: pular != null);
  }
}
