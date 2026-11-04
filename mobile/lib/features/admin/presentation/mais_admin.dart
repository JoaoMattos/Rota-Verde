import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/tiles.dart';
import '../data/acesso.dart';
import 'ajustes_screen.dart';
import 'anuncios_screen.dart';
import 'auditoria_screen.dart';
import 'consulta_admin.dart';
import 'logs_screen.dart';
import 'saude_screen.dart';

/// O que o painel de administração põe na aba Mais (tela 13.18): o que não
/// coube nas quatro abas (anúncios, logs, auditoria, saúde e ajustes) e a
/// confirmação, pelo servidor, de que a conta ainda é de administrador.
///
/// **Esconder a tela não é controle de acesso.** Se o servidor disser que não
/// há acesso (o papel foi retirado depois do login), o grupo some e em seu
/// lugar fica o aviso; as telas do painel recusariam do mesmo jeito.
class GrupoAdminDoMais extends StatefulWidget {
  const GrupoAdminDoMais({super.key});

  @override
  State<GrupoAdminDoMais> createState() => _GrupoAdminDoMaisState();
}

class _GrupoAdminDoMaisState extends State<GrupoAdminDoMais> {
  ConsultaAdmin<AcessoAdmin>? _acesso;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_acesso != null) return;
    _acesso = ConsultaAdmin<AcessoAdmin>(
      buscar: AppScope.of(context).admin.acesso,
      ler: AcessoAdmin.fromJson,
      mensagemDeErro: 'Não foi possível confirmar o acesso.',
    );
    unawaited(_acesso!.carregar());
  }

  @override
  void dispose() {
    _acesso?.dispose();
    super.dispose();
  }

  void _abrir(Widget tela) {
    unawaited(
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => tela)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _acesso!,
      builder: (context, _) {
        final a = _acesso!;
        if (a.semAcesso) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 22),
            child: JBanner(
              tone: JTone.bad,
              title: 'Sem acesso ao painel',
              text:
                  'O servidor recusou: a sua conta não tem, ou não tem mais, '
                  'o acesso de administrador. Saia e entre de novo, ou peça a '
                  'um administrador que o conceda.',
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JGroup(
              dividerInset: 58,
              children: [
                _linha(
                  'Anúncios',
                  Icons.sell_rounded,
                  const Color(0xFF0E7A44),
                  () => _abrir(const AnunciosScreen()),
                ),
                _linha(
                  'Logs',
                  Icons.terminal_rounded,
                  const Color(0xFF0A5BD0),
                  () => _abrir(const LogsScreen()),
                ),
                _linha(
                  'Auditoria',
                  Icons.fact_check_rounded,
                  const Color(0xFF6B3FD0),
                  () => _abrir(const AuditoriaScreen()),
                ),
                _linha(
                  'Saúde',
                  Icons.monitor_heart_rounded,
                  const Color(0xFFC4162A),
                  () => _abrir(const SaudeScreen()),
                ),
                _linha(
                  'Ajustes',
                  Icons.tune_rounded,
                  const Color(0xFF6C6C70),
                  () => _abrir(const AjustesScreen()),
                ),
              ],
            ),
            _Confirmacao(a),
          ],
        );
      },
    );
  }

  Widget _linha(
    String titulo,
    IconData icone,
    Color cor,
    VoidCallback aoTocar,
  ) => JRow(
    title: titulo,
    leading: JTile(
      icon: icone,
      size: 30,
      radius: 7,
      iconSize: 19,
      background: cor,
      foreground: Colors.white,
    ),
    chevron: true,
    onTap: aoTocar,
  );
}

/// "Acesso de administrador confirmado pelo servidor", ou o que falta.
class _Confirmacao extends StatelessWidget {
  const _Confirmacao(this.consulta);

  final ConsultaAdmin<AcessoAdmin> consulta;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final (texto, cor) = switch (consulta.estado) {
      EstadoDaConsulta.carregando => (
        'Confirmando o acesso de administrador…',
        p.fg2,
      ),
      EstadoDaConsulta.erro => (
        '${consulta.erro ?? 'Não foi possível confirmar o acesso.'} '
            'Toque para tentar de novo.',
        p.warn,
      ),
      EstadoDaConsulta.pronto =>
        consulta.dados?.admin == true
            ? (
                'Acesso de administrador confirmado pelo servidor'
                    '${consulta.dados?.nome == null ? '' : ' para ${consulta.dados!.nome}'}.',
                p.tint,
              )
            : ('O servidor não confirmou o acesso de administrador.', p.bad),
      EstadoDaConsulta.semAcesso => ('', p.bad),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 16),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: consulta.estado == EstadoDaConsulta.erro
            ? () => unawaited(consulta.carregar())
            : null,
        child: Text(texto, style: AppTypography.bodySmall.copyWith(color: cor)),
      ),
    );
  }
}
