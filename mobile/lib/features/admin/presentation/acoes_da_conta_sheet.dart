import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../data/contas.dart';
import '../data/dados.dart';
import 'acoes_da_conta_controller.dart';

/// Abre a folha de ações de uma conta. Devolve a mensagem do que o servidor fez
/// (para a tela de trás avisar e ler a conta de novo), ou `null` se nada mudou.
Future<String?> mostrarAcoesDaConta(
  BuildContext context, {
  required ContaDetalhe conta,
  required int? usuarioId,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    barrierColor: context.j.dim,
    builder: (_) => AcoesDaContaSheet(conta: conta, usuarioId: usuarioId),
  );
}

/// Suspender ou reativar a conta e trocar os papéis, inclusive o acesso de
/// administrador. As regras que o servidor impõe estão espelhadas aqui
/// ([RegrasDeAcoesDaConta]) só para a pessoa não digitar um motivo à toa; **o
/// servidor continua sendo quem decide**, e tudo fica na trilha de auditoria.
class AcoesDaContaSheet extends StatefulWidget {
  const AcoesDaContaSheet({
    super.key,
    required this.conta,
    required this.usuarioId,
  });

  final ContaDetalhe conta;

  /// Quem está usando o painel (para ele não mexer na própria conta).
  final int? usuarioId;

  @override
  State<AcoesDaContaSheet> createState() => _AcoesDaContaSheetState();
}

class _AcoesDaContaSheetState extends State<AcoesDaContaSheet> {
  AcoesDaContaController? _c;
  late final RegrasDeAcoesDaConta _regras = RegrasDeAcoesDaConta(
    papeisAtuais: widget.conta.papeis,
    ativa: widget.conta.ativa,
    ehVoce: widget.usuarioId != null && widget.usuarioId == widget.conta.id,
  );
  late final Set<String> _escolhidos = widget.conta.papeis.toSet();
  final _motivoSuspensao = TextEditingController();
  final _motivoAdmin = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c ??= AcoesDaContaController(
      api: AppScope.of(context).admin,
      contaId: widget.conta.id,
    );
  }

  @override
  void dispose() {
    _c?.dispose();
    _motivoSuspensao.dispose();
    _motivoAdmin.dispose();
    super.dispose();
  }

  void _alternar(String papel) {
    _c!.esquecerAviso();
    setState(() {
      if (!_escolhidos.remove(papel)) _escolhidos.add(papel);
    });
  }

  Future<void> _suspender() async {
    final ok = await confirmarEmFolha(
      context,
      titulo: 'Suspender ${widget.conta.nome}?',
      texto:
          'A pessoa perde o acesso na próxima ação que fizer. O motivo fica '
          'na trilha de auditoria com o seu nome.',
      confirmar: 'Suspender conta',
      continuar: 'Continuar com acesso',
    );
    if (!ok || !mounted) return;
    final deu = await _c!.suspender(_motivoSuspensao.text);
    if (deu && mounted) Navigator.of(context).pop(_c!.resultado);
  }

  Future<void> _reativar() async {
    final deu = await _c!.reativar();
    if (deu && mounted) Navigator.of(context).pop(_c!.resultado);
  }

  Future<void> _salvarPapeis() async {
    final mexe = _regras.mexeNoAdmin(_escolhidos);
    if (mexe) {
      final concede = _regras.concede(_escolhidos);
      final ok = await confirmarEmFolha(
        context,
        titulo: concede
            ? 'Dar acesso de administrador?'
            : 'Retirar o acesso de administrador?',
        texto: concede
            ? '${widget.conta.nome} passa a ver e mexer em tudo no painel: '
                  'pedidos, contas, dinheiro, logs e auditoria. O motivo fica '
                  'na trilha.'
            : '${widget.conta.nome} perde o painel de administração na '
                  'próxima ação que fizer. O motivo fica na trilha.',
        confirmar: concede ? 'Dar acesso' : 'Retirar acesso',
        continuar: 'Voltar',
        destrutiva: !concede,
      );
      if (!ok || !mounted) return;
    }
    final deu = await _c!.salvarPapeis(
      _regras.papeisParaEnviar(_escolhidos),
      motivo: mexe ? _motivoAdmin.text : null,
      mensagem: _regras.resultadoDosPapeis(_escolhidos),
    );
    if (deu && mounted) Navigator.of(context).pop(_c!.resultado);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: JSheetSurface(
          child: ListenableBuilder(
            listenable: Listenable.merge([c, _motivoSuspensao, _motivoAdmin]),
            builder: (context, _) => SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  JSheetHeader(
                    title: 'Ações da conta',
                    subtitle: widget.conta.nome,
                    onClose: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Cada ação fica na trilha de auditoria com o seu nome.',
                    style: AppTypography.bodySmall.copyWith(color: p.fg2),
                  ),
                  if (c.erro != null) ...[
                    const SizedBox(height: 12),
                    JBanner(
                      tone: JTone.bad,
                      title: 'Não alterado',
                      text: c.erro!,
                    ),
                  ],
                  const SizedBox(height: 16),
                  ..._acesso(c, p),
                  const SizedBox(height: 18),
                  ..._papeis(c, p),
                  SizedBox(height: MediaQuery.paddingOf(context).bottom + 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------- suspender e reativar ----------

  List<Widget> _acesso(AcoesDaContaController c, JPalette p) {
    final r = _regras;
    final titulo = Text(
      'ACESSO À CONTA',
      style: AppTypography.labelSmall.copyWith(color: p.fg2),
    );
    if (r.ehVoce) {
      return [
        titulo,
        const SizedBox(height: 8),
        const JBanner(
          tone: JTone.info,
          text: 'Esta é a sua conta: suspender a si mesmo não é permitido.',
        ),
      ];
    }
    if (!r.ativa) {
      return [
        titulo,
        const SizedBox(height: 8),
        const JBanner(
          tone: JTone.bad,
          title: 'Conta suspensa',
          text: 'Esta pessoa não consegue entrar nem usar a API.',
        ),
        const SizedBox(height: 10),
        JButton(
          'Reativar conta',
          size: JButtonSize.capsule,
          loading: c.enviando == 'situacao',
          onPressed: c.ocupado ? null : () => unawaited(_reativar()),
        ),
      ];
    }
    final motivo = _motivoSuspensao.text;
    return [
      titulo,
      const SizedBox(height: 8),
      JFieldGroup(
        children: [
          JTextField(
            label: 'Motivo da suspensão (obrigatório)',
            hint: 'Ex.: documentos falsos no cadastro; teste encerrado',
            controller: _motivoSuspensao,
            maxLines: 3,
            maxLength: RegrasDeAcoesDaConta.motivoMaximo,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => c.esquecerAviso(),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
        child: Text(
          RegrasDeAcoesDaConta.motivoValido(motivo)
              ? 'Pronto para suspender.'
              : 'Escreva o motivo, com 5 caracteres ou mais.',
          style: AppTypography.bodySmall.copyWith(color: p.fg2),
        ),
      ),
      const SizedBox(height: 10),
      JButton(
        'Suspender conta',
        kind: JButtonKind.danger,
        size: JButtonSize.capsule,
        loading: c.enviando == 'situacao',
        onPressed: c.ocupado || !r.podeSuspender(motivo)
            ? null
            : () => unawaited(_suspender()),
      ),
    ];
  }

  // ---------- papéis ----------

  List<Widget> _papeis(AcoesDaContaController c, JPalette p) {
    final r = _regras;
    final mexe = r.mexeNoAdmin(_escolhidos);
    final concede = r.concede(_escolhidos);
    final bloqueio = r.motivoDoBloqueio(_escolhidos, _motivoAdmin.text);
    final rotuloDoBotao = !mexe
        ? 'Salvar papéis'
        : concede
        ? 'Salvar e dar acesso de administrador'
        : 'Salvar e retirar acesso de administrador';
    return [
      Text(
        'PAPÉIS DE OPERAÇÃO',
        style: AppTypography.labelSmall.copyWith(color: p.fg2),
      ),
      const SizedBox(height: 8),
      JCells(
        solid: true,
        dividerInset: 14,
        children: [
          for (final papel in papeisDeOperacao)
            JRow(
              title: rotuloDoPapel(papel),
              trailing: JCheck(
                checked: _escolhidos.contains(papel),
                onChanged: c.ocupado ? null : (_) => _alternar(papel),
              ),
              onTap: c.ocupado ? null : () => _alternar(papel),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: _escolhidos.contains('admin') ? p.warnBg : p.fill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            JPressable(
              // A linha inteira liga e desliga; a caixa travada (a sua própria
              // conta) e o envio em andamento não deixam.
              onTap: c.ocupado || r.caixaDoAdminTravada
                  ? null
                  : () => _alternar('admin'),
              semanticLabel: 'Acesso de administrador',
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Acesso de administrador',
                      style: AppTypography.bodyLarge.copyWith(
                        color: p.fg,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                  ),
                  JCheck(
                    checked: _escolhidos.contains('admin'),
                    onChanged: c.ocupado || r.caixaDoAdminTravada
                        ? null
                        : (_) => _alternar('admin'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              r.caixaDoAdminTravada
                  ? 'É a sua conta: retirar o seu próprio acesso não é '
                        'permitido.'
                  : 'Dá acesso ao painel inteiro: pedidos, contas, dinheiro, '
                        'logs e auditoria. Sempre fica ao menos um '
                        'administrador ativo.',
              style: AppTypography.bodySmall.copyWith(color: p.fg2),
            ),
          ],
        ),
      ),
      if (mexe) ...[
        const SizedBox(height: 12),
        JFieldGroup(
          children: [
            JTextField(
              label: concede
                  ? 'Por que dar o acesso? (obrigatório)'
                  : 'Por que retirar o acesso? (obrigatório)',
              hint: concede
                  ? 'Ex.: Pedro vai acompanhar os testes'
                  : 'Ex.: fim do período de testes',
              controller: _motivoAdmin,
              maxLines: 3,
              maxLength: RegrasDeAcoesDaConta.motivoMaximo,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => c.esquecerAviso(),
            ),
          ],
        ),
      ],
      if (bloqueio != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            bloqueio,
            style: AppTypography.bodySmall.copyWith(color: p.warn),
          ),
        ),
      const SizedBox(height: 10),
      JButton(
        rotuloDoBotao,
        kind: mexe && !concede ? JButtonKind.danger : JButtonKind.primary,
        size: JButtonSize.capsule,
        loading: c.enviando == 'papeis',
        onPressed:
            c.ocupado || !r.podeSalvarPapeis(_escolhidos, _motivoAdmin.text)
            ? null
            : () => unawaited(_salvarPapeis()),
      ),
    ];
  }
}
