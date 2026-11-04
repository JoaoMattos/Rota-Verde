import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/endpoints/bloqueios_api.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/bloqueio/data/pessoa_bloqueada.dart';
import 'package:rota_verde/features/bloqueio/presentation/bloqueados_screen.dart';
import 'package:rota_verde/features/bloqueio/presentation/bloqueios_controller.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import 'package:rota_verde/features/mensagens/presentation/conversa_screen.dart';
import 'package:rota_verde/features/perfil/presentation/privacidade_screen.dart';

import '../../support/fila_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/mensagens_de_mentira.dart';
import '../../support/perfil_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

/// Bloquear uma pessoa (diretriz 1.2 da App Store): só existe quando o servidor
/// anuncia `recursos.bloqueio`, pergunta antes, e só diz "bloqueada" depois que
/// o servidor confirma.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
  });

  void anunciar({required bool bloqueio}) => servidor.json('GET health', {
    'status': 'ok',
    'recursos': {'bloqueio': bloqueio},
  });

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  final conversa = aberturaJson([
    mensagemJson(
      4,
      remetenteId: 2,
      nome: 'Plasmar Embalagens',
      texto: 'Combinado, obrigado.',
      criadoEm: '2026-10-25T12:30:00.000Z',
    ),
  ]);

  group('os dados', () {
    test(
      'a lista aceita { data } ou a lista solta e pula a linha ilegível',
      () {
        final linhas = [
          {
            'usuarioId': 2,
            'nome': ' Plasmar Embalagens ',
            'bloqueadoEm': '2026-10-20T12:00:00.000Z',
          },
          {'nome': 'sem id'},
          'lixo',
          {'usuarioId': 3},
        ];

        for (final resposta in [
          {'data': linhas},
          linhas,
        ]) {
          final pessoas = PessoaBloqueada.daResposta(resposta)!;
          expect(pessoas.map((p) => p.usuarioId), [2, 3]);
          expect(pessoas.first.nome, 'Plasmar Embalagens');
          expect(pessoas.first.bloqueadaEm, isNotNull);
          expect(pessoas.last.nome, 'Usuário');
          expect(pessoas.last.bloqueadaEm, isNull);
        }
      },
    );

    test('uma resposta que não é lista não vira lista vazia', () {
      expect(PessoaBloqueada.daResposta({'erro': true}), isNull);
      expect(PessoaBloqueada.daResposta(null), isNull);
    });
  });

  group('o controlador', () {
    BloqueiosController criar() =>
        BloqueiosController(BloqueiosApi(servidor.cliente()));

    test('carrega a lista', () async {
      servidor.json('GET bloqueios', {
        'data': [
          {'usuarioId': 2, 'nome': 'Plasmar Embalagens'},
        ],
      });
      final c = criar();
      addTearDown(c.dispose);

      await c.carregar();

      expect(c.estado, EstadoDaLista.pronto);
      expect(c.pessoas.single.nome, 'Plasmar Embalagens');
    });

    test('resposta fora do formato vira erro, não lista vazia', () async {
      servidor.json('GET bloqueios', {'ok': true});
      final c = criar();
      addTearDown(c.dispose);

      await c.carregar();

      expect(c.estado, EstadoDaLista.erro);
      expect(c.erro, isNotEmpty);
    });

    test('desbloquear só tira da lista depois do servidor confirmar', () async {
      servidor
        ..json('GET bloqueios', {
          'data': [
            {'usuarioId': 2, 'nome': 'Plasmar Embalagens'},
            {'usuarioId': 3, 'nome': 'Coop. Recicla Norte'},
          ],
        })
        ..rota('DELETE bloqueios/2', (_) => http.Response('', 204));
      final c = criar();
      addTearDown(c.dispose);
      await c.carregar();

      final deu = await c.desbloquear(2);

      expect(deu, isTrue);
      expect(c.pessoas.map((p) => p.usuarioId), [3]);
      expect(servidor.de('DELETE bloqueios/2'), hasLength(1));
    });

    test('se o servidor recusa, a pessoa continua bloqueada', () async {
      servidor
        ..json('GET bloqueios', {
          'data': [
            {'usuarioId': 2, 'nome': 'Plasmar Embalagens'},
          ],
        })
        ..erro('DELETE bloqueios/2', 'Não foi possível desbloquear.');
      final c = criar();
      addTearDown(c.dispose);
      await c.carregar();

      final deu = await c.desbloquear(2);

      expect(deu, isFalse);
      expect(c.pessoas, hasLength(1));
      expect(c.erroDeAcao, 'Não foi possível desbloquear.');
      expect(c.desbloqueando(2), isFalse);
    });
  });

  group('na conversa', () {
    testWidgets('sem o recurso no servidor, a bandeira só denuncia', (
      tester,
    ) async {
      anunciar(bloqueio: false);
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor);
      final s = servicosDa<ConversaScreen>(tester);
      await s.conexao.sondar();
      await tester.pumpAndSettle();

      await tocar(tester, find.bySemanticsLabel('Denunciar a conversa'));

      expect(find.text('Denunciar conversa'), findsOneWidget);
      expect(find.textContaining('Bloquear'), findsNothing);
      await desmontar(tester);
    });

    testWidgets('com o recurso, a folha oferece denunciar e bloquear', (
      tester,
    ) async {
      anunciar(bloqueio: true);
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor);
      final s = servicosDa<ConversaScreen>(tester);
      await s.conexao.sondar();
      await tester.pumpAndSettle();

      await tocar(tester, find.bySemanticsLabel('Denunciar a conversa'));

      expect(find.text('Denunciar ou bloquear'), findsOneWidget);
      expect(find.text('Denunciar a conversa'), findsOneWidget);
      expect(find.text('Bloquear Plasmar Embalagens'), findsOneWidget);
      await desmontar(tester);
    });

    testWidgets('bloquear pergunta, manda o fio certo e sai da conversa', (
      tester,
    ) async {
      anunciar(bloqueio: true);
      servidor
        ..json('GET mensagens/11', conversa)
        ..json('POST bloqueios', {'usuarioId': 2}, status: 201);
      await abrirConversaDeTeste(tester, servidor);
      final s = servicosDa<ConversaScreen>(tester);
      await s.conexao.sondar();
      await tester.pumpAndSettle();
      await tocar(tester, find.bySemanticsLabel('Denunciar a conversa'));

      await tocar(tester, find.text('Bloquear Plasmar Embalagens'));

      // Perguntou antes: nada foi ao servidor.
      expect(find.text('Bloquear Plasmar Embalagens?'), findsOneWidget);
      expect(servidor.de('POST bloqueios'), isEmpty);

      await tocar(tester, find.widgetWithText(JButton, 'Bloquear'));

      final chamada = servidor.de('POST bloqueios').single;
      expect(chamada.corpo, {'usuarioId': 2, 'coletaId': 11});
      expect(find.text('Pessoa bloqueada'), findsOneWidget);
      // A conversa deixou de ser dela: a tela se fecha.
      expect(find.byType(ConversaScreen), findsNothing);
      await desmontar(tester);
    });

    testWidgets('cancelar a pergunta não bloqueia ninguém', (tester) async {
      anunciar(bloqueio: true);
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor);
      final s = servicosDa<ConversaScreen>(tester);
      await s.conexao.sondar();
      await tester.pumpAndSettle();
      await tocar(tester, find.bySemanticsLabel('Denunciar a conversa'));
      await tocar(tester, find.text('Bloquear Plasmar Embalagens'));

      await tocar(tester, find.widgetWithText(JButton, 'Cancelar'));

      expect(servidor.de('POST bloqueios'), isEmpty);
      expect(find.byType(ConversaScreen), findsOneWidget);
      await desmontar(tester);
    });

    testWidgets(
      'o servidor recusa: a mensagem dele aparece e a conversa fica',
      (tester) async {
        anunciar(bloqueio: true);
        servidor
          ..json('GET mensagens/11', conversa)
          ..erro('POST bloqueios', 'Você não pode bloquear esta pessoa.');
        await abrirConversaDeTeste(tester, servidor);
        final s = servicosDa<ConversaScreen>(tester);
        await s.conexao.sondar();
        await tester.pumpAndSettle();
        await tocar(tester, find.bySemanticsLabel('Denunciar a conversa'));
        await tocar(tester, find.text('Bloquear Plasmar Embalagens'));

        await tocar(tester, find.widgetWithText(JButton, 'Bloquear'));

        expect(find.text('Não foi possível bloquear'), findsOneWidget);
        expect(
          find.text('Você não pode bloquear esta pessoa.'),
          findsOneWidget,
        );
        expect(find.text('Pessoa bloqueada'), findsNothing);
        expect(find.byType(ConversaScreen), findsOneWidget);
        await desmontar(tester);
      },
    );
  });

  group('em Privacidade', () {
    /// Abre a tela com o servidor dizendo (ou não) que sabe bloquear;
    /// [configurar] registra as rotas da lista.
    Future<void> abrirPrivacidade(
      WidgetTester tester, {
      required bool bloqueio,
      void Function(ServidorDeMentira servidor)? configurar,
    }) async {
      servidor = servidorDoPerfil();
      configurar?.call(servidor);
      anunciar(bloqueio: bloqueio);
      await abrirTelaDoPerfil(
        tester,
        servidor,
        (_, _) => const PrivacidadeScreen(),
      );
      final s = servicosDa<PrivacidadeScreen>(tester);
      await s.conexao.sondar();
      await tester.pumpAndSettle();
      addTearDown(() => encerrarFilaDe(s));
    }

    testWidgets('sem o recurso, a linha não existe', (tester) async {
      await abrirPrivacidade(tester, bloqueio: false);

      expect(find.text('Pessoas bloqueadas'), findsNothing);
    });

    testWidgets('com o recurso, lista e desbloqueia', (tester) async {
      await abrirPrivacidade(
        tester,
        bloqueio: true,
        configurar: (s) => s
          ..json('GET bloqueios', {
            'data': [
              {
                'usuarioId': 2,
                'nome': 'Plasmar Embalagens',
                'bloqueadoEm': '2026-10-20T15:00:00.000Z',
              },
            ],
          })
          ..rota('DELETE bloqueios/2', (_) => http.Response('', 204)),
      );

      await tocar(tester, find.text('Pessoas bloqueadas'));
      expect(find.byType(BloqueadosScreen), findsOneWidget);
      expect(find.text('Plasmar Embalagens'), findsOneWidget);
      expect(find.textContaining('Bloqueada em 20/10/2026'), findsOneWidget);

      await tocar(tester, find.text('Desbloquear'));

      expect(servidor.de('DELETE bloqueios/2'), hasLength(1));
      expect(find.text('Nenhuma pessoa bloqueada'), findsOneWidget);
      expect(find.text('Pessoa desbloqueada'), findsOneWidget);
    });

    testWidgets('a lista vazia explica onde se bloqueia', (tester) async {
      await abrirPrivacidade(
        tester,
        bloqueio: true,
        configurar: (s) => s.json('GET bloqueios', {'data': []}),
      );

      await tocar(tester, find.text('Pessoas bloqueadas'));

      expect(find.text('Nenhuma pessoa bloqueada'), findsOneWidget);
      expect(find.textContaining('abra a conversa'), findsOneWidget);
    });

    testWidgets('a lista que não carrega deixa tentar de novo', (tester) async {
      await abrirPrivacidade(
        tester,
        bloqueio: true,
        configurar: (s) => s.erro('GET bloqueios', 'Serviço fora do ar.'),
      );

      await tocar(tester, find.text('Pessoas bloqueadas'));

      expect(find.text('Não foi possível carregar'), findsOneWidget);
      expect(find.text('Tentar de novo'), findsOneWidget);
    });
  });
}
