import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_scope.dart';
import '../../../core/device/gerente_de_posicao.dart';
import '../../../core/device/localizacao.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../data/consentimento_de_posicao.dart';
import 'posicao_da_carga_controller.dart';
import 'transporte_widgets.dart';

/// "agora", "há 12 s", "há 3 min", "há 2 h": quanto tempo faz, visto de
/// [agora].
String haQuantoTempo(DateTime desde, DateTime agora) {
  final s = agora.difference(desde).inSeconds;
  if (s < 5) return 'agora';
  if (s < 60) return 'há $s s';
  final min = s ~/ 60;
  if (min < 60) return 'há $min min';
  return 'há ${min ~/ 60} h';
}

/// As coordenadas como os aplicativos de mapa as aceitam ("-23.55052,
/// -46.63331").
String coordenadasEmTexto(double latitude, double longitude) =>
    '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

/// O que a transportadora lê antes de compartilhar a posição (tela 7.9).
/// Devolve `true` só se ela aceitar; fechar a folha equivale a recusar.
Future<bool> mostrarConsentimentoDePosicao(BuildContext context) async {
  final aceitou = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => const _ConsentimentoFolha(),
  );
  return aceitou ?? false;
}

class _ConsentimentoFolha extends StatelessWidget {
  const _ConsentimentoFolha();

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.94,
      ),
      child: JSheetSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JSheetHeader(
              title: 'Compartilhar a posição?',
              subtitle: 'Leia antes de ligar. Vale só para esta viagem.',
              onClose: () => Navigator.of(context).pop(false),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 14, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    JCells(
                      solid: true,
                      children: [
                        for (final item in itensDoConsentimentoDePosicao)
                          JRow(title: item.titulo, subtitle: item.texto),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                      child: Text(
                        'Versão do texto: $versaoDoConsentimentoDePosicao',
                        style: AppTypography.bodySmall.copyWith(color: p.fg3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(
                top: 8,
                bottom: MediaQuery.paddingOf(context).bottom + 12,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  JButton(
                    'Aceitar e compartilhar',
                    size: JButtonSize.capsule,
                    icon: Icons.near_me_rounded,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                  const SizedBox(height: 8),
                  JButton(
                    'Agora não',
                    kind: JButtonKind.alt,
                    size: JButtonSize.capsule,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A seção "Posição para o comprador" da viagem em trânsito (tela 7.9): liga e
/// desliga o compartilhamento da posição e diz **o que está de fato
/// acontecendo**: só mostra "Compartilhando" depois que o servidor recebeu a
/// primeira posição.
class SecaoDaPosicaoNaViagem extends StatefulWidget {
  const SecaoDaPosicaoNaViagem({super.key, required this.coletaId});

  final int coletaId;

  @override
  State<SecaoDaPosicaoNaViagem> createState() => _SecaoDaPosicaoNaViagemState();
}

class _SecaoDaPosicaoNaViagemState extends State<SecaoDaPosicaoNaViagem> {
  EstadoDaPermissao? _bloqueio;
  bool _consentido = false;
  bool _ocupado = false;

  Future<void> _ligar() async {
    if (_ocupado) return;
    final s = AppScope.of(context);
    if (!_consentido) {
      final aceitou = await mostrarConsentimentoDePosicao(context);
      if (!aceitou || !mounted) return;
      _consentido = true;
    }
    setState(() {
      _ocupado = true;
      _bloqueio = null;
    });
    EstadoDaPermissao estado;
    try {
      estado = await s.localizacao.pedir();
    } on Object {
      estado = EstadoDaPermissao.negada;
    }
    if (!mounted) return;
    if (estado != EstadoDaPermissao.concedida) {
      setState(() {
        _ocupado = false;
        _bloqueio = estado;
      });
      return;
    }
    await s.gerenteDePosicao.iniciar(
      widget.coletaId,
      consentimento: versaoDoConsentimentoDePosicao,
    );
    if (!mounted) return;
    setState(() => _ocupado = false);
  }

  Future<void> _parar() async {
    if (_ocupado) return;
    final g = AppScope.of(context).gerenteDePosicao;
    setState(() => _ocupado = true);
    final apagou = await g.parar(widget.coletaId);
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      // Ligar de novo é um aceite novo.
      _consentido = false;
    });
    showJToast(
      context,
      title: 'Compartilhamento encerrado',
      text: apagou
          ? 'A última posição foi apagada do servidor.'
          : 'Parou neste aparelho, mas não foi possível apagar a última '
                'posição agora. Ela deixa de valer quando a entrega terminar.',
      tone: apagou ? JTone.ok : JTone.warn,
    );
  }

  void _abrirAjustes(EstadoDaPermissao estado) => unawaited(
    AppScope.of(context).localizacao.abrirAjustes(estado).catchError((_) {}),
  );

  @override
  Widget build(BuildContext context) {
    final g = AppScope.of(context).gerenteDePosicao;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JSheetHeading('Posição para o comprador'),
        ListenableBuilder(
          listenable: g,
          builder: (context, _) => _cartao(context, g),
        ),
      ],
    );
  }

  Widget _cartao(BuildContext context, GerenteDePosicao g) {
    final p = context.j;
    final situacao = g.situacaoDe(widget.coletaId);
    final ligado = situacao != null;
    final (tom, icone) = switch (situacao) {
      null => (JTone.neutral, Icons.location_off_rounded),
      SituacaoDoEnvio.ligando => (JTone.info, Icons.location_searching_rounded),
      SituacaoDoEnvio.enviando => (JTone.ok, Icons.near_me_rounded),
      SituacaoDoEnvio.atrasado => (JTone.warn, Icons.gps_not_fixed_rounded),
      SituacaoDoEnvio.comFalha => (JTone.bad, Icons.cloud_off_rounded),
    };
    final cores = coresDoTom(p, tom);
    final ultimo = g.de(widget.coletaId)?.ultimoEnvioEm;
    final titulo = switch (situacao) {
      null => 'Posição desligada',
      SituacaoDoEnvio.ligando => 'Ligando o compartilhamento…',
      SituacaoDoEnvio.enviando => 'Compartilhando a posição',
      SituacaoDoEnvio.atrasado => 'Sem enviar a posição',
      SituacaoDoEnvio.comFalha => 'Não está conseguindo enviar',
    };
    final texto = switch (situacao) {
      null =>
        'O comprador ainda não vê onde a carga está. Compartilhe a posição '
            'do aparelho só nesta viagem; você lê o que será compartilhado '
            'antes de ligar.',
      SituacaoDoEnvio.ligando =>
        'Esperando o primeiro sinal do GPS e a resposta do servidor.',
      SituacaoDoEnvio.enviando =>
        'O comprador vê a posição do aparelho. Última enviada '
            '${ultimo == null ? 'agora' : haQuantoTempo(ultimo, g.agora)}.',
      SituacaoDoEnvio.atrasado =>
        'Faz ${ultimo == null ? 'um tempo' : haQuantoTempo(ultimo, g.agora).replaceFirst('há ', '')} '
            'que nenhuma posição chega ao servidor. Confira se o GPS está '
            'ligado e com sinal.',
      SituacaoDoEnvio.comFalha =>
        'Os últimos envios falharam. Verifique a conexão: a posição volta a '
            'ser enviada sozinha quando ela voltar.',
    };
    final aviso = g.avisoDe(widget.coletaId);
    return Container(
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
              JTile(
                icon: icone,
                background: cores.fundo,
                foreground: cores.texto,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: AppTypography.titleMedium.copyWith(color: p.fg),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      texto,
                      style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (aviso != null && !ligado) ...[
            const SizedBox(height: 10),
            JBanner(tone: JTone.neutral, text: aviso),
          ],
          if (_bloqueio != null && !ligado) ...[
            const SizedBox(height: 10),
            _bloqueioBanner(_bloqueio!),
          ],
          const SizedBox(height: 12),
          if (ligado)
            JButton(
              'Parar de compartilhar',
              kind: JButtonKind.alt,
              size: JButtonSize.medium,
              icon: Icons.stop_circle_rounded,
              loading: _ocupado,
              onPressed: _ocupado ? null : () => unawaited(_parar()),
            )
          else
            JButton(
              'Compartilhar posição',
              size: JButtonSize.medium,
              icon: Icons.near_me_rounded,
              loading: _ocupado,
              onPressed: _ocupado ? null : () => unawaited(_ligar()),
            ),
        ],
      ),
    );
  }

  Widget _bloqueioBanner(EstadoDaPermissao estado) => switch (estado) {
    EstadoDaPermissao.servicoDesligado => JBanner(
      tone: JTone.warn,
      text:
          'A localização do aparelho está desligada. Ligue-a nos ajustes e '
          'volte para compartilhar.',
      action: 'Abrir ajustes',
      onAction: () => _abrirAjustes(estado),
    ),
    EstadoDaPermissao.negadaParaSempre => JBanner(
      tone: JTone.warn,
      text:
          'A permissão de localização foi recusada e o sistema não pergunta '
          'mais. Libere a localização deste aplicativo nos ajustes.',
      action: 'Abrir ajustes',
      onAction: () => _abrirAjustes(estado),
    ),
    _ => JBanner(
      tone: JTone.warn,
      text:
          'A permissão de localização não foi concedida, e sem ela o '
          'aplicativo não lê o GPS.',
      action: 'Tentar de novo',
      onAction: () => unawaited(_ligar()),
    ),
  };
}

/// Onde a carga está, para o comprador (tela 5.8): o que a transportadora
/// compartilha, com o "há quanto tempo" e o aviso quando a posição não está em
/// dia. Não há mapa de ruas no aplicativo: mostra a distância e as
/// coordenadas (que se copiam para qualquer aplicativo de mapa).
class CartaoDaPosicaoDaCarga extends StatelessWidget {
  const CartaoDaPosicaoDaCarga({
    super.key,
    required this.controller,
    this.ondeEstou,
  });

  final PosicaoDaCargaController controller;

  /// O endereço do cadastro do comprador (o destino do frete), para a
  /// distância em linha reta; `null` se o cadastro não tem coordenadas.
  final ({double latitude, double longitude})? ondeEstou;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _conteudo(context),
    );
  }

  Widget _conteudo(BuildContext context) {
    final p = context.j;
    final c = controller;
    final pos = c.posicao;

    Widget cartao({
      required JTone tom,
      required IconData icone,
      required String titulo,
      required String texto,
      List<Widget> depois = const [],
    }) {
      final cores = coresDoTom(p, tom);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.cell,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                JTile(
                  icon: icone,
                  background: cores.fundo,
                  foreground: cores.texto,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: AppTypography.titleMedium.copyWith(color: p.fg),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        texto,
                        style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ...depois,
        ],
      );
    }

    if (pos == null) {
      if (c.carregando) {
        return cartao(
          tom: JTone.neutral,
          icone: Icons.location_searching_rounded,
          titulo: 'Procurando a posição…',
          texto: 'Consultando o servidor.',
        );
      }
      return cartao(
        tom: JTone.neutral,
        icone: Icons.cloud_off_rounded,
        titulo: 'Posição indisponível',
        texto: c.erro ?? 'Não foi possível ver a posição agora.',
        depois: [
          const SizedBox(height: 10),
          JButton(
            'Tentar de novo',
            kind: JButtonKind.alt,
            size: JButtonSize.medium,
            onPressed: () => unawaited(c.atualizar()),
          ),
        ],
      );
    }

    if (!pos.compartilhando) {
      return cartao(
        tom: JTone.neutral,
        icone: Icons.location_off_rounded,
        titulo: 'Posição não compartilhada',
        texto:
            'A transportadora ainda não ligou o compartilhamento. Quando ela '
            'ligar, a posição da carga aparece aqui.',
        depois: [
          if (c.erro != null) ...[
            const SizedBox(height: 10),
            JBanner(tone: JTone.neutral, text: c.erro!),
          ],
        ],
      );
    }

    final atualizadoEm = pos.atualizadoEm;
    final velha =
        pos.desatualizada ||
        (atualizadoEm != null &&
            c.agora.difference(atualizadoEm) > const Duration(minutes: 10));
    final km = ondeEstou == null
        ? null
        : pos.distanciaKm(ondeEstou!.latitude, ondeEstou!.longitude);
    final coordenadas = pos.temPonto
        ? coordenadasEmTexto(pos.latitude!, pos.longitude!)
        : null;
    return cartao(
      tom: velha ? JTone.warn : JTone.ok,
      icone: velha ? Icons.gps_not_fixed_rounded : Icons.near_me_rounded,
      titulo: velha ? 'Posição desatualizada' : 'Posição ao vivo',
      texto: velha
          ? 'A transportadora está há mais de 10 minutos sem enviar posição '
                'nova; o ponto abaixo pode já não ser onde a carga está.'
          : 'Atualizada '
                '${atualizadoEm == null ? 'agora' : haQuantoTempo(atualizadoEm, c.agora)}.',
      depois: [
        const SizedBox(height: 10),
        JCells(
          solid: true,
          children: [
            if (km != null)
              JRow(
                title: 'Do endereço do seu cadastro',
                value: distanciaEmLinhaReta(km),
              ),
            if (coordenadas != null)
              JRow(
                title: 'Coordenadas',
                value: coordenadas,
                trailing: Icon(Icons.copy_rounded, size: 18, color: p.fg3),
                onTap: () => unawaited(_copiar(context, coordenadas)),
              ),
            if (pos.precisaoM != null)
              JRow(
                title: 'Precisão do GPS',
                value: '± ${pos.precisaoM!.round()} m',
              ),
          ],
        ),
        if (c.erro != null) ...[
          const SizedBox(height: 10),
          JBanner(
            tone: JTone.neutral,
            text: 'Não foi possível atualizar agora: ${c.erro}',
          ),
        ],
      ],
    );
  }

  Future<void> _copiar(BuildContext context, String texto) async {
    try {
      await Clipboard.setData(ClipboardData(text: texto));
    } on Object {
      return;
    }
    if (!context.mounted) return;
    showJToast(context, title: 'Coordenadas copiadas', tone: JTone.info);
  }
}
