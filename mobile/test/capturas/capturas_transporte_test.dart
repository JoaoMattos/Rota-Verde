import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';

import '../support/capturas.dart';
import '../support/fontes.dart';
import '../support/servidor_de_mentira.dart';
import '../support/transporte_de_mentira.dart';
import '../support/vendas_de_mentira.dart' show custodiaDa;

/// Capturas do módulo da transportadora: fretes disponíveis, detalhe, aceitar,
/// frete aceito, proposta de preço, minhas propostas e a rota (telas 7.1 a 7.7,
/// 7.11 e 7.12). Pulado sem `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  void escuro(WidgetTester tester, bool valor) {
    tester.platformDispatcher.platformBrightnessTestValue = valor
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  final fixo = propostaDeFrete(
    5,
    coletaId: 11,
    latDestino: -22.8219,
    lngDestino: -47.2669,
  );
  final leilao = propostaDeFrete(
    6,
    coletaId: 12,
    modelo: 'negociavel',
    valorFrete: null,
    titulo: 'Papelão OCC',
    categoria: 'papelao',
    quantidade: 'Aprox. 2.400 kg',
    agendadaPara: '2026-10-30T14:00:00.000Z',
  );
  final propostas = [
    propostaDeFrete(
      8,
      coletaId: 13,
      minha: true,
      modelo: 'negociavel',
      valorFrete: null,
      proposto: '120.00',
      transportadoraId: 30,
      prazo: '2 dias úteis',
      titulo: 'Big bag de PP',
      categoria: 'plastico',
      criadoEm: '2026-10-25T12:00:00.000Z',
    ),
    propostaDeFrete(
      7,
      coletaId: 14,
      minha: true,
      status: 'aceita',
      transportadoraId: 30,
      titulo: 'Filme stretch PEBD',
      respondidaEm: '2026-10-25T11:00:00.000Z',
    ),
    propostaDeFrete(
      9,
      coletaId: 15,
      minha: true,
      status: 'recusada',
      titulo: 'Sucata de alumínio',
      categoria: 'metal',
      criadoEm: '2026-10-20T10:00:00.000Z',
    ),
  ];

  for (final modoEscuro in [false, true]) {
    final s = modoEscuro ? 'escuro' : 'claro';

    testWidgets('fretes $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = ServidorDeMentira()
        ..json('POST transporte/6/proposta-preco', {'message': 'ok'})
        ..json('PATCH transporte/5/aceitar-fixo', {'message': 'ok'});
      await abrirFretes(
        tester,
        servidor,
        disponiveis: [fixo, leilao],
        propostas: propostas,
      );
      await foto(tester, '7.1-fretes-disponiveis-$s');

      await tocar(tester, botao('Ver e aceitar'));
      await foto(tester, '7.2-detalhe-do-frete-$s');

      await tocar(tester, botao('Aceitar frete por R\$ 180,00'));
      await foto(tester, '7.3-aceitar-o-frete-$s');

      servidor.json('GET transporte/disponiveis', {
        'data': [leilao],
      });
      await tocar(tester, botao('Aceitar frete'));
      await foto(tester, '7.6-frete-aceito-$s');
      await tocar(tester, botao('Fechar'));

      await tocar(tester, botao('Enviar proposta'));
      await tocar(tester, botao('Enviar proposta').last);
      final valor = find.descendant(
        of: find.widgetWithText(JTextField, 'Seu valor de frete (R\$)'),
        matching: find.byType(TextField),
      );
      await tester.enterText(valor, '13500');
      await tester.pumpAndSettle();
      await foto(tester, '7.4-enviar-proposta-$s');
    }, skip: pular != null);

    testWidgets('minhas propostas $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = ServidorDeMentira();
      await abrirFretes(
        tester,
        servidor,
        disponiveis: [fixo, leilao],
        propostas: propostas,
      );
      await tocar(tester, find.text('Minhas propostas'));
      await foto(tester, '7.5-minhas-propostas-$s');
    }, skip: pular != null);

    testWidgets('rota $s', (tester) async {
      escuro(tester, modoEscuro);
      Map<String, dynamic> aceita(
        int id,
        int coletaId,
        String titulo,
        String coletaStatus, {
        String? quando = '2026-10-29T09:00:00.000Z',
        String respondidaEm = '2026-10-25T11:00:00.000Z',
        String categoria = 'plastico',
      }) => propostaDeFrete(
        id,
        coletaId: coletaId,
        minha: true,
        status: 'aceita',
        transportadoraId: 30,
        titulo: titulo,
        categoria: categoria,
        coletaStatus: coletaStatus,
        agendadaPara: quando,
        respondidaEm: respondidaEm,
      );
      final servidor = ServidorDeMentira()
        ..json('GET pagamentos/21', custodiaDa(21))
        ..json('GET pagamentos/22', {
          'id': 92,
          'coletaId': 22,
          'situacao': 'aguardando',
        })
        ..json('GET coletas/21', coletaDaViagem(21))
        ..json('GET coletas/23', coletaDaViagem(23, status: 'em_transito'))
        ..json('GET coletas/24', coletaDaViagem(24, status: 'finalizada'))
        ..json('GET compras/24/transacao', fechamentoDa(24));
      await abrirRota(
        tester,
        servidor,
        propostas: [
          aceita(1, 21, 'Aparas de PEAD', 'agendada'),
          aceita(
            2,
            22,
            'Papelão OCC',
            'agendada',
            quando: '2026-10-26T14:00:00.000Z',
            categoria: 'papelao',
          ),
          aceita(3, 23, 'Big bag de PP', 'em_transito', quando: null),
          aceita(
            4,
            24,
            'Filme stretch PEBD',
            'finalizada',
            respondidaEm: '2026-10-20T08:00:00.000Z',
          ),
        ],
      );
      await foto(tester, '7.7-a-minha-rota-$s');

      await tocar(tester, find.text('Aparas de PEAD'));
      await foto(tester, '7.11-viagem-pronta-$s');
      await tocar(tester, botao('Iniciar viagem').last);
      await foto(tester, '7.11-iniciar-viagem-$s');
      await tocar(tester, botao('Voltar'));
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();

      await tocar(tester, find.text('Big bag de PP'));
      await foto(tester, '7.12-a-caminho-$s');
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();

      await tocar(tester, find.text('Filme stretch PEBD'));
      await foto(tester, '7.12-entregue-$s');
    }, skip: pular != null);

    testWidgets('rota do dia $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = ServidorDeMentira()
        ..json('GET pagamentos/21', custodiaDa(21))
        ..json('GET coletas/21', coletaDaViagem(21));
      await abrirRota(
        tester,
        servidor,
        propostas: [
          propostaDeFrete(
            1,
            coletaId: 21,
            minha: true,
            status: 'aceita',
            transportadoraId: 30,
            agendadaPara: '2026-10-25T09:00:00.000Z',
          ),
        ],
        rota: rotaDoDia([
          paradaDoDia(1, coletaId: 21),
          paradaDoDia(
            2,
            coletaId: 22,
            papel: 'transportadora',
            endereco: 'Av. das Indústrias, 900, Sumaré',
            materiais: ['Papelão OCC'],
            quantidade: 'Aprox. 2.400 kg',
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
            coletaId: 21,
            tipo: 'entrega',
            inicio: '14:00',
            fim: '16:00',
            endereco: 'Rua das Palmeiras, 50, Hortolândia',
            contato: {
              'papel': 'comprador',
              'nome': 'Coop. Recicla Norte',
              'email': 'compras@recicla.example',
            },
            distancia: 9.8,
          ),
        ]),
        todasAsViagens: false,
      );
      await foto(tester, '7.13-rota-do-dia-$s');
      await tocar(tester, find.text('domingo, 25 de outubro'));
      await foto(tester, '7.13-escolher-o-dia-$s');
    }, skip: pular != null);
  }
}
