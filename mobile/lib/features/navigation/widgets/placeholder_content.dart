import 'package:flutter/material.dart';
import '../../../core/theme/app_spacing.dart';

/// Conteúdo provisório de uma seção ainda sem tela própria.
///
/// Guarda um contador em `State`, de propósito: é o que prova, em teste,
/// que o `IndexedStack` do `NavigationShell` preserva o estado de uma aba
/// ao alternar para outra — um `Navigator` por aba recarregaria a tela e
/// perderia o valor.
class PlaceholderContent extends StatefulWidget {
  const PlaceholderContent({super.key, required this.titulo, required this.icone});

  final String titulo;
  final IconData icone;

  @override
  State<PlaceholderContent> createState() => _PlaceholderContentState();
}

class _PlaceholderContentState extends State<PlaceholderContent> {
  int _contador = 0;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final cores = Theme.of(context).colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(widget.icone, size: 48, color: cores.primary),
            const SizedBox(height: AppSpacing.md),
            Text(widget.titulo, style: textos.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            Text('Em construção nas próximas tarefas.', style: textos.bodyMedium),
            const SizedBox(height: AppSpacing.md),
            Text('Contador: $_contador', style: textos.bodySmall),
            const SizedBox(height: AppSpacing.sm),
            FilledButton(
              onPressed: () => setState(() => _contador++),
              child: const Text('Incrementar'),
            ),
          ],
        ),
      ),
    );
  }
}
