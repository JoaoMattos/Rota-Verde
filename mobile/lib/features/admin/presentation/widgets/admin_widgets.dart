import 'package:flutter/material.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/fields.dart';
import '../../data/dados.dart';
import '../../data/secao.dart';

/// A cor do texto de um tom, na paleta do tema.
Color corDoTexto(JPalette p, JTone tom) => coresDoTom(p, tom).texto;

/// O selo de uma [EtiquetaAdmin]: texto sempre, e de uma linha só (corta com
/// reticências em vez de estourar a linha).
class SeloAdmin extends StatelessWidget {
  const SeloAdmin(this.etiqueta, {super.key});

  final EtiquetaAdmin etiqueta;

  @override
  Widget build(BuildContext context) {
    final c = coresDoTom(context.j, etiqueta.tom);
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: c.fundo,
        borderRadius: BorderRadius.circular(11),
      ),
      // `widthFactor: 1` faz o selo ter a largura do texto (com `alignment` no
      // Container ele abriria até o máximo).
      child: Center(
        widthFactor: 1,
        child: Text(
          etiqueta.texto,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.pill.copyWith(color: c.texto),
        ),
      ),
    );
  }
}

/// Cartão branco de canto 16, onde o painel põe cada bloco.
class CartaoAdmin extends StatelessWidget {
  const CartaoAdmin({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 14),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin,
    child: Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: context.j.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    ),
  );
}

/// O cartão de um item de lista: toca para abrir o detalhe. Com [alerta]
/// ganha contorno vermelho (suspensa, falha), e o texto do cartão diz o motivo.
class CartaoDeItem extends StatelessWidget {
  const CartaoDeItem({
    super.key,
    required this.child,
    this.aoTocar,
    this.rotulo,
    this.alerta = false,
  });

  final Widget child;
  final VoidCallback? aoTocar;
  final String? rotulo;
  final bool alerta;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final corpo = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: alerta
            ? Border.all(color: p.bad.withValues(alpha: 0.55), width: 1.5)
            : null,
      ),
      child: child,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: aoTocar == null
          ? corpo
          : JPressable(onTap: aoTocar, semanticLabel: rotulo, child: corpo),
    );
  }
}

/// Uma linha de texto de cartão: o corpo em cinza ou na cor do tom.
class LinhaDeCartao extends StatelessWidget {
  const LinhaDeCartao(
    this.texto, {
    super.key,
    this.forte = false,
    this.tom,
    this.maxLinhas,
    this.topo = 3,
  });

  final String texto;
  final bool forte;
  final JTone? tom;
  final int? maxLinhas;
  final double topo;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final cor = tom != null
        ? corDoTexto(p, tom!)
        : forte
        ? p.fg
        : p.fg2;
    return Padding(
      padding: EdgeInsets.only(top: topo),
      child: Text(
        texto,
        maxLines: maxLinhas,
        overflow: maxLinhas == null ? null : TextOverflow.ellipsis,
        style: (forte ? AppTypography.bodyMedium : AppTypography.bodySmall)
            .copyWith(
              color: cor,
              fontVariations: forte ? const [FontVariation('wght', 600)] : null,
            ),
      ),
    );
  }
}

/// Cabeçalho de um bloco: título em destaque, nota cinza e, à direita, uma ação
/// ou selo.
class TituloDeBloco extends StatelessWidget {
  const TituloDeBloco(
    this.titulo, {
    super.key,
    this.nota,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(20, 4, 20, 8),
  });

  final String titulo;
  final String? nota;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: titulo,
                      style: AppTypography.titleMedium.copyWith(color: p.fg),
                    ),
                    if (nota != null)
                      TextSpan(
                        text: '  $nota',
                        style: AppTypography.bodySmall.copyWith(color: p.fg2),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

/// "AO VIVO · 14:32:10": a hora da última leitura que deu certo. Se a última
/// tentativa falhou, o texto diz que está desatualizado (a cor só reforça).
class IndicadorAoVivo extends StatelessWidget {
  const IndicadorAoVivo({
    super.key,
    required this.atualizadoEm,
    this.falhou = false,
    this.aCada,
  });

  final DateTime? atualizadoEm;
  final bool falhou;

  /// De quanto em quanto tempo a tela se atualiza sozinha, para dizer na nota.
  final Duration? aCada;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final hora = horaCompleta(atualizadoEm);
    final texto = atualizadoEm == null
        ? 'CARREGANDO'
        : falhou
        ? 'DESATUALIZADO · $hora'
        : 'AO VIVO · $hora';
    final cor = atualizadoEm == null
        ? p.fg2
        : falhou
        ? p.warn
        : p.tint;
    final nota = aCada == null ? null : 'a cada ${aCada!.inSeconds} s';
    return Semantics(
      label: nota == null ? texto : '$texto, $nota',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              nota == null ? texto : '$texto · $nota',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.labelSmall.copyWith(color: cor),
            ),
          ),
        ],
      ),
    );
  }
}

/// A leitura falhou e não há nada antigo para mostrar.
class ErroAdmin extends StatelessWidget {
  const ErroAdmin({super.key, required this.mensagem, this.aoTentar});

  final String mensagem;
  final VoidCallback? aoTentar;

  @override
  Widget build(BuildContext context) => JEmpty(
    icon: Icons.cloud_off_rounded,
    title: 'Não foi possível carregar',
    text: mensagem,
    action: aoTentar == null ? null : 'Tentar de novo',
    onAction: aoTentar,
  );
}

/// O servidor recusou: a conta não tem (ou perdeu) o acesso de administrador.
/// A tela só diz isso; quem decide é o servidor, a cada requisição.
class SemAcessoAdmin extends StatelessWidget {
  const SemAcessoAdmin({super.key, this.aoSair});

  final VoidCallback? aoSair;

  @override
  Widget build(BuildContext context) => JEmpty(
    icon: Icons.lock_outline_rounded,
    title: 'Sem acesso ao painel',
    text:
        'O servidor recusou esta consulta: a sua conta não tem, ou não tem '
        'mais, o acesso de administrador. Peça a um administrador que o '
        'conceda, ou saia e entre de novo.',
    action: aoSair == null ? null : 'Sair da conta',
    onAction: aoSair,
  );
}

/// A atualização automática falhou e a tela mostra o que já tinha.
class AvisoDeAtualizacao extends StatelessWidget {
  const AvisoDeAtualizacao(this.mensagem, {super.key});

  final String mensagem;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: JBanner(
      tone: JTone.warn,
      title: 'Não foi possível atualizar',
      text: '$mensagem Os dados abaixo podem estar desatualizados.',
    ),
  );
}

/// Um indicador grande: rótulo em caixa alta, valor e uma nota.
class ContadorAdmin extends StatelessWidget {
  const ContadorAdmin({
    super.key,
    required this.rotulo,
    required this.valor,
    this.detalhe,
    this.tom = JTone.neutral,
    this.destaque = false,
  });

  final String rotulo;
  final String valor;
  final String? detalhe;
  final JTone tom;

  /// O indicador principal da tela, em verde.
  final bool destaque;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final cor = destaque && tom == JTone.neutral
        ? p.tint
        : tom == JTone.neutral
        ? p.fg
        : corDoTexto(p, tom);
    return Semantics(
      label: '$rotulo: $valor${detalhe == null ? '' : ', $detalhe'}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              rotulo.toUpperCase(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.labelSmall.copyWith(color: p.fg2),
            ),
            const SizedBox(height: 4),
            Text(
              valor,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.total.copyWith(color: cor),
            ),
            if (detalhe != null && detalhe!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                detalhe!,
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Os contadores em duas colunas (uma só em telas muito estreitas).
class GradeDeContadores extends StatelessWidget {
  const GradeDeContadores({super.key, required this.contadores});

  final List<Widget> contadores;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
    child: LayoutBuilder(
      builder: (context, c) {
        const folga = 10.0;
        final colunas = c.maxWidth < 300 ? 1 : 2;
        // Cada linha leva cartões da mesma altura (o mais alto manda).
        return Column(
          children: [
            for (var i = 0; i < contadores.length; i += colunas) ...[
              if (i > 0) const SizedBox(height: folga),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = 0; j < colunas; j++) ...[
                      if (j > 0) const SizedBox(width: folga),
                      Expanded(
                        child: i + j < contadores.length
                            ? contadores[i + j]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// Uma barra horizontal de funil: rótulo, barra proporcional e o valor.
class BarraAdmin extends StatelessWidget {
  const BarraAdmin({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.fracao,
    required this.cor,
    this.recuada = false,
  });

  final String rotulo;
  final String valor;

  /// De 0 a 1.
  final double fracao;
  final Color cor;

  /// Etapa de saída do funil (expirado, recusado…), recuada.
  final bool recuada;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Semantics(
      label: '$rotulo: $valor',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(left: recuada ? 14 : 0, bottom: 8),
        child: Row(
          children: [
            SizedBox(
              width: 96,
              child: Text(
                rotulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) => Stack(
                  children: [
                    Container(
                      height: 10,
                      decoration: BoxDecoration(
                        color: p.fill,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    Container(
                      height: 10,
                      width: c.maxWidth * fracao.clamp(0.0, 1.0),
                      decoration: BoxDecoration(
                        color: cor,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: 52,
              child: Text(
                valor,
                textAlign: TextAlign.right,
                maxLines: 1,
                style: AppTypography.bodySmall.copyWith(
                  color: p.fg,
                  fontVariations: const [FontVariation('wght', 600)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uma ficha de filtro com a contagem (`Pagamento · 4`).
class FichaAdmin {
  const FichaAdmin(this.chave, this.rotulo, [this.contagem]);

  final String chave;
  final String rotulo;
  final int? contagem;
}

/// Fichas de filtro numa faixa que rola de lado.
class FichasDeFiltro extends StatelessWidget {
  const FichasDeFiltro({
    super.key,
    required this.fichas,
    required this.selecionada,
    required this.aoEscolher,
  });

  final List<FichaAdmin> fichas;
  final String selecionada;
  final ValueChanged<String> aoEscolher;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 32,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: fichas.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, i) {
        final f = fichas[i];
        return JChip(
          f.contagem == null
              ? f.rotulo
              : '${f.rotulo} · ${numeroBr(f.contagem)}',
          selected: f.chave == selecionada,
          onTap: () => aoEscolher(f.chave),
        );
      },
    ),
  );
}

/// A caixa de busca do alto das listas: busca ao tocar em "Buscar" no teclado.
class CampoDeBuscaAdmin extends StatelessWidget {
  const CampoDeBuscaAdmin({
    super.key,
    required this.controller,
    required this.dica,
    required this.aoBuscar,
    this.aoLimpar,
    this.acao,
  });

  final TextEditingController controller;
  final String dica;
  final VoidCallback aoBuscar;
  final VoidCallback? aoLimpar;

  /// Um botão ao lado do campo (filtros, exportar).
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: p.fill,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 20, color: p.fg2),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      textField: true,
                      label: dica,
                      child: TextField(
                        controller: controller,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => aoBuscar(),
                        cursorColor: p.tint,
                        style: AppTypography.bodyLarge.copyWith(color: p.fg),
                        decoration: InputDecoration(
                          isDense: true,
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: dica,
                          hintStyle: AppTypography.bodyLarge.copyWith(
                            color: p.fg2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) => controller.text.isEmpty
                        ? const SizedBox.shrink()
                        : Semantics(
                            button: true,
                            label: 'Limpar a busca',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                controller.clear();
                                aoLimpar?.call();
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.cancel_rounded,
                                  size: 18,
                                  color: p.fg3,
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
          if (acao != null) ...[const SizedBox(width: 8), acao!],
        ],
      ),
    );
  }
}

/// O botão redondo ao lado da busca (filtros, exportar).
class BotaoDeBarra extends StatelessWidget {
  const BotaoDeBarra({
    super.key,
    required this.icone,
    required this.rotulo,
    required this.aoTocar,
    this.ligado = false,
    this.carregando = false,
  });

  final IconData icone;
  final String rotulo;
  final VoidCallback? aoTocar;

  /// Há filtros aplicados.
  final bool ligado;
  final bool carregando;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return JPressable(
      onTap: carregando ? null : aoTocar,
      semanticLabel: rotulo,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: ligado ? p.tintBg : p.fill,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: carregando
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icone, size: 22, color: ligado ? p.tint : p.fg),
      ),
    );
  }
}

/// O rodapé de uma lista paginada: quantos aparecem, e "Carregar mais".
class RodapeDaLista extends StatelessWidget {
  const RodapeDaLista({
    super.key,
    required this.mostrando,
    required this.total,
    required this.temMais,
    required this.carregandoMais,
    required this.aoCarregarMais,
    this.erro,
  });

  final int mostrando;
  final int total;
  final bool temMais;
  final bool carregandoMais;
  final VoidCallback aoCarregarMais;
  final String? erro;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        children: [
          Text(
            'Mostrando ${numeroBr(mostrando)} de ${numeroBr(total)}',
            style: AppTypography.bodySmall.copyWith(color: p.fg2),
          ),
          if (erro != null) ...[
            const SizedBox(height: 6),
            Text(
              erro!,
              textAlign: TextAlign.center,
              style: AppTypography.bodySmall.copyWith(color: p.bad),
            ),
          ],
          if (temMais) ...[
            const SizedBox(height: 10),
            JButton(
              'Carregar mais',
              kind: JButtonKind.tonal,
              size: JButtonSize.medium,
              block: false,
              loading: carregandoMais,
              onPressed: aoCarregarMais,
            ),
          ],
        ],
      ),
    );
  }
}

/// A tabela que a lista lê ainda não existe no banco: o painel diz o que falta
/// em vez de mostrar uma lista vazia como se não houvesse nada.
class TabelaAusente extends StatelessWidget {
  const TabelaAusente({super.key, required this.titulo, this.motivo});

  final String titulo;
  final String? motivo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: JBanner(
      tone: JTone.warn,
      title: titulo,
      text:
          motivo ??
          'O registro ainda não existe no banco. Quem cuida do servidor '
              'precisa aplicar a migração.',
    ),
  );
}
