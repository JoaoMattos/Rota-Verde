import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../theme/app_spacing.dart';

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
        builder: (context, wakingUp, _) => wakingUp
            ? Material(
                color: Theme.of(context).colorScheme.surfaceContainer,
                child: const SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      children: [
                        Text(
                          'Acordando o servidor. A primeira conexão pode demorar um pouco.',
                          semanticsLabel:
                              'Acordando o servidor. Aguarde a conexão.',
                        ),
                        SizedBox(height: AppSpacing.sm),
                        LinearProgressIndicator(),
                      ],
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      ),
      Expanded(child: child),
    ],
  );
}
