import '../../../core/format/datas.dart';
import '../../mapa/data/modo_de_transporte.dart';
import '../../mapa/data/oferta.dart';

/// As formas de pagamento que o vendedor aceita receber (`FORMAS_PAGAMENTO` do
/// servidor). Não é o pagamento em custódia da compra: é o que o anúncio diz
/// aceitar.
enum FormaDePagamento {
  pix('pix', 'PIX'),
  transferencia('transferencia', 'Transferência bancária'),
  boleto('boleto', 'Boleto'),
  dinheiro('dinheiro', 'Dinheiro'),
  cartao('cartao', 'Cartão');

  const FormaDePagamento(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;
}

/// Uma janela de data e hora que o vendedor oferece, com quem faz o transporte
/// nela (RF12: a escolha é por janela). É dela que sai a modalidade do
/// anúncio: não existe campo separado, e o modo vira a combinação exata de
/// `tiposLogistica` que a API e a web entendem.
class JanelaDoCadastro {
  const JanelaDoCadastro({
    required this.dia,
    required this.inicio,
    required this.fim,
    required this.modo,
  });

  /// Só a data (sem hora nem fuso).
  final DateTime dia;

  /// Início e fim em minutos desde a meia-noite.
  final int inicio;
  final int fim;

  /// Quem faz o transporte nesta janela.
  final ModoDeTransporte modo;

  /// As modalidades que o comprador poderá ter nesta janela.
  Set<Modalidade> get tipos => modo.modalidades;

  String get faixa => '${_hhmm(inicio)} às ${_hhmm(fim)}';

  /// O fim vem depois do início.
  bool get horarioValido => fim > inicio;

  JanelaDoCadastro comModo(ModoDeTransporte novo) =>
      JanelaDoCadastro(dia: dia, inicio: inicio, fim: fim, modo: novo);

  /// No formato do servidor: dia `AAAA-MM-DD`, horas `HH:MM`, e as modalidades
  /// do modo, sempre na mesma ordem (`['retirada', 'terceirizada']` no modo do
  /// comprador).
  Map<String, Object> paraEnvio() => {
    'dia':
        '${dia.year.toString().padLeft(4, '0')}-'
        '${dia.month.toString().padLeft(2, '0')}-'
        '${dia.day.toString().padLeft(2, '0')}',
    'horaInicio': _hhmm(inicio),
    'horaFim': _hhmm(fim),
    'tiposLogistica': modo.tiposLogistica,
  };

  static String _hhmm(int minutos) => hora(minutos ~/ 60, minutos % 60);
}

/// Uma linha da memória de cálculo do frete.
class ItemDaSugestao {
  const ItemDaSugestao({
    required this.rotulo,
    required this.detalhe,
    required this.valorCentavos,
  });

  final String rotulo;

  /// De onde saiu o número, em texto.
  final String detalhe;
  final int valorCentavos;
}

/// A sugestão de frete do servidor (`POST /frete/sugestao`) com a memória do
/// cálculo. **O app não refaz a conta**: a fórmula e os parâmetros moram só no
/// servidor, e o valor sugerido fica gravado lá para calibrar depois.
class SugestaoDeFrete {
  const SugestaoDeFrete({
    required this.valorCentavos,
    required this.estimouPeso,
    required this.itens,
    this.aviso,
    this.brutoCentavos,
    this.arredondamento,
    this.origemDosParametros,
    this.pesoTotalKg,
  });

  /// Já no múltiplo que o servidor arredonda.
  final int valorCentavos;

  /// O servidor usou um peso padrão em algum material.
  final bool estimouPeso;
  final String? aviso;
  final List<ItemDaSugestao> itens;
  final int? brutoCentavos;
  final String? arredondamento;

  /// A advertência de que os parâmetros são arbitrados, não medidos.
  final String? origemDosParametros;
  final double? pesoTotalKg;

  factory SugestaoDeFrete.fromJson(Map<String, dynamic> json) {
    final memoria = (json['memoria'] as Map?)?.cast<String, dynamic>();
    final itens = <ItemDaSugestao>[];
    for (final i in (memoria?['itens'] as List?) ?? const []) {
      if (i is! Map) continue;
      itens.add(
        ItemDaSugestao(
          rotulo: (i['rotulo'] as String?) ?? '',
          detalhe: (i['detalhe'] as String?) ?? '',
          valorCentavos: (i['valor'] as int?) ?? 0,
        ),
      );
    }
    String? texto(Object? v) {
      final t = (v as String?)?.trim();
      return t == null || t.isEmpty ? null : t;
    }

    return SugestaoDeFrete(
      valorCentavos: json['valorSugerido'] as int,
      estimouPeso: json['estimouPeso'] == true,
      aviso: texto(json['aviso']),
      itens: itens,
      brutoCentavos: memoria?['bruto'] as int?,
      arredondamento: texto(memoria?['arredondamento']),
      origemDosParametros: texto(memoria?['origemDosParametros']),
      pesoTotalKg: (memoria?['pesoTotalKg'] as num?)?.toDouble(),
    );
  }
}
