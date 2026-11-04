import 'dart:async';

import 'package:flutter/material.dart';

import '../data/secao.dart';
import 'anuncio_detalhe_screen.dart';
import 'conta_detalhe_screen.dart';
import 'pedido_detalhe_screen.dart';

/// Abre a tela a que um nome ou número do painel leva: a conta, o anúncio ou o
/// pedido. Por cima da tela atual, para o "voltar" trazer a pessoa de volta.
void abrirLinkAdmin(BuildContext context, LinkAdmin link) {
  unawaited(
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => switch (link.destino) {
          DestinoDoLink.pedido => PedidoDetalheScreen(id: link.id),
          DestinoDoLink.anuncio => AnuncioDetalheScreen(id: link.id),
          DestinoDoLink.conta => ContaDetalheScreen(id: link.id),
        },
      ),
    ),
  );
}
