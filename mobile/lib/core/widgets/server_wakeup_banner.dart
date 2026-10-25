import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../theme/app_typography.dart';
import '../theme/j_palette.dart';

/// Faixa que avisa "Acordando o servidor" na primeira chamada, e de novo
/// sempre que o servidor passou 14 minutos sem contato (a Render dorme aos 15).
class ServerWakeupBanner extends StatelessWidget {
  const ServerWakeupBanner({
    super.key,
    required this.client,
    required this.child,
  });

  final ApiClient client;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ValueListenableBuilder<bool>(
        valueListenable: client.wakingUp,
        builder: (context, wakingUp, _) {
          if (!wakingUp) return const SizedBox.shrink();
          final p = context.j;
          return Material(
            color: p.card,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Acordando o servidor. A primeira conexão pode demorar um pouco.',
                      semanticsLabel:
                          'Acordando o servidor. Aguarde a conexão.',
                      style: AppTypography.bodyMedium.copyWith(color: p.fg),
                    ),
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(),
                  ],
                ),
              ),
            ),
          );
        },
      ),
      Expanded(child: child),
    ],
  );
}
