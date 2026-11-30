import 'dados.dart';

/// As contagens `{ chave: n }` de uma resposta.
Map<String, int> contagens(Object? v) => {
  for (final e in mapaDe(v).entries) e.key: inteiroDe(e.value) ?? 0,
};

/// Lê cada linha; a ilegível fica de fora, sem derrubar as outras.
List<T> lerLinhas<T>(Object? lista, T Function(Map<String, dynamic>) ler) {
  final itens = <T>[];
  for (final m in listaDe(lista)) {
    try {
      itens.add(ler(m));
    } on Object {
      // Linha ilegível: segue com as outras.
    }
  }
  return itens;
}

/// Uma página de uma lista do painel (`pagina`, `total`, `itens`), com as
/// contagens por situação ("fichas") que alguns painéis mandam junto.
class PaginaAdmin<T> {
  const PaginaAdmin({
    required this.itens,
    required this.total,
    this.pagina = 1,
    this.fichas = const {},
    this.disponivel = true,
    this.motivo,
    this.bruto = const {},
  });

  final List<T> itens;
  final int total;
  final int pagina;

  /// Quantos itens há em cada ficha de filtro (`aguardando_pagamento: 4`).
  final Map<String, int> fichas;

  /// `false`: o servidor ainda não tem a tabela que a lista lê.
  final bool disponivel;
  final String? motivo;

  /// A resposta inteira, para o que só uma lista traz (o registro de logs, as
  /// contagens por tipo).
  final Map<String, dynamic> bruto;

  factory PaginaAdmin.fromJson(
    Object? resposta,
    T Function(Map<String, dynamic>) ler, {
    Map<String, int> Function(Map<String, dynamic> json)? fichas,
  }) {
    final j = mapaDe(resposta);
    return PaginaAdmin(
      itens: lerLinhas(j['itens'], ler),
      total: inteiroDe(j['total']) ?? 0,
      pagina: inteiroDe(j['pagina']) ?? 1,
      fichas: fichas != null ? fichas(j) : contagens(j['porStatus']),
      disponivel: j['disponivel'] != false,
      motivo: textoDe(j['motivo']),
      bruto: j,
    );
  }
}
