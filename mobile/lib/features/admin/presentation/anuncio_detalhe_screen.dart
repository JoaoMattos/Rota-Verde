import 'package:flutter/material.dart';

import '../data/anuncios.dart';
import 'consulta_admin.dart';
import 'detalhe_admin_screen.dart';

/// O anúncio (a coleta, com ou sem compra) em cinco abas: linha do tempo,
/// chamadas à API, dinheiro, negociação e frete, e documentos. Ele volta ao
/// mercado quando uma compra é desfeita, então pode ter vários pedidos: eles
/// aparecem no alto, e cada um abre o seu detalhe.
class AnuncioDetalheScreen extends StatelessWidget {
  const AnuncioDetalheScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context) => DetalheAdminScreen<AnuncioDetalhe>(
    rotuloDaTela: 'Anúncio',
    tituloPadrao: 'Anúncio #$id',
    criarConsulta: (s) => ConsultaAdmin(
      buscar: () => s.admin.anuncio(id),
      ler: AnuncioDetalhe.fromJson,
      mensagemDeErro: 'Não foi possível carregar o anúncio. Tente novamente.',
    ),
    titulo: (d) => d.titulo,
    subtitulo: (d) => d.subtitulo,
    cabecalho: (d) => [d.resumo, d.pedidos],
    abas: [for (final a in AbaDoAnuncio.values) a.rotulo],
    secoes: (d, i) => d.secoes(AbaDoAnuncio.values[i]),
  );
}
