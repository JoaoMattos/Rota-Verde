import 'dados.dart';
import 'secao.dart';

/// A janela do painel de dinheiro.
enum PeriodoDoDinheiro {
  dia('24h', '24 h'),
  semana('7d', '7 d'),
  mes('30d', '30 d'),
  ano('12m', '12 m');

  const PeriodoDoDinheiro(this.chave, this.rotulo);

  /// O que a API recebe em `?periodo=`.
  final String chave;
  final String rotulo;

  /// "00h", "25/10" ou "10/26": o nome de cada faixa do gráfico.
  String rotuloDaFaixa(DateTime d) {
    String dois(int n) => n.toString().padLeft(2, '0');
    return switch (this) {
      PeriodoDoDinheiro.dia => '${dois(d.hour)}h',
      PeriodoDoDinheiro.ano => '${dois(d.month)}/${dois(d.year % 100)}',
      _ => '${dois(d.day)}/${dois(d.month)}',
    };
  }
}

/// Um indicador: valor em reais, quantas operações e (às vezes) a variação
/// sobre o período anterior, em pontos percentuais (12,5 = +12,5%).
class IndicadorFinanceiro {
  const IndicadorFinanceiro({this.valor, this.quantidade, this.variacao});

  final num? valor;
  final int? quantidade;
  final double? variacao;

  factory IndicadorFinanceiro.fromJson(Object? v) {
    final j = mapaDe(v);
    return IndicadorFinanceiro(
      valor: numeroDe(j['valor']),
      quantidade: inteiroDe(j['quantidade']),
      variacao: numeroDe(j['variacao']),
    );
  }

  /// "▲ 12,5% sobre o período anterior" (a palavra acompanha o símbolo).
  String get textoDaVariacao {
    final v = variacao;
    if (v == null) return 'sem período anterior para comparar';
    final sinal = v >= 0 ? '▲ aumento de' : '▼ queda de';
    return '$sinal ${v.abs().toStringAsFixed(1).replaceFirst('.', ',')}% sobre o período anterior';
  }
}

/// Uma faixa do gráfico de receita, empilhada por origem da comissão.
class FaixaDeReceita {
  const FaixaDeReceita({
    required this.inicio,
    this.comprador = 0,
    this.vendedor = 0,
    this.transporte = 0,
    this.total = 0,
  });

  final DateTime? inicio;
  final double comprador;
  final double vendedor;
  final double transporte;
  final double total;

  factory FaixaDeReceita.fromJson(Map<String, dynamic> j) => FaixaDeReceita(
    inicio: dataDe(j['inicio']),
    comprador: numeroDe(j['comprador']) ?? 0,
    vendedor: numeroDe(j['vendedor']) ?? 0,
    transporte: numeroDe(j['transporte']) ?? 0,
    total: numeroDe(j['total']) ?? 0,
  );
}

/// Uma linha do livro-razão: uma transição de um pagamento.
class MovimentoDoLivro {
  const MovimentoDoLivro({
    required this.id,
    required this.em,
    required this.para,
    this.de,
    this.coletaId,
    this.ator,
    this.valor,
    this.detalhe,
    this.simulado = false,
  });

  final int id;
  final DateTime? em;
  final String? de;
  final String para;
  final int? coletaId;
  final String? ator;
  final num? valor;
  final String? detalhe;
  final bool simulado;

  /// Dinheiro que não seguiu o caminho feliz.
  bool get excecao => situacoesDeExcecao.contains(para);

  factory MovimentoDoLivro.fromJson(Map<String, dynamic> j) => MovimentoDoLivro(
    id: inteiroDe(j['id']) ?? 0,
    em: dataDe(j['em']),
    de: textoDe(j['de']),
    para: textoDe(j['para']) ?? '—',
    coletaId: inteiroDe(j['coletaId']),
    ator: textoDe(j['ator']),
    valor: numeroDe(j['valor']),
    detalhe: textoDe(j['detalhe']),
    simulado: j['simulado'] == true,
  );
}

/// `GET /admin/financeiro?periodo=`: o painel de dinheiro.
class FinanceiroVisao {
  const FinanceiroVisao({
    required this.periodo,
    required this.receita,
    required this.volume,
    required this.taxa,
    required this.emCustodia,
    required this.liberado,
    required this.estornado,
    required this.pixAExpirar,
    required this.serie,
    required this.origemComprador,
    required this.origemVendedor,
    required this.origemTransporte,
    required this.funil,
    required this.meios,
    required this.livro,
  });

  final PeriodoDoDinheiro periodo;
  final IndicadorFinanceiro receita;
  final IndicadorFinanceiro volume;

  /// Receita sobre volume, em % (1,5 = 1,5%).
  final double? taxa;
  final IndicadorFinanceiro emCustodia;
  final IndicadorFinanceiro liberado;
  final IndicadorFinanceiro estornado;
  final IndicadorFinanceiro pixAExpirar;
  final List<FaixaDeReceita> serie;
  final num? origemComprador;
  final num? origemVendedor;
  final num? origemTransporte;

  /// Pagamentos criados no período, por situação.
  final Map<String, int> funil;

  /// Pagamentos criados no período, por meio (`pix`, `credito`, `debito`).
  final Map<String, int> meios;
  final List<MovimentoDoLivro> livro;

  /// O maior valor do funil, para dimensionar as barras.
  int get maiorDoFunil => funil.values.fold<int>(1, (m, n) => n > m ? n : m);

  int get totalDeMeios {
    final t = meios.values.fold<int>(0, (s, n) => s + n);
    return t == 0 ? 1 : t;
  }

  /// A faixa mais alta, para dimensionar as colunas do gráfico.
  double get maiorFaixa =>
      serie.fold<double>(1, (m, f) => f.total > m ? f.total : m);

  /// O banner de simulado só some se TODO o livro disser que não é simulado.
  /// Sem movimento algum, a hipótese segura é "simulado": é o único provedor
  /// que existe hoje.
  bool get simulado => livro.isEmpty || livro.any((m) => m.simulado);

  List<MovimentoDoLivro> movimentos({required bool soExcecoes}) => [
    for (final m in livro)
      if (!soExcecoes || m.excecao) m,
  ];

  static PeriodoDoDinheiro _periodoDe(String? chave) => PeriodoDoDinheiro.values
      .firstWhere((p) => p.chave == chave, orElse: () => PeriodoDoDinheiro.mes);

  factory FinanceiroVisao.fromJson(Object? resposta) {
    final j = mapaDe(resposta);
    final ind = mapaDe(j['indicadores']);
    final origem = mapaDe(j['origemReceita']);
    return FinanceiroVisao(
      periodo: _periodoDe(textoDe(j['periodo'])),
      receita: IndicadorFinanceiro.fromJson(ind['receita']),
      volume: IndicadorFinanceiro.fromJson(ind['volume']),
      taxa: numeroDe(ind['taxa']),
      emCustodia: IndicadorFinanceiro.fromJson(ind['emCustodia']),
      liberado: IndicadorFinanceiro.fromJson(ind['liberado']),
      estornado: IndicadorFinanceiro.fromJson(ind['estornado']),
      pixAExpirar: IndicadorFinanceiro.fromJson(ind['pixAExpirar']),
      serie: [for (final f in listaDe(j['serie'])) FaixaDeReceita.fromJson(f)],
      origemComprador: numeroDe(origem['comprador']),
      origemVendedor: numeroDe(origem['vendedor']),
      origemTransporte: numeroDe(origem['transporte']),
      funil: {
        for (final e in mapaDe(j['funil']).entries)
          e.key: inteiroDe(e.value) ?? 0,
      },
      meios: {
        for (final e in mapaDe(j['meios']).entries)
          e.key: inteiroDe(e.value) ?? 0,
      },
      livro: [
        for (final m in listaDe(j['livroRazao'])) MovimentoDoLivro.fromJson(m),
      ],
    );
  }
}

/// O livro-razão como seção: cada movimentação de pagamento, com a transição
/// e o valor; as que não seguiram o caminho feliz ficam em destaque.
SecaoAdmin secaoDoLivro(FinanceiroVisao v, {required bool soExcecoes}) {
  final movimentos = v.movimentos(soExcecoes: soExcecoes);
  return SecaoAdmin(
    'Livro-razão',
    subtitulo: 'movimentações de pagamento, mais recentes primeiro',
    vazio: 'Nenhuma movimentação${soExcecoes ? ' de exceção' : ''} registrada.',
    rodape:
        'Em destaque: recusa, expiração, estorno ou cancelamento. O valor é '
        'o do pagamento inteiro, não o da movimentação.',
    itens: [
      for (final m in movimentos)
        ItemAdmin(
          '${m.de == null ? 'criado' : rotuloDoPagamento(m.de)} → '
          '${rotuloDoPagamento(m.para)}',
          detalhe: [
            if (m.coletaId != null) 'anúncio #${m.coletaId}',
            'por ${m.ator ?? 'sistema'}',
            if (m.valor != null && m.valor != 0) reais(m.valor),
            ?m.detalhe,
          ].join(' · '),
          quando: dataHora(m.em),
          etiqueta: EtiquetaAdmin(
            rotuloDoPagamento(m.para),
            tomDoPagamento(m.para),
          ),
          alerta: m.excecao,
          link: m.coletaId == null
              ? null
              : LinkAdmin(DestinoDoLink.anuncio, m.coletaId!),
        ),
    ],
  );
}
