import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';
import 'package:rota_verde/features/shell/models/modos.dart';

import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/transporte_de_mentira.dart';

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('GET transporte/minhas-propostas', {'data': []});
  });

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  Finder campo(String rotulo) => find.descendant(
    of: find.widgetWithText(JTextField, rotulo),
    matching: find.byType(TextField),
  );

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  final fixo = propostaDeFrete(5);
  final leilao = propostaDeFrete(
    6,
    coletaId: 2,
    modelo: 'negociavel',
    valorFrete: null,
    titulo: 'Papelão OCC',
    categoria: 'papelao',
    quantidade: 'Aprox. 2.400 kg',
  );

  group('os fretes disponíveis', () {
    testWidgets('cada card diz a carga, o valor e como o frete é fechado', (
      tester,
    ) async {
      await abrirFretes(tester, servidor, disponiveis: [fixo, leilao]);

      expect(find.text('Fretes'), findsOneWidget);
      expect(find.text('Disponíveis · 2'), findsOneWidget);
      expect(find.text('Aparas de PEAD'), findsOneWidget);
      expect(find.text('Aprox. 1.200 kg'), findsOneWidget);
      expect(find.text('R\$ 180,00'), findsOneWidget);
      expect(find.text('frete'), findsOneWidget);
      expect(find.text('Preço fixo'), findsOneWidget);
      expect(
        find.text('Retirada: Rua Barão de Jaguara, 215, Cambuí'),
        findsWidgets,
      );
      expect(find.text('Coleta qui 29/10 · 09:00'), findsWidgets);
      expect(botao('Ver e aceitar'), findsOneWidget);
      // O leilão não tem valor inventado: a transportadora é quem propõe.
      expect(find.text('Leilão de frete'), findsOneWidget);
      expect(botao('Enviar proposta'), findsOneWidget);
      // O texto de cima diz que a taxa sai no repasse e que o valor é cheio.
      expect(find.textContaining('descontada no repasse'), findsOneWidget);
    });

    testWidgets('sem frete aberto, diz o que esperar', (tester) async {
      await abrirFretes(tester, servidor, disponiveis: []);
      expect(find.text('Nenhum frete disponível'), findsOneWidget);
      expect(find.text('Disponíveis'), findsOneWidget);
    });

    testWidgets('falha de consulta não é lista vazia', (tester) async {
      servidor.erro(
        'GET transporte/disponiveis',
        'Servidor fora do ar.',
        status: 500,
      );
      await abrirFretes(tester, servidor);

      expect(find.text('Não foi possível carregar'), findsOneWidget);
      expect(find.textContaining('Servidor fora do ar.'), findsOneWidget);
      expect(find.textContaining('a consulta falhou'), findsOneWidget);
      expect(find.text('Nenhum frete disponível'), findsNothing);

      // Tentar de novo lê outra vez e mostra o card.
      servidor.json('GET transporte/disponiveis', {
        'data': [fixo],
      });
      await tocar(tester, botao('Tentar de novo'));
      expect(find.text('Aparas de PEAD'), findsOneWidget);
    });

    testWidgets('quem já propôs vê isso no card e pode atualizar', (
      tester,
    ) async {
      await abrirFretes(
        tester,
        servidor,
        disponiveis: [
          propostaDeFrete(
            6,
            coletaId: 2,
            modelo: 'negociavel',
            valorFrete: null,
            proposto: '120.00',
            transportadoraId: 30,
            titulo: 'Papelão OCC',
          ),
        ],
      );
      expect(find.text('Você já propôs'), findsOneWidget);
      expect(find.text('R\$ 120,00'), findsOneWidget);
      expect(find.text('sua proposta'), findsOneWidget);
      expect(botao('Atualizar proposta'), findsOneWidget);
    });
  });

  group('aceitar um frete de preço fixo', () {
    testWidgets('o detalhe mostra a viagem e o valor cheio', (tester) async {
      await abrirFretes(tester, servidor, disponiveis: [fixo]);
      await tocar(tester, find.text('Aparas de PEAD'));

      expect(botao('Aceitar frete por R\$ 180,00'), findsOneWidget);
      expect(find.text('Retirada'), findsOneWidget);
      expect(find.text('Combinada com o comprador'), findsOneWidget);
      expect(find.text('Plasmar Embalagens'), findsOneWidget);
      expect(
        find.text('O comprador já pagou. Aceite e o transporte é seu.'),
        findsOneWidget,
      );
      // O app não faz a conta do que sobra: diz que a taxa sai no repasse.
      expect(find.textContaining('descontada no repasse'), findsWidgets);
    });

    testWidgets('confirma antes, aceita, e a folha vira a confirmação', (
      tester,
    ) async {
      servidor.json('PATCH transporte/5/aceitar-fixo', {'message': 'ok'});
      final destinos = <AbaId>[];
      await abrirFretes(
        tester,
        servidor,
        disponiveis: [fixo],
        irPara: destinos.add,
      );
      await tocar(tester, botao('Ver e aceitar'));
      await tocar(tester, botao('Aceitar frete por R\$ 180,00'));

      expect(find.text('Aceitar este frete?'), findsOneWidget);
      expect(find.textContaining('R\$ 180,00'), findsWidgets);
      expect(servidor.de('PATCH transporte/5/aceitar-fixo'), isEmpty);

      // Depois do aceite o card some dos abertos.
      servidor.json('GET transporte/disponiveis', {'data': []});
      await tocar(tester, botao('Aceitar frete'));

      expect(servidor.de('PATCH transporte/5/aceitar-fixo'), hasLength(1));
      expect(find.text('Frete aceito'), findsOneWidget);
      expect(
        find.text(
          'O transporte é seu. O comprador e o vendedor já foram avisados.',
        ),
        findsOneWidget,
      );
      expect(find.text('Próximos passos'), findsOneWidget);

      await tocar(tester, botao('Ver na minha rota'));
      expect(destinos, [AbaId.rota]);
      expect(find.text('Frete aceito'), findsNothing);
      expect(find.text('Nenhum frete disponível'), findsOneWidget);
    });

    testWidgets('"Voltar" na confirmação não aceita nada', (tester) async {
      await abrirFretes(tester, servidor, disponiveis: [fixo]);
      await tocar(tester, botao('Ver e aceitar'));
      await tocar(tester, botao('Aceitar frete por R\$ 180,00'));
      await tocar(tester, botao('Voltar'));

      expect(servidor.de('PATCH transporte/5/aceitar-fixo'), isEmpty);
      expect(botao('Aceitar frete por R\$ 180,00'), findsOneWidget);
    });

    testWidgets('quem chega depois vê o motivo e que o frete saiu da lista', (
      tester,
    ) async {
      servidor.erro(
        'PATCH transporte/5/aceitar-fixo',
        'Esta proposta já foi respondida (status: aceita)',
      );
      await abrirFretes(tester, servidor, disponiveis: [fixo]);
      await tocar(tester, botao('Ver e aceitar'));
      await tocar(tester, botao('Aceitar frete por R\$ 180,00'));

      servidor.json('GET transporte/disponiveis', {'data': []});
      await tocar(tester, botao('Aceitar frete'));

      expect(
        find.text('Esta proposta já foi respondida (status: aceita)'),
        findsOneWidget,
      );
      expect(find.textContaining('não está mais disponível'), findsOneWidget);
      expect(botao('Aceitar frete por R\$ 180,00'), findsNothing);
    });

    testWidgets('card sem valor de frete não oferece "aceitar por R\$ 0,00"', (
      tester,
    ) async {
      await abrirFretes(
        tester,
        servidor,
        disponiveis: [propostaDeFrete(8, coletaId: 4, valorFrete: null)],
      );
      expect(find.text('R\$ 0,00'), findsNothing);
      await tocar(tester, botao('Ver e aceitar'));

      expect(find.textContaining('não tem valor de frete'), findsOneWidget);
      expect(find.textContaining('Aceitar frete por'), findsNothing);
    });
  });

  group('propor num leilão', () {
    testWidgets('envia o valor em reais, o prazo e a observação', (
      tester,
    ) async {
      servidor.json('POST transporte/6/proposta-preco', {'message': 'ok'});
      await abrirFretes(tester, servidor, disponiveis: [leilao]);
      await tocar(tester, botao('Enviar proposta'));
      // A folha do detalhe mostra o botão; abre a da proposta.
      await tocar(tester, botao('Enviar proposta').last);

      expect(find.text('Seu valor de frete (R\$)'), findsOneWidget);
      await tester.enterText(campo('Seu valor de frete (R\$)'), '12050');
      await tester.enterText(
        campo('Prazo estimado (opcional)'),
        '2 dias úteis',
      );
      await tester.enterText(campo('Observações (opcional)'), 'Caminhão baú.');
      await tester.pumpAndSettle();
      expect(find.textContaining('Você propõe R\$ 120,50'), findsOneWidget);

      servidor.json('GET transporte/disponiveis', {
        'data': [leilao],
      });
      await tocar(tester, botao('Enviar proposta').last);

      expect(servidor.de('POST transporte/6/proposta-preco').single.corpo, {
        'valorFrete': 120.5,
        'prazoEstimado': '2 dias úteis',
        'observacoes': 'Caminhão baú.',
      });
      expect(find.text('Seu valor de frete (R\$)'), findsNothing);
      expect(find.text('Proposta enviada'), findsOneWidget);
    });

    testWidgets('sem valor, não envia e diz por quê', (tester) async {
      await abrirFretes(tester, servidor, disponiveis: [leilao]);
      await tocar(tester, botao('Enviar proposta'));
      await tocar(tester, botao('Enviar proposta').last);
      await tocar(tester, botao('Enviar proposta').last);

      expect(
        find.text('Informe um valor de frete maior que zero.'),
        findsOneWidget,
      );
      expect(servidor.de('POST transporte/6/proposta-preco'), isEmpty);
    });

    testWidgets('quem já propôs atualiza com o valor e o prazo preenchidos', (
      tester,
    ) async {
      servidor.json('POST transporte/6/proposta-preco', {'message': 'ok'});
      await abrirFretes(
        tester,
        servidor,
        disponiveis: [
          propostaDeFrete(
            6,
            coletaId: 2,
            modelo: 'negociavel',
            valorFrete: null,
            proposto: '120.00',
            transportadoraId: 30,
            prazo: '2 dias úteis',
          ),
        ],
      );
      await tocar(tester, botao('Atualizar proposta'));
      await tocar(tester, botao('Atualizar proposta').last);

      String escrito(String rotulo) =>
          tester.widget<TextField>(campo(rotulo)).controller!.text;
      expect(escrito('Seu valor de frete (R\$)'), '120,00');
      expect(escrito('Prazo estimado (opcional)'), '2 dias úteis');

      await tester.enterText(campo('Seu valor de frete (R\$)'), '11000');
      await tester.pumpAndSettle();
      await tocar(tester, botao('Atualizar proposta').last);

      expect(servidor.de('POST transporte/6/proposta-preco').single.corpo, {
        'valorFrete': 110,
        'prazoEstimado': '2 dias úteis',
      });
    });

    testWidgets('avisa que a proposta de outra transportadora será '
        'substituída', (tester) async {
      await abrirFretes(
        tester,
        servidor,
        disponiveis: [
          propostaDeFrete(
            6,
            coletaId: 2,
            modelo: 'negociavel',
            valorFrete: null,
            proposto: '120.00',
            transportadoraId: 31,
          ),
        ],
      );
      expect(find.text('Você já propôs'), findsNothing);
      await tocar(tester, botao('Enviar proposta'));
      await tocar(tester, botao('Enviar proposta').last);

      expect(
        find.textContaining('Enviar a sua substitui a dela'),
        findsOneWidget,
      );
      // O valor da outra não aparece: é da concorrente.
      expect(find.textContaining('120,00'), findsNothing);
    });

    testWidgets('o servidor recusa: a folha fica aberta com o motivo', (
      tester,
    ) async {
      servidor.erro(
        'POST transporte/6/proposta-preco',
        'Esta proposta tem preço fixo. Use o endpoint aceitar-fixo.',
      );
      await abrirFretes(tester, servidor, disponiveis: [leilao]);
      await tocar(tester, botao('Enviar proposta'));
      await tocar(tester, botao('Enviar proposta').last);
      await tester.enterText(campo('Seu valor de frete (R\$)'), '9900');
      await tester.pumpAndSettle();
      await tocar(tester, botao('Enviar proposta').last);

      // O motivo aparece na folha da proposta e, por baixo, na do detalhe.
      expect(find.textContaining('tem preço fixo'), findsWidgets);
      expect(find.text('Seu valor de frete (R\$)'), findsOneWidget);
    });
  });

  group('minhas propostas', () {
    final aguardando = propostaDeFrete(
      8,
      coletaId: 3,
      minha: true,
      modelo: 'negociavel',
      valorFrete: null,
      proposto: '120.00',
      transportadoraId: 30,
      prazo: '2 dias úteis',
      titulo: 'Big bag de PP',
    );
    final aceita = propostaDeFrete(
      7,
      minha: true,
      status: 'aceita',
      transportadoraId: 30,
      respondidaEm: '2026-10-25T11:00:00.000Z',
    );
    final recusada = propostaDeFrete(
      9,
      coletaId: 4,
      minha: true,
      status: 'recusada',
      titulo: 'Sucata',
      criadoEm: '2026-10-20T10:00:00.000Z',
    );

    Future<void> abrirAba(WidgetTester tester) async {
      await abrirFretes(
        tester,
        servidor,
        disponiveis: [],
        propostas: [aguardando, aceita, recusada],
      );
      await tocar(tester, find.text('Minhas propostas'));
    }

    testWidgets('cada proposta diz o estado dela e o da coleta', (
      tester,
    ) async {
      await abrirAba(tester);

      expect(find.text('Aguardando o comprador'), findsOneWidget);
      expect(find.text('Aceita'), findsWidgets);
      expect(find.text('Recusada'), findsWidgets);
      expect(find.text('Coleta: Agendada'), findsWidgets);
      expect(find.text('Prazo informado: 2 dias úteis'), findsOneWidget);
      // O que vale é o que ela propôs, ou o frete do card.
      expect(find.text('R\$ 120,00'), findsOneWidget);
      expect(find.text('R\$ 180,00'), findsWidgets);
    });

    testWidgets('os filtros separam as propostas', (tester) async {
      await abrirAba(tester);

      await tocar(tester, find.text('Aguardando'));
      expect(find.text('Big bag de PP'), findsOneWidget);
      expect(find.text('Sucata'), findsNothing);

      await tocar(tester, find.text('Encerradas'));
      expect(find.text('Sucata'), findsOneWidget);
      expect(find.text('Big bag de PP'), findsNothing);

      await tocar(tester, find.text('Aceitas'));
      expect(find.text('Aparas de PEAD'), findsOneWidget);
    });

    testWidgets('sem propostas, diz como elas aparecem', (tester) async {
      await abrirFretes(tester, servidor, disponiveis: [], propostas: []);
      await tocar(tester, find.text('Minhas propostas'));
      expect(find.text('Nenhuma proposta ainda'), findsOneWidget);
    });

    testWidgets('a aceita leva à rota', (tester) async {
      final destinos = <AbaId>[];
      await abrirFretes(
        tester,
        servidor,
        disponiveis: [],
        propostas: [aceita],
        irPara: destinos.add,
      );
      await tocar(tester, find.text('Minhas propostas'));
      await tocar(tester, find.text('Aparas de PEAD'));

      expect(
        find.text('Frete aceito. A viagem está na sua rota.'),
        findsOneWidget,
      );
      // Quem só acompanha não vê o botão de aceitar.
      expect(find.textContaining('Aceitar frete por'), findsNothing);
      await tocar(tester, botao('Ver na minha rota'));
      expect(destinos, [AbaId.rota]);
    });

    testWidgets('a pendente pode ser atualizada até o comprador responder', (
      tester,
    ) async {
      await abrirAba(tester);
      await tocar(tester, find.text('Big bag de PP'));

      expect(
        find.textContaining('Você pode atualizá-la até ele responder'),
        findsOneWidget,
      );
      expect(botao('Atualizar proposta'), findsOneWidget);
      expect(find.text('Suas observações'), findsNothing);
    });

    testWidgets('a recusada é só consulta', (tester) async {
      await abrirAba(tester);
      await tocar(tester, find.text('Sucata'));

      expect(find.text('O comprador recusou esta proposta.'), findsOneWidget);
      expect(botao('Atualizar proposta'), findsNothing);
      expect(botao('Ver na minha rota'), findsNothing);
    });

    testWidgets('falha ao carregar as propostas tem tentativa de novo', (
      tester,
    ) async {
      servidor.erro('GET transporte/minhas-propostas', 'caiu', status: 500);
      await abrirFretes(tester, servidor, disponiveis: []);
      await tocar(tester, find.text('Minhas propostas'));
      expect(find.text('Não foi possível carregar'), findsOneWidget);

      servidor.json('GET transporte/minhas-propostas', {
        'data': [aceita],
      });
      await tocar(tester, botao('Tentar de novo'));
      expect(find.text('Aparas de PEAD'), findsOneWidget);
    });
  });
}
