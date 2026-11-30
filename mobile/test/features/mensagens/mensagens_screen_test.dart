import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/shell/models/modos.dart';

import '../../support/fontes.dart';
import '../../support/mensagens_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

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

  final hoje = conversaJson(
    11,
    ultima: ultimaJson(
      texto: 'Posso retirar às 9h?',
      remetenteId: 2,
      criadoEm: '2026-10-25T12:30:00.000Z',
    ),
    naoLidas: 2,
  );
  final semNada = conversaJson(
    12,
    papel: 'gerador',
    resumo: 'Papelão OCC',
    outras: [parteJson(30, 'TransLog Express', papel: 'transportadora')],
    novo: true,
    status: 'em_transito',
  );
  final antiga = conversaJson(
    13,
    papel: 'transportadora',
    resumo: 'Big bag de PP +1',
    status: 'finalizada',
    outras: [parteJson(2, 'Plasmar'), parteJson(9, 'Coop. Recicla Norte')],
    ultima: ultimaJson(
      tipo: 'sistema',
      evento: 'entrega_confirmada',
      remetenteId: null,
      criadoEm: '2026-10-20T12:00:00.000Z',
    ),
  );

  group('a lista de conversas', () {
    testWidgets('cada card diz com quem, a carga, o último recado e o que '
        'não foi lido', (tester) async {
      await abrirMensagens(
        tester,
        servidor,
        conversas: [hoje, semNada, antiga],
      );

      expect(find.text('Mensagens'), findsOneWidget);
      // Com quem se fala.
      expect(find.text('Plasmar Embalagens'), findsOneWidget);
      expect(find.text('TransLog Express'), findsOneWidget);
      expect(find.text('Plasmar +1'), findsOneWidget);
      // A relação: compra, venda ou transporte.
      expect(find.text('Compra'), findsOneWidget);
      expect(find.text('Venda'), findsOneWidget);
      expect(find.text('Transporte'), findsOneWidget);
      expect(find.text('Aparas de PEAD'), findsOneWidget);
      // O último recado: de pessoa, vazio e evento do sistema.
      expect(find.text('Posso retirar às 9h?'), findsOneWidget);
      expect(find.text('Nenhuma mensagem ainda'), findsOneWidget);
      expect(find.text('Entrega confirmada'), findsOneWidget);
      // O selo de novidade e o contador de não lidas.
      expect(find.text('Novo'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      // A coleta e o estado dela, sem o código cru do servidor.
      expect(find.text('Coleta #11 · Agendada'), findsOneWidget);
      expect(find.text('Coleta #12 · Em trânsito'), findsOneWidget);
      expect(find.text('Coleta #13 · Finalizada'), findsOneWidget);
    });

    testWidgets('a hora é de hoje; as outras conversas mostram o dia', (
      tester,
    ) async {
      await abrirMensagens(tester, servidor, conversas: [hoje, antiga]);
      expect(
        find.text(horaDoAparelho('2026-10-25T12:30:00.000Z')),
        findsOneWidget,
      );
      expect(find.text('20/10'), findsOneWidget);
    });

    testWidgets('a prévia da mensagem minha leva "Você:"', (tester) async {
      await abrirMensagens(
        tester,
        servidor,
        conversas: [
          conversaJson(
            11,
            ultima: ultimaJson(texto: 'Combinado!', remetenteId: 9),
          ),
          conversaJson(
            12,
            ultima: ultimaJson(anexoTipo: 'image/png', remetenteId: 9),
          ),
        ],
      );
      expect(find.text('Você: Combinado!'), findsOneWidget);
      expect(find.text('Você: Imagem'), findsOneWidget);
    });

    testWidgets('sem conversas, diz quando elas aparecem', (tester) async {
      await abrirMensagens(tester, servidor, conversas: []);
      expect(find.text('Nenhuma conversa ainda'), findsOneWidget);
    });

    testWidgets('falha de consulta tem tentativa de novo', (tester) async {
      servidor.erro('GET mensagens/conversas', 'caiu', status: 500);
      await abrirMensagens(tester, servidor);
      expect(find.text('Não foi possível carregar'), findsOneWidget);
      expect(find.text('caiu'), findsOneWidget);

      servidor.json('GET mensagens/conversas', {
        'data': [hoje],
      });
      await tocar(tester, find.widgetWithText(JButton, 'Tentar de novo'));
      expect(find.text('Plasmar Embalagens'), findsOneWidget);
    });

    testWidgets('o selo da aba soma as mensagens não lidas', (tester) async {
      final selos = <(AbaId, int)>[];
      await abrirMensagens(
        tester,
        servidor,
        conversas: [hoje, semNada, conversaJson(14, naoLidas: 4)],
        definirSelo: (aba, n) => selos.add((aba, n)),
      );
      expect(selos.last, (AbaId.mensagens, 6));
    });

    testWidgets('sem nada para ler, nenhum selo', (tester) async {
      final selos = <(AbaId, int)>[];
      await abrirMensagens(
        tester,
        servidor,
        conversas: [semNada],
        definirSelo: (aba, n) => selos.add((aba, n)),
      );
      expect(selos, isEmpty);
    });
  });

  group('abrir uma conversa', () {
    testWidgets('leva à conversa da coleta e, ao voltar, relê a lista', (
      tester,
    ) async {
      servidor.json(
        'GET mensagens/11',
        aberturaJson([mensagemJson(1, texto: 'Posso retirar às 9h?')]),
      );
      final selos = <(AbaId, int)>[];
      await abrirMensagens(
        tester,
        servidor,
        conversas: [hoje],
        definirSelo: (aba, n) => selos.add((aba, n)),
      );
      expect(selos.last, (AbaId.mensagens, 2));

      await tocar(tester, find.text('Plasmar Embalagens'));
      expect(servidor.de('GET mensagens/11'), hasLength(1));
      expect(find.text('Posso retirar às 9h?'), findsWidgets);
      expect(find.byTooltip('Anexar imagem'), findsOneWidget);

      // Abrir a conversa a marcou como lida no servidor: a lista volta sem o
      // contador, e o selo da aba some.
      servidor.json('GET mensagens/conversas', {
        'data': [
          conversaJson(11, ultima: ultimaJson(texto: 'Posso retirar às 9h?')),
        ],
      });
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(selos.last, (AbaId.mensagens, 0));
      expect(find.text('Mensagens'), findsOneWidget);
    });
  });
}
