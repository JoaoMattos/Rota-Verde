import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/fila/acao_na_fila.dart';
import '../../../core/fila/fila_de_acoes.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';

/// "14:32" se a ação é de hoje, ou "25/10 · 14:32".
String quandoNaFila(DateTime criadaEm, DateTime agora) {
  final c = criadaEm.toLocal();
  String d(int n) => n.toString().padLeft(2, '0');
  final hora = '${d(c.hour)}:${d(c.minute)}';
  final hoje =
      c.year == agora.year && c.month == agora.month && c.day == agora.day;
  return hoje ? hora : '${d(c.day)}/${d(c.month)} · $hora';
}

/// O ícone de cada tipo de ação.
IconData iconeDaAcao(TipoDeAcao tipo) => switch (tipo) {
  TipoDeAcao.mensagem => Icons.forum_rounded,
  TipoDeAcao.confirmarRecebimento => Icons.task_alt_rounded,
  TipoDeAcao.iniciarViagem => Icons.local_shipping_rounded,
};

/// A fila de ações (tela 12.2): o que ficou esperando a conexão, na ordem, com
/// o estado de cada item, e as falhas com o motivo e a escolha de tentar de
/// novo ou descartar. Cada ação tem um código único, então enviar de novo não
/// duplica nada.
class FilaScreen extends StatelessWidget {
  const FilaScreen({super.key, this.agora});

  /// O relógio, para a hora das ações (os testes fixam um).
  final DateTime Function()? agora;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final servicos = AppScope.of(context);
    final fila = servicos.fila;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([fila, servicos.conexao]),
          builder: (context, _) {
            final semConexao = servicos.conexao.semConexao;
            final espera = fila.pendentes;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                JNavBar(
                  back: 'Mais',
                  actions: [
                    JNavAction(
                      'Enviar agora',
                      onTap: espera.isEmpty || fila.enviando || semConexao
                          ? null
                          : () => unawaited(fila.enviarAgora()),
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    children: _filhos(context, fila, semConexao),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _filhos(
    BuildContext context,
    FilaDeAcoes fila,
    bool semConexao,
  ) {
    final espera = fila.pendentes;
    final falhas = fila.falhas;
    final agora = (this.agora ?? DateTime.now)();
    final subtitulo = switch (espera.length) {
      0 => 'Nada esperando',
      1 => '1 item esperando',
      final n => '$n itens esperando',
    };
    return [
      JLargeTitle('Fila de ações', subtitle: subtitulo),
      if (semConexao)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: JBanner(
            tone: JTone.warn,
            icon: Icons.cloud_off_rounded,
            title: 'Sem conexão',
            text:
                'Os itens abaixo são enviados quando o servidor voltar a '
                'responder, com o aplicativo aberto, na ordem em que foram '
                'feitos.',
          ),
        ),
      if (fila.vazia)
        const JEmpty(
          icon: Icons.cloud_done_rounded,
          title: 'Nada esperando',
          text:
              'Quando faltar sinal, o que dá para esperar (uma mensagem, a '
              'confirmação de um recebimento, o início de uma viagem) fica '
              'aqui e é enviado quando a conexão voltar.',
        )
      else ...[
        if (espera.isNotEmpty) ...[
          const JSectionHeader('Na fila'),
          JGroup(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            dividerInset: 62,
            children: [
              for (final a in espera)
                _LinhaDaFila(
                  acao: a,
                  agora: agora,
                  aoTocar: a.estado == EstadoDaAcao.enviando
                      ? null
                      : () => unawaited(_abrirAcoes(context, fila, a)),
                ),
            ],
          ),
        ],
        if (falhas.isNotEmpty) ...[
          const JSectionHeader('Falhas'),
          JGroup(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            dividerInset: 62,
            children: [
              for (final a in falhas)
                _LinhaDaFila(
                  acao: a,
                  agora: agora,
                  aoTocar: () => unawaited(_abrirAcoes(context, fila, a)),
                ),
            ],
          ),
        ],
      ],
      const JSectionFooter(
        'Cada ação tem um código único. Se a conexão cair no meio do envio, '
        'o app confere antes de repetir: a operação não é duplicada.',
      ),
    ];
  }

  Future<void> _abrirAcoes(
    BuildContext context,
    FilaDeAcoes fila,
    AcaoNaFila a,
  ) async {
    final p = context.j;
    final escolha = await showModalBottomSheet<_Escolha>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: p.dim,
      builder: (ctx) => _FolhaDaAcao(acao: a),
    );
    switch (escolha) {
      case _Escolha.tentar:
        await fila.tentarDeNovo(a.id);
      case _Escolha.descartar:
        await fila.descartar(a.id);
      case null:
        break;
    }
  }
}

enum _Escolha { tentar, descartar }

class _LinhaDaFila extends StatelessWidget {
  const _LinhaDaFila({
    required this.acao,
    required this.agora,
    required this.aoTocar,
  });

  final AcaoNaFila acao;
  final DateTime agora;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final falhou = acao.estado == EstadoDaAcao.falhou;
    final cores = coresDoTom(
      p,
      falhou
          ? JTone.bad
          : acao.estado == EstadoDaAcao.enviando
          ? JTone.info
          : JTone.neutral,
    );
    final quando = quandoNaFila(acao.criadaEm, agora);
    return JRow(
      leading: JTile(
        icon: falhou ? Icons.error_rounded : iconeDaAcao(acao.tipo),
        size: 30,
        radius: 7,
        iconSize: 19,
        background: cores.fundo,
        foreground: cores.texto,
      ),
      title: acao.titulo,
      subtitle: falhou
          ? (acao.motivo ?? 'O servidor recusou esta ação.')
          : [if (acao.detalhe.isNotEmpty) acao.detalhe, quando].join(' · '),
      trailing: switch (acao.estado) {
        EstadoDaAcao.naFila => const JPill('Na fila', tone: JTone.warn),
        EstadoDaAcao.enviando => const JPill('Enviando', tone: JTone.info),
        EstadoDaAcao.falhou => Text(
          'Tentar',
          style: AppTypography.callout.copyWith(color: p.tint),
        ),
      },
      onTap: aoTocar,
    );
  }
}

class _FolhaDaAcao extends StatelessWidget {
  const _FolhaDaAcao({required this.acao});

  final AcaoNaFila acao;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final falhou = acao.estado == EstadoDaAcao.falhou;
    return JSheetSurface(
      child: Padding(
        padding: EdgeInsets.only(
          top: 8,
          bottom: MediaQuery.paddingOf(context).bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              acao.titulo,
              style: AppTypography.displayMedium.copyWith(color: p.fg),
            ),
            const SizedBox(height: 6),
            Text(
              falhou
                  ? (acao.motivo ?? 'O servidor recusou esta ação.')
                  : 'Esta ação espera a conexão para ser enviada. Se você a '
                        'descartar, ela não será enviada.',
              style: AppTypography.bodyMedium.copyWith(color: p.fg2),
            ),
            const SizedBox(height: 18),
            if (falhou) ...[
              JButton(
                'Tentar de novo',
                size: JButtonSize.capsule,
                icon: Icons.refresh_rounded,
                onPressed: () => Navigator.of(context).pop(_Escolha.tentar),
              ),
              const SizedBox(height: 8),
            ],
            JButton(
              'Descartar',
              kind: JButtonKind.danger,
              size: JButtonSize.capsule,
              onPressed: () => Navigator.of(context).pop(_Escolha.descartar),
            ),
            const SizedBox(height: 8),
            JButton(
              'Voltar',
              kind: JButtonKind.alt,
              size: JButtonSize.capsule,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
