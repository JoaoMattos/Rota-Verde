import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../data/perfil.dart';
import 'editar_perfil_screen.dart';
import 'perfil_controller.dart';

/// Meu perfil (tela 11.1): como a conta aparece, com o "sobre", os dados do
/// cadastro, os certificados e os documentos. "Editar" fica no alto, e um
/// perfil incompleto diz o que falta.
class PerfilScreen extends StatefulWidget {
  const PerfilScreen({super.key, required this.usuario});

  final User usuario;

  @override
  State<PerfilScreen> createState() => _PerfilScreenState();
}

class _PerfilScreenState extends State<PerfilScreen> {
  PerfilController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = PerfilController(
      inicial: widget.usuario,
      api: AppScope.of(context).usuarios,
    );
    unawaited(_c!.carregar());
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _editar() async {
    final c = _c!;
    final atualizado = await Navigator.of(context).push<User>(
      MaterialPageRoute(builder: (_) => EditarPerfilScreen(usuario: c.usuario)),
    );
    if (atualizado != null) c.usar(atualizado);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            final perfil = c.perfil;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                JNavBar(
                  back: 'Mais',
                  actions: [JNavAction('Editar', onTap: _editar)],
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: p.tint,
                    backgroundColor: p.card,
                    onRefresh: c.carregar,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.paddingOf(context).bottom + 24,
                      ),
                      children: [
                        _Cabecalho(perfil: perfil),
                        if (c.erro != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: JBanner(
                              tone: JTone.warn,
                              text:
                                  '${c.erro} O que aparece aqui é o que o '
                                  'aplicativo já tinha.',
                              action: 'Tentar de novo',
                              onAction: () => unawaited(c.carregar()),
                            ),
                          ),
                        if (perfil.faltando.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: JBanner(
                              tone: JTone.info,
                              title: 'Perfil incompleto',
                              text: 'Falta ${perfil.faltando.join(' e ')}.',
                              action: 'Editar perfil',
                              onAction: () => unawaited(_editar()),
                            ),
                          ),
                        if (perfil.sobre != null) ...[
                          const JSectionHeader('Sobre'),
                          JGroup(
                            margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    perfil.sobre!,
                                    style: AppTypography.bodyMedium.copyWith(
                                      color: p.fg2,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const JSectionHeader('Dados'),
                        JGroup(
                          margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: JKeyValues(items: _dados(perfil)),
                            ),
                          ],
                        ),
                        _Certificados(certificados: perfil.certificados),
                        if (perfil.documentos.isNotEmpty) ...[
                          const JSectionHeader('Documentos'),
                          JGroup(
                            children: [
                              for (final d in perfil.documentos)
                                JRow(
                                  leading: const JTile(
                                    icon: Icons.description_rounded,
                                    size: 30,
                                    radius: 7,
                                    iconSize: 19,
                                  ),
                                  title: d.nome,
                                  subtitle: d.tipo?.toUpperCase(),
                                ),
                            ],
                          ),
                          const JSectionFooter(
                            'Abrir um documento anexado ainda não está '
                            'disponível no aplicativo.',
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<JKeyValue> _dados(PerfilDaConta perfil) => [
    JKeyValue('E-mail', value: perfil.usuario.email),
    if (perfil.documento != null)
      JKeyValue(perfil.rotuloDoDocumento, value: perfil.documento),
    JKeyValue('Endereço', value: perfil.endereco ?? 'Não informado'),
    if (perfil.localizacao != null)
      JKeyValue('Localização', value: perfil.localizacao),
    JKeyValue('CEP', value: perfil.cep ?? 'Não informado'),
    if (perfil.fundadaEm != null)
      JKeyValue(perfil.rotuloDaData, value: perfil.fundadaEm),
    if (perfil.noAppDesde != null)
      JKeyValue('No app desde', value: perfil.noAppDesde),
  ];
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho({required this.perfil});

  final PerfilDaConta perfil;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final u = perfil.usuario;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        children: [
          JAvatar(iniciais(u.nomeCompleto), size: 84),
          const SizedBox(height: 10),
          Text(
            u.nomeCompleto,
            textAlign: TextAlign.center,
            style: AppTypography.displayMedium.copyWith(color: p.fg),
          ),
          Text(
            perfil.tipo,
            style: AppTypography.bodyMedium.copyWith(color: p.fg2),
          ),
          if (perfil.papeis.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [for (final papel in perfil.papeis) JPill(papel)],
            ),
          ],
        ],
      ),
    );
  }
}

class _Certificados extends StatelessWidget {
  const _Certificados({required this.certificados});

  final List<String> certificados;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    if (certificados.isEmpty) {
      return JGroup(
        children: [
          JRow(
            leading: JTile(
              icon: Icons.verified_rounded,
              size: 30,
              radius: 7,
              iconSize: 19,
              background: p.tintBg,
              foreground: p.tint,
            ),
            title: 'Certificados',
            subtitle: 'Nenhum ainda',
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JSectionHeader('Certificados'),
        JGroup(
          children: [
            for (final c in certificados)
              JRow(
                leading: Icon(Icons.verified_rounded, size: 24, color: p.tint),
                title: c,
              ),
          ],
        ),
      ],
    );
  }
}
