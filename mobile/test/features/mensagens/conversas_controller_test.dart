import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/mensagens_api.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import 'package:rota_verde/features/mensagens/presentation/conversas_controller.dart';

import '../../support/mensagens_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;
  late ConversasController c;

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('GET mensagens/conversas', {
        'data': [
          conversaJson(11, ultima: ultimaJson(texto: 'Bom dia'), naoLidas: 2),
          conversaJson(12, papel: 'gerador', naoLidas: 1, novo: true),
          conversaJson(13, ultima: ultimaJson(texto: 'ok', remetenteId: 9)),
        ],
      });
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    c = ConversasController(
      usuarioId: usuarioDoChat.id,
      api: MensagensApi(cliente),
    );
    addTearDown(c.dispose);
  });

  test('carrega as conversas na ordem do servidor', () async {
    expect(c.estado, EstadoDaLista.carregando);
    await c.carregar();
    expect(c.estado, EstadoDaLista.pronto);
    expect(c.conversas.map((x) => x.coletaId), [11, 12, 13]);
  });

  test('o selo é a soma das mensagens não lidas', () async {
    await c.carregar();
    expect(c.naoLidas, 3);
  });

  test('lista vazia é pronta, sem selo', () async {
    servidor.json('GET mensagens/conversas', {'data': []});
    await c.carregar();
    expect(c.estado, EstadoDaLista.pronto);
    expect(c.conversas, isEmpty);
    expect(c.naoLidas, 0);
  });

  test(
    'falha na primeira leitura é erro, com a mensagem do servidor',
    () async {
      servidor.erro(
        'GET mensagens/conversas',
        'Servidor fora do ar.',
        status: 500,
      );
      await c.carregar();
      expect(c.estado, EstadoDaLista.erro);
      expect(c.erro, 'Servidor fora do ar.');
    },
  );

  test('a leitura silenciosa que falha mantém a lista', () async {
    await c.carregar();
    servidor.erro('GET mensagens/conversas', 'caiu', status: 500);
    await c.carregar(silencioso: true);
    expect(c.estado, EstadoDaLista.pronto);
    expect(c.erro, isNull);
    expect(c.conversas, hasLength(3));
  });

  test('a leitura silenciosa não passa por "carregando"', () async {
    await c.carregar();
    final estados = <EstadoDaLista>[];
    c.addListener(() => estados.add(c.estado));
    await c.carregar(silencioso: true);
    expect(estados, everyElement(EstadoDaLista.pronto));
  });

  test('o selo acompanha a leitura de uma conversa', () async {
    await c.carregar();
    servidor.json('GET mensagens/conversas', {
      'data': [
        conversaJson(11, ultima: ultimaJson(texto: 'Bom dia')),
        conversaJson(12, papel: 'gerador', naoLidas: 1),
      ],
    });
    await c.carregar(silencioso: true);
    expect(c.naoLidas, 1);
  });
}
