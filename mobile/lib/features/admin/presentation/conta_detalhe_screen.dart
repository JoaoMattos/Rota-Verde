import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../data/contas.dart';
import '../data/secao.dart';
import 'acoes_da_conta_sheet.dart';
import 'consulta_admin.dart';
import 'detalhe_admin_screen.dart';
import 'logs_screen.dart';
import 'widgets/admin_widgets.dart';

/// A conta em cinco abas (anúncios e compras, entradas, trilha, chamadas à API
/// e consentimentos), com o cadastro no alto e o botão das ações. O CPF chega
/// mascarado do servidor; senha e token nunca saem da API.
class ContaDetalheScreen extends StatelessWidget {
  const ContaDetalheScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context) {
    final usuarioId = AppScope.of(context).auth.state.user?.id;
    return DetalheAdminScreen<ContaDetalhe>(
      rotuloDaTela: 'Conta',
      tituloPadrao: 'Conta #$id',
      criarConsulta: (s) => ConsultaAdmin(
        buscar: () => s.admin.conta(id),
        ler: ContaDetalhe.fromJson,
        mensagemDeErro: 'Não foi possível carregar a conta. Tente novamente.',
      ),
      titulo: (d) => d.nome,
      subtitulo: (d) => d.subtitulo,
      cabecalho: (d) => [d.cadastro],
      blocos: (context, d, consulta) => [
        _CartaoDeAcoes(
          conta: d,
          usuarioId: usuarioId,
          aoMudar: () => unawaited(consulta.carregar(silencioso: true)),
        ),
      ],
      abas: [for (final a in AbaDaConta.values) a.rotulo],
      secoes: (d, i) => d.secoes(AbaDaConta.values[i]),
      aoAcao: (context, d, acao) async {
        // "Ver todas na tela Logs": as chamadas desta conta, já filtradas.
        if (acao.chave != AcaoAdmin.verLogs) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) =>
                LogsScreen(abaInicial: LogsAba.api, usuarioId: d.id),
          ),
        );
      },
    );
  }
}

class _CartaoDeAcoes extends StatelessWidget {
  const _CartaoDeAcoes({
    required this.conta,
    required this.usuarioId,
    required this.aoMudar,
  });

  final ContaDetalhe conta;
  final int? usuarioId;
  final VoidCallback aoMudar;

  Future<void> _abrir(BuildContext context) async {
    final mensagem = await mostrarAcoesDaConta(
      context,
      conta: conta,
      usuarioId: usuarioId,
    );
    if (mensagem == null) return;
    aoMudar();
    if (context.mounted) {
      showJToast(context, title: 'Conta atualizada', text: mensagem);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TituloDeBloco(
          'Ações',
          nota: 'ficam na trilha de auditoria com o seu nome',
        ),
        CartaoAdmin(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                conta.ativa
                    ? 'Suspender o acesso, trocar os papéis de operação e dar '
                          'ou retirar o acesso de administrador.'
                    : 'Esta conta está suspensa. Dá para reativá-la e trocar '
                          'os papéis.',
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
              const SizedBox(height: 12),
              JButton(
                'Gerenciar acesso e papéis',
                icon: Icons.manage_accounts_rounded,
                kind: JButtonKind.tonal,
                size: JButtonSize.medium,
                onPressed: () => unawaited(_abrir(context)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
