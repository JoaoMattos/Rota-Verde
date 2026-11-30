import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/shell/models/modos.dart';

import '../../support/dispositivos.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/transporte_de_mentira.dart';
import '../../support/vendas_de_mentira.dart' show custodiaDa;

/// A Minha Rota (RF40) na aba Rota: o dia, as paradas em ordem, o contato e a
/// ligação com os fretes que já existiam (iniciar viagem, posição).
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

  /// As consultas de dia que a tela fez a `GET /rota/minha`.
  List<String?> diasPedidos() => [
    for (final c in servidor.de('GET rota/minha')) c.consulta['dia'],
  ];

  Map<String, dynamic> aceita(
    int id,
    int coletaId, {
    String status = 'agendada',
  }) => propostaDeFrete(
    id,
    coletaId: coletaId,
    minha: true,
    status: 'aceita',
    transportadoraId: 30,
    coletaStatus: status,
    agendadaPara: '2026-10-25T09:00:00.000Z',
    respondidaEm: '2026-10-24T11:00:00.000Z',
  );

  /// Três paradas: retirada da coleta 11, retirada da 12 e entrega da 11.
  Map<String, dynamic> tresParadas() => rotaDoDia([
    paradaDoDia(1),
    paradaDoDia(
      2,
      coletaId: 12,
      inicio: '09:00',
      endereco: 'Av. das Indústrias, 900, Sumaré',
      materiais: ['Papelão OCC'],
      contato: {
        'papel': 'vendedor',
        'nome': 'Rita Alves',
        'empresa': 'Vale Verde Papéis',
        'telefone': '(19) 98888-1111',
      },
      distancia: 12.4,
    ),
    paradaDoDia(
      3,
      tipo: 'entrega',
      inicio: '14:00',
      fim: null,
      endereco: 'Rua das Palmeiras, 50, Hortolândia',
      contato: {
        'papel': 'comprador',
        'nome': 'Coop. Recicla Norte',
        'email': 'compras@recicla.example',
      },
      distancia: 0.4,
    ),
  ]);

  group('o dia', () {
    testWidgets('abre em hoje e pede a rota com a data de hoje', (
      tester,
    ) async {
      await abrirRota(
        tester,
        servidor,
        propostas: [],
        rota: tresParadas(),
        todasAsViagens: false,
      );

      expect(find.text('Rota do dia'), findsOneWidget);
      expect(find.text('Hoje'), findsOneWidget);
      expect(find.text('domingo, 25 de outubro'), findsOneWidget);
      expect(diasPedidos(), ['2026-10-25']);
    });

    testWidgets('anterior e próximo trocam o dia e pedem a rota dele', (
      tester,
    ) async {
      await abrirRota(
        tester,
        servidor,
        propostas: [],
        rota: tresParadas(),
        todasAsViagens: false,
      );

      await tocar(tester, find.byTooltip('Próximo dia'));
      expect(find.text('Amanhã'), findsOneWidget);
      await tocar(tester, find.byTooltip('Próximo dia'));
      expect(find.text('ter 27/10'), findsOneWidget);
      await tocar(tester, find.byTooltip('Dia anterior'));
      await tocar(tester, find.byTooltip('Dia anterior'));
      await tocar(tester, find.byTooltip('Dia anterior'));
      expect(find.text('Ontem'), findsOneWidget);
      expect(diasPedidos(), [
        '2026-10-25',
        '2026-10-26',
        '2026-10-27',
        '2026-10-26',
        '2026-10-25',
        '2026-10-24',
      ]);
    });

    testWidgets('o calendário leva a qualquer dia, e "Hoje" volta', (
      tester,
    ) async {
      await abrirRota(
        tester,
        servidor,
        propostas: [],
        rota: tresParadas(),
        todasAsViagens: false,
      );

      await tocar(tester, find.text('domingo, 25 de outubro'));
      expect(find.text('Escolher o dia'), findsOneWidget);
      await tocar(tester, find.text('29'));
      expect(find.text('qui 29/10'), findsOneWidget);
      expect(diasPedidos().last, '2026-10-29');

      await tocar(tester, find.text('quinta-feira, 29 de outubro'));
      await tocar(tester, botao('Hoje'));
      expect(find.text('Hoje'), findsOneWidget);
      expect(diasPedidos().last, '2026-10-25');
    });
  });

  group('as paradas', () {
    testWidgets(
      'numeradas na ordem, com horário, endereço, carga e distância',
      (tester) async {
        await abrirRota(
          tester,
          servidor,
          propostas: [],
          rota: tresParadas(),
          todasAsViagens: false,
        );

        expect(find.text('3 PARADAS · ≈ 13 KM EM LINHA RETA'), findsOneWidget);
        final y1 = tester.getTopLeft(find.text('1')).dy;
        final y2 = tester.getTopLeft(find.text('2')).dy;
        final y3 = tester.getTopLeft(find.text('3')).dy;
        expect(y1, lessThan(y2));
        expect(y2, lessThan(y3));
        expect(find.text('Retirada · 09:00 às 11:00'), findsNWidgets(2));
        expect(find.text('Entrega · A partir das 14:00'), findsOneWidget);
        expect(find.text('Av. das Indústrias, 900, Sumaré'), findsOneWidget);
        expect(find.text('Papelão OCC · Aprox. 1.200 kg'), findsOneWidget);
        expect(
          find.text('≈ 12 km da parada anterior, em linha reta'),
          findsOneWidget,
        );
        expect(
          find.text('Menos de 1 km da parada anterior, em linha reta'),
          findsOneWidget,
        );
      },
    );

    testWidgets('o contato de cada parada: quem é, telefone e e-mail', (
      tester,
    ) async {
      final abridor = AbridorDeMentira();
      await abrirRota(
        tester,
        servidor,
        propostas: [],
        rota: tresParadas(),
        todasAsViagens: false,
        abridor: abridor,
      );

      expect(
        find.text('Vendedor: Paulo Lima · Plasmar Embalagens'),
        findsOneWidget,
      );
      expect(find.text('Comprador: Coop. Recicla Norte'), findsOneWidget);

      await tocar(tester, find.text('(19) 99999-0000'));
      expect(abridor.abertos.single, Uri.parse('tel:19999990000'));
      await tocar(tester, find.text('compras@recicla.example'));
      expect(
        abridor.abertos.last,
        Uri(scheme: 'mailto', path: 'compras@recicla.example'),
      );
    });

    testWidgets('sem aplicativo para ligar, o telefone é copiado', (
      tester,
    ) async {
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
      await abrirRota(
        tester,
        servidor,
        propostas: [],
        rota: tresParadas(),
        todasAsViagens: false,
        abridor: AbridorDeMentira(consegue: false),
      );

      await tocar(tester, find.text('(19) 98888-1111'));
      expect(copiados, ['(19) 98888-1111']);
      expect(find.text('Telefone copiado'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('a parada abre a viagem do frete, com "Iniciar viagem"', (
      tester,
    ) async {
      servidor
        ..json('GET pagamentos/11', custodiaDa(11))
        ..json('GET pagamentos/12', {
          'id': 82,
          'coletaId': 12,
          'situacao': 'aguardando',
        })
        ..json('GET coletas/11', coletaDaViagem(11));
      await abrirRota(
        tester,
        servidor,
        propostas: [aceita(1, 11), aceita(2, 12)],
        rota: tresParadas(),
        todasAsViagens: false,
      );

      // A etapa vem do frete: a 11 está paga; a 12 espera o pagamento.
      expect(find.text('Pronta para sair'), findsNWidgets(2));
      expect(find.text('Aguardando pagamento'), findsOneWidget);
      // Só a retirada paga tem o botão (a entrega não).
      expect(botao('Iniciar viagem'), findsOneWidget);

      await tocar(tester, botao('Iniciar viagem'));
      // A folha da viagem de sempre, com o início e a confirmação.
      expect(
        find.text(
          'Pago e em custódia. Retire a carga com o vendedor e inicie a viagem.',
        ),
        findsOneWidget,
      );
      expect(botao('Iniciar viagem'), findsWidgets);
    });

    testWidgets('as viagens em aberto de outros dias vêm embaixo', (
      tester,
    ) async {
      servidor.json('GET pagamentos/15', custodiaDa(15));
      await abrirRota(
        tester,
        servidor,
        propostas: [
          aceita(1, 11),
          propostaDeFrete(
            5,
            coletaId: 15,
            minha: true,
            status: 'aceita',
            transportadoraId: 30,
            titulo: 'Sucata de cobre',
            coletaStatus: 'em_transito',
            agendadaPara: '2026-10-24T09:00:00.000Z',
          ),
        ],
        rota: rotaDoDia([paradaDoDia(1)]),
        todasAsViagens: false,
      );

      expect(find.text('VIAGENS EM ABERTO DE OUTROS DIAS'), findsOneWidget);
      expect(find.text('Sucata de cobre'), findsOneWidget);
      expect(find.text('A caminho'), findsOneWidget);
    });
  });

  group('vazio e erro', () {
    testWidgets('dia sem paradas diz isso e leva aos fretes', (tester) async {
      final destinos = <AbaId>[];
      await abrirRota(
        tester,
        servidor,
        propostas: [],
        todasAsViagens: false,
        irPara: destinos.add,
      );

      expect(find.text('Nenhuma parada hoje'), findsOneWidget);
      expect(find.textContaining('na ordem em que fazê-las'), findsOneWidget);
      await tocar(tester, botao('Ver fretes'));
      expect(destinos, [AbaId.fretes]);

      await tocar(tester, find.byTooltip('Próximo dia'));
      expect(find.text('Nenhuma parada em seg 26/10'), findsOneWidget);
    });

    testWidgets('falha ao carregar tem tentativa de novo', (tester) async {
      servidor.erro('GET rota/minha', 'Data inválida', status: 400);
      await abrirRota(
        tester,
        servidor,
        propostas: [],
        registrarRota: false,
        todasAsViagens: false,
      );
      expect(find.text('Não foi possível carregar'), findsOneWidget);
      expect(find.text('Data inválida'), findsOneWidget);

      servidor.json('GET rota/minha', tresParadas());
      await tocar(tester, botao('Tentar de novo'));
      expect(find.text('Av. das Indústrias, 900, Sumaré'), findsOneWidget);
    });

    testWidgets('"Todas as viagens" mostra a lista de fretes de antes', (
      tester,
    ) async {
      servidor.json('GET pagamentos/11', custodiaDa(11));
      await abrirRota(
        tester,
        servidor,
        propostas: [aceita(1, 11)],
        rota: tresParadas(),
      );
      expect(find.text('A FAZER'), findsOneWidget);
      expect(find.text('Hoje'), findsNothing);
      await tocar(tester, find.text('Rota do dia'));
      expect(find.text('Hoje'), findsOneWidget);
    });
  });
}
