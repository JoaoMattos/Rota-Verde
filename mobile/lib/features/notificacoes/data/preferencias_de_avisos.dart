import 'aviso.dart';

/// Uma categoria de aviso na tela de preferências (tela 11.6), como
/// `GET /preferencias` a descreve: o servidor manda a chave, o nome, o que ela
/// cobre, se pode ser desligada e se está ligada. O app não tem lista de
/// categorias escrita nele (só o ícone de cada uma).
class CategoriaDePreferencia {
  const CategoriaDePreferencia({
    required this.chave,
    required this.titulo,
    required this.descricao,
    required this.podeDesligar,
    required this.ligada,
  });

  final String chave;
  final String titulo;
  final String descricao;

  /// A categoria de segurança e sistema não pode: é por ela que a pessoa fica
  /// sabendo que algo deu errado na conta.
  final bool podeDesligar;
  final bool ligada;

  CategoriaDeAviso? get categoria => CategoriaDeAviso.daChave(chave);

  CategoriaDePreferencia comLigada(bool valor) => CategoriaDePreferencia(
    chave: chave,
    titulo: titulo,
    descricao: descricao,
    podeDesligar: podeDesligar,
    ligada: valor,
  );

  static CategoriaDePreferencia? tentar(Object? json) {
    if (json is! Map) return null;
    final chave = json['chave'];
    final titulo = json['titulo'];
    if (chave is! String || titulo is! String) return null;
    return CategoriaDePreferencia(
      chave: chave,
      titulo: titulo,
      descricao: (json['descricao'] as String?) ?? '',
      // Sem a marca, trava: melhor um interruptor que não mexe do que deixar
      // desligar o que o servidor não confirmou que se pode desligar.
      podeDesligar: json['podeDesligar'] == true,
      ligada: json['ligada'] != false,
    );
  }

  /// As categorias de uma resposta de `GET` ou `PATCH /preferencias`, ou
  /// `null` se ela não traz o catálogo.
  static List<CategoriaDePreferencia>? doServidor(Object? json) {
    if (json is! Map) return null;
    final lista = json['categorias'];
    if (lista is! List) return null;
    return [
      for (final item in lista)
        if (tentar(item) case final c?) c,
    ];
  }
}
