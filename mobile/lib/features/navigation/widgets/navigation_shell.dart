import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/api/api_exceptions.dart';
import '../../../core/api/models/user.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/environment_badge.dart';
import '../../../core/widgets/theme_mode_selector.dart';
import '../../auth/presentation/controllers/auth_controller.dart';
import '../controllers/navigation_controller.dart';
import '../models/nav_destination.dart';
import 'app_drawer.dart';
import 'placeholder_content.dart';

/// O layout único do aplicativo autenticado: uma `AppBar`, um `IndexedStack`
/// que preserva o estado de cada aba, uma `NavigationBar` com os destinos do
/// papel ativo e um `Drawer` com os destinos comuns aos três papéis.
///
/// Substitui os dois layouts que a web mantinha separados — aqui os três
/// papéis (gerador, comprador, transportadora) compartilham a mesma casca e
/// só trocam a lista de destinos.
class NavigationShell extends StatefulWidget {
  const NavigationShell({
    super.key,
    required this.user,
    required this.roles,
    required this.themeController,
    required this.authController,
  });

  final User user;
  final List<UserRole> roles;
  final ThemeController themeController;
  final AuthController authController;

  @override
  State<NavigationShell> createState() => _NavigationShellState();
}

class _NavigationShellState extends State<NavigationShell> {
  late final NavigationController _navController;
  List<NavDestination> _bottomDestinations = const [];
  String? _erroDePapel;
  UserRole? _papelAtivo;

  /// Os papeis que fazem sentido oferecer no seletor "Atuando como".
  ///
  /// `cooperativa` SAI da lista quando a conta tem outro papel. O servidor
  /// concede a cooperativa `['cooperativa', 'comprador', 'transportadora']`,
  /// e `cooperativa` em si nao tem telas de trabalho: a barra dela e so
  /// Inicio e Mais. Antes, como `roles.first` e justamente `cooperativa`, a
  /// pessoa abria o app numa barra quase vazia e precisava descobrir o
  /// seletor sozinha para comprar ou transportar — e o seletor ainda a
  /// oferecia de volta para a barra vazia.
  ///
  /// Se `cooperativa` for o UNICO papel, ele fica: e melhor uma barra curta
  /// do que nenhuma.
  List<UserRole> get _papeisSelecionaveis {
    final unicos = widget.roles.toSet().toList();
    final operacionais = unicos
        .where((papel) => papel != UserRole.cooperativa)
        .toList();
    return operacionais.isEmpty ? unicos : operacionais;
  }

  /// Chave por usuario: dois logins no mesmo aparelho nao herdam a escolha
  /// um do outro.
  String get _chaveDoPapel => 'navegacao.papel_ativo.${widget.user.id}';

  @override
  void didUpdateWidget(covariant NavigationShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.id != widget.user.id ||
        !listEquals(oldWidget.roles, widget.roles)) {
      final trocouUsuario = oldWidget.user.id != widget.user.id;
      if (trocouUsuario) _papelAtivo = null;
      _resolverDestinos();
      _navController.reset();
      if (trocouUsuario) unawaited(_restaurarPapelSalvo());
    }
  }

  @override
  void initState() {
    super.initState();
    _navController = NavigationController();
    _resolverDestinos();
    unawaited(_restaurarPapelSalvo());
  }

  /// Volta ao papel em que a pessoa estava da ultima vez.
  ///
  /// Sem isto, toda abertura do app recomecava no primeiro papel, e quem
  /// trabalha como transportadora teria de trocar o seletor todo dia.
  /// Um valor salvo que a conta nao tem mais e ignorado em silencio: o
  /// servidor e quem manda nos papeis, e a preferencia nao pode ressuscitar
  /// um papel retirado.
  Future<void> _restaurarPapelSalvo() async {
    final usuario = widget.user.id;
    try {
      final prefs = await SharedPreferences.getInstance();
      final salvo = prefs.getString(_chaveDoPapel);
      if (!mounted || usuario != widget.user.id || salvo == null) return;
      final papel = _papeisSelecionaveis
          .where((p) => p.name == salvo)
          .firstOrNull;
      if (papel == null || papel == _papelAtivo) return;
      setState(() {
        _papelAtivo = papel;
        _resolverDestinos();
        _navController.reset();
      });
    } on Exception {
      // Preferencia e conforto, nao requisito: falhar aqui mantem o papel
      // padrao, que ja e utilizavel.
    }
  }

  Future<void> _salvarPapel(UserRole papel) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_chaveDoPapel, papel.name);
    } on Exception {
      // Idem: sem persistencia a troca continua valendo nesta sessao.
    }
  }

  /// Resolve os destinos do papel ativo sem derrubar o aplicativo: um papel
  /// desconhecido vira uma tela de erro explícita, não uma exceção não
  /// tratada em `initState`.
  void _resolverDestinos() {
    _erroDePapel = null;
    try {
      if (widget.roles.isEmpty) throw UnknownRoleException('ausente');
      final selecionaveis = _papeisSelecionaveis;
      if (!selecionaveis.contains(_papelAtivo)) {
        _papelAtivo = selecionaveis.first;
      }
      _bottomDestinations = NavCatalog.bottomDestinationsFor(_papelAtivo!);
    } on UnknownRoleException catch (erro) {
      _erroDePapel = erro.message;
    }
  }

  void _trocarPapel(UserRole? papel) {
    if (papel == null || !_papeisSelecionaveis.contains(papel)) return;
    setState(() {
      _papelAtivo = papel;
      _resolverDestinos();
      _navController.reset();
    });
    unawaited(_salvarPapel(papel));
  }

  @override
  void dispose() {
    _navController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_erroDePapel != null) {
      return _ErroDePapel(
        mensagem: _erroDePapel!,
        authController: widget.authController,
      );
    }

    return ListenableBuilder(
      listenable: _navController,
      builder: (context, _) {
        final indice = _navController.currentIndex;
        final ativo = _bottomDestinations[indice];

        return PopScope(
          canPop: !_navController.canGoBack,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _navController.goBack();
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(ativo.label),
              bottom: _papeisSelecionaveis.length > 1
                  ? PreferredSize(
                      preferredSize: const Size.fromHeight(56),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        child: Row(
                          children: [
                            const Text('Atuando como: '),
                            Expanded(
                              child: DropdownButton<UserRole>(
                                value: _papelAtivo,
                                isExpanded: true,
                                onChanged: _trocarPapel,
                                items: [
                                  for (final papel in _papeisSelecionaveis)
                                    DropdownMenuItem(
                                      value: papel,
                                      child: Text(papel.label),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : null,
              actions: [
                const EnvironmentBadge(),
                const SizedBox(width: AppSpacing.sm),
                ThemeModeSelector(controller: widget.themeController),
                const SizedBox(width: AppSpacing.xs),
              ],
            ),
            drawer: AppDrawer(
              user: widget.user,
              themeController: widget.themeController,
              authController: widget.authController,
            ),
            body: IndexedStack(
              key: ValueKey((widget.user.id, _papelAtivo)),
              index: indice,
              children: [
                for (final destino in _bottomDestinations)
                  PlaceholderContent(
                    titulo: destino.label,
                    icone: destino.icon,
                  ),
              ],
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: indice,
              onDestinationSelected: _navController.selectTab,
              destinations: [
                for (final destino in _bottomDestinations)
                  NavigationDestination(
                    icon: Icon(destino.icon),
                    selectedIcon: Icon(destino.selectedIcon ?? destino.icon),
                    label: destino.label,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Tela cheia para um papel que o catálogo de navegação não reconhece.
///
/// `AuthState.authenticated` já recusa um usuário sem papel válido (ver
/// `auth_controller.dart`), então este caminho só é alcançado se o catálogo
/// de destinos ficar dessincronizado de `UserRole` — e quando acontecer, deve
/// ser visível, não uma tela em branco.
class _ErroDePapel extends StatelessWidget {
  const _ErroDePapel({required this.mensagem, required this.authController});

  final String mensagem;
  final AuthController authController;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final cores = Theme.of(context).colorScheme;

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: cores.error),
              const SizedBox(height: AppSpacing.md),
              Text(
                mensagem,
                style: textos.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: authController.logout,
                child: const Text('Sair'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
