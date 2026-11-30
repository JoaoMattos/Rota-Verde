import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../admin/presentation/mais_admin.dart';
import '../../auth/presentation/screens/suporte_screen.dart';
import '../../auth/presentation/screens/termos_screen.dart';
import '../../fila/presentation/fila_screen.dart';
import '../../notificacoes/presentation/avisos_controller.dart';
import '../../notificacoes/presentation/notificacoes_screen.dart';
import '../../perfil/presentation/perfil_screen.dart';
import '../../relatorios/presentation/relatorios_screen.dart';
import '../../transporte/presentation/minha_rota_screen.dart';
import '../models/modos.dart';
import '../widgets/navegacao_do_shell.dart';
import 'configuracoes_screen.dart';
import 'em_breve_screen.dart';

/// A aba Mais (telas 2.1 e 2.2): quem está logado, os papéis da conta, o
/// atalho para trocar de modo e tudo o que não ganhou aba própria.
class MaisScreen extends StatelessWidget {
  const MaisScreen({
    super.key,
    required this.user,
    required this.modo,
    required this.modos,
    required this.onTrocarModo,
  });

  final User user;
  final Modo modo;
  final List<Modo> modos;
  final ValueChanged<Modo> onTrocarModo;

  void _abrir(BuildContext context, Widget tela) {
    unawaited(
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => tela)),
    );
  }

  /// A central de notificações, com a lista do shell (a mesma que alimenta o
  /// número daqui) e o caminho para as abas.
  void _abrirNotificacoes(BuildContext context) {
    final shell = NavegacaoDoShell.maybeOf(context);
    _abrir(
      context,
      NotificacoesScreen(
        usuario: user,
        controller: AvisosDoShell.maybeOf(context),
        irParaAba: (aba) {
          if (shell == null || !shell.temAba(aba)) return false;
          shell.irPara(aba);
          return true;
        },
      ),
    );
  }

  /// Sair da conta. Com ação na fila (esperando ou que falhou), **avisa antes**:
  /// a fila é desta conta, e sair a descarta.
  Future<void> _sair(BuildContext context, AppServices servicos) async {
    final n = servicos.fila.acoes.length;
    if (n > 0) {
      final sair = await confirmarEmFolha(
        context,
        titulo: 'Sair e descartar a fila?',
        texto: n == 1
            ? 'Há 1 ação que ainda não foi enviada ao servidor. Se você '
                  'sair agora, ela será descartada e não poderá ser '
                  'recuperada.'
            : 'Há $n ações que ainda não foram enviadas ao servidor. Se '
                  'você sair agora, elas serão descartadas e não poderão ser '
                  'recuperadas.',
        confirmar: 'Sair e descartar',
        continuar: 'Continuar no app',
      );
      if (!sair || !context.mounted) return;
    }
    await servicos.auth.logout();
  }

  Widget _emBreve(String titulo, IconData icone, String tarefa) =>
      EmBreveScreen(
        titulo: titulo,
        icone: icone,
        tarefa: tarefa,
        voltar: 'Mais',
      );

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final servicos = AppScope.of(context);
    final inicial = iniciais(user.nomeCompleto);
    final papeis = user.roles.where((r) => r != UserRole.cooperativa).toList();
    final transportando = modo == Modo.transportadora;
    final admin = modo == Modo.admin;
    final naoLidas = AvisosDoShell.maybeOf(context)?.naoLidas ?? 0;

    return ColoredBox(
      color: p.bg,
      child: SafeArea(
        bottom: false,
        child: ListView(
          children: [
            JNavBar(
              actions: [
                JCircleButton(
                  icon: Icons.notifications_none_rounded,
                  tooltip: 'Notificações',
                  badge: naoLidas > 0,
                  onTap: () => _abrirNotificacoes(context),
                ),
              ],
            ),
            const JLargeTitle('Mais'),
            JGroup(
              dividerInset: 78,
              children: [
                JRow(
                  padding: const EdgeInsets.all(14).copyWith(left: 16),
                  leading: JAvatar(
                    inicial,
                    size: 50,
                    kind: transportando ? JAvatarKind.ambar : null,
                  ),
                  title: user.nomeCompleto,
                  subtitle: user.email,
                  chevron: true,
                  onTap: () => _abrir(context, PerfilScreen(usuario: user)),
                ),
                if (modos.length > 1)
                  JRow(
                    leading: const JTile(
                      icon: Icons.swap_horiz_rounded,
                      size: 30,
                      radius: 7,
                      iconSize: 19,
                    ),
                    title: 'Atuando como',
                    value: modo.label,
                    trailing: Icon(
                      Icons.unfold_more_rounded,
                      size: 20,
                      color: p.fg3,
                    ),
                    onTap: () => unawaited(
                      mostrarAtuandoComo(
                        context,
                        modos: modos,
                        atual: modo,
                        roles: user.roles,
                        onEscolher: onTrocarModo,
                      ),
                    ),
                  ),
              ],
            ),
            if (user.roles.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 0, 32, 16),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final papel in papeis)
                      JPill(
                        papel.label,
                        tone: papel == UserRole.transportadora
                            ? JTone.warn
                            : JTone.ok,
                      ),
                  ],
                ),
              ),
            if (admin) const GrupoAdminDoMais(),
            if (!admin)
              JGroup(
                dividerInset: 58,
                children: [
                  // A minha rota (RF40): a transportadora a tem na aba Rota,
                  // ligada aos fretes; quem compra e busca, ou vende e
                  // entrega, a abre daqui, só para consulta.
                  JRow(
                    title: 'A minha rota',
                    subtitle: 'As paradas do dia, em ordem',
                    leading: const _IconeColorido(
                      Icons.route_rounded,
                      _IconeCor.azul,
                    ),
                    chevron: true,
                    onTap: () {
                      final shell = NavegacaoDoShell.maybeOf(context);
                      if (transportando &&
                          shell != null &&
                          shell.temAba(AbaId.rota)) {
                        shell.irPara(AbaId.rota);
                        return;
                      }
                      _abrir(context, const MinhaRotaScreen());
                    },
                  ),
                  _linha(
                    context,
                    'Relatórios',
                    Icons.bar_chart_rounded,
                    _IconeCor.laranja,
                    RelatoriosScreen(usuario: user),
                  ),
                  _linha(
                    context,
                    transportando ? 'Documentos de transporte' : 'Documentos',
                    Icons.description_rounded,
                    _IconeCor.roxo,
                    _emBreve('Documentos', Icons.description_rounded, '#71'),
                  ),
                  JRow(
                    title: 'Notificações',
                    leading: const _IconeColorido(
                      Icons.notifications_rounded,
                      _IconeCor.vermelho,
                    ),
                    trailing: naoLidas > 0
                        ? JPill('$naoLidas', tone: JTone.bad)
                        : null,
                    chevron: true,
                    onTap: () => _abrirNotificacoes(context),
                  ),
                  ListenableBuilder(
                    listenable: servicos.fila,
                    builder: (context, _) {
                      final espera = servicos.fila.quantasPendentes;
                      final falhas = servicos.fila.falhas.length;
                      return JRow(
                        title: 'Fila de ações',
                        subtitle: falhas > 0
                            ? '$falhas ${falhas == 1 ? 'falhou' : 'falharam'}'
                            : espera > 0
                            ? '$espera esperando a conexão'
                            : 'Nada esperando',
                        leading: const _IconeColorido(
                          Icons.cloud_upload_rounded,
                          _IconeCor.azulPetroleo,
                        ),
                        trailing: falhas > 0
                            ? JPill('$falhas', tone: JTone.bad)
                            : espera > 0
                            ? JPill('$espera', tone: JTone.warn)
                            : null,
                        chevron: true,
                        onTap: () => _abrir(context, const FilaScreen()),
                      );
                    },
                  ),
                ],
              ),
            JGroup(
              dividerInset: 58,
              children: [
                _linha(
                  context,
                  'Configurações',
                  Icons.settings_rounded,
                  _IconeCor.cinza,
                  ConfiguracoesScreen(user: user, theme: servicos.theme),
                ),
                _linha(
                  context,
                  'Ajuda e suporte',
                  Icons.support_agent_rounded,
                  _IconeCor.azulPetroleo,
                  const SuporteScreen(),
                ),
                _linha(
                  context,
                  'Termos e privacidade',
                  Icons.policy_rounded,
                  _IconeCor.cinza,
                  const TermosScreen(),
                ),
              ],
            ),
            JGroup(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              children: [
                JRow(
                  title: 'Sair',
                  destructive: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  onTap: () => unawaited(_sair(context, servicos)),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'Rota Verde ${AppConfig.versao} · ambiente '
                '${AppConfig.environmentTag}',
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _linha(
    BuildContext context,
    String titulo,
    IconData icone,
    _IconeCor cor,
    Widget destino,
  ) => JRow(
    title: titulo,
    leading: _IconeColorido(icone, cor),
    chevron: true,
    onTap: () => _abrir(context, destino),
  );
}

enum _IconeCor {
  azul(Color(0xFF0A5BD0)),
  laranja(Color(0xFFB86200)),
  vermelho(Color(0xFFC4162A)),
  roxo(Color(0xFF6B3FD0)),
  cinza(Color(0xFF6C6C70)),
  azulPetroleo(Color(0xFF0B7C8A));

  const _IconeCor(this.cor);
  final Color cor;
}

/// Quadradinho colorido de 30 pt com ícone branco (linhas do iOS Ajustes).
class _IconeColorido extends StatelessWidget {
  const _IconeColorido(this.icone, this.cor);

  final IconData icone;
  final _IconeCor cor;

  @override
  Widget build(BuildContext context) => JTile(
    icon: icone,
    size: 30,
    radius: 7,
    iconSize: 19,
    background: cor.cor,
    foreground: Colors.white,
  );
}

/// A folha "Atuando como" (tela 2.3): escolhe em que modo usar o aplicativo.
Future<void> mostrarAtuandoComo(
  BuildContext context, {
  required List<Modo> modos,
  required Modo atual,
  required List<UserRole> roles,
  required ValueChanged<Modo> onEscolher,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    barrierColor: context.j.dim,
    builder: (ctx) {
      final p = ctx.j;
      return SafeArea(
        top: false,
        child: JSheetSurface(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Atuando como',
                            style: AppTypography.displayMedium.copyWith(
                              color: p.fg,
                            ),
                          ),
                          Text(
                            'Escolha como usar o aplicativo agora.',
                            style: AppTypography.bodyMedium.copyWith(
                              color: p.fg2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    JCircleButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Fechar',
                      foreground: p.fg2,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                JCells(
                  dividerInset: 70,
                  children: [
                    for (final modo in modos)
                      JRow(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        leading: JTile(
                          icon: modo == Modo.transportadora
                              ? Icons.local_shipping_rounded
                              : Icons.storefront_rounded,
                        ),
                        title: modo.label,
                        subtitle: _descricaoDoModo(modo, roles),
                        trailing: Icon(
                          modo == atual
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: modo == atual ? p.tint : p.fg3,
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          if (modo != atual) onEscolher(modo);
                        },
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 16),
                  child: Text(
                    'Quem compra e quem vende ganha uma aba para cada papel '
                    'que a conta tem. Transportadora tem a barra própria, com '
                    'Fretes e Rota.',
                    style: AppTypography.bodySmall.copyWith(color: p.fg2),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

String _descricaoDoModo(Modo modo, List<UserRole> roles) {
  if (modo == Modo.transportadora) return 'Fretes, rotas e entregas';
  final compra = roles.contains(UserRole.comprador);
  final vende = roles.contains(UserRole.gerador);
  if (compra && vende) return 'Comprar e anunciar resíduos';
  if (vende) return 'Anunciar e receber propostas';
  if (compra) return 'Comprar, pagar e receber';
  return 'Mapa e mensagens';
}
