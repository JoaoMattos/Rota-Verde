import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../data/dados.dart';
import '../data/saude.dart';
import '../data/secao.dart';
import 'atualizacao_automatica.dart';
import 'consulta_admin.dart';
import 'link_admin.dart';
import 'widgets/admin_widgets.dart';
import 'widgets/corpo_de_consulta.dart';
import 'widgets/secao_view.dart';

/// A Saúde do sistema (tela 13.16): só o que o sistema consegue medir de si
/// mesmo. Não há "disponibilidade de 30 dias" nem gráfico de CPU: a API não
/// guarda histórico (as medidas são em memória e zeram a cada deploy), e
/// desenhar o número sem ter de onde tirá-lo seria mentir numa tela cuja
/// função é não mentir. Atualiza a cada 30 s com a tela à vista.
class SaudeScreen extends StatefulWidget {
  const SaudeScreen({
    super.key,
    this.atualizarACada = const Duration(seconds: 30),
    this.ambiente,
    this.enderecoDaApi,
  });

  final Duration? atualizarACada;

  /// O ambiente do aplicativo; os testes fixam um.
  final String? ambiente;
  final String? enderecoDaApi;

  @override
  State<SaudeScreen> createState() => _SaudeScreenState();
}

class _SaudeScreenState extends State<SaudeScreen>
    with AtualizacaoAutomatica<SaudeScreen> {
  ConsultaAdmin<SaudeVisao>? _c;

  @override
  Duration? get intervaloDeAtualizacao => widget.atualizarACada;

  @override
  bool get atualizacaoPausada => _c?.semAcesso ?? false;

  @override
  Future<void> aoAtualizar() =>
      _c?.carregar(silencioso: true) ?? Future.value();

  String get _ambiente => widget.ambiente ?? AppConfig.environmentTag;
  String get _endereco => widget.enderecoDaApi ?? AppConfig.apiBaseUrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = ConsultaAdmin<SaudeVisao>(
      buscar: AppScope.of(context).admin.saude,
      ler: SaudeVisao.fromJson,
      mensagemDeErro: 'Não foi possível ler a saúde do sistema.',
    );
    iniciarAtualizacao();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const JNavBar(back: 'Mais'),
            Expanded(
              child: CorpoDeConsulta<SaudeVisao>(
                consulta: c,
                rotuloCarregando: 'Lendo a saúde do sistema…',
                cabecalho: [
                  const JLargeTitle(
                    'Saúde do sistema',
                    subtitle: 'O que o sistema consegue medir de si mesmo',
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: ListenableBuilder(
                      listenable: c,
                      builder: (context, _) => IndicadorAoVivo(
                        atualizadoEm: c.atualizadoEm,
                        falhou: c.erroDaAtualizacao != null,
                        aCada: widget.atualizarACada,
                      ),
                    ),
                  ),
                ],
                construir: _conteudo,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _conteudo(BuildContext context, SaudeVisao d) {
    final p = context.j;
    final onde = SecaoAdmin(
      'Onde isto está rodando',
      campos: [
        campo('Aplicativo', 'Rota Verde 1.0.0 · $_ambiente'),
        campo('Endereço da API', _endereco),
        ...d.ambiente.campos.map(
          (f) => CampoAdmin(f.rotulo, f.valor, tom: f.tom),
        ),
      ],
    );
    final armazenamento = d.armazenamento;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: JBanner(
          tone: JTone.warn,
          title: 'OS TRÊS AMBIENTES FALAM COM A MESMA API',
          text:
              'Este aplicativo está em $_ambiente e consulta $_endereco. O '
              'endereço da API é o mesmo em DEV, QAS e PRD, e o banco é um só '
              '(achado de segurança nº 12). Enquanto isso for verdade, '
              'homologar em QAS mexe nos dados de DEV.',
        ),
      ),
      for (final s in d.servicos)
        SecaoView(s, aoAbrirLink: (l) => abrirLinkAdmin(context, l)),
      SecaoView(d.rotasMaisLentas),
      SecaoView(onde),
      const TituloDeBloco('Armazenamento', nota: 'risco conhecido'),
      CartaoAdmin(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Fotos de entrega e anexos do chat ficam em base64 dentro do '
              'banco (até 2 MB cada). O dump, baixado à mão pelo phpMyAdmin, '
              'é o primeiro limite a ser atingido.',
              style: AppTypography.bodySmall.copyWith(color: p.fg2),
            ),
            const SizedBox(height: 12),
            BarraAdmin(
              rotulo: 'Arquivos',
              valor: '${(armazenamento.fracao * 100).round()}%',
              fracao: armazenamento.fracao,
              cor: p.warn,
            ),
            Text(
              '${bytesBr(armazenamento.bytesComBase64)} nas tabelas com '
              'arquivo',
              style: AppTypography.bodySmall.copyWith(color: p.fg2),
            ),
            Text(
              '${bytesBr(armazenamento.bytesTotal)} no total',
              style: AppTypography.bodySmall.copyWith(color: p.fg2),
            ),
          ],
        ),
      ),
      SecaoView(d.maioresTabelas),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: Text(
          'Fontes: consultas diretas ao banco (information_schema, SHOW '
          'STATUS), tabelas pagamento e documento, e as medidas em memória '
          'da API. Rotinas de segundo plano não aparecem aqui porque o '
          'projeto não tem nenhuma: as expirações rodam sob demanda, na hora '
          'da consulta.',
          style: AppTypography.bodySmall.copyWith(color: p.fg2),
        ),
      ),
    ];
  }
}
