import 'package:flutter/material.dart';

import '../../../core/theme/j_palette.dart';
import '../data/aviso.dart';

/// O ícone e as cores de uma categoria de aviso (o quadradinho da linha, da
/// preferência e do banner). Sem categoria (um tipo que o app não conhece),
/// um sino neutro.
({IconData icone, Color fundo, Color texto}) estiloDaCategoria(
  JPalette p,
  CategoriaDeAviso? categoria,
) {
  const verdeAzulado = Color(0xFF0E7C86);
  const roxo = Color(0xFF6B3FD0);
  return switch (categoria) {
    CategoriaDeAviso.negocio => (
      icone: Icons.request_quote_rounded,
      fundo: p.blueBg,
      texto: p.blue,
    ),
    CategoriaDeAviso.pagamento => (
      icone: Icons.lock_rounded,
      fundo: p.tintBg,
      texto: p.tint,
    ),
    CategoriaDeAviso.transporte => (
      icone: Icons.local_shipping_rounded,
      fundo: verdeAzulado.withValues(alpha: 0.14),
      texto: verdeAzulado,
    ),
    CategoriaDeAviso.documento => (
      icone: Icons.description_rounded,
      fundo: roxo.withValues(alpha: 0.14),
      texto: roxo,
    ),
    CategoriaDeAviso.mensagem => (
      icone: Icons.forum_rounded,
      fundo: p.fill,
      texto: p.fg2,
    ),
    CategoriaDeAviso.sistema => (
      icone: Icons.shield_rounded,
      fundo: p.warnBg,
      texto: p.warn,
    ),
    null => (icone: Icons.notifications_rounded, fundo: p.fill, texto: p.fg2),
  };
}
