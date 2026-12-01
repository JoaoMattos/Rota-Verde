import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_scope.dart';
import '../../../core/device/seletor_de_foto.dart';
import '../../../core/format/brl.dart';
import '../../../core/format/datas.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/calendario.dart';
import '../../../core/ui/dinheiro.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/fundo_do_mapa.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/material_visual.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../mapa/data/modo_de_transporte.dart';
import '../../mapa/data/oferta.dart';
import '../data/cadastro.dart';
import 'cadastro_controller.dart';
import 'seletor_de_local.dart';

/// Cabeçalho de seção dentro do cadastro.
class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
    child: Text(
      texto,
      style: AppTypography.titleLarge.copyWith(color: context.j.fg),
    ),
  );
}

class _Dica extends StatelessWidget {
  const _Dica(this.texto, {this.erro = false});

  final String texto;
  final bool erro;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
      child: Text(
        texto,
        style: AppTypography.bodySmall.copyWith(color: erro ? p.bad : p.fg2),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Etapa 1: informações e endereço
// ---------------------------------------------------------------------------

/// Tipos de material, pesos, quantidade aproximada, observações e o endereço
/// de retirada (telas 6.1 e 6.2). O CEP preenche o endereço e define a posição
/// no mapa: as coordenadas do serviço de CEP seguem no anúncio (como na web), e
/// com o mapa do Google a pessoa pode ajustar o pino.
class PassoInformacoes extends StatefulWidget {
  const PassoInformacoes({super.key, required this.controller});

  final CadastroDeResiduoController controller;

  @override
  State<PassoInformacoes> createState() => _PassoInformacoesState();
}

class _PassoInformacoesState extends State<PassoInformacoes> {
  CadastroDeResiduoController get c => widget.controller;

  late final _quantidade = TextEditingController(text: c.quantidade);
  late final _observacoes = TextEditingController(text: c.observacoes);
  late final _cep = TextEditingController(text: c.cep);
  late final _endereco = TextEditingController(text: c.endereco);
  late final _numero = TextEditingController(text: c.numero);
  final Map<MaterialCat, TextEditingController> _pesos = {};

  @override
  void initState() {
    super.initState();
    c.addListener(_sincronizar);
  }

  /// O CEP preenche o endereço por fora do campo: o texto acompanha.
  void _sincronizar() {
    if (_endereco.text != c.endereco) _endereco.text = c.endereco;
    if (_cep.text != c.cep) _cep.text = c.cep;
  }

  @override
  void dispose() {
    c.removeListener(_sincronizar);
    for (final t in [_quantidade, _observacoes, _cep, _endereco, _numero]) {
      t.dispose();
    }
    for (final t in _pesos.values) {
      t.dispose();
    }
    super.dispose();
  }

  TextEditingController _pesoDe(MaterialCat m) =>
      _pesos.putIfAbsent(m, () => TextEditingController(text: c.pesoDe(m)));

  /// Abre o mapa para a pessoa corrigir o pino que o CEP deu.
  Future<void> _ajustarLocal() async {
    final fundo = fundoDoMapaDoBuild();
    final la = c.latitude;
    final lo = c.longitude;
    if (fundo == null || la == null || lo == null) return;
    final escolhido = await mostrarSeletorDeLocal(
      context,
      latitude: la,
      longitude: lo,
      fundo: fundo,
    );
    if (escolhido != null) {
      c.definirLocal(escolhido.latitude, escolhido.longitude);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final selecionados = [
      for (final m in MaterialCat.values)
        if (c.materiais.contains(m)) m,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 2, bottom: 8),
          child: _Legenda('Tipos de materiais *'),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in MaterialCat.values)
              JChip(
                m.label,
                icon: m.icone,
                selected: c.materiais.contains(m),
                onTap: () => c.alternarMaterial(m),
              ),
          ],
        ),
        if (selecionados.isNotEmpty) ...[
          const SizedBox(height: 14),
          JFieldGroup(
            children: [
              for (final m in selecionados)
                JTextField(
                  label: 'Peso de ${m.label.toLowerCase()} (kg) · opcional',
                  controller: _pesoDe(m),
                  hint: 'Ex.: 1.200',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (t) => c.definirPeso(m, t),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        JFieldGroup(
          children: [
            JTextField(
              label: 'Quantidade aproximada *',
              controller: _quantidade,
              hint: 'Ex.: Aprox. 1.200 kg, 6 big bags',
              maxLength: 100,
              textCapitalization: TextCapitalization.sentences,
              onChanged: c.definirQuantidade,
            ),
          ],
        ),
        const _Dica(
          'O peso escrito aqui ajuda a sugerir o frete e a estimar o valor por '
          'quilo.',
        ),
        const SizedBox(height: 14),
        JFieldGroup(
          children: [
            JTextField(
              label: 'Observações · opcional',
              controller: _observacoes,
              hint: 'Ex.: Material limpo, separado por tipo.',
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: c.definirObservacoes,
            ),
          ],
        ),
        const _Titulo('Fotos do resíduo *'),
        _FotosDoResiduo(controller: c),
        const _Titulo('Onde está o material?'),
        JFieldGroup(
          children: [
            JTextField(
              label: 'CEP *',
              controller: _cep,
              hint: '00000-000',
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9-]')),
                LengthLimitingTextInputFormatter(9),
              ],
              suffix: c.buscandoCep
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : c.cepLocalizado
                  ? Icon(Icons.check_circle_rounded, size: 20, color: p.tint)
                  : null,
              onChanged: c.definirCep,
            ),
            JTextField(
              label: 'Endereço *',
              controller: _endereco,
              hint: 'Rua, bairro, cidade',
              textCapitalization: TextCapitalization.words,
              onChanged: c.definirEndereco,
            ),
            JTextField(
              label: 'Número',
              controller: _numero,
              hint: 'Ex.: 215',
              onChanged: c.definirNumero,
            ),
          ],
        ),
        // O ajuste no mapa só existe com mapa de verdade (a chave do Google) e
        // depois de o CEP ter dado um ponto para abrir.
        if (c.temLocal && fundoDoMapaDoBuild() != null) ...[
          const SizedBox(height: 12),
          JCells(
            children: [
              JRow(
                leading: Icon(Icons.place_outlined, size: 22, color: p.tint),
                title: c.localAjustado
                    ? 'Local ajustado no mapa'
                    : 'Ajustar o local no mapa',
                subtitle: c.localAjustado
                    ? 'Toque para mudar de novo'
                    : 'Confira se o pino está no lugar certo',
                chevron: true,
                onTap: () => unawaited(_ajustarLocal()),
              ),
            ],
          ),
        ],
        if (c.erroCep != null)
          _Dica(c.erroCep!, erro: true)
        else
          const _Dica('O CEP define a posição no mapa.'),
      ],
    );
  }
}

/// As fotos do resíduo (RF09): as escolhidas, com "Remover", e os botões da
/// câmera e da galeria. Ao menos uma é obrigatória; a primeira é a capa, a que
/// aparece no mapa.
class _FotosDoResiduo extends StatelessWidget {
  const _FotosDoResiduo({required this.controller});

  final CadastroDeResiduoController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    final fotos = c.fotos;
    final ocupado = c.lendoFoto || c.publicando;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fotos.isNotEmpty || c.lendoFoto) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < fotos.length; i++)
                _MiniaturaDaFoto(
                  foto: fotos[i],
                  indice: i,
                  capa: i == 0,
                  aoRemover: ocupado ? null : () => c.removerFoto(i),
                ),
              if (c.lendoFoto)
                SizedBox(
                  width: 88,
                  height: 88,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.cell,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Center(child: JLoading()),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Expanded(
              child: JButton(
                fotos.isEmpty ? 'Tirar foto' : 'Tirar outra',
                kind: JButtonKind.alt,
                size: JButtonSize.medium,
                icon: Icons.photo_camera_rounded,
                onPressed: ocupado || !c.cabeFoto
                    ? null
                    : () => unawaited(c.escolherFoto(OrigemDaFoto.camera)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: JButton(
                'Galeria',
                kind: JButtonKind.alt,
                size: JButtonSize.medium,
                icon: Icons.photo_library_rounded,
                onPressed: ocupado || !c.cabeFoto
                    ? null
                    : () => unawaited(c.escolherFoto(OrigemDaFoto.galeria)),
              ),
            ),
          ],
        ),
        if (c.erroDaFoto != null) ...[
          const SizedBox(height: 10),
          JBanner(
            tone: JTone.bad,
            text: c.erroDaFoto!,
            // Permissão negada: a pessoa a liga de novo nos ajustes (tela 12.5).
            action: c.precisaDosAjustes ? 'Abrir os ajustes' : null,
            onAction: c.precisaDosAjustes
                ? () => unawaited(AppScope.of(context).ajustes.abrirOsDoApp())
                : null,
          ),
        ],
        _Dica(
          c.cabeFoto
              ? 'Ao menos uma, até ${CadastroDeResiduoController.maximoDeFotos}. '
                    'É por ela que o comprador confere o material; a primeira '
                    'aparece no mapa.'
              : 'Limite de ${CadastroDeResiduoController.maximoDeFotos} fotos. '
                    'Remova uma para trocar.',
        ),
      ],
    );
  }
}

class _MiniaturaDaFoto extends StatelessWidget {
  const _MiniaturaDaFoto({
    required this.foto,
    required this.indice,
    required this.capa,
    this.aoRemover,
  });

  final FotoEscolhida foto;
  final int indice;
  final bool capa;
  final VoidCallback? aoRemover;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return SizedBox(
      width: 88,
      height: 88,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Semantics(
                image: true,
                label: 'Foto ${indice + 1} do resíduo',
                child: Image.memory(
                  foto.bytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => ColoredBox(color: p.cell),
                ),
              ),
            ),
          ),
          if (capa) const Positioned(left: 4, bottom: 4, child: JPill('Capa')),
          Positioned(
            right: 4,
            top: 4,
            child: JPressable(
              onTap: aoRemover,
              semanticLabel: 'Remover a foto ${indice + 1}',
              child: Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.bad, shape: BoxShape.circle),
                child: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Legenda extends StatelessWidget {
  const _Legenda(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Text(
    texto.toUpperCase(),
    style: AppTypography.bodySmall.copyWith(color: context.j.fg2),
  );
}

// ---------------------------------------------------------------------------
// Etapa 2: preço
// ---------------------------------------------------------------------------

/// O modelo de preço, o preço do lote e o do frete (tela 6.4), com a sugestão
/// de frete do servidor e a memória do cálculo (tela 6.5).
class PassoPreco extends StatefulWidget {
  const PassoPreco({super.key, required this.controller});

  final CadastroDeResiduoController controller;

  @override
  State<PassoPreco> createState() => _PassoPrecoState();
}

class _PassoPrecoState extends State<PassoPreco> {
  CadastroDeResiduoController get c => widget.controller;

  late final _preco = TextEditingController(
    text: c.precoCentavos == null ? '' : reaisSemSimbolo(c.precoCentavos!),
  );
  late final _frete = TextEditingController(
    text: c.freteCentavos == null ? '' : reaisSemSimbolo(c.freteCentavos!),
  );

  @override
  void initState() {
    super.initState();
    c.addListener(_sincronizar);
    // A sugestão depende dos materiais e dos pesos da etapa anterior: pede de
    // novo a cada visita, depois do primeiro quadro (não dá para notificar
    // durante a construção).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(c.buscarSugestao());
    });
  }

  /// "Usar sugestão" preenche o frete por fora do campo: o texto acompanha.
  void _sincronizar() {
    final centavos = c.freteCentavos;
    if (centavosDoTexto(_frete.text) != centavos) {
      _frete.text = centavos == null ? '' : reaisSemSimbolo(centavos);
    }
  }

  @override
  void dispose() {
    c.removeListener(_sincronizar);
    _preco.dispose();
    _frete.dispose();
    super.dispose();
  }

  static String _tituloDoModelo(ModeloPreco m) => switch (m) {
    ModeloPreco.fixo => 'Preço fixo',
    ModeloPreco.fixoNegociavel => 'Preço fixo e aceitar propostas',
    ModeloPreco.negociavel => 'Apenas aceitar propostas',
  };

  static String _apoioDoModelo(ModeloPreco m) => switch (m) {
    ModeloPreco.fixo => 'Você define o valor. Compradores aceitam ou não.',
    ModeloPreco.fixoNegociavel =>
      'Você define um preço, mas aceita outros valores.',
    ModeloPreco.negociavel => 'Sem preço definido. Compradores propõem.',
  };

  @override
  Widget build(BuildContext context) {
    final kg = c.textoPorKg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in ModeloPreco.values) ...[
          JOptionCard(
            title: _tituloDoModelo(m),
            subtitle: _apoioDoModelo(m),
            selected: c.modelo == m,
            onTap: () => c.escolherModelo(m),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
        JFieldGroup(
          children: [
            if (c.modelo.temPreco)
              JTextField(
                label: 'Preço do lote (R\$) *',
                controller: _preco,
                hint: '0,00',
                keyboardType: TextInputType.number,
                inputFormatters: const [FormatadorDeReais()],
                onChanged: (t) => c.definirPreco(centavosDoTexto(t)),
              ),
            JTextField(
              label: 'Preço do frete (R\$) *',
              controller: _frete,
              hint: '0,00',
              keyboardType: TextInputType.number,
              inputFormatters: const [FormatadorDeReais()],
              onChanged: (t) => c.definirFrete(centavosDoTexto(t)),
            ),
          ],
        ),
        if (kg != null)
          _Dica(
            '${kg.replaceFirst('/kg', ' por kg')}, estimado pelo peso da '
            'quantidade aproximada. Na compra vale só o preço do lote.',
          ),
        const _Dica(
          'O frete entra no total do comprador quando você entrega ou uma '
          'transportadora leva; quando ele mesmo busca, não entra. Zero só '
          'vale se você mesmo entregar ("Eu, o vendedor"): com transportadora, '
          'o frete precisa ser maior que zero.',
        ),
        if (c.freteZeroComTransportadora)
          const _Dica(
            'Algum horário usa transportadora: informe um frete maior que '
            'zero.',
            erro: true,
          ),
        const SizedBox(height: 12),
        _SugestaoDeFreteBloco(controller: c),
      ],
    );
  }
}

class _SugestaoDeFreteBloco extends StatelessWidget {
  const _SugestaoDeFreteBloco({required this.controller});

  final CadastroDeResiduoController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.sugestao;
    if (c.buscandoSugestao) {
      return const JBanner(
        tone: JTone.neutral,
        icon: Icons.auto_awesome_rounded,
        text: 'Calculando a sugestão de frete…',
      );
    }
    if (s == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          JBanner(
            tone: JTone.neutral,
            icon: Icons.auto_awesome_rounded,
            text:
                c.erroSugestao ??
                'Escolha um material para o sistema sugerir o frete.',
          ),
          const SizedBox(height: 10),
          JButton(
            'Recalcular',
            kind: JButtonKind.alt,
            size: JButtonSize.medium,
            onPressed: () => unawaited(c.buscarSugestao()),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JBanner(
          tone: JTone.ok,
          icon: Icons.auto_awesome_rounded,
          title: 'Sugestão do sistema: ${brl(s.valorCentavos)}',
          text:
              'Entra no total quando você entrega ou uma transportadora leva.',
          action: s.itens.isEmpty ? null : 'Como foi calculado',
          onAction: () => unawaited(mostrarComoFoiCalculado(context, s)),
        ),
        if (s.aviso != null) ...[
          const SizedBox(height: 8),
          JBanner(tone: JTone.neutral, text: s.aviso!),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: JButton(
                'Recalcular',
                kind: JButtonKind.alt,
                size: JButtonSize.medium,
                onPressed: () => unawaited(c.buscarSugestao()),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: JButton(
                'Usar sugestão',
                kind: JButtonKind.tonal,
                size: JButtonSize.medium,
                onPressed: c.usarSugestao,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A memória do cálculo do frete, linha por linha, como o servidor a deu. Os
/// parâmetros são arbitrados, não medidos, e a tela repete a advertência dele.
Future<void> mostrarComoFoiCalculado(
  BuildContext context,
  SugestaoDeFrete s,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (ctx) {
      final p = ctx.j;
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.92,
        ),
        child: JSheetSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JSheetHeader(
                title: 'Como foi calculado',
                subtitle: s.pesoTotalKg == null
                    ? 'Sugestão de frete'
                    : 'Sugestão de frete · ${_kgTexto(s.pesoTotalKg!)}',
                onClose: () => Navigator.of(ctx).pop(),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    top: 14,
                    bottom: MediaQuery.paddingOf(ctx).bottom + 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      JCells(
                        solid: true,
                        children: [
                          for (final i in s.itens)
                            JRow(
                              title: i.rotulo,
                              subtitle: i.detalhe,
                              value: brl(i.valorCentavos),
                            ),
                          if (s.brutoCentavos != null)
                            JRow(
                              title: 'Soma antes de arredondar',
                              value: brl(s.brutoCentavos!),
                            ),
                        ],
                      ),
                      if (s.arredondamento != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                          child: Text(
                            s.arredondamento!,
                            style: AppTypography.bodySmall.copyWith(
                              color: p.fg2,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      JCells(
                        solid: true,
                        children: [
                          JRow(
                            title: 'Sugestão do sistema',
                            trailing: Text(
                              brl(s.valorCentavos),
                              style: AppTypography.titleMedium.copyWith(
                                color: p.tint,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (s.aviso != null) ...[
                        const SizedBox(height: 10),
                        JBanner(tone: JTone.neutral, text: s.aviso!),
                      ],
                      if (s.origemDosParametros != null) ...[
                        const SizedBox(height: 10),
                        JBanner(tone: JTone.info, text: s.origemDosParametros!),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

String _kgTexto(double kg) {
  final inteiro = kg == kg.roundToDouble();
  return '${inteiro ? kg.round() : kg} kg'.replaceFirst('.', ',');
}

// ---------------------------------------------------------------------------
// Etapa 3: disponibilidade
// ---------------------------------------------------------------------------

/// "Quem faz o transporte?": as três opções, cada uma com a frase de ajuda.
/// Escolha única, no lugar da seleção de modalidades de antes.
class _EscolhaDoTransporte extends StatelessWidget {
  const _EscolhaDoTransporte({
    required this.escolhido,
    required this.onEscolher,
  });

  final ModoDeTransporte? escolhido;
  final ValueChanged<ModoDeTransporte> onEscolher;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final m in ModoDeTransporte.values) ...[
        JOptionCard(
          title: m.rotulo,
          subtitle: m.ajuda,
          selected: escolhido == m,
          onTap: () => onEscolher(m),
        ),
        const SizedBox(height: 8),
      ],
    ],
  );
}

/// Troca quem faz o transporte num horário já adicionado.
Future<ModoDeTransporte?> _mostrarEscolhaDoTransporte(
  BuildContext context,
  JanelaDoCadastro janela,
) => showModalBottomSheet<ModoDeTransporte>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  barrierColor: context.j.dim,
  builder: (ctx) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.9),
    child: JSheetSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          JSheetHeader(
            title: 'Quem faz o transporte?',
            subtitle: '${diaCurto(janela.dia)} · ${janela.faixa}',
            onClose: () => Navigator.of(ctx).pop(),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                top: 14,
                bottom: MediaQuery.paddingOf(ctx).bottom + 8,
              ),
              child: _EscolhaDoTransporte(
                escolhido: janela.modo,
                onEscolher: (m) => Navigator.of(ctx).pop(m),
              ),
            ),
          ),
        ],
      ),
    ),
  ),
);

/// Os dias e horários em que o vendedor entrega ou deixa buscar, cada um com
/// quem faz o transporte nele (tela 6.6; RF12: a escolha é por horário).
class PassoDisponibilidade extends StatelessWidget {
  const PassoDisponibilidade({super.key, required this.controller});

  final CadastroDeResiduoController controller;

  Future<void> _adicionar(BuildContext context) async {
    final janela = await showModalBottomSheet<JanelaDoCadastro>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.j.dim,
      builder: (_) => _EditorDeJanela(
        hoje: controller.hoje,
        modoInicial: controller.modoParaNovaJanela,
      ),
    );
    if (janela != null) controller.adicionarJanela(janela);
  }

  Future<void> _trocarModo(BuildContext context, int i) async {
    final modo = await _mostrarEscolhaDoTransporte(
      context,
      controller.janelas[i],
    );
    if (modo != null) controller.escolherModo(i, modo);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < c.janelas.length; i++) ...[
          Container(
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
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            diaExtenso(c.janelas[i].dia),
                            style: AppTypography.callout.copyWith(
                              color: p.fg,
                              fontVariations: const [
                                FontVariation('wght', 600),
                              ],
                            ),
                          ),
                          Text(
                            c.janelas[i].faixa,
                            style: AppTypography.bodyMedium.copyWith(
                              color: p.fg2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    JCircleButton(
                      icon: Icons.delete_outline_rounded,
                      tooltip: 'Remover horário',
                      foreground: p.bad,
                      onTap: () => c.removerJanela(i),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                JRow(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  title: 'Quem faz o transporte',
                  subtitle: c.janelas[i].modo.rotulo,
                  chevron: true,
                  onTap: () => unawaited(_trocarModo(context, i)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        JButton(
          'Adicionar horário',
          kind: JButtonKind.alt,
          icon: Icons.add_rounded,
          onPressed: () => unawaited(_adicionar(context)),
        ),
        const _Dica(
          'O comprador só escolhe entre os horários que você publicar aqui, e '
          'o transporte de cada um segue a sua escolha.',
        ),
        if (c.freteZeroComTransportadora)
          const _Dica(
            'O frete está em zero, e a transportadora cobra o frete. Volte ao '
            'preço e informe o frete, ou escolha "Eu, o vendedor".',
            erro: true,
          ),
      ],
    );
  }
}

/// Escolher o dia, o horário e quem faz o transporte de uma janela.
class _EditorDeJanela extends StatefulWidget {
  const _EditorDeJanela({required this.hoje, this.modoInicial});

  final DateTime hoje;

  /// A escolha do horário anterior, com que este começa (ou `null` no
  /// primeiro, e aí a pessoa escolhe).
  final ModoDeTransporte? modoInicial;

  @override
  State<_EditorDeJanela> createState() => _EditorDeJanelaState();
}

class _EditorDeJanelaState extends State<_EditorDeJanela> {
  late DateTime _mes = widget.hoje;
  DateTime? _dia;
  int _inicio = 9 * 60;
  int _fim = 11 * 60;
  late ModoDeTransporte? _modo = widget.modoInicial;

  String _hhmm(int min) => hora(min ~/ 60, min % 60);

  Set<DateTime> get _diasLivres {
    final dias = DateTime(_mes.year, _mes.month + 1, 0).day;
    return {
      for (var d = 1; d <= dias; d++)
        if (!DateTime(_mes.year, _mes.month, d).isBefore(widget.hoje))
          DateTime(_mes.year, _mes.month, d),
    };
  }

  Future<void> _escolherHora({required bool inicio}) async {
    final atual = inicio ? _inicio : _fim;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: atual ~/ 60, minute: atual % 60),
      builder: (context, filho) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: filho!,
      ),
    );
    if (t == null || !mounted) return;
    setState(() {
      final min = t.hour * 60 + t.minute;
      if (inicio) {
        _inicio = min;
        if (_fim <= _inicio) _fim = (_inicio + 120).clamp(0, 23 * 60 + 59);
      } else {
        _fim = min;
      }
    });
  }

  bool get _pronto => _dia != null && _fim > _inicio && _modo != null;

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
              title: 'Novo horário',
              subtitle: 'Dia, horário e quem faz o transporte',
              onClose: () => Navigator.of(context).pop(),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 14, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    JCalendar(
                      mes: _mes,
                      disponiveis: _diasLivres,
                      selecionado: _dia,
                      hoje: widget.hoje,
                      onSelecionar: (d) => setState(() => _dia = soData(d)),
                      onMes: (d) => setState(
                        () => _mes = DateTime(_mes.year, _mes.month + d),
                      ),
                    ),
                    const SizedBox(height: 12),
                    JCells(
                      solid: true,
                      children: [
                        JRow(
                          title: 'Início',
                          value: _hhmm(_inicio),
                          chevron: true,
                          onTap: () => unawaited(_escolherHora(inicio: true)),
                        ),
                        JRow(
                          title: 'Fim',
                          value: _hhmm(_fim),
                          chevron: true,
                          onTap: () => unawaited(_escolherHora(inicio: false)),
                        ),
                      ],
                    ),
                    if (_fim <= _inicio)
                      const _Dica(
                        'O fim precisa ser depois do início.',
                        erro: true,
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        _dia == null
                            ? 'Escolha o dia no calendário.'
                            : diaExtenso(_dia!),
                        style: AppTypography.bodySmall.copyWith(color: p.fg2),
                      ),
                    ),
                    const _Titulo('Quem faz o transporte?'),
                    _EscolhaDoTransporte(
                      escolhido: _modo,
                      onEscolher: (m) => setState(() => _modo = m),
                    ),
                    if (_modo == null)
                      const _Dica('Escolha quem faz o transporte.')
                    else if (_modo == widget.modoInicial)
                      const _Dica(
                        'A mesma escolha do horário anterior. Troque se este '
                        'for diferente.',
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
              child: JButton(
                'Adicionar horário',
                size: JButtonSize.capsule,
                onPressed: _pronto
                    ? () => Navigator.of(context).pop(
                        JanelaDoCadastro(
                          dia: _dia!,
                          inicio: _inicio,
                          fim: _fim,
                          modo: _modo!,
                        ),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Etapa 4: formas de pagamento
// ---------------------------------------------------------------------------

/// As formas de pagamento que o vendedor aceita receber (tela 6.7).
class PassoPagamento extends StatelessWidget {
  const PassoPagamento({super.key, required this.controller});

  final CadastroDeResiduoController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JGroup(
          margin: EdgeInsets.zero,
          children: [
            for (final f in FormaDePagamento.values)
              JRow(
                title: f.rotulo,
                leading: JCheck(checked: c.formas.contains(f)),
                onTap: () => c.alternarForma(f),
              ),
          ],
        ),
        const _Dica(
          'É o que você aceita receber. O pagamento da compra pelo aplicativo '
          'fica em custódia até o comprador confirmar o recebimento.',
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Etapa 5: revisão
// ---------------------------------------------------------------------------

/// A revisão de tudo antes de publicar (tela 6.8); cada bloco leva de volta à
/// etapa dele.
class PassoConfirmar extends StatelessWidget {
  const PassoConfirmar({super.key, required this.controller});

  final CadastroDeResiduoController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = context.j;
    final kg = c.textoPorKg;
    final endereco = c.numero.trim().isEmpty
        ? c.endereco.trim()
        : '${c.endereco.trim()}, ${c.numero.trim()}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Bloco(
          titulo: 'Material e endereço',
          aoAlterar: () => c.irPara(EtapaDoCadastro.informacoes),
          itens: [
            JKeyValue('Materiais', value: c.titulo),
            JKeyValue('Quantidade', value: c.quantidade.trim()),
            JKeyValue(
              'Fotos',
              value: c.fotos.length == 1 ? '1 foto' : '${c.fotos.length} fotos',
            ),
            JKeyValue('Endereço', value: endereco),
            JKeyValue('CEP', value: c.cep),
            if (c.observacoes.trim().isNotEmpty)
              JKeyValue('Observações', value: c.observacoes.trim()),
          ],
        ),
        _Bloco(
          titulo: 'Preço',
          aoAlterar: () => c.irPara(EtapaDoCadastro.preco),
          itens: [
            JKeyValue(
              'Preço',
              widget: c.modelo.temPreco && c.precoCentavos != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          brl(c.precoCentavos!),
                          style: AppTypography.titleMedium.copyWith(
                            color: p.fg,
                          ),
                        ),
                        if (kg != null)
                          Text(
                            kg,
                            style: AppTypography.bodySmall.copyWith(
                              color: p.fg2,
                            ),
                          ),
                      ],
                    )
                  : Text(
                      'A negociar',
                      style: AppTypography.bodyMedium.copyWith(color: p.fg),
                    ),
            ),
            JKeyValue(
              'Modelo',
              value: switch (c.modelo) {
                ModeloPreco.fixo => 'Preço fixo',
                ModeloPreco.fixoNegociavel => 'Fixo, aceita propostas',
                ModeloPreco.negociavel => 'Só propostas',
              },
            ),
            JKeyValue(
              'Frete',
              value: c.freteCentavos == null ? '' : brl(c.freteCentavos!),
            ),
          ],
          rodape:
              'O frete entra no total quando você entrega ou uma '
              'transportadora leva.',
        ),
        _Bloco(
          titulo: 'Entrega e pagamento',
          aoAlterar: () => c.irPara(EtapaDoCadastro.disponibilidade),
          itens: [
            // Um par por horário: quando, e quem faz o transporte nele.
            for (final j in c.janelas)
              JKeyValue(
                '${diaCurto(j.dia)}, ${j.faixa.replaceAll(' às ', '–')}',
                value: j.modo.rotulo,
              ),
            JKeyValue(
              'Pagamento',
              value: [
                for (final f in FormaDePagamento.values)
                  if (c.formas.contains(f)) f.rotulo,
              ].join(', '),
            ),
          ],
        ),
      ],
    );
  }
}

class _Bloco extends StatelessWidget {
  const _Bloco({
    required this.titulo,
    required this.itens,
    required this.aoAlterar,
    this.rodape,
  });

  final String titulo;
  final List<JKeyValue> itens;
  final VoidCallback aoAlterar;
  final String? rodape;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
            child: Row(
              children: [
                Expanded(child: _Legenda(titulo)),
                JPressable(
                  onTap: aoAlterar,
                  semanticLabel: 'Alterar $titulo',
                  child: Text(
                    'Alterar',
                    style: AppTypography.bodyMedium.copyWith(color: p.tint),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: JKeyValues(items: itens),
          ),
          if (rodape != null) _Dica(rodape!),
        ],
      ),
    );
  }
}
