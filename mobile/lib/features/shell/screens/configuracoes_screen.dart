import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../notificacoes/presentation/preferencias_de_avisos_screen.dart';
import '../../perfil/presentation/aparencia_screen.dart';
import '../../perfil/presentation/conta_screen.dart';
import '../../perfil/presentation/privacidade_screen.dart';
import '../../perfil/presentation/sessoes_screen.dart';
import '../../perfil/presentation/sobre_screen.dart';

/// Configurações (tela 11.3): as cinco seções da web, na ordem dela (Conta,
/// Aparência, Notificações, Sessões e Privacidade) e, à parte, o Sobre o app.
/// Sessões aparece marcada como indisponível, e não escondida.
class ConfiguracoesScreen extends StatelessWidget {
  const ConfiguracoesScreen({
    super.key,
    required this.user,
    required this.theme,
  });

  final User user;
  final ThemeController theme;

  void _abrir(BuildContext context, Widget tela) => unawaited(
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => tela)),
  );

  static String _rotuloDoTema(ThemeMode modo) => switch (modo) {
    ThemeMode.light => 'Claro',
    ThemeMode.dark => 'Escuro',
    ThemeMode.system => 'Do aparelho',
  };

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + 24,
          ),
          children: [
            const JNavBar(back: 'Mais'),
            const JLargeTitle('Configurações'),
            JGroup(
              dividerInset: 58,
              children: [
                _Linha(
                  titulo: 'Conta',
                  subtitulo: 'Seus dados de acesso',
                  icone: Icons.manage_accounts_rounded,
                  cor: p.blue,
                  fundo: p.blueBg,
                  aoTocar: () => _abrir(context, const ContaScreen()),
                ),
                ListenableBuilder(
                  listenable: theme,
                  builder: (context, _) => _Linha(
                    titulo: 'Aparência',
                    // O tema de agora no lugar da explicação: ao lado do
                    // título, os dois não cabem numa linha só.
                    subtitulo: _rotuloDoTema(theme.themeMode),
                    icone: Icons.palette_rounded,
                    cor: const Color(0xFF6B3FD0),
                    fundo: const Color(0xFF6B3FD0).withValues(alpha: 0.14),
                    aoTocar: () =>
                        _abrir(context, AparenciaScreen(usuario: user)),
                  ),
                ),
                _Linha(
                  titulo: 'Notificações',
                  subtitulo: 'O que avisamos e o que não avisamos',
                  icone: Icons.notifications_rounded,
                  cor: p.bad,
                  fundo: p.badBg,
                  aoTocar: () =>
                      _abrir(context, const PreferenciasDeAvisosScreen()),
                ),
                _Linha(
                  titulo: 'Sessões',
                  subtitulo: 'Indisponível por enquanto',
                  icone: Icons.devices_rounded,
                  cor: p.fg2,
                  fundo: p.fill,
                  aoTocar: () => _abrir(context, const SessoesScreen()),
                ),
                _Linha(
                  titulo: 'Privacidade',
                  subtitulo: 'Quais dados guardamos',
                  icone: Icons.shield_rounded,
                  cor: p.tint,
                  fundo: p.tintBg,
                  aoTocar: () => _abrir(context, const PrivacidadeScreen()),
                ),
              ],
            ),
            JGroup(
              dividerInset: 58,
              children: [
                _Linha(
                  titulo: 'Sobre o app',
                  icone: Icons.info_rounded,
                  cor: const Color(0xFF0E7C86),
                  fundo: const Color(0xFF0E7C86).withValues(alpha: 0.14),
                  aoTocar: () => _abrir(context, const SobreScreen()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Linha extends StatelessWidget {
  const _Linha({
    required this.titulo,
    required this.icone,
    required this.cor,
    required this.fundo,
    required this.aoTocar,
    this.subtitulo,
  });

  final String titulo;
  final String? subtitulo;
  final IconData icone;
  final Color cor;
  final Color fundo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => JRow(
    title: titulo,
    subtitle: subtitulo,
    leading: Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(icone, size: 19, color: cor),
    ),
    chevron: true,
    onTap: aoTocar,
  );
}
