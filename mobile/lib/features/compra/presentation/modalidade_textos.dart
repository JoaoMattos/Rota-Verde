import '../../../core/format/brl.dart';
import '../../mapa/data/oferta.dart';

/// Como cada modalidade de saída do material aparece para quem compra.
String tituloDaModalidade(Modalidade m) => switch (m) {
  Modalidade.retirada => 'Você retira no local',
  Modalidade.entregaGerador => 'O vendedor entrega',
  Modalidade.terceirizada => 'Transportadora',
};

/// A linha de apoio da modalidade. O frete é o que o vendedor anunciou; a conta
/// final (com a taxa) é do servidor e aparece no pagamento.
String detalheDaModalidade(Modalidade m, Oferta o) {
  if (m == Modalidade.retirada) return 'Sem frete.';
  final frete = o.freteCentavos;
  return frete == null
      ? 'O frete entra no total.'
      : 'O frete de ${brl(frete)} entra no total.';
}
