/// Uma pessoa que a conta bloqueou.
class PessoaBloqueada {
  const PessoaBloqueada({
    required this.usuarioId,
    required this.nome,
    this.bloqueadaEm,
  });

  final int usuarioId;
  final String nome;

  /// Quando a conta a bloqueou, no horário do aparelho.
  final DateTime? bloqueadaEm;

  /// A linha de `GET /bloqueios`, ou `null` se não der para ler quem é.
  static PessoaBloqueada? deJson(Object? json) {
    if (json is! Map) return null;
    final id = json['usuarioId'];
    if (id is! int) return null;
    final nome = json['nome'] ?? json['nomeCompleto'];
    final quando = json['bloqueadoEm'];
    return PessoaBloqueada(
      usuarioId: id,
      nome: nome is String && nome.trim().isNotEmpty ? nome.trim() : 'Usuário',
      bloqueadaEm: quando is String
          ? DateTime.tryParse(quando)?.toLocal()
          : null,
    );
  }

  /// As pessoas de uma resposta de `GET /bloqueios` (`{ data: [...] }` ou a
  /// lista solta); uma linha ilegível fica de fora. `null` se a resposta não
  /// tem a forma de uma lista.
  static List<PessoaBloqueada>? daResposta(Object? resposta) {
    final lista = switch (resposta) {
      {'data': final List<dynamic> d} => d,
      final List<dynamic> d => d,
      _ => null,
    };
    if (lista == null) return null;
    return [
      for (final item in lista)
        if (deJson(item) case final PessoaBloqueada p) p,
    ];
  }
}
