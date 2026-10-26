import 'package:flutter/widgets.dart';

import '../models/modos.dart';

/// O que uma aba pode pedir ao shell: trocar de aba (o vazio de Comprar leva ao
/// Mapa, por exemplo) e mostrar um selo de pendências no ícone dela. As folhas
/// que sobem por cima do shell não enxergam este escopo: quem as abre passa o
/// que elas precisam como função.
///
/// Diz também qual aba está na frente. As abas ficam todas vivas num
/// `IndexedStack`, que (por manter a animação) não desliga o `TickerMode` das
/// escondidas, então é por aqui que uma aba sabe se está à vista: para não
/// buscar dados escondida e para ler de novo quando a pessoa volta a ela.
class NavegacaoDoShell extends InheritedWidget {
  const NavegacaoDoShell({
    super.key,
    required this.irPara,
    required super.child,
    this.definirSelo = _semSelo,
    this.abaAtiva,
    this.temAba = _temQualquerAba,
  });

  /// Seleciona a aba [aba] do modo ativo, se ela existir nele.
  final void Function(AbaId aba) irPara;

  /// A aba [aba] existe no modo ativo (a transportadora não tem Comprar, por
  /// exemplo). Quem vai mandar a pessoa para uma aba confere antes, para não
  /// fechar uma tela e não levar a lugar nenhum.
  final bool Function(AbaId aba) temAba;

  /// Mostra [quantidade] no selo da aba [aba]; zero esconde o selo.
  final void Function(AbaId aba, int quantidade) definirSelo;

  /// A aba que está na frente, ou `null` quando quem monta o escopo não diz
  /// (testes de uma tela solta): aí toda aba conta como à vista.
  final AbaId? abaAtiva;

  /// [aba] está à vista.
  bool estaAtiva(AbaId aba) => abaAtiva == null || abaAtiva == aba;

  static void _semSelo(AbaId aba, int quantidade) {}

  static bool _temQualquerAba(AbaId aba) => true;

  static NavegacaoDoShell? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NavegacaoDoShell>();

  /// Quem usa [maybeOf] e precisa só saber se a sua aba está à vista, também
  /// quando não há shell por perto.
  static bool abaEstaAtiva(BuildContext context, AbaId aba) =>
      maybeOf(context)?.estaAtiva(aba) ?? true;

  @override
  bool updateShouldNotify(NavegacaoDoShell oldWidget) =>
      abaAtiva != oldWidget.abaAtiva;
}
