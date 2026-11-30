import '../../../core/format/brl.dart';
import '../../mapa/data/modo_de_transporte.dart';
import '../../mapa/data/oferta.dart';

/// Como cada modalidade de saída do material aparece para quem compra.
String tituloDaModalidade(Modalidade m) => switch (m) {
  Modalidade.retirada => 'Você busca com transporte próprio',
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

/// A frase curta que diz quem transporta, depois da escolha (ou quando não há
/// o que escolher).
String quemTransporta(Modalidade m) => switch (m) {
  Modalidade.retirada => 'Você busca com transporte próprio.',
  Modalidade.entregaGerador => 'O vendedor entrega com transporte próprio.',
  Modalidade.terceirizada => 'Uma transportadora parceira faz o transporte.',
};

/// O rótulo curto do filtro do mapa (chip): o que quem compra procura.
String rotuloDoFiltro(Modalidade m) => switch (m) {
  Modalidade.retirada => 'Eu busco',
  Modalidade.entregaGerador => 'Vendedor entrega',
  Modalidade.terceirizada => 'Transportadora',
};

/// Um modo de transporte visto por quem compra (o selo do anúncio e da
/// janela).
String modoParaQuemCompra(ModoDeTransporte m) => switch (m) {
  ModoDeTransporte.terceiro => 'Transportadora',
  ModoDeTransporte.comprador => 'Você busca ou transportadora',
  ModoDeTransporte.vendedor => 'O vendedor entrega',
};
