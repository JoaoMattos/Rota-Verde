import 'dart:convert';
import 'dart:typed_data';

import 'periodo.dart';
import 'recolha.dart';
import 'resumo.dart';

/// Em que arquivo o relatório sai do aplicativo.
enum FormatoDoRelatorio {
  /// O relatório para ler e guardar: resumo, quilos e histórico (tela 9.5).
  pdf('PDF', 'Resumo, quilos e histórico, pronto para ler e imprimir'),

  /// O histórico recolha a recolha, para abrir numa planilha.
  csv('Planilha (CSV)', 'O histórico para abrir no Excel ou no Planilhas');

  const FormatoDoRelatorio(this.rotulo, this.descricao);

  final String rotulo;
  final String descricao;
}

/// O relatório que sai do aplicativo: o resumo em texto e o histórico em CSV.
///
/// O CSV usa `;` e vírgula decimal, que é o que o Excel e o Planilhas em
/// português abrem direito, e começa com a marca de UTF-8 para os acentos não
/// quebrarem. Uma célula que começa com `=`, `+`, `-` ou `@` ganha um apóstrofo:
/// o nome de um material não pode virar fórmula na planilha de quem abre.
class ExportacaoDoRelatorio {
  const ExportacaoDoRelatorio(this.resumo);

  final ResumoDoPeriodo resumo;

  String get nomeDoArquivo =>
      'relatorio-rota-verde-${resumo.periodo.chave}.csv';

  /// O resumo em frases, para a mensagem que acompanha o arquivo.
  String get texto {
    final r = resumo;
    final linhas = [
      'Relatório Rota Verde · ${r.periodo.rotulo}',
      r.realizadas == 0
          ? 'Nenhuma recolha realizada.'
          : 'Recolhido: ${r.temPeso ? pesoBr(r.recolhidoKg) : 'sem peso informado'}'
                ' em ${_recolhas(r.realizadas)}'
                '${r.semPeso == 0 ? '' : ' (${r.semPeso} sem peso informado)'}.',
      'Pendentes: ${r.pendentes}. Canceladas: ${r.canceladas}.',
    ];
    return linhas.join('\n');
  }

  static String _recolhas(int n) => n == 1 ? '1 recolha' : '$n recolhas';

  Uint8List get csv {
    final linhas = <String>[
      [
        'Anúncio',
        'Papel',
        'Material',
        'Vendedor',
        'Estado',
        'Data',
        'Quantidade informada',
        'Peso (kg)',
        'Origem do peso',
      ].map(_celula).join(';'),
      for (final r in _ordenadas)
        [
          '#${r.id}',
          r.papel.rotulo,
          r.titulo,
          r.oferta.geradorNome,
          r.grupo.rotulo,
          diaCompleto(r.referencia),
          r.oferta.quantidade ?? '',
          _peso(r.pesoKg),
          r.pesoKg == null
              ? 'sem peso'
              : (r.pesoMedido
                    ? 'medido no recebimento'
                    : 'informado no anúncio'),
        ].map(_celula).join(';'),
    ];
    return Uint8List.fromList([
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode('${linhas.join('\r\n')}\r\n'),
    ]);
  }

  List<Recolha> get _ordenadas {
    final lista = [...resumo.recolhas];
    lista.sort(comparaPorData);
    return lista;
  }

  static String _peso(double? kgValor) {
    if (kgValor == null) return '';
    return kgValor
        .toStringAsFixed(3)
        .replaceFirst(RegExp(r'\.?0+$'), '')
        .replaceFirst('.', ',');
  }

  static String _celula(String valor) {
    var v = valor.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    if (v.isNotEmpty && '=+-@\t'.contains(v[0])) v = "'$v";
    if (v.contains(';') || v.contains('"')) {
      v = '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }
}

/// Das mais recentes para as mais antigas; sem data, por último.
int comparaPorData(Recolha a, Recolha b) {
  final da = a.referencia;
  final db = b.referencia;
  if (da == null && db == null) return b.id.compareTo(a.id);
  if (da == null) return 1;
  if (db == null) return -1;
  final c = db.compareTo(da);
  return c != 0 ? c : b.id.compareTo(a.id);
}
