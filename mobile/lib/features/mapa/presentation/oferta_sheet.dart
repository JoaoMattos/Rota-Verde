import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/foto.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/price.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/presentation/modalidade_textos.dart';
import '../../denuncia/data/denuncia.dart';
import '../../denuncia/presentation/denuncia_sheet.dart';
import '../data/oferta.dart';

/// O que a pessoa pode fazer com uma oferta.
typedef AoComprar = void Function(Oferta oferta);

/// Abre a ficha da empresa que anunciou (tela 3.5).
typedef AoVerEmpresa = void Function(Oferta oferta);

/// Abre o card da oferta (telas 4.1 e 4.2) numa folha sobre o mapa.
///
/// **Quem pode comprar:** só conta com o papel `comprador` e que não seja a
/// dona do anúncio. Na própria oferta, os botões somem e aparece o aviso de
/// que ela está visível para compradores. Sem o papel, o aviso diz o que
/// falta, em vez de esconder o botão sem explicar.
Future<void> mostrarOferta(
  BuildContext context, {
  required Oferta oferta,
  required User usuario,
  double? distanciaKm,
  AoComprar? aoComprar,
  AoComprar? aoPropor,
  AoVerEmpresa? aoVerEmpresa,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.transparent,
    builder: (ctx) => OfertaCard(
      oferta: oferta,
      usuario: usuario,
      distanciaKm: distanciaKm,
      aoComprar: aoComprar == null
          ? null
          : (o) {
              Navigator.of(ctx).pop();
              aoComprar(o);
            },
      aoPropor: aoPropor == null
          ? null
          : (o) {
              Navigator.of(ctx).pop();
              aoPropor(o);
            },
      aoVerEmpresa: aoVerEmpresa == null
          ? null
          : (o) {
              Navigator.of(ctx).pop();
              aoVerEmpresa(o);
            },
    ),
  );
}

class OfertaCard extends StatelessWidget {
  const OfertaCard({
    super.key,
    required this.oferta,
    required this.usuario,
    this.distanciaKm,
    this.aoComprar,
    this.aoPropor,
    this.aoVerEmpresa,
  });

  final Oferta oferta;
  final User usuario;
  final double? distanciaKm;
  final AoComprar? aoComprar;
  final AoComprar? aoPropor;
  final AoVerEmpresa? aoVerEmpresa;

  bool get _ehMinha => oferta.geradorId == usuario.id;
  bool get _podeComprar => usuario.roles.contains(UserRole.comprador);

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final modelo = oferta.modeloPreco;
    final preco = oferta.precoCentavos;
    final altura = MediaQuery.sizeOf(context).height;
    final km = distanciaKm == null
        ? null
        : '${distanciaKm!.round().clamp(1, 9999)} km';
    final subtitulo = [
      oferta.geradorNome,
      if (oferta.lugar.isNotEmpty) oferta.lugar,
      ?km,
    ].join(' · ');

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: altura * 0.82),
      child: JSheetSurface(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FotosDoAnuncio(oferta: oferta),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                oferta.titulo,
                                style: AppTypography.displayMedium.copyWith(
                                  color: p.fg,
                                  fontSize: 23,
                                  height: 28 / 23,
                                ),
                              ),
                              Text(
                                subtitulo,
                                style: AppTypography.bodyMedium.copyWith(
                                  color: p.fg2,
                                ),
                              ),
                              if (aoVerEmpresa != null)
                                JPressable(
                                  onTap: () => aoVerEmpresa!(oferta),
                                  semanticLabel: 'Ver empresa',
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Ver empresa',
                                          style: AppTypography.bodyMedium
                                              .copyWith(color: p.tint),
                                        ),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 18,
                                          color: p.tint,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        JCircleButton(
                          icon: Icons.close_rounded,
                          tooltip: 'Fechar',
                          foreground: p.fg2,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (preco != null && modelo.temPreco)
                      PrecoDoLote(
                        centavos: preco,
                        size: PrecoSize.medium,
                        porKg: oferta.textoPorKg,
                        legenda: modelo == ModeloPreco.fixo
                            ? 'preço fixo do lote'
                            : null,
                      )
                    else
                      Text(
                        'Somente propostas',
                        style: AppTypography.displayMedium.copyWith(
                          color: p.fg,
                        ),
                      ),
                    if (modelo.aceitaProposta)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: JPill('Aceita proposta'),
                        ),
                      ),
                    const SizedBox(height: 10),
                    JKeyValues(
                      items: [
                        JKeyValue(
                          'Quantidade',
                          value: oferta.quantidade ?? '—',
                        ),
                        if (oferta.freteCentavos != null)
                          JKeyValue(
                            'Frete',
                            widget: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: brl(oferta.freteCentavos!),
                                    style: AppTypography.bodyMedium.copyWith(
                                      color: p.fg,
                                      fontVariations: const [
                                        FontVariation('wght', 500),
                                      ],
                                    ),
                                  ),
                                  TextSpan(
                                    text: '  só com entrega',
                                    style: AppTypography.bodySmall.copyWith(
                                      color: p.fg2,
                                    ),
                                  ),
                                ],
                              ),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        // Quem faz o transporte, pelos modos das janelas que o
                        // servidor manda, um por linha (em texto, que quebra
                        // com a letra grande); sem eles (servidor de antes),
                        // as modalidades, como era.
                        if (oferta.modosTransporte.isNotEmpty)
                          JKeyValue(
                            'Transporte',
                            value: oferta.modosTransporte
                                .map(modoParaQuemCompra)
                                .join('\n'),
                          )
                        else if (oferta.modalidades.isNotEmpty)
                          JKeyValue(
                            'Como sai',
                            widget: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              alignment: WrapAlignment.end,
                              children: [
                                for (final m in oferta.modalidades)
                                  JPill(rotuloDoFiltro(m), tone: JTone.neutral),
                              ],
                            ),
                          ),
                        if ((oferta.observacoes ?? '').trim().isNotEmpty)
                          JKeyValue(
                            'Observações',
                            value: oferta.observacoes!.trim(),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Acoes(card: this),
                  if (!_ehMinha) _Denunciar(oferta: oferta),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// As fotos do anúncio no card: as INTEIRAS, de deslizar, pela rota da foto
/// (`GET /coletas/:id/fotos/:indice`), com a miniatura da lista por baixo
/// enquanto cada uma chega.
///
/// A lista do mapa traz só a miniatura da capa e o total; a foto inteira é
/// baixada aqui, uma de cada vez, quando a pessoa abre a oferta. Sem o
/// endereço da API (fora do app) ou sem foto nenhuma, fica como era: a capa
/// que veio, ou o desenho.
class FotosDoAnuncio extends StatelessWidget {
  const FotosDoAnuncio({super.key, required this.oferta});

  final Oferta oferta;

  @override
  Widget build(BuildContext context) {
    final api = AppScope.maybeOf(context)?.client.baseUrl;
    final total = oferta.quantasFotos;
    if (api == null || total <= 0) {
      return FotoDaOferta(
        fonte: oferta.fotos.isEmpty ? null : oferta.fotos.first,
        indice: oferta.fotos.isEmpty ? null : 1,
        total: oferta.fotos.isEmpty ? null : total,
      );
    }
    return GaleriaDaOferta(
      fotos: [
        for (var i = 0; i < total; i++)
          (
            inteira: '$api${oferta.caminhoDaFoto(i)}',
            miniatura: oferta.miniaturaDa(i),
          ),
      ],
    );
  }
}

/// "Denunciar anúncio": o caminho para o aviso de conteúdo impróprio, golpe ou
/// anúncio falso, pedido pelas lojas.
class _Denunciar extends StatelessWidget {
  const _Denunciar({required this.oferta});

  final Oferta oferta;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Center(
      child: JPressable(
        onTap: () => unawaited(
          mostrarDenuncia(
            context,
            tipo: TipoDeDenuncia.anuncio,
            referencia:
                'Anúncio #${oferta.id} · ${oferta.titulo} · '
                '${oferta.geradorNome}',
            trecho: oferta.observacoes,
          ),
        ),
        semanticLabel: 'Denunciar anúncio',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.flag_outlined, size: 16, color: p.fg2),
              const SizedBox(width: 4),
              Text(
                'Denunciar anúncio',
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Acoes extends StatelessWidget {
  const _Acoes({required this.card});

  final OfertaCard card;

  @override
  Widget build(BuildContext context) {
    final oferta = card.oferta;
    if (card._ehMinha) {
      return const JBanner(
        tone: JTone.info,
        text: 'Este anúncio é seu e está visível para compradores.',
      );
    }
    if (!oferta.disponivelParaCompra) {
      return const JBanner(
        tone: JTone.neutral,
        text: 'Esta oferta já está em negociação com outro comprador.',
      );
    }
    if (!card._podeComprar) {
      return const JBanner(
        tone: JTone.neutral,
        text: 'Para comprar ou propor, a conta precisa do papel de comprador.',
      );
    }
    final modelo = oferta.modeloPreco;
    final preco = oferta.precoCentavos;
    final comprar = modelo.temPreco && preco != null
        ? JButton(
            'Comprar por ${brl(preco)}',
            size: JButtonSize.capsule,
            onPressed: card.aoComprar == null
                ? null
                : () => card.aoComprar!(oferta),
          )
        : null;
    final propor = modelo.aceitaProposta
        ? JButton(
            'Enviar proposta',
            kind: comprar == null ? JButtonKind.primary : JButtonKind.alt,
            size: JButtonSize.capsule,
            onPressed: card.aoPropor == null
                ? null
                : () => card.aoPropor!(oferta),
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Dois botões ficam um sobre o outro: lado a lado, "Comprar por
        // R$ 2.220,00" e "Enviar proposta" não cabem na largura do celular e
        // viram reticências.
        if (comprar != null) comprar,
        if (comprar != null && propor != null) const SizedBox(height: 8),
        if (propor != null) propor,
        if (modelo.temPreco)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'O vendedor tem 48 h para aceitar a compra.',
              textAlign: TextAlign.center,
              style: AppTypography.bodySmall.copyWith(color: context.j.fg2),
            ),
          ),
      ],
    );
  }
}

/// Linha de oferta para listas (mapa, busca, bolha): quadrinho do material,
/// título, vendedor, e à direita o preço do lote com o por quilo estimado e a
/// distância.
class OfertaRow extends StatelessWidget {
  const OfertaRow({
    super.key,
    required this.oferta,
    this.distanciaKm,
    this.onTap,
    this.subtitulo,
  });

  final Oferta oferta;
  final double? distanciaKm;
  final VoidCallback? onTap;

  /// Troca o vendedor, que é o que a linha mostra por padrão (na ficha da
  /// empresa o vendedor é sempre o mesmo, e repetir o nome seria ruído).
  final String? subtitulo;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final cat = oferta.categoriaPrincipal;
    final preco = oferta.precoCentavos;
    final km = distanciaKm == null
        ? null
        : '${distanciaKm!.round().clamp(1, 9999)} km';
    final lado = <Widget>[
      if (preco != null && oferta.modeloPreco.temPreco)
        Text(
          brl(preco, comCentavos: false),
          style: AppTypography.callout.copyWith(
            color: p.fg,
            fontVariations: const [FontVariation('wght', 600)],
          ),
        )
      else
        Text(
          'Proposta',
          style: AppTypography.callout.copyWith(
            color: p.fg,
            fontVariations: const [FontVariation('wght', 600)],
          ),
        ),
      if (oferta.textoPorKg != null && oferta.modeloPreco.temPreco)
        Text(
          oferta.textoPorKg!,
          style: AppTypography.pill.copyWith(
            color: p.fg2,
            fontVariations: const [FontVariation('wght', 400)],
          ),
        ),
      if (km != null)
        Text(
          km,
          style: AppTypography.pill.copyWith(
            color: p.fg2,
            fontVariations: const [FontVariation('wght', 400)],
          ),
        ),
    ];
    return JRow(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      leading: JTile(
        icon: cat.icone,
        background: coresDoMaterial(p, cat.tipo).fundo,
        foreground: coresDoMaterial(p, cat.tipo).cor,
      ),
      title: oferta.titulo,
      subtitle: subtitulo ?? oferta.geradorNome,
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: lado,
      ),
      onTap: onTap,
    );
  }
}
