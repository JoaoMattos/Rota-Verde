import 'package:flutter/material.dart';
import '../theme/theme_controller.dart';

/// Os três botões de tema: claro, escuro e do sistema.
///
/// Tocar num botão troca o tema na hora, sem reiniciar o aplicativo, porque
/// `ThemeController` é `ChangeNotifier` e quem constrói a árvore escuta essa
/// notificação.
class ThemeModeSelector extends StatelessWidget {
  const ThemeModeSelector({super.key, required this.controller});

  final ThemeController controller;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;

    Widget botao(ThemeMode modo, IconData icone, String rotulo) {
      final ativo = controller.themeMode == modo;
      return IconButton(
        tooltip: rotulo,
        icon: Icon(icone, color: ativo ? cores.primary : cores.onSurface),
        onPressed: () async => controller.setThemeMode(modo),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        botao(ThemeMode.light, Icons.light_mode, 'Tema claro'),
        botao(ThemeMode.dark, Icons.dark_mode, 'Tema escuro'),
        botao(ThemeMode.system, Icons.brightness_auto, 'Tema do sistema'),
      ],
    );
  }
}
