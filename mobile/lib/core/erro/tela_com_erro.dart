import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_typography.dart';
import '../theme/j_palette.dart';

/// O que aparece no lugar de um trecho de tela que quebrou (tela 12.7).
///
/// Sem isto o Flutter mostra uma caixa cinza em produção (vermelha em
/// desenvolvimento). Como ele troca **só o trecho que quebrou**, o resto do
/// aplicativo (a barra de abas, a navegação) continua funcionando, e a pessoa
/// sai da tela em vez de ficar presa.
///
/// A pessoa pode copiar os detalhes para mandar à equipe; **nada é enviado
/// sozinho**. Em desenvolvimento o erro também aparece na tela.
class TelaComErro extends StatefulWidget {
  const TelaComErro({super.key, required this.erro, this.pilha});

  final Object erro;
  final StackTrace? pilha;

  @override
  State<TelaComErro> createState() => _TelaComErroState();
}

class _TelaComErroState extends State<TelaComErro> {
  bool _copiou = false;

  String get _detalhes =>
      '${widget.erro}${widget.pilha == null ? '' : '\n\n${widget.pilha}'}';

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: _detalhes));
    if (mounted) setState(() => _copiou = true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    // Pode ser montada acima de qualquer coisa (até acima do MaterialApp): não
    // conta com nenhuma ancestral além do que ela mesma põe.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: p.bg,
        child: LayoutBuilder(
          builder: (context, caixa) {
            // Num espaço pequeno (um selo, um cartão) o texto não cabe: só o
            // ícone, para o erro não vazar do lugar dele.
            if (caixa.maxWidth < 200 || caixa.maxHeight < 150) {
              return Center(
                child: Icon(Icons.error_outline_rounded, color: p.fg3),
              );
            }
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline_rounded, size: 48, color: p.fg3),
                    const SizedBox(height: 10),
                    Text(
                      'Algo deu errado nesta tela',
                      textAlign: TextAlign.center,
                      style: AppTypography.titleLarge.copyWith(color: p.fg),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'O Rota Verde não conseguiu mostrar este trecho. Volte e '
                      'tente de novo: o resto do aplicativo continua '
                      'funcionando.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                    ),
                    if (kDebugMode) ...[
                      const SizedBox(height: 12),
                      Text(
                        '${widget.erro}',
                        textAlign: TextAlign.center,
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodySmall.copyWith(color: p.bad),
                      ),
                    ],
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: _copiou ? null : () => unawaited(_copiar()),
                      child: Text(
                        _copiou ? 'Detalhes copiados' : 'Copiar os detalhes',
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
