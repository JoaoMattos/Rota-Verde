import '../../compra/data/janela.dart';

/// Uma janela de coleta que o vendedor publicou, livre ou já reservada.
class JanelaPublicada {
  const JanelaPublicada({required this.janela, required this.reservada});

  final Janela janela;
  final bool reservada;
}

/// O que `GET /coletas/:id` acrescenta à linha da lista, para o detalhe do
/// vendedor: quem comprou, quem transporta e todas as janelas publicadas
/// (a rota de janelas só devolve as livres).
class DetalheDaColeta {
  const DetalheDaColeta({
    this.compradorNome,
    this.compradorLugar,
    this.transportadoraNome,
    this.janelas = const [],
  });

  final String? compradorNome;
  final String? compradorLugar;
  final String? transportadoraNome;
  final List<JanelaPublicada> janelas;

  factory DetalheDaColeta.fromJson(Map<String, dynamic> json) {
    String? nome(Object? m) =>
        ((m as Map?)?['nomeCompleto'] as String?)?.trim();
    final comprador = (json['comprador'] as Map?)?.cast<String, dynamic>();
    final cidade = (comprador?['cidade'] as String?)?.trim() ?? '';
    final estado = (comprador?['estado'] as String?)?.trim() ?? '';
    final lugar = [cidade, estado].where((t) => t.isNotEmpty).join(', ');
    final janelas = <JanelaPublicada>[];
    for (final j in (json['disponibilidades'] as List?) ?? const []) {
      if (j is! Map) continue;
      try {
        final m = j.cast<String, dynamic>();
        janelas.add(
          JanelaPublicada(
            janela: Janela.fromJson(m),
            reservada: m['reservado'] == true,
          ),
        );
      } on Object {
        // Janela ilegível: segue com as outras.
      }
    }
    janelas.sort((a, b) {
      final porDia = a.janela.dia.compareTo(b.janela.dia);
      if (porDia != 0) return porDia;
      return (a.janela.horaInicio * 60 + a.janela.minutoInicio).compareTo(
        b.janela.horaInicio * 60 + b.janela.minutoInicio,
      );
    });
    return DetalheDaColeta(
      compradorNome: nome(json['comprador']),
      compradorLugar: lugar.isEmpty ? null : lugar,
      transportadoraNome: nome(json['transportadora']),
      janelas: janelas,
    );
  }
}
