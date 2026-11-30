import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/device/seletor_de_foto.dart';
import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../fila/presentation/fila_screen.dart';
import '../../mapa/data/oferta.dart';
import '../data/transacao.dart';
import 'modalidade_textos.dart';
import 'recebimento_controller.dart';

/// Confirmar o recebimento, com a foto do material (tela 4.18), e a tela de
/// compra concluída (4.19).
///
/// Devolve `true` se a compra foi concluída, para a lista recarregar.
Future<bool> mostrarRecebimento(
  BuildContext context, {
  required Oferta oferta,
}) async {
  final servicos = AppScope.of(context);
  final controller = RecebimentoController(
    oferta: oferta,
    compras: servicos.compras,
    seletor: servicos.seletorDeFoto,
    fila: servicos.fila,
  );
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _RecebimentoFolha(controller: controller),
  );
  final concluida = controller.concluida;
  controller.dispose();
  return concluida;
}

class _RecebimentoFolha extends StatefulWidget {
  const _RecebimentoFolha({required this.controller});

  final RecebimentoController controller;

  @override
  State<_RecebimentoFolha> createState() => _RecebimentoFolhaState();
}

class _RecebimentoFolhaState extends State<_RecebimentoFolha> {
  final _peso = TextEditingController();
  final _observacoes = TextEditingController();

  RecebimentoController get c => widget.controller;

  @override
  void dispose() {
    _peso.dispose();
    _observacoes.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    final sim = await confirmarEmFolha(
      context,
      titulo: 'Confirmar o recebimento?',
      texto:
          'O valor que está em custódia é liberado ao vendedor. Isso não pode '
          'ser desfeito.',
      confirmar: 'Confirmar e concluir',
      continuar: 'Voltar',
      destrutiva: false,
    );
    if (!sim || !mounted) return;
    final ok = await c.confirmar(
      pesoTexto: _peso.text,
      observacoes: _observacoes.text,
    );
    if (ok && mounted) {
      showJToast(
        context,
        title: 'Recebimento confirmado',
        text: 'O pagamento foi liberado ao vendedor.',
      );
    } else if (c.naFila && mounted) {
      // Nada foi liberado: a confirmação só foi guardada. O aviso não diz o
      // contrário.
      showJToast(
        context,
        title: 'Guardada na fila',
        text: 'Ela é enviada quando a conexão voltar.',
        tone: JTone.warn,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.94,
        ),
        child: JSheetSurface(
          child: ListenableBuilder(
            listenable: c,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                JSheetHeader(
                  title: c.concluida
                      ? 'Compra concluída'
                      : c.naFila
                      ? 'Confirmação guardada'
                      : 'Confirmar recebimento',
                  subtitle: c.oferta.titulo,
                  onClose: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: c.concluida
                      ? _Concluida(controller: c)
                      : c.naFila
                      ? const _GuardadaNaFila()
                      : _Formulario(
                          controller: c,
                          peso: _peso,
                          observacoes: _observacoes,
                          aoConfirmar: () => unawaited(_confirmar()),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Formulario extends StatelessWidget {
  const _Formulario({
    required this.controller,
    required this.peso,
    required this.observacoes,
    required this.aoConfirmar,
  });

  final RecebimentoController controller;
  final TextEditingController peso;
  final TextEditingController observacoes;
  final VoidCallback aoConfirmar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    final foto = c.foto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const JBanner(
                  tone: JTone.info,
                  text:
                      'A foto do material recebido comprova a entrega, e é ela '
                      'que libera o pagamento da custódia.',
                ),
                const SizedBox(height: 12),
                _Foto(controller: c),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: JButton(
                        foto == null ? 'Tirar foto' : 'Tirar outra',
                        kind: JButtonKind.alt,
                        size: JButtonSize.medium,
                        icon: Icons.photo_camera_rounded,
                        onPressed: c.lendoFoto || c.enviando
                            ? null
                            : () => unawaited(
                                c.escolherFoto(OrigemDaFoto.camera),
                              ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: JButton(
                        'Galeria',
                        kind: JButtonKind.alt,
                        size: JButtonSize.medium,
                        icon: Icons.photo_library_rounded,
                        onPressed: c.lendoFoto || c.enviando
                            ? null
                            : () => unawaited(
                                c.escolherFoto(OrigemDaFoto.galeria),
                              ),
                      ),
                    ),
                  ],
                ),
                if (c.erro != null) ...[
                  const SizedBox(height: 10),
                  JBanner(
                    tone: JTone.bad,
                    text: c.erro!,
                    // Permissão negada: a pessoa a liga de novo nos ajustes
                    // (tela 12.5).
                    action: c.precisaDosAjustes ? 'Abrir os ajustes' : null,
                    onAction: c.precisaDosAjustes
                        ? () => unawaited(
                            AppScope.of(context).ajustes.abrirOsDoApp(),
                          )
                        : null,
                  ),
                ],
                if (c.recusaDaFila != null) ...[
                  const SizedBox(height: 10),
                  JBanner(
                    tone: JTone.bad,
                    title: 'A confirmação guardada foi recusada',
                    text: c.recusaDaFila!,
                  ),
                ],
                const SizedBox(height: 12),
                JFieldGroup(
                  children: [
                    JTextField(
                      label: 'Peso real recebido (kg) · opcional',
                      controller: peso,
                      hint: 'Ex.: 1.184',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    JTextField(
                      label: 'Observações · opcional',
                      controller: observacoes,
                      hint: 'Algum problema com o material?',
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                  child: Text(
                    'Ao confirmar, o valor em custódia é liberado ao vendedor.',
                    style: AppTypography.bodySmall.copyWith(color: p.fg2),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            top: 8,
            bottom: MediaQuery.paddingOf(context).bottom + 12,
          ),
          child: JButton(
            'Confirmar e concluir',
            size: JButtonSize.capsule,
            loading: c.enviando,
            onPressed: c.podeConfirmar ? aoConfirmar : null,
          ),
        ),
      ],
    );
  }
}

/// A foto escolhida, ou o espaço pedindo a foto.
class _Foto extends StatelessWidget {
  const _Foto({required this.controller});

  final RecebimentoController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final foto = controller.foto;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 180,
        child: foto == null
            ? ColoredBox(
                color: p.cell,
                child: Center(
                  child: controller.lendoFoto
                      ? const JLoading()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.photo_camera_rounded,
                              size: 40,
                              color: p.fg3,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Foto do material',
                              style: AppTypography.bodyMedium.copyWith(
                                color: p.fg2,
                              ),
                            ),
                          ],
                        ),
                ),
              )
            : Semantics(
                image: true,
                label: 'Foto do material recebido',
                child: Image.memory(
                  foto.bytes,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  gaplessPlayback: true,
                ),
              ),
      ),
    );
  }
}

/// A confirmação ficou guardada no aparelho, esperando a conexão (telas 12.1 e
/// 12.2). **Não é uma compra concluída**: o pagamento continua em custódia até
/// a confirmação chegar ao servidor, e a tela diz isso sem rodeio.
class _GuardadaNaFila extends StatelessWidget {
  const _GuardadaNaFila();

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.warnBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.cloud_upload_rounded,
                      size: 40,
                      color: p.warn,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Sem conexão. A confirmação e a foto ficaram guardadas '
                  'neste aparelho e são enviadas quando a conexão voltar.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
                const SizedBox(height: 12),
                const JBanner(
                  tone: JTone.warn,
                  text:
                      'O pagamento continua em custódia. Ele só é liberado ao '
                      'vendedor quando a confirmação chegar ao servidor.',
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            top: 8,
            bottom: MediaQuery.paddingOf(context).bottom + 12,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JButton(
                'Ver a fila de ações',
                size: JButtonSize.capsule,
                icon: Icons.cloud_upload_rounded,
                onPressed: () {
                  Navigator.of(context).pop();
                  unawaited(
                    Navigator.of(context).push<void>(
                      MaterialPageRoute(builder: (_) => const FilaScreen()),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              JButton(
                'Fechar',
                kind: JButtonKind.alt,
                size: JButtonSize.capsule,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Compra concluída (tela 4.19): o fechamento linha a linha, como o servidor
/// o gravou.
class _Concluida extends StatelessWidget {
  const _Concluida({required this.controller});

  final RecebimentoController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final t = controller.transacao;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.tintBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 42,
                      color: p.tint,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'A entrega foi confirmada e o pagamento foi liberado ao '
                  'vendedor.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
                if (t != null) ...[
                  const SizedBox(height: 16),
                  _Fechamento(transacao: t),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            top: 8,
            bottom: MediaQuery.paddingOf(context).bottom + 12,
          ),
          child: JButton(
            'Ver minhas compras',
            size: JButtonSize.capsule,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }
}

class _Fechamento extends StatelessWidget {
  const _Fechamento({required this.transacao});

  final TransacaoDaCompra transacao;

  @override
  Widget build(BuildContext context) {
    final t = transacao;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JCells(
          solid: true,
          children: [
            JRow(title: 'Valor do material', value: brl(t.valorCompraCentavos)),
            if (t.tipoLogistica != null)
              JRow(
                title: 'Tipo de entrega',
                value: tituloDaModalidade(t.tipoLogistica!),
              ),
            if (t.freteCobradoCentavos > 0)
              JRow(title: 'Frete', value: brl(t.freteCobradoCentavos)),
            JRow(
              title: 'Taxa da plataforma',
              value: brl(t.comissaoCompradorCentavos),
            ),
            JRow(
              title: 'Total pago',
              trailing: Text(
                brl(t.totalCompradorCentavos),
                style: AppTypography.titleMedium.copyWith(color: context.j.fg),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        JCells(
          solid: true,
          children: [
            JRow(
              title: 'Líquido do vendedor',
              value: brl(t.liquidoVendedorCentavos),
            ),
            if (t.liquidoTransportadoraCentavos > 0)
              JRow(
                title: 'Líquido da transportadora',
                value: brl(t.liquidoTransportadoraCentavos),
              ),
          ],
        ),
      ],
    );
  }
}
