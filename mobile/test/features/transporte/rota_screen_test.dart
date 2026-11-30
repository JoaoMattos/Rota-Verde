import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/shell/models/modos.dart';

import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/transporte_de_mentira.dart';
import '../../support/vendas_de_mentira.dart' show custodiaDa;

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
  });

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> aceita(
    int id,
    int coletaId, {
    String coletaStatus = 'agendada',
    String? agendadaPara = '2026-10-29T09:00:00.000Z',
    String titulo = 'Aparas de PEAD',
    String respondidaEm = '2026-10-25T11:00:00.000Z',
  }) => propostaDeFrete(
    id,
    coletaId: coletaId,
    minha: true,
    status: 'aceita',
    transportadoraId: 30,
    coletaStatus: coletaStatus,
    agendadaPara: agendadaPara,
    titulo: titulo,
    respondidaEm: respondidaEm,
  );

  final pronta = aceita(1, 11);
  final semPagar = aceita(
    2,
    12,
    titulo: 'Papelão OCC',
    agendadaPara: '2026-10-26T14:00:00.000Z',
  );
  final aCaminho = aceita(
    3,
    13,
    titulo: 'Big bag de PP',
    coletaStatus: 'em_transito',
  );
  final entregue = aceita(
    4,
    14,
    titulo: 'Sucata',
    coletaStatus: 'finalizada',
    respondidaEm: '2026-10-20T08:00:00.000Z',
  );

  void pagamentos() {
    servidor
      ..json('GET pagamentos/11', custodiaDa(11))
      ..json('GET pagamentos/12', {
        'id': 82,
        'coletaId': 12,
        'situacao': 'aguardando',
      });
  }

  group('a lista da rota', () {
    testWidgets('três grupos, cada viagem com o estado e o que fazer', (
      tester,
    ) async {
      pagamentos();
      await abrirRota(
        tester,
        servidor,
        propostas: [pronta, semPagar, aCaminho, entregue],
      );

      expect(find.text('Rota'), findsOneWidget);
      expect(find.text('EM ANDAMENTO'), findsOneWidget);
      expect(find.text('A FAZER'), findsOneWidget);
      expect(find.text('ENCERRADAS'), findsOneWidget);
      expect(find.text('A caminho'), findsOneWidget);
      expect(find.text('Pronta para sair'), findsOneWidget);
      expect(find.text('Aguardando pagamento'), findsOneWidget);
      expect(find.text('Entregue'), findsOneWidget);
      // "Iniciar viagem" só na que está paga.
      expect(botao('Iniciar viagem'), findsOneWidget);
      // A data aparece relativa a hoje (domingo 25/10, 10h).
      // Três viagens estão marcadas para a quinta (a que sai, a que está a
      // caminho e a entregue); a de amanhã vem escrita "Amanhã".
      expect(find.text('qui 29/10 · 09:00'), findsNWidgets(3));
      expect(find.text('Amanhã · 14:00'), findsOneWidget);
      expect(find.text('R\$ 180,00'), findsWidgets);
    });

    testWidgets('o selo da aba conta as viagens em aberto', (tester) async {
      pagamentos();
      final selos = <(AbaId, int)>[];
      await abrirRota(
        tester,
        servidor,
        propostas: [pronta, semPagar, aCaminho, entregue],
        definirSelo: (aba, n) => selos.add((aba, n)),
      );
      expect(selos.last, (AbaId.rota, 3));
    });

    testWidgets('sem viagens, leva aos fretes', (tester) async {
      final destinos = <AbaId>[];
      await abrirRota(tester, servidor, propostas: [], irPara: destinos.add);

      expect(find.text('Nenhuma rota por enquanto'), findsOneWidget);
      await tocar(tester, botao('Ver fretes'));
      expect(destinos, [AbaId.fretes]);
    });

    testWidgets('só proposta que não foi aceita não vira viagem', (
      tester,
    ) async {
      await abrirRota(
        tester,
        servidor,
        propostas: [
          propostaDeFrete(7, coletaId: 17, minha: true, status: 'recusada'),
        ],
      );
      expect(find.text('Nenhuma rota por enquanto'), findsOneWidget);
    });

    testWidgets('falha ao carregar tem tentativa de novo', (tester) async {
      servidor.erro('GET transporte/minhas-propostas', 'caiu', status: 500);
      await abrirRota(tester, servidor);
      expect(find.text('Não foi possível carregar'), findsOneWidget);

      servidor.json('GET transporte/minhas-propostas', {
        'data': [aCaminho],
      });
      await tocar(tester, botao('Tentar de novo'));
      expect(find.text('Big bag de PP'), findsOneWidget);
    });
  });

  group('iniciar a viagem', () {
    testWidgets('mostra o contato, o frete e o que o servidor não sabe', (
      tester,
    ) async {
      pagamentos();
      servidor.json('GET coletas/11', coletaDaViagem(11));
      await abrirRota(tester, servidor, propostas: [pronta]);
      await tocar(tester, find.text('Aparas de PEAD'));

      expect(
        find.text(
          'Pago e em custódia. Retire a carga com o vendedor e inicie a viagem.',
        ),
        findsOneWidget,
      );
      // A lista não traz a quantidade; a folha a mostra quando a coleta chega.
      expect(find.text('A carga'), findsOneWidget);
      expect(find.text('Aprox. 1.200 kg'), findsWidgets);
      expect(find.text('Plasmar Embalagens'), findsOneWidget);
      expect(find.text('(19) 99999-0000'), findsOneWidget);
      expect(find.text('vendas@plasmar.example'), findsOneWidget);
      expect(find.text('Coop. Recicla Norte'), findsOneWidget);
      expect(find.text('Portão 2, falar com o Sr. Paulo.'), findsOneWidget);
      // O servidor não guarda o endereço do comprador: a folha não inventa um.
      expect(
        find.textContaining('o endereço é combinado com ele'),
        findsOneWidget,
      );
      expect(find.text('R\$ 180,00'), findsWidgets);
      expect(find.textContaining('descontada no repasse'), findsOneWidget);
      expect(find.textContaining('Você recebeu'), findsNothing);
    });

    testWidgets('confirma, manda start_transit e a lista mostra a caminho', (
      tester,
    ) async {
      pagamentos();
      servidor
        ..json('GET coletas/11', coletaDaViagem(11))
        ..json('PATCH coletas/11/status', {'id': 11});
      await abrirRota(tester, servidor, propostas: [pronta]);
      await tocar(tester, find.text('Aparas de PEAD'));
      await tocar(tester, botao('Iniciar viagem').last);

      expect(find.text('Iniciar a viagem?'), findsOneWidget);
      expect(servidor.de('PATCH coletas/11/status'), isEmpty);

      servidor.json('GET transporte/minhas-propostas', {
        'data': [aceita(1, 11, coletaStatus: 'em_transito')],
      });
      await tocar(tester, botao('Iniciar viagem').last);

      expect(servidor.de('PATCH coletas/11/status').single.corpo, {
        'action': 'start_transit',
      });
      expect(find.text('Viagem iniciada'), findsOneWidget);
      // A folha fechou e a lista mostra a viagem a caminho.
      expect(find.text('Iniciar a viagem?'), findsNothing);
      expect(find.text('A caminho'), findsOneWidget);
      expect(botao('Iniciar viagem'), findsNothing);
    });

    testWidgets('"Voltar" na confirmação não inicia nada', (tester) async {
      pagamentos();
      servidor.json('GET coletas/11', coletaDaViagem(11));
      await abrirRota(tester, servidor, propostas: [pronta]);
      await tocar(tester, find.text('Aparas de PEAD'));
      await tocar(tester, botao('Iniciar viagem').last);
      await tocar(tester, botao('Voltar'));

      expect(servidor.de('PATCH coletas/11/status'), isEmpty);
    });

    testWidgets('o servidor recusa: a folha fica aberta com o motivo', (
      tester,
    ) async {
      pagamentos();
      servidor
        ..json('GET coletas/11', coletaDaViagem(11))
        ..erro(
          'PATCH coletas/11/status',
          "Não é possível executar 'start_transit' no status atual "
              "'em_transito'",
        );
      await abrirRota(tester, servidor, propostas: [pronta]);
      await tocar(tester, find.text('Aparas de PEAD'));
      await tocar(tester, botao('Iniciar viagem').last);

      servidor.json('GET transporte/minhas-propostas', {
        'data': [aceita(1, 11, coletaStatus: 'em_transito')],
      });
      await tocar(tester, botao('Iniciar viagem').last);

      expect(find.textContaining("status atual 'em_transito'"), findsOneWidget);
      // A rota foi relida: a folha agora mostra a viagem a caminho.
      expect(find.text('A caminho'), findsWidgets);
      expect(botao('Iniciar viagem'), findsNothing);
    });

    testWidgets('sem pagamento em custódia o botão fica desligado', (
      tester,
    ) async {
      pagamentos();
      servidor.json('GET coletas/12', coletaDaViagem(12));
      await abrirRota(tester, servidor, propostas: [semPagar]);
      await tocar(tester, find.text('Papelão OCC'));

      expect(find.textContaining('Sem pagamento em custódia'), findsOneWidget);
      await tester.tap(botao('Iniciar viagem').last, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Iniciar a viagem?'), findsNothing);
      expect(servidor.de('PATCH coletas/12/status'), isEmpty);
    });
  });

  group('depois que a carga saiu', () {
    testWidgets('a caminho: quem encerra é o comprador', (tester) async {
      servidor.json(
        'GET coletas/13',
        coletaDaViagem(13, status: 'em_transito'),
      );
      await abrirRota(tester, servidor, propostas: [aCaminho]);
      await tocar(tester, find.text('Big bag de PP'));

      expect(find.text('A carga está a caminho do comprador.'), findsOneWidget);
      expect(
        find.textContaining('o comprador confirma o recebimento, com a foto'),
        findsOneWidget,
      );
      expect(botao('Iniciar viagem'), findsNothing);
    });

    testWidgets('entregue: mostra o repasse que o servidor calculou', (
      tester,
    ) async {
      servidor
        ..json('GET coletas/14', coletaDaViagem(14, status: 'finalizada'))
        ..json('GET compras/14/transacao', fechamentoDa(14));
      await abrirRota(tester, servidor, propostas: [entregue]);
      await tocar(tester, find.text('Sucata'));

      expect(
        find.text('Entrega concluída: o comprador confirmou o recebimento.'),
        findsOneWidget,
      );
      expect(find.text('Você recebeu R\$ 178,20'), findsOneWidget);
      expect(find.text('R\$ 180,00'), findsWidgets);
    });

    testWidgets('entregue sem fechamento lido não inventa o repasse', (
      tester,
    ) async {
      servidor.json('GET coletas/14', coletaDaViagem(14, status: 'finalizada'));
      await abrirRota(tester, servidor, propostas: [entregue]);
      await tocar(tester, find.text('Sucata'));

      expect(find.textContaining('Você recebeu'), findsNothing);
    });

    testWidgets('a compra desfeita deixa o frete sem efeito', (tester) async {
      servidor.json('GET coletas/15', coletaDaViagem(15, status: 'disponivel'));
      await abrirRota(
        tester,
        servidor,
        propostas: [aceita(5, 15, coletaStatus: 'disponivel')],
      );
      await tocar(tester, find.text('Aparas de PEAD'));

      expect(find.text('Sem efeito'), findsWidgets);
      expect(find.textContaining('a coleta voltou ao mapa'), findsOneWidget);
    });
  });

  group('o contato', () {
    testWidgets('telefone e e-mail se copiam com um toque', (tester) async {
      pagamentos();
      servidor.json('GET coletas/11', coletaDaViagem(11));
      final copiados = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiados.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await abrirRota(tester, servidor, propostas: [pronta]);
      await tocar(tester, find.text('Aparas de PEAD'));

      await tocar(tester, find.text('Telefone'));
      expect(copiados, ['(19) 99999-0000']);
      expect(find.text('Telefone copiado'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tocar(tester, find.text('E-mail'));
      expect(copiados.last, 'vendas@plasmar.example');
    });

    testWidgets('sem ler a coleta, diz que o contato não está disponível', (
      tester,
    ) async {
      pagamentos();
      servidor.erro('GET coletas/11', 'Coleta não encontrada', status: 404);
      await abrirRota(tester, servidor, propostas: [pronta]);
      await tocar(tester, find.text('Aparas de PEAD'));

      expect(find.text('Contato indisponível'), findsOneWidget);
      // A viagem segue aberta com o que a lista deu.
      expect(botao('Iniciar viagem').last, findsOneWidget);
    });
  });
}
