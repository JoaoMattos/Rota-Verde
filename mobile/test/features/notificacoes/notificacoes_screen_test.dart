import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/ui/lists.dart';
import 'package:rota_verde/core/ui/nav.dart';
import 'package:rota_verde/features/notificacoes/presentation/preferencias_de_avisos_screen.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/screens/configuracoes_screen.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/mensagens_de_mentira.dart';
import '../../support/notificacoes_de_mentira.dart';
import '../../support/relatorios_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

/// Uma coleta no formato de `GET /coletas/:id`, com as partes.
Map<String, dynamic> coletaDoAviso(
  int id, {
  String status = 'negociando',
  int geradorId = 5,
  int? compradorId,
}) => {
  ...coletaDoRelatorio(
    id,
    status: status,
    geradorId: geradorId,
    geradorNome: geradorId == 5 ? 'Ana Souza' : 'Vale Verde Papéis',
    compradorId: compradorId,
    finalizadaEm: status == 'finalizada' ? '2026-10-24T15:00:00.000Z' : null,
  ),
  'comprador': null,
  'transportadora': null,
  'disponibilidades': <Object>[],
};

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
  });

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder bolinhas() => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'Não lida',
  );

  final avisos = [
    avisoJson(
      1,
      'nova_negociacao',
      titulo: 'Nova proposta',
      mensagem: 'Coop. Recicla Norte propôs R\$ 820,00 em Filme stretch PEBD.',
      coletaId: 4,
      minutosAtras: 12,
    ),
    avisoJson(
      2,
      'pagamento_confirmado',
      titulo: 'Pagamento confirmado',
      mensagem: 'R\$ 1.109,60 em custódia. O transporte já pode seguir.',
      coletaId: 5,
      minutosAtras: 180,
    ),
    avisoJson(
      3,
      'documento_emitido',
      titulo: 'NF-e e MTR emitidos',
      mensagem: 'Os documentos do anúncio 5 estão prontos.',
      coletaId: 5,
      lida: true,
      minutosAtras: 60 * 20,
    ),
    avisoJson(
      4,
      'alerta_sistema',
      titulo: 'Novo acesso à sua conta',
      mensagem: 'Entrada em Campinas.',
      lida: true,
      minutosAtras: 60 * 21,
    ),
  ];

  group('a central (tela 10.1)', () {
    testWidgets('avisos por dia, com a hora e a bolinha dos não lidos', (
      tester,
    ) async {
      await abrirNotificacoes(tester, servidor, avisos: avisos);

      expect(find.text('Notificações'), findsOneWidget);
      expect(find.text('HOJE'), findsOneWidget);
      expect(find.text('ONTEM'), findsOneWidget);
      expect(find.text('Nova proposta'), findsOneWidget);
      expect(
        find.text(
          'Coop. Recicla Norte propôs R\$ 820,00 em Filme stretch PEBD.',
        ),
        findsOneWidget,
      );
      expect(find.text('há 12 min'), findsOneWidget);
      expect(find.text('09:00'), findsOneWidget);
      expect(find.text('25/10 · 16:00'), findsOneWidget);
      // Só os dois de hoje estão por ler.
      expect(bolinhas(), findsNWidgets(2));
      expect(servidor.de('GET notificacoes'), hasLength(1));
    });

    testWidgets('diz que a notificação com o app fechado ainda não existe', (
      tester,
    ) async {
      await abrirNotificacoes(tester, servidor, avisos: avisos);
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Com ele fechado, o aplicativo ainda não envia'),
        findsOneWidget,
      );
      expect(find.text('Escolher o que avisar'), findsOneWidget);
    });

    testWidgets('marcar lidas tira as bolinhas e pede ao servidor uma vez só', (
      tester,
    ) async {
      servidor.json('PATCH notificacoes/mark-read', {'count': 2});
      await abrirNotificacoes(tester, servidor, avisos: avisos);

      await tocar(tester, find.text('Marcar lidas'));

      expect(bolinhas(), findsNothing);
      expect(servidor.de('PATCH notificacoes/mark-read'), hasLength(1));
      // Sem nada por ler, o botão não faz mais nada.
      await tester.tap(find.text('Marcar lidas'));
      await tester.pumpAndSettle();
      expect(servidor.de('PATCH notificacoes/mark-read'), hasLength(1));
    });

    testWidgets('se marcar falha, as bolinhas voltam e a tela diz por quê', (
      tester,
    ) async {
      servidor.erro('PATCH notificacoes/mark-read', 'Fora do ar.', status: 500);
      await abrirNotificacoes(tester, servidor, avisos: avisos);

      await tocar(tester, find.text('Marcar lidas'));

      expect(bolinhas(), findsNWidgets(2));
      expect(find.text('Não foi possível marcar como lidas'), findsOneWidget);
      expect(find.text('Fora do ar.'), findsOneWidget);
    });

    testWidgets('sem avisos, diz o que vai aparecer ali', (tester) async {
      await abrirNotificacoes(tester, servidor, avisos: const []);

      expect(find.text('Nenhuma notificação'), findsOneWidget);
      expect(find.textContaining('proposta, um pagamento'), findsOneWidget);
    });

    testWidgets('erro do servidor: mostra o motivo e tenta de novo', (
      tester,
    ) async {
      servidor.erro('GET notificacoes', 'Servidor fora do ar.', status: 500);
      await abrirNotificacoes(tester, servidor);

      expect(find.text('Não foi possível carregar'), findsOneWidget);
      expect(find.text('Servidor fora do ar.'), findsOneWidget);

      servidor.json('GET notificacoes', listaDeAvisosJson(avisos));
      await tocar(tester, find.text('Tentar de novo'));

      expect(find.text('Não foi possível carregar'), findsNothing);
      expect(find.text('Nova proposta'), findsOneWidget);
    });

    testWidgets('lista cheia: avisa que são só os 50 mais recentes', (
      tester,
    ) async {
      await abrirNotificacoes(
        tester,
        servidor,
        avisos: [
          for (var i = 1; i <= 50; i++)
            avisoJson(i, 'lembrete', lida: true, minutosAtras: i * 2),
        ],
      );
      await tester.drag(find.byType(ListView), const Offset(0, -20000));
      await tester.pumpAndSettle();

      expect(
        find.text('Mostrando os 50 avisos mais recentes.'),
        findsOneWidget,
      );
    });

    testWidgets('as preferências abrem da própria central', (tester) async {
      servidor.json('GET preferencias', preferenciasJson());
      await abrirNotificacoes(tester, servidor, avisos: avisos);
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();

      await tocar(tester, find.text('Escolher o que avisar'));

      expect(find.text('O que avisamos e o que não avisamos.'), findsOneWidget);
    });
  });

  group('tocar num aviso leva ao assunto', () {
    testWidgets(
      'recolha em aberto: vai para a aba onde ela se resolve e fecha a central',
      (tester) async {
        servidor.json('GET coletas/4', coletaDoAviso(4));
        final abas = await abrirNotificacoes(tester, servidor, avisos: avisos);

        await tocar(tester, find.text('Nova proposta'));

        // A pessoa é a vendedora, então a aba é Vender; a central some.
        expect(abas, [AbaId.vender]);
        expect(find.text('abrir central'), findsOneWidget);
        expect(find.text('Marcar lidas'), findsNothing);
      },
    );

    testWidgets('quem compra vai para Comprar', (tester) async {
      servidor.json(
        'GET coletas/4',
        coletaDoAviso(4, status: 'agendada', geradorId: 2, compradorId: 5),
      );
      final abas = await abrirNotificacoes(tester, servidor, avisos: avisos);

      await tocar(tester, find.text('Nova proposta'));

      expect(abas, [AbaId.comprar]);
    });

    testWidgets('sem a aba no modo atual, abre a ficha da recolha', (
      tester,
    ) async {
      servidor.json('GET coletas/4', coletaDoAviso(4));
      final abas = await abrirNotificacoes(
        tester,
        servidor,
        avisos: avisos,
        resultadoDoIrParaAba: false,
      );

      await tocar(tester, find.text('Nova proposta'));

      expect(abas, [AbaId.vender]);
      expect(find.text('Anúncio nº 4 · você vendeu'), findsOneWidget);
      // O botão de voltar diz de onde a pessoa veio.
      expect(find.text('Notificações'), findsWidgets);
    });

    testWidgets('recolha concluída: abre a ficha, com os valores', (
      tester,
    ) async {
      servidor
        ..json(
          'GET coletas/5',
          coletaDoAviso(5, status: 'finalizada', geradorId: 2, compradorId: 5),
        )
        ..json('GET compras/5/transacao', transacaoDeVenda());
      final abas = await abrirNotificacoes(tester, servidor, avisos: avisos);

      await tocar(tester, find.text('Pagamento confirmado'));

      // Concluída não tem ação em aba nenhuma: nem pergunta por aba.
      expect(abas, isEmpty);
      expect(find.text('Anúncio nº 5 · você comprou'), findsOneWidget);
      expect(find.text('Total pago'), findsOneWidget);
    });

    testWidgets('coleta de que a pessoa não participa: diz isso', (
      tester,
    ) async {
      servidor.json('GET coletas/4', coletaDoAviso(4, geradorId: 2));
      final abas = await abrirNotificacoes(tester, servidor, avisos: avisos);

      await tocar(tester, find.text('Nova proposta'));

      expect(abas, isEmpty);
      expect(find.text('Este aviso não está mais disponível'), findsOneWidget);
      expect(find.text('Marcar lidas'), findsOneWidget);
    });

    testWidgets(
      'se a coleta não carrega, diz que não abriu e fica na central',
      (tester) async {
        servidor.erro('GET coletas/4', 'Coleta não encontrada', status: 404);
        await abrirNotificacoes(tester, servidor, avisos: avisos);

        await tocar(tester, find.text('Nova proposta'));

        expect(find.text('Não foi possível abrir'), findsOneWidget);
        expect(find.text('Marcar lidas'), findsOneWidget);
      },
    );

    testWidgets('aviso sem coleta não leva a lugar nenhum', (tester) async {
      await abrirNotificacoes(tester, servidor, avisos: avisos);

      await tocar(tester, find.text('Novo acesso à sua conta'));

      expect(find.text('Marcar lidas'), findsOneWidget);
      expect(
        servidor.chamadas.where((c) => c.caminho.startsWith('coletas')),
        isEmpty,
      );
    });

    testWidgets('coleta nova leva ao Mapa', (tester) async {
      final abas = await abrirNotificacoes(
        tester,
        servidor,
        avisos: [
          avisoJson(
            9,
            'nova_coleta',
            titulo: 'Nova coleta perto de você',
            coletaId: 9,
          ),
        ],
      );

      await tocar(tester, find.text('Nova coleta perto de você'));

      expect(abas, [AbaId.mapa]);
      expect(find.text('abrir central'), findsOneWidget);
    });

    testWidgets('mensagem nova abre a conversa da coleta', (tester) async {
      servidor.json('GET mensagens/9', aberturaJson([]));
      await abrirNotificacoes(
        tester,
        servidor,
        avisos: [
          avisoJson(9, 'mensagem_chat', titulo: 'Nova mensagem', coletaId: 9),
        ],
      );

      await tocar(tester, find.text('Nova mensagem'));

      expect(servidor.de('GET mensagens/9'), hasLength(1));
      // A conversa tem polling: desmonta para não sobrar relógio.
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('as preferências (tela 11.6)', () {
    Future<void> abrir(
      WidgetTester tester, {
      Widget tela = const PreferenciasDeAvisosScreen(),
    }) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      await tester.pumpWidget(
        h.appCom(
          tela,
          servicos: AppServices(client: cliente, auth: h.auth, theme: h.theme),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('as seis categorias, com o que cada uma cobre', (tester) async {
      servidor.json('GET preferencias', preferenciasJson());
      await abrir(tester);

      for (final t in [
        'Negócios',
        'Pagamentos',
        'Transporte',
        'Documentos',
        'Mensagens',
        'Segurança e sistema',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(
        find.text('Novas mensagens no chat das suas coletas.'),
        findsOneWidget,
      );
      // Cinco interruptores: a sexta categoria é travada.
      expect(find.byType(CupertinoSwitch), findsNWidgets(5));
      expect(find.text('Sempre ligado'), findsOneWidget);
      expect(find.textContaining('Não pode ser desligado'), findsOneWidget);
    });

    testWidgets('desligar uma categoria grava só ela e fica desligada', (
      tester,
    ) async {
      servidor
        ..json('GET preferencias', preferenciasJson())
        ..json(
          'PATCH preferencias',
          preferenciasJson(desligadas: {'mensagem'}),
        );
      await abrir(tester);

      // A quinta categoria é Mensagens.
      await tester.tap(find.byType(CupertinoSwitch).at(4));
      await tester.pumpAndSettle();

      expect(servidor.de('PATCH preferencias').single.corpo, {
        'notificacoes': {'mensagem': false},
      });
      expect(
        tester
            .widget<CupertinoSwitch>(find.byType(CupertinoSwitch).at(4))
            .value,
        isFalse,
      );
      expect(
        tester
            .widget<CupertinoSwitch>(find.byType(CupertinoSwitch).at(0))
            .value,
        isTrue,
      );
    });

    testWidgets('se o servidor recusa, o interruptor volta e a tela avisa', (
      tester,
    ) async {
      servidor
        ..json('GET preferencias', preferenciasJson())
        ..erro('PATCH preferencias', 'Não deu para salvar.', status: 400);
      await abrir(tester);

      await tester.tap(find.byType(CupertinoSwitch).at(1));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<CupertinoSwitch>(find.byType(CupertinoSwitch).at(1))
            .value,
        isTrue,
      );
      expect(find.text('Preferência não salva'), findsOneWidget);
      expect(find.text('Não deu para salvar.'), findsOneWidget);
    });

    testWidgets('uma categoria que já estava desligada vem desligada', (
      tester,
    ) async {
      servidor.json(
        'GET preferencias',
        preferenciasJson(desligadas: {'documento'}),
      );
      await abrir(tester);

      expect(
        tester
            .widget<CupertinoSwitch>(find.byType(CupertinoSwitch).at(3))
            .value,
        isFalse,
      );
    });

    testWidgets('erro ao carregar mostra o motivo e tenta de novo', (
      tester,
    ) async {
      servidor.erro('GET preferencias', 'Sem conexão.', status: 500);
      await abrir(tester);

      expect(find.text('Sem conexão.'), findsOneWidget);

      servidor.json('GET preferencias', preferenciasJson());
      await tocar(tester, find.text('Tentar de novo'));

      expect(find.text('Negócios'), findsOneWidget);
    });

    testWidgets('chega pelas Configurações', (tester) async {
      servidor.json('GET preferencias', preferenciasJson());
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      await tester.pumpWidget(
        h.appCom(
          ConfiguracoesScreen(user: usuarioDosAvisos, theme: h.theme),
          servicos: AppServices(client: cliente, auth: h.auth, theme: h.theme),
        ),
      );
      await tester.pumpAndSettle();

      await tocar(tester, find.text('Notificações'));

      expect(find.text('Segurança e sistema'), findsOneWidget);
    });
  });

  group('no aplicativo inteiro', () {
    Future<AppHarness> abrirApp(WidgetTester tester) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(
        roles: [UserRole.gerador],
        handler: servidor.atender,
      );
      addTearDown(h.dispose);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();
      return h;
    }

    List<String> rotulosDaBarra(WidgetTester tester) => tester
        .widget<JTabBar>(find.byType(JTabBar))
        .items
        .map((i) => i.label)
        .toList();

    testWidgets('o número de não lidos aparece na aba Mais e na linha', (
      tester,
    ) async {
      servidor
        ..json('GET coletas', {'data': []})
        ..json('GET compras/propostas-recebidas', {'data': []})
        ..json('GET notificacoes', listaDeAvisosJson(avisos, naoLidas: 2));
      await abrirApp(tester);

      final barra = tester.widget<JTabBar>(find.byType(JTabBar));
      final mais = barra.items.firstWhere((i) => i.label == 'Mais');
      expect(mais.badge, 2);

      await tester.tap(find.text('Mais'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.widgetWithText(JRow, 'Notificações'),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );

      await tocar(tester, find.text('Notificações'));
      expect(find.text('Nova proposta'), findsOneWidget);
    });

    testWidgets('aviso novo desce como banner, e tocar nele leva ao assunto', (
      tester,
    ) async {
      var rodada = 0;
      servidor
        ..json('GET coletas', {'data': []})
        ..json('GET compras/propostas-recebidas', {'data': []})
        ..json('GET coletas/4', coletaDoAviso(4, geradorId: 1))
        ..rota('GET notificacoes', (_) {
          rodada++;
          return jsonResposta(
            listaDeAvisosJson([
              if (rodada > 1)
                avisoJson(
                  7,
                  'nova_negociacao',
                  titulo: 'Proposta recebida',
                  mensagem: 'Coop. Recicla Norte propôs R\$ 820,00.',
                  coletaId: 4,
                  minutosAtras: 0,
                ),
              avisoJson(
                1,
                'compra_aceita',
                titulo: 'Compra aceita',
                lida: true,
              ),
            ]),
          );
        });
      await abrirApp(tester);
      // A primeira leitura não faz banner: o que já existia não é novidade.
      expect(find.text('Proposta recebida'), findsNothing);
      expect(find.text('Compra aceita'), findsNothing);

      await tester.pump(const Duration(seconds: 20));
      // O banner desce numa animação: leva alguns quadros para aparecer.
      await tester.pumpAndSettle();

      expect(find.text('Proposta recebida'), findsOneWidget);
      expect(
        find.text('Coop. Recicla Norte propôs R\$ 820,00.'),
        findsOneWidget,
      );

      // A pessoa está no Mapa; o assunto é dela como vendedora, em Vender.
      expect(tester.widget<JTabBar>(find.byType(JTabBar)).index, 0);
      await tester.tap(find.text('Proposta recebida'));
      await tester.pumpAndSettle();

      final barra = tester.widget<JTabBar>(find.byType(JTabBar));
      expect(barra.items[barra.index].label, 'Vender');
      expect(servidor.de('GET coletas/4'), hasLength(1));
    });

    testWidgets(
      'com o app em segundo plano não consulta; ao voltar, lê na hora',
      (tester) async {
        servidor
          ..json('GET coletas', {'data': []})
          ..json('GET compras/propostas-recebidas', {'data': []})
          ..json('GET notificacoes', listaDeAvisosJson([]));
        await abrirApp(tester);
        expect(servidor.de('GET notificacoes'), hasLength(1));

        for (final e in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(e);
        }
        await tester.pump(const Duration(seconds: 90));
        expect(servidor.de('GET notificacoes'), hasLength(1));

        for (final e in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(e);
        }
        await tester.pump();
        expect(servidor.de('GET notificacoes'), hasLength(2));
        expect(rotulosDaBarra(tester), contains('Mais'));
      },
    );
  });
}
