import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/material_visual.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../denuncia/data/denuncia.dart';
import '../../denuncia/presentation/denuncia_sheet.dart';
import '../../mapa/data/oferta.dart';
import '../../mapa/presentation/oferta_sheet.dart';
import 'perfil_completo_screen.dart';
import 'perfil_publico_controller.dart';

/// A ficha da empresa (tela 3.5), numa folha sobre o mapa: capa com a inicial
/// no lugar do logo, nota, número de ofertas e ano de entrada, o "sobre" e as
/// ofertas dela, com o botão do perfil completo preso no rodapé.
///
/// [ofertas] são as da empresa que **já estão no mapa**: não há chamada nova
/// para elas. O perfil vem de `GET /users/:id/profile`; se falhar, a ficha
/// segue com o nome e a cidade que o anúncio traz, porque um perfil incompleto
/// não pode impedir ninguém de comprar.
///
/// Devolve a oferta que a pessoa tocou (o mapa abre o card dela), ou `null`.
Future<Oferta?> mostrarFichaDaEmpresa(
  BuildContext context, {
  required List<Oferta> ofertas,
  required double? Function(Oferta) distancia,
}) => showModalBottomSheet<Oferta>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  barrierColor: context.j.dim,
  builder: (_) => FichaDaEmpresa(ofertas: ofertas, distancia: distancia),
);

class FichaDaEmpresa extends StatefulWidget {
  const FichaDaEmpresa({
    super.key,
    required this.ofertas,
    required this.distancia,
  });

  final List<Oferta> ofertas;
  final double? Function(Oferta) distancia;

  @override
  State<FichaDaEmpresa> createState() => _FichaDaEmpresaState();
}

class _FichaDaEmpresaState extends State<FichaDaEmpresa> {
  PerfilPublicoController? _c;
  MaterialCat? _filtro;

  Oferta get _primeira => widget.ofertas.first;

  /// A empresa é a da própria pessoa: não há o que denunciar.
  bool get _ehMinha =>
      AppScope.of(context).auth.state.user?.id == _primeira.geradorId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = PerfilPublicoController(
      usuarioId: _primeira.geradorId,
      api: AppScope.of(context).usuarios,
    );
    unawaited(_c!.carregar());
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  void _perfilCompleto() {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PerfilCompletoScreen(
            usuarioId: _primeira.geradorId,
            nomeDoAnuncio: _primeira.geradorNome,
            localDoAnuncio: _primeira.lugar.isEmpty ? null : _primeira.lugar,
            inicial: _c!.perfil,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final altura = MediaQuery.sizeOf(context).height;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: altura * 0.9),
      child: JSheetSurface(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 12),
                child: ListenableBuilder(
                  listenable: _c!,
                  builder: (context, _) => _conteudo(context, p),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(
                top: 4,
                bottom: MediaQuery.paddingOf(context).bottom + 16,
              ),
              child: JButton(
                'Ver perfil completo',
                kind: JButtonKind.alt,
                size: JButtonSize.capsule,
                onPressed: _perfilCompleto,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _conteudo(BuildContext context, JPalette p) {
    final c = _c!;
    final perfil = c.perfil;
    final nome = perfil?.nome ?? _primeira.geradorNome;
    final local = perfil?.localizacao ?? _primeira.lugar;
    final n = widget.ofertas.length;

    // O filtro por material só existe quando há mais de um: um filtro com uma
    // opção só é ruído. Se a oferta filtrada saiu do mapa com a folha aberta e o
    // material sumiu, volta para "Todas".
    final materiais = <MaterialCat>[];
    for (final o in widget.ofertas) {
      if (!materiais.contains(o.categoriaPrincipal)) {
        materiais.add(o.categoriaPrincipal);
      }
    }
    final filtro = materiais.contains(_filtro) ? _filtro : null;
    final visiveis = filtro == null
        ? widget.ofertas
        : [
            for (final o in widget.ofertas)
              if (o.categoriaPrincipal == filtro) o,
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          // A capa (64) mais o que o avatar (72, com o anel de 4) passa dela.
          height: 112,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 64,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.tintBg,
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: JCircleButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Fechar',
                  foreground: p.fg2,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 28,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.bg,
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: JAvatar(iniciais(nome), size: 72),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Text(
          nome,
          textAlign: TextAlign.center,
          style: AppTypography.displayMedium.copyWith(color: p.fg),
        ),
        if (perfil?.razaoSocial != null)
          Text(
            perfil!.razaoSocial!,
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall.copyWith(color: p.fg2),
          ),
        if (local.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              local,
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium.copyWith(color: p.fg2),
            ),
          ),
        const SizedBox(height: 14),
        JKpiStrip(
          items: [
            JKpi(
              perfil?.notaMedia == null ? 'Sem nota' : 'Nota',
              perfil?.notaTexto ?? '—',
              icon: perfil?.notaMedia == null ? null : Icons.star_rounded,
            ),
            JKpi(n == 1 ? 'Oferta' : 'Ofertas', '$n'),
            JKpi('No app', perfil?.anoNoApp ?? '—'),
          ],
        ),
        const SizedBox(height: 12),
        _Sobre(controller: c),
        const JSheetHeading('Ofertas'),
        if (materiais.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                JChip(
                  'Todas',
                  selected: filtro == null,
                  onTap: () => setState(() => _filtro = null),
                ),
                for (final m in materiais)
                  JChip(
                    m.label,
                    selected: filtro == m,
                    onTap: () => setState(() => _filtro = m),
                  ),
              ],
            ),
          ),
        JCells(
          dividerInset: 70,
          children: [
            for (final o in visiveis)
              OfertaRow(
                oferta: o,
                distanciaKm: widget.distancia(o),
                subtitulo: o.quantidade ?? o.lugar,
                onTap: () => Navigator.of(context).pop(o),
              ),
          ],
        ),
        if (!_ehMinha) _Denunciar(nome: nome, usuarioId: _primeira.geradorId),
      ],
    );
  }
}

/// "Denunciar empresa": perfil falso ou conteúdo impróprio no "sobre".
class _Denunciar extends StatelessWidget {
  const _Denunciar({required this.nome, required this.usuarioId});

  final String nome;
  final int usuarioId;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Center(
      child: JPressable(
        onTap: () => unawaited(
          mostrarDenuncia(
            context,
            tipo: TipoDeDenuncia.empresa,
            referencia: 'Empresa $nome (conta #$usuarioId)',
          ),
        ),
        semanticLabel: 'Denunciar empresa',
        child: Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.flag_outlined, size: 16, color: p.fg2),
              const SizedBox(width: 4),
              Text(
                'Denunciar empresa',
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sobre extends StatelessWidget {
  const _Sobre({required this.controller});

  final PerfilPublicoController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final perfil = controller.perfil;
    final estilo = AppTypography.bodyMedium.copyWith(color: p.fg2);
    if (perfil?.sobre != null) return Text(perfil!.sobre!, style: estilo);
    if (perfil != null) {
      return Text(
        perfil.ehEmpresa
            ? 'A empresa ainda não escreveu uma apresentação.'
            : 'Esta pessoa ainda não escreveu uma apresentação.',
        style: estilo.copyWith(fontStyle: FontStyle.italic),
      );
    }
    if (controller.estado == EstadoDoPerfilPublico.erro) {
      return JBanner(
        tone: JTone.neutral,
        text: 'Não foi possível carregar o perfil. As ofertas continuam aqui.',
        action: 'Tentar de novo',
        onAction: () => unawaited(controller.carregar()),
      );
    }
    return Text('Carregando o perfil…', style: estilo);
  }
}
