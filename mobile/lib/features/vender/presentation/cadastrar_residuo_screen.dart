import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/material_visual.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import 'cadastro_controller.dart';
import 'cadastro_passos.dart';

/// Abre o cadastro de resíduo em tela cheia (telas 6.1 a 6.9).
///
/// Devolve `true` se algum resíduo foi publicado, para a lista de coletas
/// recarregar.
Future<bool> mostrarCadastroDeResiduo(
  BuildContext context, {
  required User usuario,
}) async {
  final s = AppScope.of(context);
  final controller = CadastroDeResiduoController(
    coletas: s.coletas,
    frete: s.frete,
    cepService: s.cep,
    // A mesma câmera e galeria da foto do recebimento (RF09).
    seletor: s.seletorDeFoto,
    // A miniatura de cada foto, que é o que a lista do mapa mostra.
    miniaturas: s.geradorDeMiniatura,
    cepInicial: usuario.cep,
    enderecoInicial: usuario.endereco,
    numeroInicial: usuario.numero,
  );
  final publicou = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => CadastrarResiduoScreen(controller: controller),
    ),
  );
  controller.dispose();
  return publicou ?? controller.publicado;
}

/// O cadastro de resíduo, uma etapa por vez: informações, preço,
/// disponibilidade, pagamento e confirmação.
class CadastrarResiduoScreen extends StatelessWidget {
  const CadastrarResiduoScreen({super.key, required this.controller});

  final CadastroDeResiduoController controller;

  /// Sair do cadastro; com algo preenchido, a pessoa confirma antes.
  Future<void> _sair(BuildContext context) async {
    final c = controller;
    if (c.temAlteracao && !c.publicado) {
      final descartar = await confirmarEmFolha(
        context,
        titulo: 'Descartar o cadastro?',
        texto: 'Nada do que você preencheu foi publicado, e será perdido.',
        confirmar: 'Descartar',
        continuar: 'Continuar cadastrando',
      );
      if (!descartar || !context.mounted) return;
    }
    Navigator.of(context).pop(c.publicado);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        if (c.publicado) return _Sucesso(controller: c);
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (!c.voltar()) unawaited(_sair(context));
          },
          child: Scaffold(
            backgroundColor: p.bg,
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 4),
                  JNavBar(
                    leading: c.indiceDaEtapa == 0
                        ? JNavAction(
                            'Cancelar',
                            onTap: () => unawaited(_sair(context)),
                          )
                        : null,
                    back: c.indiceDaEtapa == 0 ? null : 'Voltar',
                    onBack: c.voltar,
                    actions: [
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          '${c.indiceDaEtapa + 1} de '
                          '${CadastroDeResiduoController.totalDeEtapas}',
                          style: AppTypography.bodyMedium.copyWith(
                            color: p.fg2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  _Progresso(atual: c.indiceDaEtapa),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 16),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          JLargeTitle(
                            c.etapa == EtapaDoCadastro.informacoes
                                ? 'Cadastrar resíduo'
                                : c.etapa.titulo,
                            subtitle: c.etapa == EtapaDoCadastro.informacoes
                                ? c.etapa.titulo
                                : c.etapa.subtitulo,
                            size: 30,
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (c.erro != null) ...[
                                  JBanner(tone: JTone.bad, text: c.erro!),
                                  const SizedBox(height: 12),
                                ],
                                // Cada etapa tem a sua chave: voltar a ela
                                // recria os campos com o que está guardado.
                                KeyedSubtree(
                                  key: ValueKey(c.etapa),
                                  child: switch (c.etapa) {
                                    EtapaDoCadastro.informacoes =>
                                      PassoInformacoes(controller: c),
                                    EtapaDoCadastro.preco => PassoPreco(
                                      controller: c,
                                    ),
                                    EtapaDoCadastro.disponibilidade =>
                                      PassoDisponibilidade(controller: c),
                                    EtapaDoCadastro.pagamento => PassoPagamento(
                                      controller: c,
                                    ),
                                    EtapaDoCadastro.confirmar => PassoConfirmar(
                                      controller: c,
                                    ),
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      MediaQuery.paddingOf(context).bottom > 0 ? 4 : 12,
                    ),
                    child: JButton(
                      c.etapa == EtapaDoCadastro.confirmar
                          ? 'Publicar resíduo'
                          : 'Continuar',
                      size: JButtonSize.capsule,
                      loading: c.publicando,
                      onPressed: c.etapa == EtapaDoCadastro.confirmar
                          ? () => unawaited(c.publicar())
                          : c.avancar,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// As cinco barrinhas de progresso: cheias até a etapa de agora.
class _Progresso extends StatelessWidget {
  const _Progresso({required this.atual});

  final int atual;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          for (var i = 0; i < CadastroDeResiduoController.totalDeEtapas; i++)
            Expanded(
              child: Container(
                height: 4,
                margin: EdgeInsets.only(left: i == 0 ? 0 : 4),
                decoration: BoxDecoration(
                  color: i <= atual ? p.tint : p.fill,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// O anúncio foi publicado (tela 6.9).
class _Sucesso extends StatelessWidget {
  const _Sucesso({required this.controller});

  final CadastroDeResiduoController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    final primeira = c.materiais.isEmpty ? null : c.materiais.first;
    final kg = c.textoPorKg;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Center(
                child: Container(
                  width: 84,
                  height: 84,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.tintBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 48,
                    color: p.tint,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Resíduo cadastrado!',
                textAlign: TextAlign.center,
                style: AppTypography.displayMedium.copyWith(color: p.fg),
              ),
              const SizedBox(height: 6),
              Text(
                'Ele aparecerá no mapa para compradores.',
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium.copyWith(color: p.fg2),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    JThumb(
                      icon: primeira?.icone ?? MaterialCat.outro.icone,
                      kind: primeira?.tipo ?? MaterialCat.outro.tipo,
                      small: true,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.titulo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.callout.copyWith(
                              color: p.fg,
                              fontVariations: const [
                                FontVariation('wght', 600),
                              ],
                            ),
                          ),
                          Text(
                            [
                              c.quantidade.trim(),
                              if (c.modelo.temPreco && c.precoCentavos != null)
                                brl(c.precoCentavos!),
                              ?kg,
                            ].join(' · '),
                            style: AppTypography.bodySmall.copyWith(
                              color: p.fg2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const JPill('Disponível'),
                  ],
                ),
              ),
              const Spacer(),
              JButton(
                'Ver minhas coletas',
                size: JButtonSize.capsule,
                onPressed: () => Navigator.of(context).pop(true),
              ),
              const SizedBox(height: 8),
              JButton(
                'Cadastrar outro resíduo',
                kind: JButtonKind.alt,
                size: JButtonSize.capsule,
                onPressed: c.recomecar,
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
