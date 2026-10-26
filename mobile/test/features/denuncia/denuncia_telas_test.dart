import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/denuncia/presentation/denuncia_sheet.dart';
import 'package:rota_verde/features/empresa/presentation/ficha_da_empresa_sheet.dart';

import '../../support/dispositivos.dart';
import '../../support/empresa_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/mensagens_de_mentira.dart';
import '../../support/ofertas.dart';
import '../../support/servidor_de_mentira.dart';

/// Denunciar o que outra pessoa publicou: mensagem (toque longo no balão),
/// conversa (a bandeira do alto), anúncio (o card da oferta) e empresa (a
/// ficha). Pedido pelas lojas para todo app com conteúdo de usuário.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;
  late AbridorDeMentira abridor;

  setUp(() {
    servidor = ServidorDeMentira();
    abridor = AbridorDeMentira();
  });

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder enviar() => find.widgetWithText(JButton, 'Enviar por e-mail');

  /// O que a área de transferência recebeu.
  List<String> copiados(WidgetTester tester) {
    final lista = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          lista.add((call.arguments as Map)['text'] as String);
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
    return lista;
  }

  final conversa = aberturaJson([
    mensagemJson(
      3,
      texto: 'Faça um Pix antes da retirada.',
      criadoEm: '2026-10-25T12:00:00.000Z',
    ),
    mensagemJson(
      4,
      remetenteId: 9,
      nome: 'Coop. Recicla Norte',
      texto: 'Combinado, obrigado.',
      criadoEm: '2026-10-25T12:30:00.000Z',
    ),
  ]);

  group('a mensagem', () {
    testWidgets('toque longo no balão de outra parte abre a denúncia', (
      tester,
    ) async {
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor, abridor: abridor);

      await tester.longPress(find.text('Faça um Pix antes da retirada.'));
      await tester.pumpAndSettle();

      expect(find.text('Denunciar mensagem'), findsOneWidget);
      expect(
        find.textContaining('Coleta #11 · mensagem #3 · de Plasmar Embalagens'),
        findsOneWidget,
      );
      await desmontar(tester);
    });

    testWidgets('a própria mensagem não se denuncia', (tester) async {
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor, abridor: abridor);

      await tester.longPress(find.text('Combinado, obrigado.'));
      await tester.pumpAndSettle();

      expect(find.byType(DenunciaSheet), findsNothing);
      await desmontar(tester);
    });

    testWidgets('só envia com o motivo escolhido, e abre o e-mail pronto', (
      tester,
    ) async {
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor, abridor: abridor);
      await tester.longPress(find.text('Faça um Pix antes da retirada.'));
      await tester.pumpAndSettle();

      // Sem motivo, o botão está desligado.
      expect(tester.widget<JButton>(enviar()).onPressed, isNull);

      await tocar(tester, find.text('Golpe, fraude ou spam'));
      await tester.enterText(
        find.descendant(
          of: find.byType(DenunciaSheet),
          matching: find.byType(TextField),
        ),
        'Pediu dinheiro adiantado.',
      );
      await tester.pumpAndSettle();
      expect(abridor.abertos, isEmpty, reason: 'nada abre antes do toque');
      await tocar(tester, enviar());

      final e = abridor.abertos.single;
      expect(e.scheme, 'mailto');
      expect(e.path, 'contato@rotaverde.com.br');
      expect(
        e.queryParameters['subject'],
        'Denúncia de mensagem: Golpe, fraude ou spam',
      );
      final corpo = e.queryParameters['body']!;
      expect(
        corpo,
        contains('Coleta #11 · mensagem #3 · de Plasmar Embalagens'),
      );
      expect(corpo, contains('Trecho: "Faça um Pix antes da retirada."'));
      expect(corpo, contains('Detalhes: Pediu dinheiro adiantado.'));
      // A folha fechou e a pessoa foi avisada de que falta enviar o e-mail.
      expect(find.byType(DenunciaSheet), findsNothing);
      expect(find.text('Denúncia pronta'), findsOneWidget);
      await desmontar(tester);
    });

    testWidgets('sem aplicativo de e-mail, copia o texto e diz o que fazer', (
      tester,
    ) async {
      abridor.consegue = false;
      final copia = copiados(tester);
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor, abridor: abridor);
      await tester.longPress(find.text('Faça um Pix antes da retirada.'));
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Conteúdo ofensivo ou ameaça'));
      await tocar(tester, enviar());

      // A folha continua aberta e diz a verdade, em vez de fechar como se desse certo.
      expect(find.byType(DenunciaSheet), findsOneWidget);
      expect(
        find.text('Não encontramos um aplicativo de e-mail'),
        findsOneWidget,
      );
      expect(find.text('Denúncia pronta'), findsNothing);
      expect(copia, hasLength(1));
      expect(copia.single, startsWith('Para: contato@rotaverde.com.br\n'));
      expect(copia.single, contains('Conteúdo ofensivo ou ameaça'));

      await tocar(tester, find.widgetWithText(JButton, 'Fechar'));
      expect(find.byType(DenunciaSheet), findsNothing);
      await desmontar(tester);
    });

    testWidgets('a bandeira do alto denuncia a conversa inteira', (
      tester,
    ) async {
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor, abridor: abridor);

      await tocar(tester, find.bySemanticsLabel('Denunciar a conversa'));

      expect(find.text('Denunciar conversa'), findsOneWidget);
      expect(
        find.textContaining('Coleta #11 · conversa com Plasmar Embalagens'),
        findsOneWidget,
      );
      await desmontar(tester);
    });

    testWidgets('fechar a folha não abre nada', (tester) async {
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor, abridor: abridor);
      await tester.longPress(find.text('Faça um Pix antes da retirada.'));
      await tester.pumpAndSettle();

      await tocar(tester, find.byTooltip('Fechar'));

      expect(find.byType(DenunciaSheet), findsNothing);
      expect(abridor.abertos, isEmpty);
      await desmontar(tester);
    });
  });

  group('o anúncio e a empresa', () {
    final pead = oferta(id: 1, geradorId: 2);

    testWidgets('o card da oferta tem "Denunciar anúncio"', (tester) async {
      servidor.json('GET users/2/profile', perfilPublicoJson());
      await abrirMapaComEmpresa(tester, servidor, [pead]);
      await tester.fling(
        find.text('Buscar material ou empresa').first,
        const Offset(0, -700),
        3000,
      );
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Aparas de PEAD').first);

      await tocar(tester, find.text('Denunciar anúncio'));

      expect(find.text('Denunciar anúncio'), findsWidgets);
      expect(
        find.textContaining('Anúncio #1 · Aparas de PEAD · Plasmar Embalagens'),
        findsOneWidget,
      );
    });

    testWidgets('a ficha da empresa tem "Denunciar empresa"', (tester) async {
      servidor.json('GET users/2/profile', perfilPublicoJson());
      await abrirMapaComEmpresa(tester, servidor, [pead]);
      await tester.fling(
        find.text('Buscar material ou empresa').first,
        const Offset(0, -700),
        3000,
      );
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Aparas de PEAD').first);
      await tocar(tester, find.text('Ver empresa'));
      expect(find.byType(FichaDaEmpresa), findsOneWidget);

      await tocar(tester, find.text('Denunciar empresa'));

      expect(
        find.textContaining('Empresa Plasmar Embalagens (conta #2)'),
        findsOneWidget,
      );
    });
  });
}
