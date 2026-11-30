import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/device/gerente_de_posicao.dart';
import '../../../core/fila/acao_na_fila.dart';
import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../../shell/models/modos.dart';
import '../../shell/widgets/navegacao_do_shell.dart';
import '../data/parada.dart';
import 'parada_sheet.dart';
import 'rota_controller.dart';
import 'rota_do_dia_controller.dart';
import 'rota_do_dia_view.dart';
import 'transporte_widgets.dart';

/// A aba Rota, em duas partes:
///
/// - **Rota do dia** (RF40, a que abre): as paradas de um dia, numeradas na
///   ordem em que o servidor as montou (`GET /rota/minha`), com horário,
///   endereço e contato. Cada parada é ligada ao frete aceito pela coleta, e
///   tocar nela abre a viagem: iniciar (com a fila sem sinal), a posição da
///   carga, o contato e o repasse continuam onde estavam;
/// - **Todas as viagens** (telas 7.7 e 7.12): os fretes aceitos de qualquer
///   dia. Quem está em andamento vem primeiro; depois as por fazer, pela data
///   marcada; por último as encerradas.
///
/// Mostra no ícone da aba quantas viagens estão em aberto, e atualiza sozinha a
/// cada [atualizarACada], puxando para baixo e ao voltar para a aba.
class RotaScreen extends StatefulWidget {
  const RotaScreen({
    super.key,
    required this.usuario,
    this.atualizarACada = const Duration(seconds: 20),
    this.agora,
  });

  final User usuario;

  /// Intervalo da atualização automática; `null` desliga (testes).
  final Duration? atualizarACada;

  /// O relógio, para "hoje" e "amanhã" nos cards; os testes fixam um.
  final DateTime Function()? agora;

  @override
  State<RotaScreen> createState() => _RotaScreenState();
}

class _RotaScreenState extends State<RotaScreen> {
  RotaController? _c;
  RotaDoDiaController? _dia;
  Timer? _timer;
  NavegacaoDoShell? _shell;
  int _seloPublicado = 0;
  bool _ativa = true;

  /// 0: a rota do dia; 1: todas as viagens.
  int _aba = 0;

  /// Publica no ícone da aba quantas viagens estão em aberto.
  void _publicarSelo() {
    final n = _c!.abertas;
    if (n == _seloPublicado) return;
    _seloPublicado = n;
    _shell?.definirSelo(AbaId.rota, n);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shell = NavegacaoDoShell.maybeOf(context);
    final ativa = _shell?.estaAtiva(AbaId.rota) ?? true;
    final voltou = ativa && !_ativa;
    _ativa = ativa;
    if (_c == null) {
      final s = AppScope.of(context);
      _c = RotaController(
        usuarioId: widget.usuario.id,
        transporte: s.transporte,
        coletas: s.coletas,
        compras: s.compras,
        pagamentos: s.pagamentos,
        fila: s.fila,
        agora: widget.agora,
      )..addListener(_publicarSelo);
      _dia = RotaDoDiaController(rota: s.rota, agora: widget.agora);
      unawaited(_c!.carregar());
      unawaited(_dia!.carregar());
      final intervalo = widget.atualizarACada;
      if (intervalo != null) {
        _timer = Timer.periodic(intervalo, (_) {
          // A aba escondida (outra aba da barra) não precisa buscar nada.
          if (!mounted || !_ativa) return;
          unawaited(_atualizar());
        });
      }
      return;
    }
    // Voltou para esta aba: lê de novo (acabou de aceitar um frete, talvez).
    if (voltou) unawaited(_atualizar());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c?.dispose();
    _dia?.dispose();
    super.dispose();
  }

  Future<void> _atualizar() => Future.wait([
    _c!.carregar(silencioso: true),
    _dia!.carregar(silencioso: true),
  ]);

  Future<void> _abrir(ParadaDaRota p) async {
    final mudou = await mostrarParada(context, controller: _c!, parada: p);
    if (mudou && mounted) await _atualizar();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    final dia = _dia!;
    return ColoredBox(
      color: p.bg,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            const JLargeTitle('Rota'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: JSegmented(
                labels: const ['Rota do dia', 'Todas as viagens'],
                index: _aba,
                onChanged: (i) => setState(() => _aba = i),
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: ListenableBuilder(
                listenable: Listenable.merge([c, dia]),
                builder: (context, _) =>
                    _aba == 0 ? _rotaDoDia(c, dia) : _conteudo(c),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A rota do dia, com cada parada ligada ao frete aceito da coleta.
  ///
  /// O servidor só monta as paradas do dia escolhido. As viagens em aberto de
  /// outros dias (a que começou ontem e ainda está a caminho, o frete que
  /// acabou de ser aceito para a semana que vem) vêm embaixo, nos cards de
  /// sempre: nenhuma viagem por fazer some da aba por causa do dia.
  Widget _rotaDoDia(RotaController c, RotaDoDiaController dia) {
    final noDia = {for (final pd in dia.paradas) pd.coletaId};
    final outrosDias = dia.estado == EstadoDaLista.carregando
        ? const <ParadaDaRota>[]
        : [
            ...c.emAndamento,
            ...c.aFazer,
          ].where((v) => !noDia.contains(v.coletaId)).toList();
    return _atualizavel(
      ParadasDoDia(
        controller: dia,
        viagemDe: (coletaId) {
          for (final v in c.paradas) {
            if (v.coletaId == coletaId) return v;
          }
          return null;
        },
        aoAbrirViagem: (v) => unawaited(_abrir(v)),
        aoVerFretes: _shell == null ? null : () => _shell?.irPara(AbaId.fretes),
        rodape: [
          if (outrosDias.isNotEmpty) ...[
            const SecaoDaLista('Viagens em aberto de outros dias'),
            for (final v in outrosDias)
              _CartaoDaParada(
                parada: v,
                agora: c.agora,
                aoAbrir: () => unawaited(_abrir(v)),
              ),
          ],
        ],
      ),
    );
  }

  EdgeInsets get _margemDaLista => EdgeInsets.only(
    top: 8,
    bottom: MediaQuery.paddingOf(context).bottom + 16,
  );

  Widget _atualizavel(Widget lista) {
    final p = context.j;
    return RefreshIndicator(
      color: p.tint,
      backgroundColor: p.card,
      onRefresh: _atualizar,
      child: lista,
    );
  }

  Widget _conteudo(RotaController c) {
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return const JLoading(label: 'Carregando a rota…');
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
    if (c.paradas.isEmpty) {
      return _atualizavel(
        ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            JEmpty(
              icon: Icons.route_rounded,
              title: 'Nenhuma rota por enquanto',
              text:
                  'Os fretes que você aceitar aparecem aqui, na ordem em que '
                  'fazê-los.',
              action: _shell == null ? null : 'Ver fretes',
              onAction: () => _shell?.irPara(AbaId.fretes),
            ),
          ],
        ),
      );
    }
    final andamento = c.emAndamento;
    final aFazer = c.aFazer;
    final encerradas = c.encerradas;
    Widget cartao(ParadaDaRota parada) => _CartaoDaParada(
      parada: parada,
      agora: c.agora,
      aoAbrir: () => unawaited(_abrir(parada)),
    );
    return _atualizavel(
      ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: _margemDaLista,
        children: [
          if (andamento.isNotEmpty) ...[
            const SecaoDaLista('Em andamento'),
            for (final parada in andamento) cartao(parada),
          ],
          if (aFazer.isNotEmpty) ...[
            const SecaoDaLista('A fazer'),
            for (final parada in aFazer) cartao(parada),
          ],
          if (andamento.isEmpty && aFazer.isEmpty)
            const JBanner(
              tone: JTone.neutral,
              text: 'Nenhuma viagem em aberto. Veja os fretes para pegar uma.',
            ),
          if (encerradas.isNotEmpty) ...[
            const SecaoDaLista('Encerradas'),
            for (final parada in encerradas) cartao(parada),
          ],
        ],
      ),
    );
  }
}

/// O card de uma viagem: o material, em que ponto está, quando, o frete e o que
/// fazer.
class _CartaoDaParada extends StatelessWidget {
  const _CartaoDaParada({
    required this.parada,
    required this.agora,
    required this.aoAbrir,
  });

  final ParadaDaRota parada;
  final DateTime agora;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final f = parada.frete;
    final etapa = parada.etapa;
    final cores = coresDoTom(p, etapa.tom);
    final quando = quandoDaParada(f.agendadaPara, agora);
    final valor = f.valorCentavos;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: JPressable(
        onTap: aoAbrir,
        semanticLabel: '${f.titulo}, ${etapa.rotulo}',
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  JTile(
                    icon: etapa.icone,
                    background: cores.fundo,
                    foreground: cores.texto,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.titulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.callout.copyWith(
                            color: p.fg,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                        if (f.resumoDaCarga.isNotEmpty)
                          Text(
                            f.resumoDaCarga,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodySmall.copyWith(
                              color: p.fg2,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (valor != null) ...[
                    const SizedBox(width: 10),
                    Text(
                      brl(valor),
                      style: AppTypography.callout.copyWith(
                        color: p.fg,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: ListenableBuilder(
                  listenable: AppScope.of(context).gerenteDePosicao,
                  builder: (context, _) {
                    final g = AppScope.of(context).gerenteDePosicao;
                    final situacao = g.situacaoDe(f.coletaId);
                    return Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        JPill(etapa.rotulo, tone: etapa.tom),
                        // Só diz que a posição está ligada quando o servidor
                        // já recebeu a primeira.
                        if (situacao == SituacaoDoEnvio.enviando)
                          const JPill(
                            'Posição ligada',
                            icon: Icons.near_me_rounded,
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              LinhaDoCartao(
                Icons.place_rounded,
                f.origem.isEmpty
                    ? 'Retirada: endereço não informado'
                    : 'Retirada: ${f.origem}',
              ),
              if (quando != null) LinhaDoCartao(Icons.event_rounded, quando),
              if (etapa.acao != null) ...[
                const SizedBox(height: 12),
                // O início da viagem pode estar guardado na fila (sem
                // conexão): o botão diz isso.
                ListenableBuilder(
                  listenable: AppScope.of(context).fila,
                  builder: (context, _) {
                    final naFila =
                        etapa == EtapaDaParada.pronta &&
                        AppScope.of(context).fila.temPendente(
                          f.coletaId,
                          TipoDeAcao.iniciarViagem,
                        );
                    return JButton(
                      naFila ? 'Início na fila' : etapa.acao!,
                      size: JButtonSize.medium,
                      icon: naFila ? Icons.cloud_upload_rounded : null,
                      onPressed: aoAbrir,
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
