import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/fila/acao_na_fila.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_screen.dart';
import 'package:rota_verde/features/mensagens/presentation/conversa_screen.dart';
import 'package:rota_verde/features/transporte/presentation/rota_screen.dart';
import 'package:rota_verde/features/vender/presentation/vender_screen.dart';

import '../../support/compras_de_mentira.dart';
import '../../support/dispositivos.dart';
import '../../support/fila_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/mensagens_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/transporte_de_mentira.dart';
import '../../support/vendas_de_mentira.dart';

/// As ações que podem esperar a conexão, vistas pela tela: o que a pessoa lê
/// quando falta sinal, e que **nada é dado como feito** antes de o servidor
/// receber.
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

  http.Response sucesso() => jsonResposta({'ok': true});

  group('confirmar o recebimento (comprador)', () {
    late SeletorDeMentira seletor;
    late List<String?> chaves;
    var noAr = false;

    setUp(() {
      noAr = false;
      chaves = [];
      seletor = SeletorDeMentira(foto: FotoEscolhida(bytes: pngMinimo));
      servidor
        ..json('GET compras/minhas-propostas', {'data': []})
        ..json('GET pagamentos/1', cobranca(1, situacao: 'em_custodia'))
        ..rota('PATCH compras/1/finalizar-entrega', (r) {
          chaves.add(r.headers['Idempotency-Key']);
          if (!noAr) throw http.ClientException('sem rede');
          return sucesso();
        });
    });

    Future<void> abrir(WidgetTester tester) async {
      await abrirMinhasCompras(tester, servidor, [
        coleta(
          1,
          status: 'em_transito',
          titulo: 'Lote um',
          logistica: 'terceirizada',
        ),
      ], seletor: seletor);
      await servicosDa<MinhasComprasScreen>(tester).fila.abrir(1);
    }

    Future<void> confirmarSemSinal(WidgetTester tester) async {
      await tester.tap(botao('Confirmar recebimento'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Tirar foto'));
      await tester.pumpAndSettle();
      await tocar(tester, botao('Confirmar e concluir'));
      await tester.tap(botao('Confirmar e concluir').last);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'sem sinal a confirmação fica guardada, e nada é dado como liberado',
      (tester) async {
        await abrir(tester);
        final s = servicosDa<MinhasComprasScreen>(tester);
        await confirmarSemSinal(tester);

        expect(find.text('Confirmação guardada'), findsOneWidget);
        expect(
          find.textContaining('O pagamento continua em custódia'),
          findsOneWidget,
        );
        // Nada de "concluída", nem no título, nem no aviso.
        expect(find.text('Compra concluída'), findsNothing);
        expect(find.text('Recebimento confirmado'), findsNothing);
        expect(find.text('Guardada na fila'), findsOneWidget);

        final a = s.fila.acoes.single;
        expect(a.tipo, TipoDeAcao.confirmarRecebimento);
        expect(a.metodo, 'PATCH');
        expect(a.caminho, 'compras/1/finalizar-entrega');
        final corpo = a.corpo! as Map;
        expect((corpo['fotos'] as List).single, startsWith('data:image/'));
        expect(s.conexao.semConexao, isTrue);

        encerrarFilaDe(s);
      },
    );

    testWidgets(
      'o detalhe da compra mostra "na fila" e não o botão de confirmar',
      (tester) async {
        await abrir(tester);
        final s = servicosDa<MinhasComprasScreen>(tester);
        s.conexao.registrarFalhaDeRede();
        await s.fila.enfileirar(
          tipo: TipoDeAcao.confirmarRecebimento,
          coletaId: 1,
          titulo: 'Confirmar recebimento',
          detalhe: 'Lote um · com foto',
          metodo: 'PATCH',
          caminho: 'compras/1/finalizar-entrega',
          corpo: {
            'fotos': ['data:image/png;base64,AAAA'],
          },
        );

        await tester.tap(find.text('Lote um'));
        await tester.pumpAndSettle();

        // O botão do card ("Confirmação na fila") e o aviso da folha.
        expect(find.text('Confirmação na fila'), findsNWidgets(2));
        expect(botao('Ver a fila de ações'), findsOneWidget);
        expect(botao('Confirmar recebimento'), findsNothing);
        expect(
          find.textContaining('o pagamento continua em custódia'),
          findsOneWidget,
        );

        encerrarFilaDe(s);
      },
    );

    testWidgets(
      'quando o sinal volta a folha aberta vira "concluída", com o mesmo código',
      (tester) async {
        servidor.json('GET compras/1/transacao', {
          'valorCompra': '2220.00',
          'comissaoComprador': '22.20',
          'freteCobrado': '180.00',
          'totalComprador': '2422.20',
          'liquidoVendedor': '2197.80',
          'liquidoTransportadora': '178.20',
          'tipoLogistica': 'terceirizada',
        });
        await abrir(tester);
        final s = servicosDa<MinhasComprasScreen>(tester);
        await confirmarSemSinal(tester);
        final id = s.fila.acoes.single.id;

        noAr = true;
        s.conexao.registrarContato();
        await tester.pumpAndSettle();

        expect(find.text('Compra concluída'), findsOneWidget);
        expect(find.text('Confirmação guardada'), findsNothing);
        expect(chaves, [id, id], reason: 'o reenvio leva o mesmo código');
        expect(s.fila.acoes, isEmpty);

        encerrarFilaDe(s);
      },
    );

    testWidgets(
      'se o servidor recusar a confirmação guardada, a folha diz o motivo',
      (tester) async {
        await abrir(tester);
        final s = servicosDa<MinhasComprasScreen>(tester);
        await confirmarSemSinal(tester);

        servidor.erro(
          'PATCH compras/1/finalizar-entrega',
          'O pagamento ainda não está em custódia.',
        );
        s.conexao.registrarContato();
        await tester.pumpAndSettle();

        expect(find.text('Confirmar recebimento'), findsWidgets);
        expect(
          find.text('A confirmação guardada foi recusada'),
          findsOneWidget,
        );
        expect(
          find.text('O pagamento ainda não está em custódia.'),
          findsOneWidget,
        );
        expect(find.text('Compra concluída'), findsNothing);

        encerrarFilaDe(s);
      },
    );
  });

  group('pagar', () {
    testWidgets('precisa de conexão: o botão fica desligado e diz isso', (
      tester,
    ) async {
      servidor
        ..json('GET compras/minhas-propostas', {'data': []})
        ..json('GET pagamentos/5', null);
      await abrirMinhasCompras(tester, servidor, [
        coleta(
          5,
          status: 'agendada',
          titulo: 'Lote cinco',
          logistica: 'retirada',
        ),
      ]);
      final s = servicosDa<MinhasComprasScreen>(tester);
      await tester.tap(find.text('Lote cinco'));
      await tester.pumpAndSettle();
      expect(tester.widget<JButton>(botao('Pagar').last).onPressed, isNotNull);

      s.conexao.registrarFalhaDeRede();
      await tester.pumpAndSettle();

      // O botão do card e o da folha: os dois ficam desligados.
      final desligado = botao('Pagar precisa de conexão');
      expect(desligado, findsNWidgets(2));
      for (final b in tester.widgetList<JButton>(desligado)) {
        expect(b.onPressed, isNull);
      }

      s.conexao.registrarContato();
      await tester.pumpAndSettle();
      expect(botao('Pagar precisa de conexão'), findsNothing);
      expect(tester.widget<JButton>(botao('Pagar').last).onPressed, isNotNull);
    });
  });

  group('iniciar a viagem (transportadora)', () {
    Map<String, dynamic> aceita(String coletaStatus) => propostaDeFrete(
      1,
      coletaId: 11,
      minha: true,
      status: 'aceita',
      transportadoraId: 30,
      coletaStatus: coletaStatus,
      respondidaEm: '2026-10-25T11:00:00.000Z',
    );

    testWidgets(
      'sem sinal o início fica na fila; com sinal, a viagem passa a "a caminho"',
      (tester) async {
        final chaves = <String?>[];
        var noAr = false;
        servidor
          ..json('GET pagamentos/11', custodiaDa(11))
          ..json('GET coletas/11', coletaDaViagem(11))
          ..rota('PATCH coletas/11/status', (r) {
            chaves.add(r.headers['Idempotency-Key']);
            if (!noAr) throw http.ClientException('sem rede');
            return sucesso();
          });
        await abrirRota(tester, servidor, propostas: [aceita('agendada')]);
        final s = servicosDa<RotaScreen>(tester);
        await s.fila.abrir(30);

        await tocar(tester, find.text('Aparas de PEAD'));
        await tocar(tester, botao('Iniciar viagem').last);
        await tester.tap(botao('Iniciar viagem').last);
        await tester.pumpAndSettle();

        // Nada começou: o início só foi guardado.
        expect(find.text('Início guardado na fila'), findsOneWidget);
        expect(find.text('Viagem iniciada'), findsNothing);
        expect(find.text('Início na fila'), findsWidgets);
        expect(botao('Iniciar viagem'), findsNothing);
        final a = s.fila.acoes.single;
        expect(a.tipo, TipoDeAcao.iniciarViagem);
        expect(a.caminho, 'coletas/11/status');
        expect(a.corpo, {'action': 'start_transit'});

        // O sinal volta, e o servidor já mostra a coleta em trânsito.
        noAr = true;
        servidor.json('GET transporte/minhas-propostas', {
          'data': [aceita('em_transito')],
        });
        s.conexao.registrarContato();
        await tester.pumpAndSettle();

        expect(chaves, [a.id, a.id]);
        expect(s.fila.acoes, isEmpty);
        expect(find.text('A caminho'), findsWidgets);
        expect(find.text('Início na fila'), findsNothing);

        encerrarFilaDe(s);
      },
    );
  });

  group('iniciar a entrega (vendedor)', () {
    testWidgets(
      'sem sinal o início fica na fila e a folha diz que não começou',
      (tester) async {
        final paga = anuncio(
          5,
          status: 'agendada',
          titulo: 'Paga',
          comprador: 9,
          logistica: 'terceirizada',
        );
        servidor
          ..json('GET compras/propostas-recebidas', {'data': []})
          ..json('GET pagamentos/5', custodiaDa(5))
          ..json('GET coletas/5', {
            ...paga,
            'comprador': {
              'id': 9,
              'nomeCompleto': 'Coop. Recicla Norte',
              'cidade': 'Sumaré',
              'estado': 'SP',
            },
            'transportadora': null,
            'disponibilidades': <Object>[],
          })
          ..rota(
            'PATCH coletas/5/status',
            (_) => throw http.ClientException('sem rede'),
          );
        await abrirVender(tester, servidor, coletas: [paga]);
        final s = servicosDa<VenderScreen>(tester);
        await s.fila.abrir(2);

        await tester.tap(find.text('Paga'));
        await tester.pumpAndSettle();
        await tocar(tester, botao('Iniciar entrega').last);
        await tester.tap(botao('Iniciar entrega').last);
        await tester.pumpAndSettle();

        expect(find.text('Início guardado na fila'), findsOneWidget);
        expect(find.text('Entrega iniciada'), findsNothing);
        expect(find.text('Início na fila'), findsWidgets);
        // O botão da folha (o último) fica desligado.
        final desligado = botao('Início na fila').last;
        expect(tester.widget<JButton>(desligado).onPressed, isNull);
        final a = s.fila.acoes.single;
        expect(a.tipo, TipoDeAcao.iniciarViagem);
        expect(a.titulo, 'Iniciar entrega');
        expect(a.caminho, 'coletas/5/status');

        encerrarFilaDe(s);
      },
    );
  });

  group('mensagem (chat)', () {
    final aberta = aberturaJson([]);

    Finder campo() => find.byType(TextField);
    Finder enviar() => find.byTooltip('Enviar');

    Future<void> escrever(WidgetTester tester, String texto) async {
      await tester.enterText(campo(), texto);
      await tester.pumpAndSettle();
    }

    setUp(() {
      servidor
        ..json('GET mensagens/11', aberta)
        ..json('GET health', {
          'status': 'ok',
          'recursos': {'idempotencia': true},
        });
    });

    testWidgets(
      'sem sinal e com o servidor aceitando o código único, a mensagem entra na fila',
      (tester) async {
        servidor.rota(
          'POST mensagens/11',
          (_) => throw http.ClientException('sem rede'),
        );
        await abrirConversaDeTeste(tester, servidor);
        final s = servicosDa<ConversaScreen>(tester);
        await s.fila.abrir(usuarioDoChat.id);
        await s.conexao.sondar();
        expect(s.conexao.podeEnfileirarMensagem, isTrue);

        await escrever(tester, 'Chego em 20 minutos.');
        await tocar(tester, enviar());

        // O campo esvaziou e a mensagem aparece, marcada como não enviada.
        expect(tester.widget<TextField>(campo()).controller!.text, isEmpty);
        expect(find.text('Chego em 20 minutos.'), findsOneWidget);
        expect(
          find.text('Na fila · enviada quando a conexão voltar'),
          findsOneWidget,
        );
        final a = s.fila.acoes.single;
        expect(a.tipo, TipoDeAcao.mensagem);
        expect(a.caminho, 'mensagens/11');
        expect(a.corpo, {'texto': 'Chego em 20 minutos.'});
        expect(a.detalhe, contains('Plasmar Embalagens'));

        encerrarFilaDe(s);
        await desmontar(tester);
      },
    );

    testWidgets(
      'quando o sinal volta, a mensagem sai, com o mesmo código, e o balão some',
      (tester) async {
        final chaves = <String?>[];
        var noAr = false;
        servidor.rota('POST mensagens/11', (r) {
          chaves.add(r.headers['Idempotency-Key']);
          if (!noAr) throw http.ClientException('sem rede');
          return jsonResposta(
            mensagemJson(
              5,
              remetenteId: 9,
              nome: 'Coop. Recicla Norte',
              texto: 'Chego em 20 minutos.',
              criadoEm: '2026-10-25T14:00:00.000Z',
            ),
            status: 201,
          );
        });
        await abrirConversaDeTeste(tester, servidor);
        final s = servicosDa<ConversaScreen>(tester);
        await s.fila.abrir(usuarioDoChat.id);
        await s.conexao.sondar();
        await escrever(tester, 'Chego em 20 minutos.');
        await tocar(tester, enviar());
        final id = s.fila.acoes.single.id;

        noAr = true;
        servidor.json(
          'GET mensagens/11/novas',
          novasJson([
            mensagemJson(
              5,
              remetenteId: 9,
              nome: 'Coop. Recicla Norte',
              texto: 'Chego em 20 minutos.',
              criadoEm: '2026-10-25T14:00:00.000Z',
            ),
          ], ultimoId: 5),
        );
        s.conexao.registrarContato();
        await tester.pumpAndSettle();

        expect(chaves, [id, id]);
        expect(s.fila.acoes, isEmpty);
        expect(
          find.text('Na fila · enviada quando a conexão voltar'),
          findsNothing,
        );
        // A mensagem agora é a do servidor, uma só vez.
        expect(find.text('Chego em 20 minutos.'), findsOneWidget);

        encerrarFilaDe(s);
        await desmontar(tester);
      },
    );

    testWidgets(
      'sem o servidor aceitar o código único, a mensagem NÃO entra na fila: mostra o erro',
      (tester) async {
        servidor
          ..json('GET health', {'status': 'ok'})
          ..rota(
            'POST mensagens/11',
            (_) => throw http.ClientException('sem rede'),
          );
        await abrirConversaDeTeste(tester, servidor);
        final s = servicosDa<ConversaScreen>(tester);
        await s.fila.abrir(usuarioDoChat.id);
        await s.conexao.sondar();
        expect(s.conexao.podeEnfileirarMensagem, isFalse);

        await escrever(tester, 'Oi');
        await tocar(tester, enviar());

        // Um reenvio duplicaria a mensagem: ela fica no campo, com o aviso.
        expect(s.fila.acoes, isEmpty);
        expect(tester.widget<TextField>(campo()).controller!.text, 'Oi');
        expect(
          find.textContaining('Não foi possível conectar'),
          findsOneWidget,
        );

        encerrarFilaDe(s);
        await desmontar(tester);
      },
    );

    testWidgets('o motivo da recusa aparece no próprio balão', (tester) async {
      servidor.rota(
        'POST mensagens/11',
        (_) => throw http.ClientException('sem rede'),
      );
      await abrirConversaDeTeste(tester, servidor);
      final s = servicosDa<ConversaScreen>(tester);
      await s.fila.abrir(usuarioDoChat.id);
      await s.conexao.sondar();
      await escrever(tester, 'Oi');
      await tocar(tester, enviar());

      servidor.erro(
        'POST mensagens/11',
        'Você não participa mais desta coleta.',
      );
      servidor.json('GET mensagens/11/novas', novasJson([], ultimoId: 0));
      s.conexao.registrarContato();
      await tester.pumpAndSettle();

      expect(
        find.text('Não enviada: Você não participa mais desta coleta.'),
        findsOneWidget,
      );
      expect(s.fila.falhas, hasLength(1));

      encerrarFilaDe(s);
      await desmontar(tester);
    });
  });

  // O caso que justifica a fila ter esforço máximo: o servidor executa e a
  // conexão cai antes de a resposta chegar. Uma mensagem em dobro, ou uma
  // liberação de pagamento repetida, atinge outra pessoa.
  group('a resposta se perde DEPOIS de o servidor executar', () {
    testWidgets('a mensagem não é duplicada no reenvio', (tester) async {
      servidor
        ..json('GET mensagens/11', aberturaJson([]))
        ..json('GET mensagens/11/novas', novasJson([], ultimoId: 0))
        ..json('GET health', {
          'status': 'ok',
          'recursos': {'idempotencia': true},
        });
      final idempotente = ServidorIdempotenteDeMentira(
        servidor,
        'POST mensagens/11',
      )..ligar();
      idempotente.perdasDeResposta = 1;
      await abrirConversaDeTeste(tester, servidor);
      final s = servicosDa<ConversaScreen>(tester);
      await s.fila.abrir(usuarioDoChat.id);
      await s.conexao.sondar();

      await tester.enterText(find.byType(TextField), 'Chego em 20 minutos.');
      await tester.pumpAndSettle();
      await tocar(tester, find.byTooltip('Enviar'));
      // O servidor gravou a mensagem uma vez, e a resposta se perdeu.
      expect(idempotente.execucoes, 1);
      expect(s.fila.acoes, hasLength(1));

      s.conexao.registrarContato();
      await tester.pumpAndSettle();

      expect(idempotente.execucoes, 1, reason: 'gravou uma vez só');
      expect(s.fila.acoes, isEmpty);

      encerrarFilaDe(s);
      await desmontar(tester);
    });

    testWidgets('a confirmação de recebimento não é repetida', (tester) async {
      servidor
        ..json('GET compras/minhas-propostas', {'data': []})
        ..json('GET pagamentos/1', cobranca(1, situacao: 'em_custodia'));
      final idempotente = ServidorIdempotenteDeMentira(
        servidor,
        'PATCH compras/1/finalizar-entrega',
      )..ligar();
      idempotente.perdasDeResposta = 1;
      await abrirMinhasCompras(
        tester,
        servidor,
        [
          coleta(
            1,
            status: 'em_transito',
            titulo: 'Lote um',
            logistica: 'terceirizada',
          ),
        ],
        seletor: SeletorDeMentira(foto: FotoEscolhida(bytes: pngMinimo)),
      );
      final s = servicosDa<MinhasComprasScreen>(tester);
      await s.fila.abrir(1);

      await tester.tap(botao('Confirmar recebimento'));
      await tester.pumpAndSettle();
      await tester.tap(botao('Tirar foto'));
      await tester.pumpAndSettle();
      await tocar(tester, botao('Confirmar e concluir'));
      await tester.tap(botao('Confirmar e concluir').last);
      await tester.pumpAndSettle();
      expect(idempotente.execucoes, 1);
      expect(find.text('Confirmação guardada'), findsOneWidget);

      s.conexao.registrarContato();
      await tester.pumpAndSettle();

      expect(idempotente.execucoes, 1, reason: 'liberou uma vez só');
      expect(find.text('Compra concluída'), findsOneWidget);

      encerrarFilaDe(s);
    });
  });
}
