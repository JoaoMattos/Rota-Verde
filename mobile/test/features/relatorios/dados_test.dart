import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/compra/data/transacao.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/relatorios/data/exportacao.dart';
import 'package:rota_verde/features/relatorios/data/periodo.dart';
import 'package:rota_verde/features/relatorios/data/recolha.dart';
import 'package:rota_verde/features/relatorios/data/resumo.dart';
import 'package:rota_verde/features/relatorios/data/valores.dart';

import '../../support/relatorios_de_mentira.dart';

Recolha recolhaDe(Map<String, dynamic> json, {int usuario = 5}) =>
    Recolha.de(Oferta.fromJson(json), usuario)!;

List<Recolha> doJson(List<Map<String, dynamic>> lista) => [
  for (final j in lista)
    if (Recolha.de(Oferta.fromJson(j), 5) case final r?) r,
];

void main() {
  group('a recolha', () {
    test('o papel vem de quem a pessoa é na coleta', () {
      expect(
        recolhaDe(coletaDoRelatorio(1, geradorId: 5)).papel,
        PapelNaRecolha.vendeu,
      );
      expect(
        recolhaDe(coletaDoRelatorio(1, geradorId: 2, compradorId: 5)).papel,
        PapelNaRecolha.comprou,
      );
      expect(
        recolhaDe(
          coletaDoRelatorio(1, geradorId: 2, transportadoraId: 5),
        ).papel,
        PapelNaRecolha.transportou,
      );
    });

    test('coleta de outra pessoa não vira recolha', () {
      final o = Oferta.fromJson(coletaDoRelatorio(1, geradorId: 2));
      expect(Recolha.de(o, 5), isNull);
    });

    test('pendente é tudo o que não foi recolhido nem cancelado', () {
      GrupoDeRecolha grupo(String status) =>
          recolhaDe(coletaDoRelatorio(1, status: status)).grupo;
      expect(grupo('finalizada'), GrupoDeRecolha.realizada);
      expect(grupo('cancelada'), GrupoDeRecolha.cancelada);
      for (final s in ['disponivel', 'negociando', 'agendada', 'em_transito']) {
        expect(grupo(s), GrupoDeRecolha.pendente, reason: s);
      }
    });

    test('o dia que conta depende do estado da recolha', () {
      final recolhida = recolhaDe(
        coletaDoRelatorio(1, finalizadaEm: '2026-10-12T15:00:00.000Z'),
      );
      expect(diaEMes(recolhida.referencia), '12/10');

      final cancelada = recolhaDe(
        coletaDoRelatorio(
          1,
          status: 'cancelada',
          canceladaEm: '2026-10-16T15:00:00.000Z',
        ),
      );
      expect(diaEMes(cancelada.referencia), '16/10');

      // O dia marcado é relógio de parede escrito em UTC: 29/10 às 09:00 é
      // 29/10 às 09:00 em qualquer fuso.
      final agendada = recolhaDe(
        coletaDoRelatorio(
          1,
          status: 'agendada',
          agendadaPara: '2026-10-29T09:00:00.000Z',
        ),
      );
      expect(agendada.referencia, DateTime(2026, 10, 29, 9));

      final noMapa = recolhaDe(
        coletaDoRelatorio(
          1,
          status: 'disponivel',
          criadoEm: '2026-10-20T15:00:00.000Z',
        ),
      );
      expect(diaEMes(noMapa.referencia), '20/10');
    });

    test('o estado é dito em palavras e a recolhida não é "finalizada"', () {
      expect(recolhaDe(coletaDoRelatorio(1)).estado, 'Recolhida');
      expect(
        recolhaDe(coletaDoRelatorio(1, status: 'em_transito')).estado,
        'Em trânsito',
      );
      expect(
        recolhaDe(
          coletaDoRelatorio(
            1,
            status: 'agendada',
            agendadaPara: '2026-10-29T09:00:00.000Z',
          ),
        ).situacao,
        'Agendada para qui 29/10 · 09:00',
      );
    });

    test('a contraparte é o vendedor, menos para quem vendeu', () {
      expect(
        recolhaDe(
          coletaDoRelatorio(
            1,
            geradorId: 2,
            geradorNome: 'Vale Verde Papéis',
            compradorId: 5,
          ),
        ).contraparte,
        'Vale Verde Papéis',
      );
      expect(recolhaDe(coletaDoRelatorio(1)).contraparte, isNull);
    });
  });

  group('o peso', () {
    test('o peso medido no recebimento vale mais que o informado', () {
      final r = recolhaDe(
        coletaDoRelatorio(
          1,
          quantidade: 'Aprox. 1.000 kg',
          pesoEstimadoKg: 1000,
          pesoRealKg: 1184.5,
        ),
      );
      expect(r.pesoKg, 1184.5);
      expect(r.pesoMedido, isTrue);
    });

    test('sem peso medido, vale o peso por material ou o texto seguro', () {
      expect(
        recolhaDe(
          coletaDoRelatorio(1, quantidade: null, pesoEstimadoKg: 450),
        ).pesoKg,
        450,
      );
      final texto = recolhaDe(
        coletaDoRelatorio(1, quantidade: 'Aprox. 1.200 kg'),
      );
      expect(texto.pesoKg, 1200);
      expect(texto.pesoMedido, isFalse);
    });

    test('peso incerto não entra: faixa, volumes e texto sem unidade', () {
      for (final q in [
        'de 50 a 100 kg',
        '5 sacos de 10 kg',
        'algumas sacolas',
        '50',
      ]) {
        expect(
          recolhaDe(coletaDoRelatorio(1, quantidade: q)).pesoKg,
          isNull,
          reason: q,
        );
      }
    });

    test('o peso do lote vai inteiro para o lote, sem repartir', () {
      final json = coletaDoRelatorio(1, quantidade: 'Aprox. 900 kg');
      final materiais = [
        ...(json['materiais'] as List),
        {
          'categoria': 'papel',
          'descricao': 'Papel branco',
          'fotos': <String>[],
        },
      ];
      final r = recolhaDe({...json, 'materiais': materiais});
      expect(r.pesoPorMaterial, hasLength(1));
      expect(r.pesoPorMaterial.single.kg, 900);
      expect(r.pesoPorMaterial.single.nome, 'Aparas de PEAD + Papel branco');
    });

    test(
      'o peso medido da carga toda (gravado no 1º material) vale pelo lote',
      () {
        final json = coletaDoRelatorio(
          1,
          pesoEstimadoKg: 300,
          pesoRealKg: 2000,
        );
        final materiais = [
          ...(json['materiais'] as List),
          {
            'categoria': 'papel',
            'descricao': 'Papel branco',
            'quantidadeEstimadaKg': 500,
            'fotos': <String>[],
          },
        ];
        final r = recolhaDe({...json, 'materiais': materiais});
        expect(r.pesoMedido, isTrue);
        // Não soma os 500 kg estimados do segundo material por cima dos 2.000
        // medidos da carga toda.
        expect(r.pesoKg, 2000);
        expect(r.pesoPorMaterial, hasLength(1));
        expect(r.pesoPorMaterial.single.nome, 'Aparas de PEAD + Papel branco');
        expect(r.pesoPorMaterial.single.kg, 2000);
      },
    );

    test('com o peso de cada material, o gráfico separa os materiais', () {
      final json = coletaDoRelatorio(1, pesoEstimadoKg: 300);
      final materiais = [
        ...(json['materiais'] as List),
        {
          'categoria': 'papel',
          'descricao': 'Papel branco',
          'quantidadeEstimadaKg': '120.50',
          'fotos': <String>[],
        },
      ];
      final r = recolhaDe({...json, 'materiais': materiais});
      expect(r.pesoKg, 420.5);
      expect(r.pesoPorMaterial.map((p) => (p.nome, p.kg)), [
        ('Aparas de PEAD', 300.0),
        ('Papel branco', 120.5),
      ]);
    });
  });

  group('a busca', () {
    test('acha por material, vendedor, número e quantidade, sem acento', () {
      final r = recolhaDe(
        coletaDoRelatorio(
          187,
          titulo: 'Papelão OCC',
          geradorId: 2,
          geradorNome: 'Vale Verde Papéis',
          compradorId: 5,
        ),
      );
      for (final t in [
        'papelao',
        'PAPELÃO',
        'vale verde',
        'papeis',
        '187',
        '#187',
      ]) {
        expect(r.combinaCom(t), isTrue, reason: t);
      }
      expect(r.combinaCom('vidro'), isFalse);
      expect(r.combinaCom('   '), isTrue);
    });
  });

  group('o período', () {
    test('o mês contém só os dias dele; "tudo" contém tudo', () {
      const outubro = PeriodoDoRelatorio.mes(2026, 10);
      expect(outubro.contem(DateTime(2026, 10, 1)), isTrue);
      expect(outubro.contem(DateTime(2026, 10, 31, 23)), isTrue);
      expect(outubro.contem(DateTime(2026, 11, 1)), isFalse);
      expect(outubro.contem(DateTime(2025, 10, 5)), isFalse);
      expect(outubro.contem(null), isFalse);
      expect(const PeriodoDoRelatorio.tudo().contem(null), isTrue);
    });

    test('os nomes', () {
      expect(const PeriodoDoRelatorio.mes(2026, 10).rotulo, 'Outubro de 2026');
      expect(const PeriodoDoRelatorio.mes(2026, 3).chave, '2026-03');
      expect(const PeriodoDoRelatorio.tudo().rotulo, 'Todo o período');
      expect(const PeriodoDoRelatorio.tudo().chave, 'tudo');
      expect(
        const PeriodoDoRelatorio.mes(2026, 10),
        PeriodoDoRelatorio.de(DateTime(2026, 10, 9)),
      );
    });
  });

  group('o resumo', () {
    final recolhas = doJson(coletasDeOutubro());
    final resumo = ResumoDoPeriodo.calcular(
      recolhas,
      const PeriodoDoRelatorio.mes(2026, 10),
    );

    test('só as recolhas da pessoa, só as do mês', () {
      // 1 a 8 são de outubro; a 10 é de setembro; a 11 é de outra pessoa.
      expect(recolhas.map((r) => r.id), [1, 2, 3, 4, 5, 6, 7, 8, 10]);
      expect(resumo.recolhas.map((r) => r.id), [1, 2, 3, 4, 5, 6, 7, 8]);
    });

    test('conta realizadas, pendentes e canceladas', () {
      expect(resumo.realizadas, 5);
      expect(resumo.pendentes, 2);
      expect(resumo.canceladas, 1);
    });

    test('soma só o peso seguro e diz quantas ficaram de fora', () {
      // 1.800 + 1.200 (medido) + 2.400 + 800; a "algumas sacolas" fica de fora.
      expect(resumo.recolhidoKg, 6200);
      expect(resumo.semPeso, 1);
      expect(resumo.temPeso, isTrue);
    });

    test(
      'as semanas: S1 até o dia 7, S2 até o 14, S3 até o 21, S4 do 22 em diante',
      () {
        expect(ResumoDoPeriodo.semanaDoMes(DateTime(2026, 10, 1)), 0);
        expect(ResumoDoPeriodo.semanaDoMes(DateTime(2026, 10, 7)), 0);
        expect(ResumoDoPeriodo.semanaDoMes(DateTime(2026, 10, 8)), 1);
        expect(ResumoDoPeriodo.semanaDoMes(DateTime(2026, 10, 14)), 1);
        expect(ResumoDoPeriodo.semanaDoMes(DateTime(2026, 10, 15)), 2);
        expect(ResumoDoPeriodo.semanaDoMes(DateTime(2026, 10, 21)), 2);
        expect(ResumoDoPeriodo.semanaDoMes(DateTime(2026, 10, 22)), 3);
        expect(ResumoDoPeriodo.semanaDoMes(DateTime(2026, 10, 31)), 3);
        expect(resumo.barras.map((b) => (b.rotulo, b.kg)), [
          ('S1', 1800.0),
          ('S2', 1200.0),
          ('S3', 2400.0),
          ('S4', 800.0),
        ]);
      },
    );

    test(
      'por material: junta o mesmo material e ordena do maior para o menor',
      () {
        expect(resumo.materiais.map((m) => (m.nome, m.kg)), [
          ('Papelão OCC', 4200.0),
          ('Aparas de PEAD', 1200.0),
          ('Filme PEBD', 800.0),
        ]);
      },
    );

    test('depois de cinco materiais, o resto vira "Outros materiais"', () {
      final muitas = doJson([
        for (var i = 0; i < 7; i++)
          coletaDoRelatorio(
            i + 1,
            titulo: 'Material $i',
            quantidade: 'Aprox. ${(7 - i) * 100} kg',
            finalizadaEm: '2026-10-05T15:00:00.000Z',
          ),
      ]);
      final r = ResumoDoPeriodo.calcular(
        muitas,
        const PeriodoDoRelatorio.mes(2026, 10),
      );
      expect(r.materiais, hasLength(6));
      expect(r.materiais.last.nome, 'Outros materiais');
      // Os dois menores: 200 + 100.
      expect(r.materiais.last.kg, 300);
    });

    test('todo o período agrupa por mês', () {
      final r = ResumoDoPeriodo.calcular(
        recolhas,
        const PeriodoDoRelatorio.tudo(),
      );
      expect(r.recolhas, hasLength(9));
      expect(r.barras.map((b) => (b.rotulo, b.kg)), [
        ('set/26', 900.0),
        ('out/26', 6200.0),
      ]);
    });

    test('um mês sem recolhas é vazio, não um erro', () {
      final r = ResumoDoPeriodo.calcular(
        recolhas,
        const PeriodoDoRelatorio.mes(2026, 1),
      );
      expect(r.vazio, isTrue);
      expect(r.recolhidoKg, 0);
      expect(r.temPeso, isFalse);
    });

    test('o peso é escrito em quilos ou toneladas', () {
      expect(pesoBr(850), '850 kg');
      expect(pesoBr(12.5), '12,5 kg');
      expect(pesoBr(4300), '4,3 t');
      expect(pesoBr(1560, casas: 2), '1,56 t');
      expect(pesoBr(0), '0 kg');
    });
  });

  group('o que sai do aplicativo', () {
    final resumo = ResumoDoPeriodo.calcular(
      doJson(coletasDeOutubro()),
      const PeriodoDoRelatorio.mes(2026, 10),
    );
    final exportacao = ExportacaoDoRelatorio(resumo);

    String csv() => utf8.decode(exportacao.csv.sublist(3));

    test('o nome do arquivo diz o período', () {
      expect(exportacao.nomeDoArquivo, 'relatorio-rota-verde-2026-10.csv');
    });

    test('começa com a marca de UTF-8 e usa ; e vírgula decimal', () {
      expect(exportacao.csv.take(3), [0xEF, 0xBB, 0xBF]);
      final linhas = csv().trim().split('\r\n');
      expect(
        linhas.first,
        'Anúncio;Papel;Material;Vendedor;Estado;Data;Quantidade informada;'
        'Peso (kg);Origem do peso',
      );
      // Uma linha por recolha do mês, a de data mais recente primeiro (a
      // agendada para 29/10 vem antes da recolhida em 24/10).
      expect(linhas, hasLength(9));
      expect(
        linhas[1],
        '#5;Compra;Aparas de PEAD;Plasmar Embalagens;Pendente;29/10/2026;'
        'Aprox. 1.200 kg;1200;informado no anúncio',
      );
      expect(
        linhas[2],
        startsWith('#4;Venda;Filme PEBD;Ana Souza;Realizada;24/10/2026'),
      );
      expect(
        linhas.firstWhere((l) => l.startsWith('#2;')),
        '#2;Venda;Aparas de PEAD;Ana Souza;Realizada;12/10/2026;'
        'Aprox. 1.000 kg;1200;medido no recebimento',
      );
      expect(
        linhas.firstWhere((l) => l.startsWith('#8;')),
        endsWith(';;sem peso'),
      );
    });

    test('nome de material não vira fórmula nem quebra a linha', () {
      final r = ResumoDoPeriodo.calcular(
        doJson([
          coletaDoRelatorio(
            1,
            titulo: '=HYPERLINK("http://x")',
            finalizadaEm: '2026-10-05T15:00:00.000Z',
          ),
          coletaDoRelatorio(
            2,
            titulo: 'Papel; "misto"\nbranco',
            finalizadaEm: '2026-10-06T15:00:00.000Z',
          ),
        ]),
        const PeriodoDoRelatorio.mes(2026, 10),
      );
      final texto = utf8.decode(ExportacaoDoRelatorio(r).csv.sublist(3));
      expect(texto, contains('"\'=HYPERLINK(""http://x"")"'));
      expect(texto, contains('"Papel; ""misto"" branco"'));
      expect(texto.trim().split('\r\n'), hasLength(3));
    });

    test('o resumo em texto diz o que ficou de fora', () {
      expect(
        exportacao.texto,
        'Relatório Rota Verde · Outubro de 2026\n'
        'Recolhido: 6,2 t em 5 recolhas (1 sem peso informado).\n'
        'Pendentes: 2. Canceladas: 1.',
      );
    });
  });

  group('os valores', () {
    final t = TransacaoDaCompra.fromJson({
      'valorCompra': 115200,
      'comissaoComprador': 1152,
      'comissaoVendedor': 2304,
      'valorFrete': 18000,
      'freteCobrado': 18000,
      'comissaoTransporte': 900,
      'liquidoVendedor': 112896,
      'liquidoTransportadora': 17100,
      'totalComprador': 134352,
    });

    test('o comprador vê o que pagou', () {
      expect(
        linhasDeValores(
          PapelNaRecolha.comprou,
          t,
        ).map((l) => (l.rotulo, l.valor)),
        [
          ('Material', 'R\$ 1.152,00'),
          ('Frete', 'R\$ 180,00'),
          ('Taxa da plataforma', 'R\$ 11,52'),
          ('Total pago', 'R\$ 1.343,52'),
        ],
      );
      expect(linhasDeValores(PapelNaRecolha.comprou, t).last.forte, isTrue);
    });

    test('o vendedor vê o líquido, e a retirada não tem frete', () {
      expect(
        linhasDeValores(
          PapelNaRecolha.vendeu,
          t,
        ).map((l) => (l.rotulo, l.valor)),
        [
          ('Material', 'R\$ 1.152,00'),
          ('Taxa da plataforma', 'R\$ 23,04'),
          ('Líquido recebido', 'R\$ 1.128,96'),
        ],
      );
      const retirada = TransacaoDaCompra(
        valorCompraCentavos: 100,
        comissaoCompradorCentavos: 1,
        freteCobradoCentavos: 0,
        totalCompradorCentavos: 101,
        liquidoVendedorCentavos: 99,
        liquidoTransportadoraCentavos: 0,
      );
      expect(
        linhasDeValores(PapelNaRecolha.comprou, retirada)[1].valor,
        'Sem frete',
      );
    });

    test('a transportadora vê o frete e o líquido dela', () {
      expect(
        linhasDeValores(
          PapelNaRecolha.transportou,
          t,
        ).map((l) => (l.rotulo, l.valor)),
        [
          ('Frete', 'R\$ 180,00'),
          ('Taxa da plataforma', 'R\$ 9,00'),
          ('Líquido recebido', 'R\$ 171,00'),
        ],
      );
    });
  });
}
