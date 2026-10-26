import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../admin/presentation/mais_admin.dart';
import '../../notificacoes/presentation/avisos_controller.dart';
import '../../notificacoes/presentation/notificacoes_screen.dart';
import '../../relatorios/presentation/relatorios_screen.dart';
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
                  onTap: () => _abrir(
                    context,
                    _emBreve('Perfil', Icons.person_outline_rounded, '#73'),
                  ),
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
                  if (transportando)
                    _linha(
                      context,
                      'A minha rota',
                      Icons.route_rounded,
                      _IconeCor.azul,
                      _emBreve('A minha rota', Icons.route_rounded, '#69'),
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
                  _emBreve(
                    'Ajuda e suporte',
                    Icons.support_agent_rounded,
                    '#61',
                  ),
                ),
                _linha(
                  context,
                  'Termos e privacidade',
                  Icons.policy_rounded,
                  _IconeCor.cinza,
                  _emBreve('Termos e privacidade', Icons.policy_rounded, '#73'),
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
                  onTap: () => unawaited(servicos.auth.logout()),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'Rota Verde 1.0.0 · ambiente ${AppConfig.environmentTag}',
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
