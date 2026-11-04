import '../../../core/format/datas.dart';

String _dois(int n) => n.toString().padLeft(2, '0');

/// "12/10" (o dia da linha do histórico), ou um travessão sem data.
String diaEMes(DateTime? d) =>
    d == null ? '—' : '${_dois(d.day)}/${_dois(d.month)}';

/// "12/10/2026", ou nada sem data (a coluna do CSV).
String diaCompleto(DateTime? d) =>
    d == null ? '' : '${_dois(d.day)}/${_dois(d.month)}/${d.year}';

/// O recorte de tempo do relatório: um mês ou tudo.
///
/// O mês é o do **dia que a recolha conta** (quando foi recolhida ou cancelada;
/// se ainda está aberta, o dia marcado). A web somava todas as coletas da lista
/// sob o rótulo "(Mês)", sem recorte nenhum (bug nº 10).
class PeriodoDoRelatorio {
  const PeriodoDoRelatorio.mes(int this.ano, int this.mes);

  const PeriodoDoRelatorio.tudo() : ano = null, mes = null;

  /// O mês de [d].
  PeriodoDoRelatorio.de(DateTime d) : ano = d.year, mes = d.month;

  final int? ano;
  final int? mes;

  bool get ehTudo => ano == null;

  /// A recolha sem data só entra em "tudo".
  bool contem(DateTime? d) {
    if (ehTudo) return true;
    if (d == null) return false;
    return d.year == ano && d.month == mes;
  }

  /// "Outubro de 2026" ou "Todo o período".
  String get rotulo {
    if (ehTudo) return 'Todo o período';
    final texto = mesEAno(DateTime(ano!, mes!));
    return '${texto[0].toUpperCase()}${texto.substring(1)}';
  }

  /// "outubro de 2026" ou "todo o período", para frases.
  String get rotuloEmFrase => rotulo.toLowerCase();

  /// Para o nome do arquivo: `2026-10` ou `tudo`.
  String get chave =>
      ehTudo ? 'tudo' : '$ano-${mes!.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is PeriodoDoRelatorio && other.ano == ano && other.mes == mes;

  @override
  int get hashCode => Object.hash(ano, mes);
}
