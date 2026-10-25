import 'package:flutter/widgets.dart';

import '../models/modos.dart';

/// Deixa uma aba pedir ao shell para trocar de aba (o vazio de Comprar leva ao
/// Mapa, por exemplo). As folhas que sobem por cima do shell não enxergam este
/// escopo: quem as abre passa o que elas precisam como função.
class NavegacaoDoShell extends InheritedWidget {
  const NavegacaoDoShell({
    super.key,
    required this.irPara,
    required super.child,
  });

  /// Seleciona a aba [aba] do modo ativo, se ela existir nele.
  final void Function(AbaId aba) irPara;

  static NavegacaoDoShell? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NavegacaoDoShell>();

  @override
  bool updateShouldNotify(NavegacaoDoShell oldWidget) => false;
}
