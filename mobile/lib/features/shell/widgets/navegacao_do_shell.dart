import 'package:flutter/widgets.dart';

import '../models/modos.dart';

/// O que uma aba pode pedir ao shell: trocar de aba (o vazio de Comprar leva ao
/// Mapa, por exemplo) e mostrar um selo de pendências no ícone dela. As folhas
/// que sobem por cima do shell não enxergam este escopo: quem as abre passa o
/// que elas precisam como função.
class NavegacaoDoShell extends InheritedWidget {
  const NavegacaoDoShell({
    super.key,
    required this.irPara,
    required super.child,
    this.definirSelo = _semSelo,
  });

  /// Seleciona a aba [aba] do modo ativo, se ela existir nele.
  final void Function(AbaId aba) irPara;

  /// Mostra [quantidade] no selo da aba [aba]; zero esconde o selo.
  final void Function(AbaId aba, int quantidade) definirSelo;

  static void _semSelo(AbaId aba, int quantidade) {}

  static NavegacaoDoShell? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NavegacaoDoShell>();

  @override
  bool updateShouldNotify(NavegacaoDoShell oldWidget) => false;
}
