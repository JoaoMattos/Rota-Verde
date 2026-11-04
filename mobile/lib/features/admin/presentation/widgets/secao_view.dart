import 'package:flutter/material.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../data/secao.dart';
import 'admin_widgets.dart';

/// Desenha uma [SecaoAdmin]: título com selo, aviso, ficha de campos, lista de
/// itens e botões. É assim que as nove abas do pedido, as cinco do anúncio e as
/// cinco da conta cabem no celular com a mesma cara.
class SecaoView extends StatelessWidget {
  const SecaoView(this.secao, {super.key, this.aoAbrirLink, this.aoAcao});

  final SecaoAdmin secao;

  /// Toque num nome ou número que leva a outra tela do painel.
  final void Function(LinkAdmin link)? aoAbrirLink;

  /// Toque num botão da seção (baixar o PDF de um documento).
  final void Function(AcaoAdmin acao)? aoAcao;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final s = secao;
    final vazia = s.semConteudo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TituloDeBloco(
          s.titulo,
          nota: s.subtitulo,
          trailing: s.etiqueta == null ? null : SeloAdmin(s.etiqueta!),
        ),
        CartaoAdmin(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (s.aviso != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: JBanner(tone: JTone.warn, text: s.aviso!),
                ),
              if (s.campos.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    children: [
                      for (var i = 0; i < s.campos.length; i++)
                        Padding(
                          padding: EdgeInsets.only(top: i == 0 ? 0 : 9),
                          child: _CampoView(
                            s.campos[i],
                            aoAbrirLink: aoAbrirLink,
                          ),
                        ),
                    ],
                  ),
                ),
              if (s.campos.isNotEmpty && s.itens.isNotEmpty)
                Container(height: 1, color: p.sep),
              for (var i = 0; i < s.itens.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 14),
                    child: Container(height: 1, color: p.sep),
                  ),
                _ItemView(s.itens[i], aoAbrirLink: aoAbrirLink),
              ],
              if (s.acoes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in s.acoes)
                        JButton(
                          a.rotulo,
                          icon: a.icone,
                          kind: JButtonKind.tonal,
                          size: JButtonSize.medium,
                          block: false,
                          onPressed: aoAcao == null ? null : () => aoAcao!(a),
                        ),
                    ],
                  ),
                ),
              if (vazia && s.aviso == null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    s.vazio ?? 'Nada para mostrar.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                  ),
                ),
              if (vazia && s.aviso != null && s.vazio != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                    s.vazio!,
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                  ),
                ),
            ],
          ),
        ),
        if (s.rodape != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: Text(
              s.rodape!,
              style: AppTypography.bodySmall.copyWith(color: p.fg2),
            ),
          ),
      ],
    );
  }
}

class _CampoView extends StatelessWidget {
  const _CampoView(this.campo, {this.aoAbrirLink});

  final CampoAdmin campo;
  final void Function(LinkAdmin link)? aoAbrirLink;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final link = campo.link;
    final abre = link != null && aoAbrirLink != null;
    final cor = abre
        ? p.tint
        : campo.tom == null
        ? p.fg
        : corDoTexto(p, campo.tom!);
    final valor = Text(
      campo.valor,
      textAlign: TextAlign.right,
      style: AppTypography.bodyMedium.copyWith(
        color: cor,
        fontVariations: const [FontVariation('wght', 500)],
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          flex: 4,
          child: Text(
            campo.rotulo,
            style: AppTypography.bodyMedium.copyWith(color: p.fg2),
          ),
        ),
        const SizedBox(width: 14),
        Flexible(
          flex: 6,
          child: Align(
            alignment: Alignment.centerRight,
            child: abre
                ? JPressable(
                    onTap: () => aoAbrirLink!(link),
                    semanticLabel: '${campo.rotulo}: ${campo.valor}',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: valor),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: p.tint,
                        ),
                      ],
                    ),
                  )
                : valor,
          ),
        ),
      ],
    );
  }
}

class _ItemView extends StatelessWidget {
  const _ItemView(this.item, {this.aoAbrirLink});

  final ItemAdmin item;
  final void Function(LinkAdmin link)? aoAbrirLink;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final link = item.link;
    final abre = link != null && aoAbrirLink != null;
    final cor = item.alerta ? p.bad : p.fg;
    final corpo = Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.alerta) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(Icons.error_rounded, size: 18, color: p.bad),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.titulo,
                  style: AppTypography.bodyMedium.copyWith(
                    color: cor,
                    fontVariations: const [FontVariation('wght', 600)],
                  ),
                ),
                if (item.detalhe != null && item.detalhe!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      item.detalhe!,
                      style: AppTypography.bodySmall.copyWith(color: p.fg2),
                    ),
                  ),
                for (final c in item.campos)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: _CampoView(c, aoAbrirLink: aoAbrirLink),
                  ),
                if (item.quando != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      item.quando!,
                      style: AppTypography.bodySmall.copyWith(color: p.fg2),
                    ),
                  ),
              ],
            ),
          ),
          if (item.etiqueta != null) ...[
            const SizedBox(width: 10),
            SeloAdmin(item.etiqueta!),
          ],
          if (abre) ...[
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 20, color: p.fg3),
          ],
        ],
      ),
    );
    if (!abre) return corpo;
    return JPressable(
      onTap: () => aoAbrirLink!(link),
      semanticLabel: item.titulo,
      child: corpo,
    );
  }
}
