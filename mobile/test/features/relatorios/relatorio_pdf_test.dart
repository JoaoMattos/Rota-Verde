import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/relatorios/data/periodo.dart';
import 'package:rota_verde/features/relatorios/data/recolha.dart';
import 'package:rota_verde/features/relatorios/data/relatorio_pdf.dart';
import 'package:rota_verde/features/relatorios/data/resumo.dart';

import '../../support/relatorios_de_mentira.dart';

List<Recolha> recolhasDe(List<Map<String, dynamic>> lista) => [
  for (final j in lista)
    if (Recolha.de(Oferta.fromJson(j), 5) case final r?) r,
];

void main() {
  const outubro = PeriodoDoRelatorio.mes(2026, 10);
  final agora = DateTime(2026, 10, 30, 9, 30);

  ResumoDoPeriodo resumoDeOutubro() =>
      ResumoDoPeriodo.calcular(recolhasDe(coletasDeOutubro()), outubro);

  /// O texto desenhado no arquivo, sem compressão, na ordem em que aparece.
  ///
  /// O PDF guarda cada palavra à parte, como `[(palavra)]TJ`, em bytes
  /// latin1 (por isso `latin1.decode` não perde acento); aqui as palavras
  /// voltam a ser frases, separadas por espaço.
  Future<String> texto(ResumoDoPeriodo r) async {
    final bytes = await RelatorioEmPdf(
      r,
      geradoEm: agora,
      comprimir: false,
    ).gerar();
    final arquivo = latin1.decode(bytes);
    return [
      for (final m in RegExp(r'\[\((.*?)\)\]TJ').allMatches(arquivo)) m[1],
    ].join(' ');
  }

  group('RelatorioEmPdf', () {
    test('gera um PDF de verdade, com o nome do período', () async {
      final relatorio = RelatorioEmPdf(resumoDeOutubro(), geradoEm: agora);
      final bytes = await relatorio.gerar();

      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
      expect(latin1.decode(bytes.sublist(bytes.length - 6)), contains('%%EOF'));
      expect(relatorio.nomeDoArquivo, 'relatorio-rota-verde-2026-10.pdf');
    });

    test('traz o período, o resumo e as recolhas do histórico', () async {
      final t = await texto(resumoDeOutubro());

      expect(t, contains('Rota Verde'));
      expect(t, contains('Outubro de 2026'));
      // Os quilos recolhidos: 6,2 t em 5 recolhas (uma sem peso).
      expect(t, contains('6,2 t'));
      expect(t, contains('Papel'));
      expect(t, contains('Aparas de PEAD'));
      expect(t, contains('Vale Verde'));
      // O rodapé diz quando foi gerado.
      expect(t, contains('30/10/2026'));
    });

    test('a recolha sem peso seguro é contada fora da soma, e dita', () async {
      final t = await texto(resumoDeOutubro());
      expect(t, contains('sem peso'));
      expect(t, contains('fora da soma'));
    });

    test(
      'não fala de impacto ambiental, que saiu dos requisitos, e diz o que o '
      'total é',
      () async {
        final t = await texto(resumoDeOutubro());
        expect(t, isNot(contains('Impacto')));
        expect(t, isNot(contains('CO2')));
        // Nem a expressão do desenho antigo.
        expect(t, isNot(contains('desviado')));
        expect(t, isNot(contains('aterro')));
        expect(t, contains('destino final'));
      },
    );

    test('período sem recolhas gera o arquivo e diz que está vazio', () async {
      final vazio = ResumoDoPeriodo.calcular(
        recolhasDe(coletasDeOutubro()),
        const PeriodoDoRelatorio.mes(2020, 1),
      );
      final t = await texto(vazio);
      expect(t, contains('Nenhuma recolha neste'));
      expect(t, contains('Janeiro de 2020'));
    });

    test('um histórico grande passa para a página seguinte', () async {
      final muitas = recolhasDe([
        for (var i = 1; i <= 160; i++)
          coletaDoRelatorio(
            i,
            titulo: 'Papelão OCC $i',
            quantidade: 'Aprox. 100 kg',
            finalizadaEm:
                '2026-10-${(i % 27 + 1).toString().padLeft(2, '0')}T15:00:00.000Z',
            compradorId: 9,
          ),
      ]);
      final t = await texto(ResumoDoPeriodo.calcular(muitas, outubro));
      // O rodapé de cada página diz "Página N de TOTAL".
      final total = int.parse(
        RegExp(r'Página \d+ de (\d+)').firstMatch(t)![1]!,
      );
      expect(total, greaterThan(2));
      expect(t, contains('Papel'));
    });

    test('o título com emoji ou outro alfabeto não quebra o arquivo', () async {
      final r = ResumoDoPeriodo.calcular(
        recolhasDe([
          coletaDoRelatorio(
            1,
            titulo: 'Sucata ♻️ 金属',
            quantidade: 'Aprox. 100 kg',
            finalizadaEm: '2026-10-03T15:00:00.000Z',
            compradorId: 9,
          ),
        ]),
        outubro,
      );
      final bytes = await RelatorioEmPdf(r, geradoEm: agora).gerar();
      expect(bytes, isNotEmpty);
    });
  });

  group('textoParaPdf', () {
    test('mantém o português e os sinais comuns', () {
      expect(
        textoParaPdf('Papelão · Açúcar — “ok”'),
        'Papelão · Açúcar — “ok”',
      );
    });

    test('troca o que a Helvetica não desenha por interrogação', () {
      expect(textoParaPdf('PET ♻ 金'), 'PET ? ?');
    });

    test('uma célula é uma linha só', () {
      expect(textoParaPdf('a\r\nb\tc'), 'a b c');
    });
  });
}
