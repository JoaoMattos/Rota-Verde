import 'package:flutter/material.dart';

import 'tiles.dart';

/// Categoria de material, como o servidor a escreve (`MaterialCategoria`), com
/// o nome na tela, o ícone e a cor da miniatura.
enum MaterialCat {
  plastico(
    'plastico',
    'Plástico',
    Icons.recycling_rounded,
    JMaterialKind.plastico,
  ),
  papel('papel', 'Papel', Icons.description_rounded, JMaterialKind.papel),
  papelao('papelao', 'Papelão', Icons.inventory_2_rounded, JMaterialKind.papel),
  vidro('vidro', 'Vidro', Icons.wine_bar_rounded, JMaterialKind.vidro),
  metal('metal', 'Metal', Icons.hardware_rounded, JMaterialKind.metal),
  oleo('oleo', 'Óleo', Icons.oil_barrel_rounded, JMaterialKind.metal),
  eletronico(
    'eletronico',
    'Eletrônico',
    Icons.memory_rounded,
    JMaterialKind.metal,
  ),
  organico(
    'organico',
    'Orgânico',
    Icons.compost_rounded,
    JMaterialKind.organico,
  ),
  outro('outro', 'Outro', Icons.category_rounded, JMaterialKind.metal);

  const MaterialCat(this.codigo, this.label, this.icone, this.tipo);

  /// Valor que a API usa (`plastico`, `papelao`…).
  final String codigo;
  final String label;
  final IconData icone;
  final JMaterialKind tipo;

  /// Categoria desconhecida cai em "Outro", em vez de derrubar a lista.
  static MaterialCat doCodigo(String? codigo) => MaterialCat.values.firstWhere(
    (c) => c.codigo == codigo?.toLowerCase(),
    orElse: () => MaterialCat.outro,
  );
}
