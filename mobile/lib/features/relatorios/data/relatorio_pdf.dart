import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'exportacao.dart';
import 'periodo.dart';
import 'resumo.dart';

/// O relatório do período em PDF (tela 9.5): o resumo, os quilos por semana ou
/// por mês e por material, e o histórico recolha a recolha.
///
/// Diz só o que a plataforma sabe: o total é **material recolhido** (a
/// plataforma não confere o destino final) e as recolhas sem peso seguro ficam
/// fora da soma e são contadas. Impacto ambiental não aparece: o cálculo saiu
/// dos requisitos (30/11/2026), e o relatório não traz número de CO2 nenhum.
///
/// Usa a fonte Helvetica que todo leitor de PDF já tem, para o arquivo não
/// depender de uma fonte embutida. Ela cobre o português (o Latin-1), mas não
/// emoji nem outros alfabetos: o texto que a pessoa digitou passa por
/// [textoParaPdf] antes de entrar no arquivo.
class RelatorioEmPdf {
  const RelatorioEmPdf(
    this.resumo, {
    required this.geradoEm,
    this.comprimir = true,
  });

  final ResumoDoPeriodo resumo;

  /// Quando o arquivo foi gerado, impresso no rodapé.
  final DateTime geradoEm;

  /// Desligado só nos testes, para o texto do arquivo poder ser lido.
  final bool comprimir;

  String get nomeDoArquivo =>
      'relatorio-rota-verde-${resumo.periodo.chave}.pdf';

  static const _tinta = PdfColor.fromInt(0xFF1C1C1E);
  static const _tintaSuave = PdfColor.fromInt(0xFF636366);
  static const _verde = PdfColor.fromInt(0xFF1F7A4D);
  static const _linha = PdfColor.fromInt(0xFFD1D1D6);
  static const _fundoDoCabecalho = PdfColor.fromInt(0xFFF2F2F7);

  Future<Uint8List> gerar() async {
    final r = resumo;
    final base = pw.Font.helvetica();
    final negrito = pw.Font.helveticaBold();
    final doc = pw.Document(
      compress: comprimir,
      title: 'Relatório Rota Verde · ${r.periodo.rotulo}',
      author: 'Rota Verde',
      theme: pw.ThemeData.withFont(base: base, bold: negrito),
    );

    pw.TextStyle estilo(double tamanho, {bool forte = false, PdfColor? cor}) =>
        pw.TextStyle(
          fontSize: tamanho,
          fontWeight: forte ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: cor ?? _tinta,
        );

    pw.Widget titulo(String texto) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(
        textoParaPdf(texto),
        style: estilo(13, forte: true, cor: _verde),
      ),
    );

    pw.Widget numero(String rotulo, String valor) => pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: _fundoDoCabecalho,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(textoParaPdf(valor), style: estilo(17, forte: true)),
            pw.SizedBox(height: 2),
            pw.Text(textoParaPdf(rotulo), style: estilo(8.5, cor: _tintaSuave)),
          ],
        ),
      ),
    );

    pw.Widget tabela({
      required List<String> cabecalho,
      required List<List<String>> linhas,
      Map<int, pw.TableColumnWidth>? larguras,
      Set<int> aDireita = const {},
    }) => pw.TableHelper.fromTextArray(
      headers: [for (final c in cabecalho) textoParaPdf(c)],
      data: [
        for (final l in linhas) [for (final c in l) textoParaPdf(c)],
      ],
      headerStyle: estilo(8.5, forte: true),
      cellStyle: estilo(8.5),
      headerDecoration: const pw.BoxDecoration(color: _fundoDoCabecalho),
      border: const pw.TableBorder(
        bottom: pw.BorderSide(color: _linha, width: 0.5),
        horizontalInside: pw.BorderSide(color: _linha, width: 0.5),
      ),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      columnWidths: larguras,
      cellAlignments: {
        for (var i = 0; i < cabecalho.length; i++)
          i: aDireita.contains(i)
              ? pw.Alignment.centerRight
              : pw.Alignment.centerLeft,
      },
      headerAlignments: {
        for (var i = 0; i < cabecalho.length; i++)
          i: aDireita.contains(i)
              ? pw.Alignment.centerRight
              : pw.Alignment.centerLeft,
      },
    );

    final recolhas = [...r.recolhas]..sort(comparaPorData);
    final rotuloDasBarras = r.periodo.ehTudo ? 'Mês' : 'Semana';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 40, 36, 44),
        footer: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                textoParaPdf(
                  'Gerado em ${diaCompleto(geradoEm)} pelo aplicativo Rota Verde',
                ),
                style: estilo(7.5, cor: _tintaSuave),
              ),
              pw.Text(
                'Página ${ctx.pageNumber} de ${ctx.pagesCount}',
                style: estilo(7.5, cor: _tintaSuave),
              ),
            ],
          ),
        ),
        build: (ctx) => [
          pw.Text('Rota Verde', style: estilo(10, forte: true, cor: _verde)),
          pw.SizedBox(height: 2),
          pw.Text('Relatório de recolhas', style: estilo(22, forte: true)),
          pw.SizedBox(height: 2),
          pw.Text(
            textoParaPdf(r.periodo.rotulo),
            style: estilo(12, cor: _tintaSuave),
          ),
          titulo('Resumo do período'),
          pw.Row(
            children: [
              numero(
                'material recolhido',
                r.temPeso ? pesoBr(r.recolhidoKg) : 'sem peso',
              ),
              pw.SizedBox(width: 8),
              numero('recolhas realizadas', '${r.realizadas}'),
              pw.SizedBox(width: 8),
              numero('pendentes', '${r.pendentes}'),
              pw.SizedBox(width: 8),
              numero('canceladas', '${r.canceladas}'),
            ],
          ),
          if (r.semPeso > 0)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text(
                textoParaPdf(
                  '${r.semPeso} ${r.semPeso == 1 ? 'recolha realizada ficou' : 'recolhas realizadas ficaram'} '
                  'fora da soma de quilos por não ter peso seguro informado.',
                ),
                style: estilo(8.5, cor: _tintaSuave),
              ),
            ),
          if (r.temPeso && r.barras.isNotEmpty) ...[
            titulo(
              r.periodo.ehTudo
                  ? 'Quilos recolhidos por mês'
                  : 'Quilos recolhidos por semana',
            ),
            tabela(
              cabecalho: [rotuloDasBarras, 'Recolhido'],
              linhas: [
                for (final b in r.barras) [b.rotulo, pesoBr(b.kg, casas: 2)],
              ],
              aDireita: const {1},
            ),
          ],
          if (r.temPeso && r.materiais.isNotEmpty) ...[
            titulo('Por material'),
            tabela(
              cabecalho: const ['Material', 'Recolhido'],
              linhas: [
                for (final m in r.materiais) [m.nome, pesoBr(m.kg, casas: 2)],
              ],
              aDireita: const {1},
            ),
          ],
          // A seção "Impacto ambiental" saiu com a tela 9.4: o cálculo saiu
          // dos requisitos. Fica o aviso que continua verdadeiro sobre o total.
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 10),
            child: pw.Text(
              'O total acima é de material recolhido: a plataforma não confere '
              'o destino final.',
              style: estilo(9, cor: _tintaSuave),
            ),
          ),
          titulo('Histórico'),
          if (recolhas.isEmpty)
            pw.Text(
              'Nenhuma recolha neste período.',
              style: estilo(9, cor: _tintaSuave),
            )
          else
            tabela(
              cabecalho: const [
                'Anúncio',
                'Papel',
                'Material',
                'Vendedor',
                'Estado',
                'Data',
                'Peso',
              ],
              linhas: [
                for (final x in recolhas)
                  [
                    '#${x.id}',
                    x.papel.rotulo,
                    x.titulo,
                    x.oferta.geradorNome,
                    x.grupo.rotulo,
                    diaCompleto(x.referencia),
                    x.pesoKg == null
                        ? 'sem peso'
                        : '${pesoBr(x.pesoKg!, casas: 2)}'
                              '${x.pesoMedido ? '' : '*'}',
                  ],
              ],
              larguras: {
                0: const pw.FixedColumnWidth(40),
                1: const pw.FixedColumnWidth(44),
                2: const pw.FlexColumnWidth(3),
                3: const pw.FlexColumnWidth(2.4),
                4: const pw.FixedColumnWidth(58),
                5: const pw.FixedColumnWidth(58),
                6: const pw.FixedColumnWidth(58),
              },
              aDireita: const {6},
            ),
          if (recolhas.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text(
                '* Peso informado no anúncio, não medido no recebimento.',
                style: estilo(7.5, cor: _tintaSuave),
              ),
            ),
        ],
      ),
    );

    return doc.save();
  }
}

/// O texto como a fonte padrão do PDF consegue desenhar.
///
/// A Helvetica do PDF cobre o Latin-1 e alguns sinais do Windows-1252 (as
/// aspas curvas, o travessão, a reticência). O resto (emoji, alfabetos que não
/// são o latino) viraria um quadrado ou um aviso no arquivo; aqui vira "?".
/// Quebras de linha viram espaço: uma célula de tabela é uma linha só.
String textoParaPdf(String texto) {
  const extras = {
    0x2013, // –
    0x2014, // —
    0x2018, // ‘
    0x2019, // ’
    0x201C, // “
    0x201D, // ”
    0x2022, // •
    0x2026, // …
    0x20AC, // €
  };
  final saida = StringBuffer();
  for (final c in texto.replaceAll(RegExp(r'[\r\n\t]+'), ' ').runes) {
    if ((c >= 0x20 && c <= 0x7E) ||
        (c >= 0xA0 && c <= 0xFF) ||
        extras.contains(c)) {
      saida.writeCharCode(c);
    } else {
      saida.write('?');
    }
  }
  return saida.toString();
}
