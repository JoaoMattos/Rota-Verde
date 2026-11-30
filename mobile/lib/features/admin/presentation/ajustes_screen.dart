import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../data/ajustes.dart';
import 'consulta_admin.dart';
import 'link_admin.dart';
import 'widgets/corpo_de_consulta.dart';
import 'widgets/secao_view.dart';

/// O que a leitura de Ajustes junta: a configuração do servidor e os dois
/// provedores (de rotas públicas, que podem falhar sem derrubar a tela).
typedef LeituraDeAjustes = ({
  AjustesVisao ajustes,
  Object? pagamento,
  Object? documentos,
});

/// Os Ajustes (tela 13.17): a configuração que **está valendo**, lida da
/// própria fonte. Só leitura, de propósito: nenhuma destas regras mora no
/// banco, e um campo que "editasse" a taxa gravaria um número que o cálculo
/// não lê, o pior tipo de botão, o que parece funcionar.
class AjustesScreen extends StatefulWidget {
  const AjustesScreen({super.key, this.enderecoDaApi});

  /// O endereço da API que o aplicativo usa; os testes fixam um.
  final String? enderecoDaApi;

  @override
  State<AjustesScreen> createState() => _AjustesScreenState();
}

class _AjustesScreenState extends State<AjustesScreen> {
  ConsultaAdmin<LeituraDeAjustes>? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    Future<Object?> opcional(Future<dynamic> Function() ler) async {
      try {
        return await ler();
      } on Object {
        return null;
      }
    }

    _c = ConsultaAdmin<LeituraDeAjustes>(
      buscar: () async {
        final ajustes = await s.admin.ajustes();
        return {
          'ajustes': ajustes,
          'pagamento': await opcional(s.pagamentos.provedor),
          'documentos': await opcional(s.documentos.provedor),
        };
      },
      ler: (j) {
        final m = j as Map<String, Object?>;
        return (
          ajustes: AjustesVisao.fromJson(m['ajustes']),
          pagamento: m['pagamento'],
          documentos: m['documentos'],
        );
      },
      mensagemDeErro: 'Não foi possível ler os ajustes. Tente novamente.',
    );
    unawaited(_c!.carregar());
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const JNavBar(back: 'Mais'),
            Expanded(
              child: CorpoDeConsulta<LeituraDeAjustes>(
                consulta: _c!,
                rotuloCarregando: 'Lendo os ajustes…',
                cabecalho: const [
                  JLargeTitle(
                    'Ajustes',
                    subtitle: 'A configuração que está valendo',
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: JBanner(
                      tone: JTone.info,
                      title: 'SOMENTE LEITURA',
                      text:
                          'Estes valores estão no código e nas variáveis do '
                          'servidor, não no banco. Mudar um deles é uma '
                          'alteração de código revisada e publicada pela Dev; '
                          'esta tela mostra o que está valendo agora.',
                    ),
                  ),
                ],
                construir: (context, l) {
                  final a = l.ajustes;
                  return [
                    SecaoView(a.comissoes),
                    SecaoView(a.prazos),
                    SecaoView(a.limites),
                    SecaoView(
                      a.administradores,
                      aoAbrirLink: (link) => abrirLinkAdmin(context, link),
                    ),
                    SecaoView(a.seguranca),
                    SecaoView(a.registroDeChamadas),
                    SecaoView(
                      AjustesVisao.provedores(
                        pagamento: l.pagamento,
                        documentos: l.documentos,
                      ),
                    ),
                    SecaoView(a.papeisEditaveis),
                    SecaoView(
                      a.ambiente(
                        enderecoDaApi:
                            widget.enderecoDaApi ?? AppConfig.apiBaseUrl,
                      ),
                    ),
                  ];
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
