import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';

/// Em que "casa" do aplicativo a pessoa está. Cada modo tem a sua barra de
/// abas, como no desenho J:
///
/// - **empresa**: quem anuncia e/ou compra resíduo (Mapa, Comprar, Vender,
///   Mensagens, Mais). Comprar e Vender são abas **separadas** e cada uma só
///   aparece para quem tem o papel (decisão do João em 25/10/2026: "nem sempre
///   o usuário que compra é o que vende").
/// - **transportadora**: Mapa, Fretes, Rota, Mensagens, Mais.
/// - **admin**: Torre, Pedidos, Contas, Dinheiro, Mais. Como na web, o painel
///   **substitui** o aplicativo de usuário: administrador não tem coleta, rota
///   nem proposta.
enum Modo {
  empresa,
  transportadora,
  admin;

  String get label => switch (this) {
    empresa => 'Empresa',
    transportadora => 'Transportadora',
    admin => 'Administrador',
  };
}

/// Identifica cada aba, para a tela certa ser montada no lugar certo.
enum AbaId {
  mapa,
  comprar,
  vender,
  fretes,
  rota,
  mensagens,
  mais,
  torre,
  pedidos,
  contas,
  dinheiro,
}

/// Uma aba da barra inferior: rótulo de uma palavra e ícone nas duas formas
/// (contorno quando solta, cheio quando ativa).
@immutable
class AbaSpec {
  const AbaSpec(this.id, this.label, this.icon, this.selectedIcon);

  final AbaId id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  static const mapa = AbaSpec(
    AbaId.mapa,
    'Mapa',
    Icons.map_outlined,
    Icons.map_rounded,
  );
  static const comprar = AbaSpec(
    AbaId.comprar,
    'Comprar',
    Icons.shopping_bag_outlined,
    Icons.shopping_bag_rounded,
  );
  static const vender = AbaSpec(
    AbaId.vender,
    'Vender',
    Icons.sell_outlined,
    Icons.sell_rounded,
  );
  static const fretes = AbaSpec(
    AbaId.fretes,
    'Fretes',
    Icons.local_shipping_outlined,
    Icons.local_shipping_rounded,
  );
  static const rota = AbaSpec(
    AbaId.rota,
    'Rota',
    Icons.route_outlined,
    Icons.route_rounded,
  );
  static const mensagens = AbaSpec(
    AbaId.mensagens,
    'Mensagens',
    Icons.forum_outlined,
    Icons.forum_rounded,
  );
  static const mais = AbaSpec(
    AbaId.mais,
    'Mais',
    Icons.more_horiz_rounded,
    Icons.more_horiz_rounded,
  );
  static const torre = AbaSpec(
    AbaId.torre,
    'Torre',
    Icons.radar_outlined,
    Icons.radar_rounded,
  );
  static const pedidos = AbaSpec(
    AbaId.pedidos,
    'Pedidos',
    Icons.receipt_long_outlined,
    Icons.receipt_long_rounded,
  );
  static const contas = AbaSpec(
    AbaId.contas,
    'Contas',
    Icons.groups_outlined,
    Icons.groups_rounded,
  );
  static const dinheiro = AbaSpec(
    AbaId.dinheiro,
    'Dinheiro',
    Icons.payments_outlined,
    Icons.payments_rounded,
  );
}

/// Os modos que a conta pode usar, na ordem em que o primeiro é o inicial.
///
/// O servidor manda nos papéis: um papel que a conta não tem não abre modo
/// nenhum. `admin` sozinho encerra a conversa (o painel substitui o app).
List<Modo> modosDaConta(Iterable<UserRole> roles) {
  final papeis = roles.toSet();
  if (papeis.contains(UserRole.admin)) return const [Modo.admin];
  final modos = <Modo>[];
  final empresa = papeis.any(
    (p) =>
        p == UserRole.gerador ||
        p == UserRole.comprador ||
        p == UserRole.cooperativa,
  );
  if (empresa) modos.add(Modo.empresa);
  if (papeis.contains(UserRole.transportadora)) modos.add(Modo.transportadora);
  return modos;
}

/// A barra de abas de um modo, para os papéis da conta.
List<AbaSpec> abasDoModo(Modo modo, Iterable<UserRole> roles) {
  final papeis = roles.toSet();
  return switch (modo) {
    Modo.empresa => [
      AbaSpec.mapa,
      if (papeis.contains(UserRole.comprador)) AbaSpec.comprar,
      if (papeis.contains(UserRole.gerador)) AbaSpec.vender,
      AbaSpec.mensagens,
      AbaSpec.mais,
    ],
    Modo.transportadora => const [
      AbaSpec.mapa,
      AbaSpec.fretes,
      AbaSpec.rota,
      AbaSpec.mensagens,
      AbaSpec.mais,
    ],
    Modo.admin => const [
      AbaSpec.torre,
      AbaSpec.pedidos,
      AbaSpec.contas,
      AbaSpec.dinheiro,
      AbaSpec.mais,
    ],
  };
}
