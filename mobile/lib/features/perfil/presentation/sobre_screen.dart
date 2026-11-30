import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_scope.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../data/diagnostico.dart';
import '../data/dispositivo.dart';
import 'sobre_controller.dart';

/// Sobre o app (tela 11.9): versão, ambiente (DEV, QAS ou PRD, que apontam
/// para a mesma API), estado do servidor e aparelho. É o que o suporte pede
/// para diagnosticar um problema; "Copiar informações" leva isso para a área de
/// transferência, sem nenhum dado da pessoa.
///
/// Ficam de fora o "Verificar atualização" e a versão mínima da API do
/// desenho: não há loja nem API versionada ainda (tarefas #79 e #82).
class SobreScreen extends StatefulWidget {
  const SobreScreen({super.key});

  @override
  State<SobreScreen> createState() => _SobreScreenState();
}

class _SobreScreenState extends State<SobreScreen> {
  SobreController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = SobreController(AppScope.of(context).client);
    unawaited(_c!.consultar());
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  String get _ambiente => AppConfig.environmentTag;

  Future<void> _copiar() async {
    final c = _c!;
    await Clipboard.setData(
      ClipboardData(
        text: textoDeDiagnostico(
          versao: AppConfig.versao,
          ambiente: _ambiente,
          apiUrl: AppConfig.apiBaseUrl,
          servidor: c.servidor.rotulo,
          sistema: sistemaComVersao(),
          geradoEm: DateTime.now(),
        ),
      ),
    );
    if (mounted) showJToast(context, title: 'Informações copiadas');
  }

  void _licencas() => showLicensePage(
    context: context,
    applicationName: 'Rota Verde',
    applicationVersion: AppConfig.versao,
  );

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + 24,
          ),
          children: [
            const JNavBar(back: 'Configurações'),
            const JLargeTitle('Sobre o app'),
            ListenableBuilder(
              listenable: c,
              builder: (context, _) => JGroup(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: JKeyValues(
                      items: [
                        const JKeyValue('Versão', value: AppConfig.versao),
                        JKeyValue(
                          'Ambiente',
                          widget: JPill(
                            _ambiente,
                            tone: switch (AppConfig.currentEnvironment) {
                              Environment.prd => JTone.ok,
                              Environment.qas => JTone.info,
                              Environment.dev => JTone.warn,
                            },
                          ),
                        ),
                        JKeyValue('API', value: _enderecoDaApi),
                        JKeyValue(
                          'Servidor',
                          widget: JPill(
                            c.servidor.rotulo,
                            tone: switch (c.servidor) {
                              EstadoDoServidor.operando => JTone.ok,
                              EstadoDoServidor.comFalhas => JTone.warn,
                              EstadoDoServidor.semResposta => JTone.bad,
                              EstadoDoServidor.consultando => JTone.neutral,
                            },
                          ),
                        ),
                        JKeyValue('Aparelho', value: sistemaComVersao()),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            JGroup(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              children: [
                JRow(
                  title: 'Copiar informações de diagnóstico',
                  trailing: Icon(
                    Icons.content_copy_rounded,
                    size: 20,
                    color: p.tint,
                  ),
                  onTap: () => unawaited(_copiar()),
                ),
                JRow(
                  title: 'Licenças de código aberto',
                  chevron: true,
                  onTap: _licencas,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                AppConfig.apiUrlFoiSobrescrita
                    ? 'Este build aponta para um servidor definido na '
                          'compilação.'
                    : 'O mesmo servidor atende DEV, QAS e PRD.',
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// O endereço sem o `https://` e sem o `/api`: o que cabe numa linha.
  String get _enderecoDaApi {
    final uri = Uri.tryParse(AppConfig.apiBaseUrl);
    return uri?.host.isNotEmpty == true ? uri!.host : AppConfig.apiBaseUrl;
  }
}
