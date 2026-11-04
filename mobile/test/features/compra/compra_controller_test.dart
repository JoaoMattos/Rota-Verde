import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/coletas_api.dart';
import 'package:rota_verde/core/api/endpoints/compras_api.dart';
import 'package:rota_verde/features/compra/presentation/compra_controller.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';

import '../../support/ofertas.dart';
import '../../support/servidor_de_mentira.dart';

Map<String, dynamic> janela(
  int id, {
  String dia = '2026-10-29T00:00:00.000Z',
  String inicio = '09:00',
  String fim = '11:00',
  Object? tipos = const ['retirada', 'terceirizada'],
}) => {
  'id': id,
  'dia': dia,
  'horaInicio': '1970-01-01T$inicio:00.000Z',
  'horaFim': '1970-01-01T$fim:00.000Z',
  'tiposLogistica': tipos,
  'reservado': false,
};

void main() {
  late ServidorDeMentira servidor;
  late CompraController c;

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('POST compras/7/aceitar', {'id': 7, 'status': 'negociando'})
      ..json('GET coletas/7/disponibilidades', {
        'data': [
          janela(11),
          janela(12, inicio: '14:00', fim: '16:00', tipos: ['retirada']),
          janela(13, dia: '2026-10-30T00:00:00.000Z', tipos: ['terceirizada']),
          janela(
            14,
            dia: '2026-10-30T00:00:00.000Z',
            inicio: '16:00',
            fim: '17:00',
            tipos: null,
          ),
        ],
      })
      ..json('POST compras/7/agendar', {
        'message': 'Data enviada.',
        'expiraEm': '2026-10-31T12:00:00.000Z',
        'prazoAceiteHoras': 48,
      })
      ..json('PATCH compras/7/desistir', {'id': 7, 'status': 'disponivel'});
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    c = CompraController(
      oferta: oferta(id: 7),
      compras: ComprasApi(cliente),
      coletas: ColetasApi(cliente),
    );
    addTearDown(c.dispose);
  });

  group('iniciar', () {
    test('reserva a oferta e carrega as janelas, nessa ordem', () async {
      expect(c.etapa, EtapaDaCompra.reservando);
      await c.iniciar();
      expect(servidor.chamadas.map((e) => '${e.metodo} ${e.caminho}'), [
        'POST compras/7/aceitar',
        'GET coletas/7/disponibilidades',
      ]);
      expect(c.etapa, EtapaDaCompra.escolhendoData);
      expect(c.reservada, isTrue);
      expect(c.janelas.length, 4);
      // O primeiro dia com horário já vem selecionado.
      expect(c.diaEscolhido, DateTime(2026, 10, 29));
    });

    test('a reserva é um POST sem corpo: o preço é o do servidor', () async {
      await c.iniciar();
      expect(servidor.de('POST compras/7/aceitar').single.corpo, isNull);
    });

    test('se o servidor recusa a reserva, não carrega janelas', () async {
      servidor.erro('POST compras/7/aceitar', 'Esta coleta já tem comprador.');
      await c.iniciar();
      expect(c.etapa, EtapaDaCompra.erro);
      expect(c.erro, 'Esta coleta já tem comprador.');
      expect(c.reservada, isFalse);
      expect(servidor.de('GET coletas/7/disponibilidades'), isEmpty);
    });

    test(
      'falha ao carregar horários não vira "vendedor sem horários"',
      () async {
        servidor.erro(
          'GET coletas/7/disponibilidades',
          'Falha de rede.',
          status: 500,
        );
        await c.iniciar();
        expect(c.reservada, isTrue);
        expect(c.etapa, EtapaDaCompra.escolhendoData);
        expect(c.erro, 'Falha de rede.');
        expect(c.janelas, isEmpty);

        // Tentar de novo, agora com sucesso.
        servidor.json('GET coletas/7/disponibilidades', {
          'data': [janela(11)],
        });
        await c.carregarJanelas();
        expect(c.erro, isNull);
        expect(c.janelas.length, 1);
      },
    );
  });

  group('escolha de janela e modalidade', () {
    setUp(() async => c.iniciar());

    test('janela com uma só modalidade não pergunta nada', () {
      final unica = c.janelasDoDia.firstWhere((j) => j.id == 12);
      c.escolherJanela(unica);
      expect(c.precisaEscolherModalidade, isFalse);
      expect(c.modalidade, Modalidade.retirada);
      expect(c.podeConfirmar, isTrue);
    });

    test('janela com várias modalidades exige a escolha', () {
      final varias = c.janelasDoDia.firstWhere((j) => j.id == 11);
      c.escolherJanela(varias);
      expect(c.precisaEscolherModalidade, isTrue);
      expect(c.modalidade, isNull);
      expect(c.podeConfirmar, isFalse);
      c.escolherModalidade(Modalidade.terceirizada);
      expect(c.modalidade, Modalidade.terceirizada);
      expect(c.podeConfirmar, isTrue);
    });

    test('trocar de janela descarta a modalidade que ela não oferece', () {
      c.escolherJanela(c.janelasDoDia.firstWhere((j) => j.id == 11));
      c.escolherModalidade(Modalidade.terceirizada);
      c.escolherJanela(c.janelasDoDia.firstWhere((j) => j.id == 12));
      // A janela 12 só tem retirada: a escolha anterior não vale.
      expect(c.modalidade, Modalidade.retirada);
    });

    test('trocar de dia limpa a janela escolhida', () {
      c.escolherJanela(c.janelasDoDia.first);
      c.escolherDia(DateTime(2026, 10, 30));
      expect(c.janelaEscolhida, isNull);
      expect(c.podeConfirmar, isFalse);
      expect(c.janelasDoDia.map((j) => j.id), [13, 14]);
    });

    test('janela sem forma de entrega não pode ser confirmada', () {
      c.escolherDia(DateTime(2026, 10, 30));
      final sem = c.janelasDoDia.firstWhere((j) => j.id == 14);
      expect(sem.semModalidade, isTrue);
      c.escolherJanela(sem);
      expect(c.podeConfirmar, isFalse);
    });
  });

  group('confirmar', () {
    setUp(() async => c.iniciar());

    test(
      'envia a janela e a modalidade exatas e passa a esperar o vendedor',
      () async {
        c.escolherJanela(c.janelasDoDia.firstWhere((j) => j.id == 11));
        c.escolherModalidade(Modalidade.terceirizada);
        await c.confirmar();

        expect(servidor.de('POST compras/7/agendar').single.corpo, {
          'disponibilidadeId': 11,
          'tipoLogistica': 'terceirizada',
        });
        expect(c.etapa, EtapaDaCompra.aguardandoVendedor);
        expect(c.prazoHoras, 48);
        expect(c.prazoDoVendedor, isNotNull);
      },
    );

    test('sem escolha completa, não chama o servidor', () async {
      c.escolherJanela(c.janelasDoDia.firstWhere((j) => j.id == 11));
      await c.confirmar();
      expect(servidor.de('POST compras/7/agendar'), isEmpty);
      expect(c.etapa, EtapaDaCompra.escolhendoData);
    });

    test(
      'erro do servidor volta à escolha, com o motivo e a seleção',
      () async {
        servidor.erro(
          'POST compras/7/agendar',
          'Este horário já foi reservado',
        );
        final janelaEscolhida = c.janelasDoDia.firstWhere((j) => j.id == 12);
        c.escolherJanela(janelaEscolhida);
        await c.confirmar();
        expect(c.etapa, EtapaDaCompra.escolhendoData);
        expect(c.erro, 'Este horário já foi reservado');
        expect(c.janelaEscolhida?.id, 12);
        expect(c.reservada, isTrue);
      },
    );
  });

  group('desistir', () {
    test('desfaz a compra no servidor e devolve a oferta', () async {
      await c.iniciar();
      final ok = await c.desistir();
      expect(ok, isTrue);
      expect(servidor.de('PATCH compras/7/desistir').length, 1);
      expect(c.etapa, EtapaDaCompra.desfeita);
      expect(c.reservada, isFalse);
    });

    test('depois de enviar a data, também dá para desistir', () async {
      await c.iniciar();
      c.escolherJanela(c.janelasDoDia.firstWhere((j) => j.id == 12));
      await c.confirmar();
      expect(c.etapa, EtapaDaCompra.aguardandoVendedor);
      expect(await c.desistir(), isTrue);
      expect(c.etapa, EtapaDaCompra.desfeita);
    });

    test('se o servidor recusa, a compra segue e o motivo aparece', () async {
      await c.iniciar();
      servidor.erro(
        'PATCH compras/7/desistir',
        'Só é possível desistir enquanto o vendedor não aceitou a compra.',
      );
      expect(await c.desistir(), isFalse);
      expect(c.etapa, EtapaDaCompra.escolhendoData);
      expect(c.erro, contains('vendedor não aceitou'));
      expect(c.reservada, isTrue);
    });

    test('sem reserva (a compra nem começou), não chama o servidor', () async {
      servidor.erro('POST compras/7/aceitar', 'Fora do ar', status: 500);
      await c.iniciar();
      expect(await c.desistir(), isTrue);
      expect(servidor.de('PATCH compras/7/desistir'), isEmpty);
    });
  });
}
