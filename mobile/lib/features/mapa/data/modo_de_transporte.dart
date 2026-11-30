import 'oferta.dart';

/// Quem faz o transporte numa janela de coleta (decisão do dono do projeto,
/// 30/11/2026).
///
/// **Não é campo do servidor**: é só a combinação de `tiposLogistica` da
/// janela, e cada modo é uma combinação exata:
///
/// - [terceiro]: só `terceirizada`. Uma transportadora leva.
/// - [comprador]: `retirada` e `terceirizada`. No checkout o comprador diz se
///   tem transporte próprio (retirada, sem frete) ou não (transportadora, com
///   o frete no total).
/// - [vendedor]: só `entrega_gerador`. O vendedor entrega.
///
/// O dinheiro não muda com o modo, e o app não faz conta nenhuma: retirada é
/// sem frete, as outras duas põem o frete no total, e quem soma é o servidor
/// (`previaFechamento`).
enum ModoDeTransporte {
  terceiro(
    'terceiro',
    'Transportadora (terceiro)',
    'Uma transportadora parceira busca aqui e leva ao comprador. O frete '
        'entra no total do comprador.',
    {Modalidade.terceirizada},
  ),
  comprador(
    'comprador',
    'O comprador',
    'O comprador busca com transporte próprio ou, se não tiver, pede uma '
        'transportadora. Aí o frete entra no total dele.',
    {Modalidade.retirada, Modalidade.terceirizada},
  ),
  vendedor(
    'vendedor',
    'Eu, o vendedor',
    'Você entrega com transporte próprio. O frete entra no total do '
        'comprador e fica com você.',
    {Modalidade.entregaGerador},
  );

  const ModoDeTransporte(
    this.codigo,
    this.rotulo,
    this.ajuda,
    this.modalidades,
  );

  /// Como a API escreve o modo em `modosTransporte`.
  final String codigo;

  /// Como o vendedor vê a opção no cadastro ("Quem faz o transporte?").
  final String rotulo;

  /// A frase de ajuda da opção, para o vendedor.
  final String ajuda;

  /// As modalidades exatas que a janela recebe.
  final Set<Modalidade> modalidades;

  /// A lista de `tiposLogistica` que vai ao servidor, sempre na mesma ordem
  /// (a de [Modalidade.values]): `['retirada', 'terceirizada']` no modo do
  /// comprador.
  List<String> get tiposLogistica => [
    for (final m in Modalidade.values)
      if (modalidades.contains(m)) m.codigo,
  ];

  /// Alguma das saídas passa por uma transportadora, que cobra o frete: aí
  /// frete zero não faz sentido (só no modo do vendedor, que pode entregar de
  /// graça).
  bool get envolveTransportadora =>
      modalidades.contains(Modalidade.terceirizada);

  static ModoDeTransporte? doCodigo(String? codigo) {
    for (final m in values) {
      if (m.codigo == codigo) return m;
    }
    return null;
  }

  /// O modo cuja combinação é **exatamente** [tipos], ou `null` (combinação
  /// antiga, de antes dos três modos, ou vazia). É o que decide se o checkout
  /// usa a pergunta nova ou o comportamento de antes.
  static ModoDeTransporte? exato(Iterable<Modalidade> tipos) {
    final a = tipos.toSet();
    for (final m in values) {
      if (a.length == m.modalidades.length && a.containsAll(m.modalidades)) {
        return m;
      }
    }
    return null;
  }

  /// O modo mais próximo de uma combinação qualquer: o de maior semelhança de
  /// Jaccard (|A∩B| / |A∪B|) entre [tipos] e a combinação de cada modo, com
  /// empate resolvido na ordem terceiro, comprador, vendedor. Vazio dá `null`.
  ///
  /// É a mesma regra da API e da web, para as janelas cadastradas antes dos
  /// três modos (`['retirada']` vira comprador; as três juntas, comprador;
  /// `['retirada', 'entrega_gerador']`, vendedor).
  ///
  /// A comparação é feita em frações inteiras (a·d contra c·b), sem divisão:
  /// 1/3 contra 1/3 empata de verdade, sem erro de arredondamento decidir.
  static ModoDeTransporte? maisProximo(Iterable<Modalidade> tipos) {
    final a = tipos.toSet();
    if (a.isEmpty) return null;
    ModoDeTransporte? melhor;
    var comum = 0;
    var junto = 1;
    for (final m in values) {
      final c = a.intersection(m.modalidades).length;
      final u = a.union(m.modalidades).length;
      if (melhor == null || c * junto > comum * u) {
        melhor = m;
        comum = c;
        junto = u;
      }
    }
    return melhor;
  }
}
