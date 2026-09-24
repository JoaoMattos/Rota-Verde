import 'package:flutter/material.dart';
import '../../../core/api/api_exceptions.dart';
import '../../../core/api/models/user.dart';

/// Identifica, de forma única, cada destino do aplicativo — seja ele um
/// item da barra inferior ou do menu lateral.
enum NavId {
  dashboard,
  cadastrarResiduo,
  propostasRecebidas,
  minhasColetas,
  mapaResiduos,
  minhasCompras,
  propostasEnviadas,
  fretesDisponiveis,
  minhasPropostas,
  minhasRotas,
  mais,
  mensagens,
  relatorios,
  perfil,
  configuracoes,
}

/// Um destino tipado de navegação: ícone, rótulo, identificador e os papéis
/// que podem vê-lo. É a partir de [allowedRoles] que a barra inferior de
/// cada papel nunca mostra uma ação proibida para os outros dois.
@immutable
class NavDestination {
  const NavDestination({
    required this.id,
    required this.label,
    required this.icon,
    required this.allowedRoles,
    this.selectedIcon,
  });

  final NavId id;
  final String label;
  final IconData icon;
  final IconData? selectedIcon;
  final Set<UserRole> allowedRoles;

  bool allowsRole(UserRole role) => allowedRoles.contains(role);

  @override
  bool operator ==(Object other) => other is NavDestination && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Catálogo estático de todos os destinos do aplicativo, organizado por
/// papel (barra inferior) e por uso comum (menu lateral).
class NavCatalog {
  NavCatalog._();

  static const Set<UserRole> _todosOsPapeis = {
    UserRole.gerador,
    UserRole.comprador,
    UserRole.transportadora,
    UserRole.cooperativa,
  };

  // --- Comuns aos três papéis -----------------------------------------
  static const NavDestination dashboard = NavDestination(
    id: NavId.dashboard,
    label: 'Início',
    icon: Icons.dashboard_outlined,
    selectedIcon: Icons.dashboard,
    allowedRoles: _todosOsPapeis,
  );

  static const NavDestination mais = NavDestination(
    id: NavId.mais,
    label: 'Mais',
    icon: Icons.more_horiz_outlined,
    selectedIcon: Icons.more_horiz,
    allowedRoles: _todosOsPapeis,
  );

  // --- Papel Gerador ----------------------------------------------------
  static const NavDestination cadastrarResiduo = NavDestination(
    id: NavId.cadastrarResiduo,
    label: 'Cadastrar Resíduo',
    icon: Icons.add_box_outlined,
    selectedIcon: Icons.add_box,
    allowedRoles: {UserRole.gerador},
  );

  static const NavDestination propostasRecebidas = NavDestination(
    id: NavId.propostasRecebidas,
    label: 'Propostas Recebidas',
    icon: Icons.inbox_outlined,
    selectedIcon: Icons.inbox,
    allowedRoles: {UserRole.gerador},
  );

  static const NavDestination minhasColetas = NavDestination(
    id: NavId.minhasColetas,
    label: 'Minhas Coletas',
    icon: Icons.inventory_2_outlined,
    selectedIcon: Icons.inventory_2,
    allowedRoles: {UserRole.gerador},
  );

  // --- Papel Comprador ----------------------------------------------------
  static const NavDestination mapaResiduos = NavDestination(
    id: NavId.mapaResiduos,
    label: 'Mapa de Resíduos',
    icon: Icons.map_outlined,
    selectedIcon: Icons.map,
    allowedRoles: {UserRole.comprador},
  );

  static const NavDestination minhasCompras = NavDestination(
    id: NavId.minhasCompras,
    label: 'Minhas Compras',
    icon: Icons.shopping_bag_outlined,
    selectedIcon: Icons.shopping_bag,
    allowedRoles: {UserRole.comprador},
  );

  static const NavDestination propostasEnviadas = NavDestination(
    id: NavId.propostasEnviadas,
    label: 'Propostas Enviadas',
    icon: Icons.outbox_outlined,
    selectedIcon: Icons.outbox,
    allowedRoles: {UserRole.comprador},
  );

  // --- Papel Transportadora ---------------------------------------------
  static const NavDestination fretesDisponiveis = NavDestination(
    id: NavId.fretesDisponiveis,
    label: 'Fretes Disponíveis',
    icon: Icons.local_shipping_outlined,
    selectedIcon: Icons.local_shipping,
    allowedRoles: {UserRole.transportadora},
  );

  static const NavDestination minhasPropostas = NavDestination(
    id: NavId.minhasPropostas,
    label: 'Minhas Propostas',
    icon: Icons.assignment_outlined,
    selectedIcon: Icons.assignment,
    allowedRoles: {UserRole.transportadora},
  );

  static const NavDestination minhasRotas = NavDestination(
    id: NavId.minhasRotas,
    label: 'Minhas Rotas',
    icon: Icons.alt_route_outlined,
    selectedIcon: Icons.alt_route,
    allowedRoles: {UserRole.transportadora},
  );

  // --- Somente no menu lateral, comuns aos três papéis -------------------
  static const NavDestination mensagens = NavDestination(
    id: NavId.mensagens,
    label: 'Mensagens',
    icon: Icons.chat_bubble_outline,
    selectedIcon: Icons.chat_bubble,
    allowedRoles: _todosOsPapeis,
  );

  static const NavDestination relatorios = NavDestination(
    id: NavId.relatorios,
    label: 'Relatórios',
    icon: Icons.bar_chart_outlined,
    selectedIcon: Icons.bar_chart,
    allowedRoles: _todosOsPapeis,
  );

  static const NavDestination perfil = NavDestination(
    id: NavId.perfil,
    label: 'Meu Perfil',
    icon: Icons.person_outline,
    selectedIcon: Icons.person,
    allowedRoles: _todosOsPapeis,
  );

  static const NavDestination configuracoes = NavDestination(
    id: NavId.configuracoes,
    label: 'Tema',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
    allowedRoles: _todosOsPapeis,
  );

  static const Map<UserRole, List<NavDestination>> _barraPorPapel = {
    // Cooperativa não implica gerador. Comprar e transportar são papéis
    // adicionais concedidos pelo servidor e selecionados explicitamente.
    UserRole.cooperativa: [dashboard, mais],
    UserRole.gerador: [
      dashboard,
      cadastrarResiduo,
      propostasRecebidas,
      minhasColetas,
      mais,
    ],
    UserRole.comprador: [
      dashboard,
      mapaResiduos,
      minhasCompras,
      propostasEnviadas,
      mais,
    ],
    UserRole.transportadora: [
      dashboard,
      fretesDisponiveis,
      minhasPropostas,
      minhasRotas,
      mais,
    ],
  };

  /// Os até 5 destinos da barra inferior para [papel].
  ///
  /// Lança [UnknownRoleException] para qualquer papel fora dos três
  /// conhecidos, e nunca devolve um destino que [NavDestination.allowsRole]
  /// recusaria — a lista e a permissão vêm da mesma fonte, mas a checagem
  /// fica aqui como rede de segurança caso um dos dois mude sozinho.
  static List<NavDestination> bottomDestinationsFor(UserRole papel) {
    final destinos = _barraPorPapel[papel];
    if (destinos == null) throw UnknownRoleException(papel.toString());
    for (final destino in destinos) {
      if (!destino.allowsRole(papel)) {
        throw UnknownRoleException(papel.toString());
      }
    }
    return destinos;
  }

  /// Destinos do menu lateral: comuns aos três papéis.
  static const List<NavDestination> drawerDestinations = [
    mensagens,
    relatorios,
    perfil,
    configuracoes,
  ];
}
