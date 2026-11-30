import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/format/coleta.dart';
import '../../../core/format/datas.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../../shell/models/modos.dart';
import '../../shell/widgets/navegacao_do_shell.dart';
import '../data/conversa.dart';
import 'conversa_screen.dart';
import 'conversas_controller.dart';

/// A aba Mensagens: uma conversa por coleta em que a pessoa é parte (tela 8.1),
/// com a contraparte, a carga, a última mensagem e o que não foi lido.
///
/// O ícone da aba mostra quantas mensagens esperam leitura. Atualiza sozinha a
/// cada [atualizarACada] com a aba à vista (e bem mais devagar escondida, só
/// para o selo não ficar velho), puxando para baixo e ao voltar para a aba.
class MensagensScreen extends StatefulWidget {
  const MensagensScreen({
    super.key,
    required this.usuario,
    this.atualizarACada = const Duration(seconds: 20),
    this.agora,
  });

  final User usuario;

  /// Intervalo da atualização automática; `null` desliga (testes).
  final Duration? atualizarACada;

  /// O relógio, para "hoje" nas horas da lista; os testes fixam um.
  final DateTime Function()? agora;

  @override
  State<MensagensScreen> createState() => _MensagensScreenState();
}

class _MensagensScreenState extends State<MensagensScreen> {
  /// Escondida, a aba lê só a cada tantos ciclos (o selo não precisa de mais).
  static const _ciclosComAbaEscondida = 3;

  ConversasController? _c;
  Timer? _timer;
  NavegacaoDoShell? _shell;
  int _seloPublicado = 0;
  bool _ativa = true;
  int _ciclos = 0;

  DateTime get _agora => (widget.agora ?? DateTime.now)();

  /// Publica no ícone da aba quantas mensagens não foram lidas.
  void _publicarSelo() {
    final n = _c!.naoLidas;
    if (n == _seloPublicado) return;
    _seloPublicado = n;
    _shell?.definirSelo(AbaId.mensagens, n);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shell = NavegacaoDoShell.maybeOf(context);
    final ativa = _shell?.estaAtiva(AbaId.mensagens) ?? true;
    final voltou = ativa && !_ativa;
    _ativa = ativa;
    if (_c == null) {
      _c = ConversasController(
        usuarioId: widget.usuario.id,
        api: AppScope.of(context).mensagens,
      )..addListener(_publicarSelo);
      unawaited(_c!.carregar());
      final intervalo = widget.atualizarACada;
      if (intervalo != null) {
        _timer = Timer.periodic(intervalo, (_) {
          if (!mounted) return;
          _ciclos++;
          if (!_ativa && _ciclos % _ciclosComAbaEscondida != 0) return;
          unawaited(_c!.carregar(silencioso: true));
        });
      }
      return;
    }
    // Voltou para esta aba: lê de novo, que pode ter chegado mensagem.
    if (voltou) unawaited(_c!.carregar(silencioso: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c?.dispose();
    super.dispose();
  }

  Future<void> _atualizar() => _c!.carregar(silencioso: true);

  Future<void> _abrir(Conversa conversa) async {
    await mostrarConversa(
      context,
      coletaId: conversa.coletaId,
      usuarioId: widget.usuario.id,
      papel: conversa.papel,
      nome: conversa.nome,
      detalhe: conversa.resumoMaterial,
      statusColeta: conversa.statusColeta,
    );
    // Abrir a conversa a marcou como lida: a lista (e o selo) precisam saber.
    if (mounted) await _c!.carregar(silencioso: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return ColoredBox(
      color: p.bg,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            const JLargeTitle('Mensagens'),
            Expanded(
              child: ListenableBuilder(
                listenable: c,
                builder: (context, _) => _conteudo(c),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _atualizavel(Widget lista) {
    final p = context.j;
    return RefreshIndicator(
      color: p.tint,
      backgroundColor: p.card,
      onRefresh: _atualizar,
      child: lista,
    );
  }

  Widget _conteudo(ConversasController c) {
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return const JLoading(label: 'Carregando as conversas…');
      case EstadoDaLista.erro:
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            JEmpty(
              icon: Icons.cloud_off_rounded,
              title: 'Não foi possível carregar',
              text: c.erro ?? 'Tente novamente.',
              action: 'Tentar de novo',
              onAction: () => unawaited(c.carregar()),
            ),
          ],
        );
      case EstadoDaLista.pronto:
        break;
    }
    if (c.conversas.isEmpty) {
      return _atualizavel(
        ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            JEmpty(
              icon: Icons.forum_rounded,
              title: 'Nenhuma conversa ainda',
              text:
                  'Elas aparecem aqui quando você compra, vende ou transporta '
                  'um resíduo.',
            ),
          ],
        ),
      );
    }
    return _atualizavel(
      ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          top: 8,
          bottom: MediaQuery.paddingOf(context).bottom + 16,
        ),
        children: [
          for (final conversa in c.conversas)
            _CartaoDaConversa(
              conversa: conversa,
              usuarioId: widget.usuario.id,
              agora: _agora,
              aoAbrir: () => unawaited(_abrir(conversa)),
            ),
        ],
      ),
    );
  }
}

/// "14:32" para uma conversa de hoje, "24/10" para as outras.
String momentoNaLista(DateTime quando, DateTime agora) {
  final mesmoDia = soData(quando) == soData(agora);
  if (mesmoDia) return hora(quando.hour, quando.minute);
  final dia = quando.day.toString().padLeft(2, '0');
  final mes = quando.month.toString().padLeft(2, '0');
  return '$dia/$mes';
}

class _CartaoDaConversa extends StatelessWidget {
  const _CartaoDaConversa({
    required this.conversa,
    required this.usuarioId,
    required this.agora,
    required this.aoAbrir,
  });

  final Conversa conversa;
  final int usuarioId;
  final DateTime agora;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = conversa;
    final naoLida = c.naoLidas > 0;
    final quando = c.ultima?.criadoEm;
    final papel = c.papel;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: JPressable(
        onTap: aoAbrir,
        semanticLabel: 'Conversa com ${c.nome}',
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              JAvatar(
                iniciais(c.outras.isEmpty ? '#' : c.outras.first.nome),
                size: 44,
                kind: switch (papel) {
                  PapelNaConversa.comprador => JAvatarKind.azul,
                  PapelNaConversa.transportadora => JAvatarKind.ambar,
                  _ => JAvatarKind.verde,
                },
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.nome,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.callout.copyWith(
                              color: p.fg,
                              fontVariations: const [
                                FontVariation('wght', 600),
                              ],
                            ),
                          ),
                        ),
                        if (quando != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            momentoNaLista(quando, agora),
                            style: AppTypography.bodySmall.copyWith(
                              color: p.fg3,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (papel != null) ...[
                          JPill(papel.rotulo, tone: papel.tom),
                          const SizedBox(width: 6),
                        ],
                        if (c.novo) ...[
                          const JPill('Novo'),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            c.resumoMaterial,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodySmall.copyWith(
                              color: p.fg2,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.previa(usuarioId),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyMedium.copyWith(
                              color: naoLida ? p.fg : p.fg2,
                              fontVariations: [
                                FontVariation('wght', naoLida ? 600 : 400),
                              ],
                            ),
                          ),
                        ),
                        if (naoLida) ...[
                          const SizedBox(width: 8),
                          Container(
                            constraints: const BoxConstraints(minWidth: 22),
                            height: 22,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: p.bad,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Text(
                              c.naoLidas > 99 ? '99+' : '${c.naoLidas}',
                              style: AppTypography.pill.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Coleta #${c.coletaId} · ${rotuloDaColeta(c.statusColeta)}',
                      style: AppTypography.bodySmall.copyWith(color: p.fg3),
                    ),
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
