import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_scope.dart';
import '../../../core/device/gerente_de_posicao.dart';
import '../../../core/fila/acao_na_fila.dart';
import '../../../core/format/datas.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/calendario.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/parada.dart';
import '../data/rota_do_dia.dart';
import 'rota_do_dia_controller.dart';
import 'transporte_widgets.dart';

/// O dia da rota, com "anterior" e "próximo" dos lados e o calendário ao tocar
/// no meio; no calendário, "Hoje" volta para hoje.
class SeletorDeDia extends StatelessWidget {
  const SeletorDeDia({super.key, required this.controller});

  final RotaDoDiaController controller;

  Future<void> _calendario(BuildContext context) async {
    final escolhido = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.j.dim,
      builder: (_) =>
          _CalendarioDaRota(dia: controller.dia, hoje: controller.hoje),
    );
    if (escolhido != null) unawaited(controller.irPara(escolhido));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Row(
        children: [
          JCircleButton(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Dia anterior',
            onTap: () => unawaited(c.diaAnterior()),
          ),
          Expanded(
            child: JPressable(
              onTap: () => unawaited(_calendario(context)),
              semanticLabel: 'Escolher o dia, ${c.rotulo}',
              child: Column(
                children: [
                  Text(
                    c.rotulo,
                    style: AppTypography.titleMedium.copyWith(color: p.fg),
                  ),
                  Text(
                    diaExtenso(c.dia),
                    style: AppTypography.bodySmall.copyWith(color: p.fg2),
                  ),
                ],
              ),
            ),
          ),
          JCircleButton(
            icon: Icons.chevron_right_rounded,
            tooltip: 'Próximo dia',
            onTap: () => unawaited(c.proximoDia()),
          ),
        ],
      ),
    );
  }
}

/// O calendário do mês para pular a um dia qualquer (passado ou futuro).
class _CalendarioDaRota extends StatefulWidget {
  const _CalendarioDaRota({required this.dia, required this.hoje});

  final DateTime dia;
  final DateTime hoje;

  @override
  State<_CalendarioDaRota> createState() => _CalendarioDaRotaState();
}

class _CalendarioDaRotaState extends State<_CalendarioDaRota> {
  late DateTime _mes = widget.dia;

  /// Todos os dias do mês valem: a rota de qualquer dia pode ser lida.
  Set<DateTime> get _dias => {
    for (var d = 1; d <= DateTime(_mes.year, _mes.month + 1, 0).day; d++)
      DateTime(_mes.year, _mes.month, d),
  };

  @override
  Widget build(BuildContext context) => JSheetSurface(
    child: Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          JSheetHeader(
            title: 'Escolher o dia',
            subtitle: 'A rota de qualquer dia, passado ou futuro',
            onClose: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 12),
          JCalendar(
            mes: _mes,
            disponiveis: _dias,
            selecionado: widget.dia,
            hoje: widget.hoje,
            onSelecionar: (d) => Navigator.of(context).pop(soData(d)),
            onMes: (d) =>
                setState(() => _mes = DateTime(_mes.year, _mes.month + d)),
          ),
          const SizedBox(height: 10),
          JButton(
            'Hoje',
            kind: JButtonKind.alt,
            size: JButtonSize.medium,
            onPressed: () => Navigator.of(context).pop(widget.hoje),
          ),
        ],
      ),
    ),
  );
}

/// As paradas de um dia (RF32), numeradas na ordem do servidor: o horário, o
/// que se faz (retirada ou entrega), o endereço, a carga, a distância da
/// anterior e o contato, com telefone e e-mail que abrem a ligação e o e-mail
/// (ou se copiam, se o aparelho não abrir).
///
/// Para a transportadora, [viagemDe] liga a parada ao frete aceito (pelo
/// `coletaId`): o card mostra a etapa da viagem, "Iniciar viagem" na retirada
/// pronta e abre a folha da viagem ([aoAbrirViagem]), onde continuam o início
/// com a fila sem sinal e a posição da carga. Sem ela (comprador e vendedor),
/// a parada só informa.
class ParadasDoDia extends StatelessWidget {
  const ParadasDoDia({
    super.key,
    required this.controller,
    this.viagemDe,
    this.aoAbrirViagem,
    this.rodape = const [],
    this.aoVerFretes,
  });

  final RotaDoDiaController controller;
  final ParadaDaRota? Function(int coletaId)? viagemDe;
  final void Function(ParadaDaRota viagem)? aoAbrirViagem;

  /// O que vem depois das paradas, em qualquer estado já lido (as viagens em
  /// aberto de outros dias, na aba da transportadora).
  final List<Widget> rodape;

  /// "Ver fretes" no vazio (só quando há para onde ir).
  final VoidCallback? aoVerFretes;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final topo = <Widget>[SeletorDeDia(controller: c)];
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return Column(
          children: [
            ...topo,
            const Expanded(child: JLoading(label: 'Carregando a rota do dia…')),
          ],
        );
      case EstadoDaLista.erro:
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ...topo,
            JEmpty(
              icon: Icons.cloud_off_rounded,
              title: 'Não foi possível carregar',
              text: c.erro ?? 'Tente novamente.',
              action: 'Tentar de novo',
              onAction: () => unawaited(c.carregar()),
            ),
            ...rodape,
          ],
        );
      case EstadoDaLista.pronto:
        break;
    }
    final paradas = c.paradas;
    if (paradas.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + 16,
        ),
        children: [
          ...topo,
          JEmpty(
            icon: Icons.route_rounded,
            title: c.ehHoje
                ? 'Nenhuma parada hoje'
                : 'Nenhuma parada em ${diaCurto(c.dia)}',
            text:
                'As retiradas e as entregas marcadas para este dia aparecem '
                'aqui, na ordem em que fazê-las.',
            action: aoVerFretes == null || rodape.isNotEmpty
                ? null
                : 'Ver fretes',
            onAction: aoVerFretes,
          ),
          ...rodape,
        ],
      );
    }
    final km = c.rota?.distanciaTotalKm;
    final quantas = paradas.length == 1
        ? '1 parada'
        : '${paradas.length} paradas';
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + 16,
      ),
      children: [
        ...topo,
        SecaoDaLista(
          km == null || km <= 0
              ? quantas
              : '$quantas · ${distanciaEmLinhaReta(km)}',
        ),
        for (final parada in paradas)
          _CartaoDaParadaDoDia(
            key: ValueKey(parada.chave),
            parada: parada,
            viagem: viagemDe?.call(parada.coletaId),
            aoAbrirViagem: aoAbrirViagem,
          ),
        ...rodape,
      ],
    );
  }
}

class _CartaoDaParadaDoDia extends StatelessWidget {
  const _CartaoDaParadaDoDia({
    super.key,
    required this.parada,
    required this.viagem,
    required this.aoAbrirViagem,
  });

  final ParadaDoDia parada;

  /// O frete aceito desta coleta (só para a transportadora).
  final ParadaDaRota? viagem;
  final void Function(ParadaDaRota viagem)? aoAbrirViagem;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final pd = parada;
    final v = viagem;
    final abrir = v == null || aoAbrirViagem == null
        ? null
        : () => aoAbrirViagem!(v);
    final horario = pd.horario;
    final carga = [
      if (pd.materiais.isNotEmpty) pd.materiais.join(', '),
      ?pd.quantidade,
    ].join(' · ');
    final distancia = pd.distanciaDaAnteriorKm;
    final etapa = v?.etapa;
    final card = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              JAvatar(
                '${pd.ordem}',
                size: 34,
                kind: pd.tipo == TipoDeParada.retirada
                    ? JAvatarKind.verde
                    : JAvatarKind.azul,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [pd.tipo.rotulo, ?horario].join(' · '),
                      style: AppTypography.callout.copyWith(
                        color: p.fg,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                    Text(
                      pd.endereco ?? 'Endereço não informado',
                      style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                    ),
                    // Os selos embaixo do título, e não ao lado: com a letra
                    // grande, "Aguardando pagamento" ao lado não cabe.
                    const SizedBox(height: 6),
                    _Situacao(parada: pd, etapa: etapa),
                  ],
                ),
              ),
            ],
          ),
          if (carga.isNotEmpty) LinhaDoCartao(Icons.inventory_2_rounded, carga),
          if (distancia != null)
            LinhaDoCartao(
              Icons.straighten_rounded,
              distancia < 1
                  ? 'Menos de 1 km da parada anterior, em linha reta'
                  : '≈ ${distancia.round()} km da parada anterior, em linha '
                        'reta',
            ),
          if (pd.contato != null) _Contato(contato: pd.contato!),
          // A retirada pronta para sair abre a viagem, onde ela começa (com a
          // fila sem sinal, como antes).
          if (pd.tipo == TipoDeParada.retirada &&
              etapa != null &&
              etapa.acao != null &&
              abrir != null) ...[
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: AppScope.of(context).fila,
              builder: (context, _) {
                final naFila = AppScope.of(
                  context,
                ).fila.temPendente(pd.coletaId, TipoDeAcao.iniciarViagem);
                return JButton(
                  naFila ? 'Início na fila' : etapa.acao!,
                  size: JButtonSize.medium,
                  icon: naFila ? Icons.cloud_upload_rounded : null,
                  onPressed: abrir,
                );
              },
            ),
          ],
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: abrir == null
          ? Semantics(
              label: 'Parada ${pd.ordem}, ${pd.tipo.rotulo}',
              child: card,
            )
          : JPressable(
              onTap: abrir,
              semanticLabel: 'Parada ${pd.ordem}, ${pd.tipo.rotulo}',
              child: card,
            ),
    );
  }
}

/// O selo da parada: a etapa da viagem (transportadora) ou a situação da
/// coleta, e "Posição ligada" quando o servidor já recebe a posição.
class _Situacao extends StatelessWidget {
  const _Situacao({required this.parada, required this.etapa});

  final ParadaDoDia parada;
  final EtapaDaParada? etapa;

  @override
  Widget build(BuildContext context) {
    final g = AppScope.of(context).gerenteDePosicao;
    return ListenableBuilder(
      listenable: g,
      builder: (context, _) => Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          if (etapa != null)
            JPill(etapa!.rotulo, tone: etapa!.tom)
          else
            JPill(
              parada.situacao,
              tone: parada.emTransito ? JTone.info : JTone.neutral,
            ),
          if (g.situacaoDe(parada.coletaId) == SituacaoDoEnvio.enviando)
            const JPill('Posição ligada', icon: Icons.near_me_rounded),
        ],
      ),
    );
  }
}

/// Com quem falar na parada. Telefone e e-mail abrem a ligação e o e-mail; se
/// o aparelho não abrir (sem discador, sem e-mail configurado), o texto vai
/// para a área de transferência e a tela avisa.
class _Contato extends StatelessWidget {
  const _Contato({required this.contato});

  final ContatoDaParada contato;

  Future<void> _abrir(
    BuildContext context,
    Uri endereco,
    String texto,
    String rotulo,
  ) async {
    final abriu = await AppScope.of(context).abridorDeLinks.abrir(endereco);
    if (abriu || !context.mounted) return;
    try {
      await Clipboard.setData(ClipboardData(text: texto));
    } on Object {
      // Sem área de transferência não há o que avisar.
      return;
    }
    if (!context.mounted) return;
    showJToast(context, title: '$rotulo copiado', tone: JTone.info);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final ct = contato;
    final quem = [
      ct.papel?.rotulo ?? 'Contato',
      [
        ?ct.nome,
        if (ct.empresa != null && ct.empresa != ct.nome) ct.empresa!,
      ].join(' · '),
    ].where((t) => t.isNotEmpty).join(': ');
    final telefone = ct.telefone;
    final email = ct.email;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: p.cell,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              quem,
              style: AppTypography.bodyMedium.copyWith(
                color: p.fg,
                fontVariations: const [FontVariation('wght', 600)],
              ),
            ),
            if (telefone != null)
              _LinhaTocavel(
                icone: Icons.call_rounded,
                texto: telefone,
                rotulo: 'Ligar para $telefone',
                aoTocar: () => unawaited(
                  _abrir(
                    context,
                    Uri(
                      scheme: 'tel',
                      path: telefone.replaceAll(RegExp(r'[^\d+]'), ''),
                    ),
                    telefone,
                    'Telefone',
                  ),
                ),
              ),
            if (email != null)
              _LinhaTocavel(
                icone: Icons.mail_rounded,
                texto: email,
                rotulo: 'Escrever para $email',
                aoTocar: () => unawaited(
                  _abrir(
                    context,
                    Uri(scheme: 'mailto', path: email),
                    email,
                    'E-mail',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LinhaTocavel extends StatelessWidget {
  const _LinhaTocavel({
    required this.icone,
    required this.texto,
    required this.rotulo,
    required this.aoTocar,
  });

  final IconData icone;
  final String texto;
  final String rotulo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return JPressable(
      onTap: aoTocar,
      semanticLabel: rotulo,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icone, size: 18, color: p.tint),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texto,
                style: AppTypography.bodyMedium.copyWith(color: p.tint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
