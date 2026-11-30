import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_scope.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../data/denuncia.dart';

/// Denunciar um conteúdo de outra pessoa (mensagem, conversa, anúncio ou
/// empresa). Pedido pela Apple (diretriz 1.2) e pela Google para todo app com
/// conteúdo de usuário.
///
/// A pessoa escolhe o motivo e, se quiser, escreve mais. O aplicativo abre o
/// aplicativo de e-mail dela com a denúncia pronta para a equipe: **ela confere
/// e envia**, e a folha diz isso. Sem aplicativo de e-mail, o texto vai para a
/// área de transferência. Devolve `true` quando o e-mail foi aberto.
Future<bool> mostrarDenuncia(
  BuildContext context, {
  required TipoDeDenuncia tipo,
  required String referencia,
  String? trecho,
}) async {
  final p = context.j;
  final enviou = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: p.dim,
    builder: (_) =>
        DenunciaSheet(tipo: tipo, referencia: referencia, trecho: trecho),
  );
  return enviou ?? false;
}

class DenunciaSheet extends StatefulWidget {
  const DenunciaSheet({
    super.key,
    required this.tipo,
    required this.referencia,
    this.trecho,
  });

  final TipoDeDenuncia tipo;
  final String referencia;
  final String? trecho;

  @override
  State<DenunciaSheet> createState() => _DenunciaSheetState();
}

class _DenunciaSheetState extends State<DenunciaSheet> {
  final _detalhes = TextEditingController();
  MotivoDaDenuncia? _motivo;
  bool _abrindo = false;

  /// Nenhum aplicativo de e-mail abriu: o texto foi copiado e a folha mostra
  /// isso, em vez de fechar como se tivesse dado certo.
  bool _copiou = false;

  @override
  void dispose() {
    _detalhes.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final motivo = _motivo;
    if (motivo == null || _abrindo) return;
    final servicos = AppScope.of(context);
    final conta = servicos.auth.state.user;
    final denuncia = Denuncia(
      tipo: widget.tipo,
      motivo: motivo,
      referencia: widget.referencia,
      trecho: widget.trecho,
      detalhes: _detalhes.text,
      denuncianteId: conta?.id ?? 0,
      denuncianteNome: conta?.nomeCompleto ?? 'conta não identificada',
    );
    setState(() => _abrindo = true);
    final abriu = await servicos.abridorDeLinks.abrir(denuncia.mailto);
    if (!mounted) return;
    if (abriu) {
      Navigator.of(context).pop(true);
      return;
    }
    await Clipboard.setData(ClipboardData(text: denuncia.textoCompleto));
    if (mounted) {
      setState(() {
        _abrindo = false;
        _copiou = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final altura = MediaQuery.sizeOf(context).height;
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      padding: EdgeInsets.only(bottom: teclado),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: altura * 0.9),
        child: JSheetSurface(
          child: SingleChildScrollView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                JSheetHeader(
                  title: widget.tipo.titulo,
                  subtitle: widget.referencia,
                  onClose: () => Navigator.of(context).pop(false),
                ),
                const SizedBox(height: 4),
                Text(
                  'Escolha o motivo. Abrimos o seu aplicativo de e-mail com a '
                  'denúncia pronta para a equipe do Rota Verde '
                  '(${AppConfig.emailDeContato}). Falta só você enviar.',
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
                const SizedBox(height: 12),
                JCells(
                  children: [
                    for (final m in MotivoDaDenuncia.values)
                      JRow(
                        leading: Icon(
                          _motivo == m
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: _motivo == m ? p.tint : p.fg3,
                        ),
                        title: m.rotulo,
                        onTap: _abrindo
                            ? null
                            : () => setState(() {
                                _motivo = m;
                                _copiou = false;
                              }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                JFieldGroup(
                  children: [
                    JTextField(
                      label: 'Detalhes (opcional)',
                      controller: _detalhes,
                      maxLines: 3,
                      maxLength: 500,
                      enabled: !_abrindo,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                  ],
                ),
                if (_copiou) ...[
                  const SizedBox(height: 12),
                  const JBanner(
                    tone: JTone.warn,
                    title: 'Não encontramos um aplicativo de e-mail',
                    text:
                        'Copiamos o texto da denúncia. Cole num e-mail para '
                        '${AppConfig.emailDeContato}.',
                  ),
                ],
                const SizedBox(height: 14),
                if (_copiou)
                  JButton(
                    'Fechar',
                    kind: JButtonKind.alt,
                    size: JButtonSize.capsule,
                    onPressed: () => Navigator.of(context).pop(false),
                  )
                else
                  JButton(
                    'Enviar por e-mail',
                    size: JButtonSize.capsule,
                    loading: _abrindo,
                    onPressed: _motivo == null
                        ? null
                        : () => unawaited(_enviar()),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
