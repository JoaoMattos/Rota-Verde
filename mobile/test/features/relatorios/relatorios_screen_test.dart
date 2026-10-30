import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/ui/lists.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/relatorios_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
  });

  Future<void> rolar(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder nosNumeros(String texto) =>
      find.descendant(of: find.byType(JKpiStrip), matching: find.text(texto));

  group('o resumo do mês (tela 9.1)', () {
    testWidgets('os três números, as semanas e o volume por material', (
      tester,
    ) async {
      await abrirRelatorios(tester, servidor, coletas: coletasDeOutubro());

      expect(find.text('Relatórios'), findsOneWidget);
      expect(find.text('Outubro de 2026'), findsOneWidget);
      expect(nosNumeros('6,2 t'), findsOneWidget);
      expect(nosNumeros('5'), findsOneWidget);
      expect(nosNumeros('2'), findsOneWidget);
      expect(find.text('RECOLHIDO'), findsOneWidget);
      expect(find.text('REALIZADAS'), findsOneWidget);
      expect(find.text('PENDENTES'), findsOneWidget);

      expect(find.text('Por semana'), findsOneWidget);
      expect(find.text('Por material'), findsOneWidget);
      expect(find.text('Papelão OCC'), findsOneWidget);
      expect(find.text('4,20 t'), findsOneWidget);
      expect(find.text('Aparas de PEAD'), findsOneWidget);
      expect(find.text('1,20 t'), findsOneWidget);
      expect(find.text('Filme PEBD'), findsOneWidget);
      // Abaixo de uma tonelada o peso vem em quilos.
      expect(find.text('800 kg'), findsOneWidget);

      // O que ficou de fora da soma é dito, não escondido.
      expect(
        find.textContaining('1 recolha realizada não tem peso informado'),
        findsOneWidget,
      );
      await rolar(tester, find.text('Atualizado às 12:00'));
      expect(find.text('Atualizado às 12:00'), findsOneWidget);
      expect(servidor.de('GET coletas'), hasLength(1));
    });

    testWidgets('mostra só as recolhas da pessoa: o histórico tem 8, não 10', (
      tester,
    ) async {
      await abrirRelatorios(tester, servidor, coletas: coletasDeOutubro());
      await rolar(tester, find.text('Histórico de recolhas'));

      expect(find.text('Histórico de recolhas'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      expect(find.text('Impacto ambiental'), findsOneWidget);
      expect(find.text('PREVISTO'), findsOneWidget);
    });

    testWidgets('troca o período pela folha', (tester) async {
      await abrirRelatorios(tester, servidor, coletas: coletasDeOutubro());

      await tocar(tester, find.text('Outubro de 2026'));
      expect(find.text('Setembro de 2026'), findsOneWidget);
      expect(find.text('Todo o período'), findsOneWidget);

      await tocar(tester, find.text('Setembro de 2026'));
      expect(find.text('Setembro de 2026'), findsOneWidget);
      expect(nosNumeros('900 kg'), findsOneWidget);
      expect(nosNumeros('1'), findsOneWidget);
      expect(nosNumeros('0'), findsOneWidget);
      expect(find.text('Papel branco'), findsOneWidget);
      // Trocar de período não pede nada ao servidor: os dados já estão aqui.
      expect(servidor.de('GET coletas'), hasLength(1));

      await tocar(tester, find.text('Setembro de 2026'));
      await tocar(tester, find.text('Todo o período'));
      expect(find.text('Por mês'), findsOneWidget);
      expect(nosNumeros('7,1 t'), findsOneWidget);
    });

    testWidgets('mês sem recolhas diz isso e oferece o período todo', (
      tester,
    ) async {
      await abrirRelatorios(
        tester,
        servidor,
        coletas: [
          coletaDoRelatorio(10, finalizadaEm: '2026-08-10T15:00:00.000Z'),
        ],
      );

      expect(find.text('Nenhuma recolha'), findsOneWidget);
      expect(find.text('Não há recolhas em outubro de 2026.'), findsOneWidget);

      await tocar(tester, find.text('Ver todo o período'));
      expect(find.text('Nenhuma recolha'), findsNothing);
      expect(find.text('Todo o período'), findsOneWidget);
      expect(nosNumeros('1'), findsWidgets);
    });

    testWidgets('avisa quando o app não leu todas as coletas da plataforma', (
      tester,
    ) async {
      await abrirRelatorios(
        tester,
        servidor,
        coletas: coletasDeOutubro(),
        meta: {'totalPages': 9},
      );

      expect(find.text('Relatório parcial'), findsOneWidget);
      expect(
        find.textContaining('As suas vendas estão completas'),
        findsOneWidget,
      );
      // Cinco páginas da lista geral e as vendas, à parte.
      expect(
        servidor
            .de('GET coletas')
            .where((c) => c.consulta['gerador_id'] == '5'),
        isNotEmpty,
      );
    });

    testWidgets('erro do servidor: mostra o motivo e tenta de novo', (
      tester,
    ) async {
      servidor.erro('GET coletas', 'Servidor fora do ar.', status: 500);
      await abrirRelatorios(tester, servidor);

      expect(find.text('Não foi possível carregar'), findsOneWidget);
      expect(find.text('Servidor fora do ar.'), findsOneWidget);

      servidor.json('GET coletas', {'data': coletasDeOutubro()});
      await tocar(tester, find.text('Tentar de novo'));

      expect(find.text('Não foi possível carregar'), findsNothing);
      expect(nosNumeros('6,2 t'), findsOneWidget);
    });

    testWidgets('pergunta o formato antes de compartilhar', (tester) async {
      final folha = await abrirRelatorios(
        tester,
        servidor,
        coletas: coletasDeOutubro(),
      );

      await tocar(tester, find.byTooltip('Compartilhar o relatório'));

      expect(find.text('Compartilhar o relatório'), findsOneWidget);
      expect(find.text('PDF'), findsOneWidget);
      expect(find.text('Planilha (CSV)'), findsOneWidget);
      // Nada saiu ainda: a pessoa não escolheu.
      expect(folha.enviados, isEmpty);

      await tocar(tester, find.byTooltip('Fechar'));
      expect(folha.enviados, isEmpty);
    });

    testWidgets('compartilha o histórico do período em planilha', (
      tester,
    ) async {
      final folha = await abrirRelatorios(
        tester,
        servidor,
        coletas: coletasDeOutubro(),
      );

      await tocar(tester, find.byTooltip('Compartilhar o relatório'));
      await tocar(tester, find.text('Planilha (CSV)'));

      final enviado = folha.enviados.single;
      expect(enviado.nome, 'relatorio-rota-verde-2026-10.csv');
      expect(enviado.mime, 'text/csv');
      expect(enviado.texto, contains('Recolhido: 6,2 t em 5 recolhas'));
    });

    testWidgets('compartilha o relatório do período em PDF', (tester) async {
      final folha = await abrirRelatorios(
        tester,
        servidor,
        coletas: coletasDeOutubro(),
      );

      await tocar(tester, find.byTooltip('Compartilhar o relatório'));
      await tocar(tester, find.text('PDF'));

      final enviado = folha.enviados.single;
      expect(enviado.nome, 'relatorio-rota-verde-2026-10.pdf');
      expect(enviado.mime, 'application/pdf');
      expect(String.fromCharCodes(enviado.bytes.take(5)), '%PDF-');
      expect(enviado.texto, contains('Recolhido: 6,2 t em 5 recolhas'));
    });

    testWidgets('sem recolhas no período, não há o que compartilhar', (
      tester,
    ) async {
      final folha = await abrirRelatorios(
        tester,
        servidor,
        coletas: [
          coletaDoRelatorio(10, finalizadaEm: '2026-08-10T15:00:00.000Z'),
        ],
      );

      await tester.tap(find.byTooltip('Compartilhar o relatório'));
      await tester.pumpAndSettle();

      expect(folha.enviados, isEmpty);
    });
  });

  group('o histórico (tela 9.2)', () {
    Future<void> abrirHistorico(WidgetTester tester) async {
      await abrirRelatorios(tester, servidor, coletas: coletasDeOutubro());
      await tocar(tester, find.text('Histórico de recolhas'));
    }

    testWidgets(
      'lista as recolhas do mês, da data mais recente à mais antiga',
      (tester) async {
        await abrirHistorico(tester);

        expect(find.text('Histórico'), findsOneWidget);
        expect(find.text('Todas · 8'), findsOneWidget);
        expect(find.text('Realizadas · 5'), findsOneWidget);
        expect(find.text('Pendentes · 2'), findsOneWidget);
        expect(find.text('Canceladas · 1'), findsOneWidget);
        // A agendada para 29/10 abre a lista; a venda da pessoa diz o papel.
        expect(find.text('29/10'), findsOneWidget);
        expect(find.text('Agendada'), findsOneWidget);
        expect(
          find.text('Plasmar Embalagens · Aprox. 1.200 kg'),
          findsOneWidget,
        );
        expect(find.text('Você vendeu · Aprox. 800 kg'), findsOneWidget);
      },
    );

    testWidgets('filtra por estado e por busca', (tester) async {
      await abrirHistorico(tester);

      await tocar(tester, find.text('Canceladas · 1'));
      expect(find.text('Vidro plano'), findsOneWidget);
      expect(find.text('Filme PEBD'), findsNothing);

      await tocar(tester, find.text('Todas · 8'));
      await tester.enterText(find.byType(TextField), 'vale verde');
      await tester.pumpAndSettle();
      expect(find.text('Papelão OCC'), findsOneWidget);
      expect(find.text('Filme PEBD'), findsNothing);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Nada encontrado'), findsOneWidget);

      await tocar(tester, find.text('Limpar filtros'));
      expect(find.text('Nada encontrado'), findsNothing);
      expect(find.text('Filme PEBD'), findsOneWidget);
    });
  });

  group('a recolha (tela 9.3)', () {
    Future<void> abrirRecolha(WidgetTester tester, String titulo) async {
      await abrirRelatorios(tester, servidor, coletas: coletasDeOutubro());
      await tocar(tester, find.text('Histórico de recolhas'));
      await tocar(tester, find.text(titulo).first);
    }

    testWidgets('venda concluída: a carga, as partes e o líquido recebido', (
      tester,
    ) async {
      servidor
        ..json('GET coletas/4', {
          ...coletasDeOutubro()[3],
          'comprador': {'nomeCompleto': 'Coop. Recicla Norte'},
          'disponibilidades': [],
        })
        ..json('GET compras/4/transacao', transacaoDeVenda());
      await abrirRecolha(tester, 'Filme PEBD');

      expect(find.text('Anúncio nº 4 · você vendeu'), findsOneWidget);
      expect(find.text('Recolhida em 24/10'), findsOneWidget);
      expect(find.text('800 kg (informado)'), findsOneWidget);
      expect(find.text('Coop. Recicla Norte'), findsOneWidget);
      expect(find.text('Líquido recebido'), findsOneWidget);
      expect(find.text('R\$ 1.128,96'), findsOneWidget);
      expect(find.text('Taxa da plataforma'), findsOneWidget);
      expect(find.text('R\$ 23,04'), findsOneWidget);
      // O app só mostra o que o servidor gravou.
      expect(servidor.de('GET compras/4/transacao'), hasLength(1));

      await rolar(tester, find.text('Documentos'));
      expect(find.text('Documentos'), findsOneWidget);
      expect(find.text('SIMULADO'), findsOneWidget);
      expect(find.text('Conversa do anúncio'), findsOneWidget);
    });

    testWidgets('sem o fechamento, a ficha continua e deixa tentar de novo', (
      tester,
    ) async {
      servidor
        ..json('GET coletas/4', {
          ...coletasDeOutubro()[3],
          'comprador': null,
          'disponibilidades': [],
        })
        ..erro(
          'GET compras/4/transacao',
          'Transação não encontrada.',
          status: 404,
        );
      await abrirRecolha(tester, 'Filme PEBD');

      expect(find.text('Valores indisponíveis'), findsOneWidget);
      expect(find.text('Líquido recebido'), findsNothing);
      // A carga aparece mesmo assim.
      expect(find.text('800 kg (informado)'), findsOneWidget);

      servidor.json('GET compras/4/transacao', transacaoDeVenda());
      await tocar(tester, find.text('Tentar de novo'));

      expect(find.text('Valores indisponíveis'), findsNothing);
      expect(find.text('R\$ 1.128,96'), findsOneWidget);
    });

    testWidgets('recolha cancelada: o motivo, e nada de valores nem conversa', (
      tester,
    ) async {
      servidor.json('GET coletas/7', {
        ...coletasDeOutubro()[6],
        'comprador': null,
        'disponibilidades': [],
      });
      await abrirRecolha(tester, 'Vidro plano');

      expect(find.text('Cancelada em 16/10'), findsOneWidget);
      expect(find.text('O vendedor desistiu da venda.'), findsOneWidget);
      expect(find.text('Anúncio nº 7 · você comprou'), findsOneWidget);
      expect(find.text('Valores'), findsNothing);
      expect(find.text('Documentos'), findsNothing);
      expect(find.text('Conversa do anúncio'), findsNothing);
      expect(servidor.de('GET compras/7/transacao'), isEmpty);
    });

    testWidgets('recolha em aberto: diz quando está marcada', (tester) async {
      servidor.json('GET coletas/5', {
        ...coletasDeOutubro()[4],
        'comprador': null,
        'disponibilidades': [],
      });
      await abrirRecolha(tester, 'Aparas de PEAD');

      expect(find.text('Agendada para qui 29/10 · 09:00'), findsOneWidget);
      expect(find.text('Valores'), findsNothing);
      expect(find.text('Como sai'), findsOneWidget);
      expect(find.text('Transportadora'), findsOneWidget);
    });
  });

  group('o impacto (tela 9.4)', () {
    testWidgets('é previsto: mostra o material recolhido e não inventa CO₂', (
      tester,
    ) async {
      await abrirRelatorios(tester, servidor, coletas: coletasDeOutubro());
      await rolar(tester, find.text('Impacto ambiental'));
      await tocar(tester, find.text('Impacto ambiental'));

      expect(find.text('Impacto'), findsOneWidget);
      expect(find.text('Previsto, ainda não calculado'), findsOneWidget);
      expect(find.text('MATERIAL RECOLHIDO'), findsOneWidget);
      expect(find.text('6,2 t'), findsOneWidget);
      expect(find.text('Em 5 recolhas realizadas'), findsOneWidget);
      // O que não existe aparece como o que é: sem número de exemplo.
      expect(find.text('Ainda não calculado'), findsOneWidget);
      expect(find.text('Ainda não existe'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(2));
    });
  });

  testWidgets('Mais abre os Relatórios da pessoa que entrou', (tester) async {
    servidor.json('GET coletas', {
      'data': [
        coletaDoRelatorio(
          1,
          geradorId: 1,
          finalizadaEm: '2026-10-03T15:00:00.000Z',
          compradorId: 9,
        ),
      ],
    });
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(
      roles: [UserRole.gerador],
      handler: servidor.atender,
    );
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Relatórios'));
    await tester.pumpAndSettle();

    expect(find.text('Relatórios'), findsOneWidget);
    expect(find.text('PERÍODO'), findsOneWidget);
  });
}
