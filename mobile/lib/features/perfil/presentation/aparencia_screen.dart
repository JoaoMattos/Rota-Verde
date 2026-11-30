import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/theme/tema_da_conta.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/nav.dart';

/// Aparência (tela 11.5): claro, escuro ou do aparelho, com uma prévia de
/// cada um. A escolha vale **na hora** e sobe para a conta, para acompanhar a
/// pessoa em outro aparelho; se não puder subir, o tema continua valendo aqui
/// e a tela avisa que ele pode não acompanhar a pessoa (não desfaz a escolha:
/// tirar o tema da frente de quem acabou de escolher seria pior que o erro).
class AparenciaScreen extends StatefulWidget {
  const AparenciaScreen({super.key, required this.usuario});

  final User usuario;

  @override
  State<AparenciaScreen> createState() => _AparenciaScreenState();
}

class _AparenciaScreenState extends State<AparenciaScreen> {
  ThemeController? _theme;
  TemaDaConta? _conta;
  bool _salvando = false;
  bool _naoSubiu = false;
  int _geracao = 0;

  static const _modos = [ThemeMode.light, ThemeMode.dark, ThemeMode.system];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_conta != null) return;
    final s = AppScope.of(context);
    _theme = s.theme;
    _conta = TemaDaConta(
      theme: s.theme,
      api: s.preferencias,
      usuarioId: widget.usuario.id,
    );
  }

  Future<void> _escolher(ThemeMode modo) async {
    final geracao = ++_geracao;
    setState(() {
      _salvando = true;
      _naoSubiu = false;
    });
    await _theme!.setThemeMode(modo);
    final subiu = await _conta!.salvar(modo);
    // Uma escolha mais nova já está em andamento: o resultado desta não vale.
    if (!mounted || geracao != _geracao) return;
    setState(() {
      _salvando = false;
      _naoSubiu = !subiu;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final theme = _theme!;
    final agoraEscuro =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: theme,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const JNavBar(back: 'Configurações'),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  children: [
                    const JLargeTitle(
                      'Aparência',
                      subtitle: 'Como o Rota Verde aparece para você.',
                      padding: EdgeInsets.fromLTRB(0, 2, 0, 8),
                    ),
                    for (final modo in _modos) ...[
                      JOptionCard(
                        title: switch (modo) {
                          ThemeMode.light => 'Claro',
                          ThemeMode.dark => 'Escuro',
                          ThemeMode.system => 'Do aparelho',
                        },
                        subtitle: switch (modo) {
                          ThemeMode.light => 'Fundo claro, sempre.',
                          ThemeMode.dark => 'Fundo escuro, sempre.',
                          ThemeMode.system =>
                            'Acompanha o tema do seu aparelho. Agora: '
                                '${agoraEscuro ? 'escuro' : 'claro'}.',
                        },
                        selected: theme.themeMode == modo,
                        leading: _Previa(modo: modo),
                        onTap: () => unawaited(_escolher(modo)),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
                      child: Text(
                        _salvando
                            ? 'Salvando na sua conta…'
                            : 'Salvando na sua conta, o tema acompanha você em '
                                  'outro aparelho.',
                        style: AppTypography.bodySmall.copyWith(color: p.fg2),
                      ),
                    ),
                    if (_naoSubiu) ...[
                      const SizedBox(height: 14),
                      Semantics(
                        liveRegion: true,
                        child: JBanner(
                          tone: JTone.warn,
                          text:
                              'O tema já está aplicado aqui, mas não foi '
                              'possível salvar no servidor. Ele pode não '
                              'acompanhar você em outro aparelho até tentar de '
                              'novo.',
                          action: 'Tentar de novo',
                          onAction: () => unawaited(_escolher(theme.themeMode)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A miniatura de cada opção: fundo claro, fundo escuro ou os dois lado a lado.
class _Previa extends StatelessWidget {
  const _Previa({required this.modo});

  final ThemeMode modo;

  static const _claro = Color(0xFFF2F2F7);
  static const _escuro = Color(0xFF111111);

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    Widget fundo(Color cor, Color barra) => Container(
      color: cor,
      alignment: Alignment.center,
      child: Container(
        width: 20,
        height: 8,
        decoration: BoxDecoration(
          color: barra,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
    return Container(
      width: 56,
      height: 40,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: p.sep),
      ),
      child: switch (modo) {
        ThemeMode.light => fundo(_claro, Colors.white),
        ThemeMode.dark => fundo(_escuro, const Color(0xFF2C2C2E)),
        ThemeMode.system => Row(
          children: [
            Expanded(child: fundo(_claro, Colors.white)),
            Expanded(child: fundo(_escuro, const Color(0xFF2C2C2E))),
          ],
        ),
      },
    );
  }
}
