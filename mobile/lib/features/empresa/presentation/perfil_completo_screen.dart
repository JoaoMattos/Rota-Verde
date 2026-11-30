import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../data/perfil_publico.dart';
import 'perfil_publico_controller.dart';

/// Perfil completo da empresa (tela 3.6): o que o servidor mostra a qualquer
/// pessoa logada, em seções: sobre, dados, certificados e avaliações.
///
/// **O que não aparece, e por quê:** e-mail, telefone, endereço, CEP, CPF e
/// CNPJ não vêm do perfil público do servidor, e os documentos anexados também
/// não: o app não mostra o que a API não entrega. Os certificados são textos
/// que a própria empresa escreve; a tela diz isso, porque o Rota Verde não os
/// confere.
class PerfilCompletoScreen extends StatefulWidget {
  const PerfilCompletoScreen({
    super.key,
    required this.usuarioId,
    required this.nomeDoAnuncio,
    this.localDoAnuncio,
    this.inicial,
  });

  final int usuarioId;

  /// O nome que o anúncio traz, para a tela abrir com algo mesmo sem o perfil.
  final String nomeDoAnuncio;
  final String? localDoAnuncio;

  /// O perfil que a ficha já leu, para abrir sem esperar.
  final PerfilPublico? inicial;

  @override
  State<PerfilCompletoScreen> createState() => _PerfilCompletoScreenState();
}

class _PerfilCompletoScreenState extends State<PerfilCompletoScreen> {
  PerfilPublicoController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = PerfilPublicoController(
      usuarioId: widget.usuarioId,
      api: AppScope.of(context).usuarios,
      inicial: widget.inicial,
    );
    unawaited(_c!.carregar());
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
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            final perfil = c.perfil;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const JNavBar(back: 'Voltar'),
                Expanded(
                  child: RefreshIndicator(
                    color: p.tint,
                    backgroundColor: p.card,
                    onRefresh: c.carregar,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.paddingOf(context).bottom + 24,
                      ),
                      children: [
                        _Cabecalho(
                          nome: perfil?.nome ?? widget.nomeDoAnuncio,
                          razaoSocial: perfil?.razaoSocial,
                          local: perfil?.localizacao ?? widget.localDoAnuncio,
                          tipo: perfil == null
                              ? null
                              : (perfil.ehEmpresa ? 'Empresa' : null),
                          papeis:
                              perfil?.papeis.map((r) => r.label) ?? const [],
                        ),
                        if (perfil == null)
                          _SemPerfil(controller: c)
                        else
                          ..._secoes(context, perfil, c),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _secoes(
    BuildContext context,
    PerfilPublico perfil,
    PerfilPublicoController c,
  ) {
    final p = context.j;
    return [
      if (c.erro != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: JBanner(
            tone: JTone.warn,
            text: '${c.erro} O que aparece aqui é o que já foi lido.',
            action: 'Tentar de novo',
            onAction: () => unawaited(c.carregar()),
          ),
        ),
      const JSectionHeader('Sobre'),
      JGroup(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                perfil.sobre ??
                    (perfil.ehEmpresa
                        ? 'A empresa ainda não escreveu uma apresentação.'
                        : 'Esta pessoa ainda não escreveu uma apresentação.'),
                style: AppTypography.bodyMedium.copyWith(
                  color: p.fg2,
                  fontStyle: perfil.sobre == null
                      ? FontStyle.italic
                      : FontStyle.normal,
                ),
              ),
            ),
          ),
        ],
      ),
      const JSectionHeader('Dados'),
      JGroup(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: JKeyValues(items: _dados(perfil)),
          ),
        ],
      ),
      if (perfil.certificados.isNotEmpty) ...[
        const JSectionHeader('Certificados'),
        JGroup(
          children: [
            for (final cert in perfil.certificados)
              JRow(
                leading: Icon(Icons.verified_rounded, size: 24, color: p.tint),
                title: cert,
              ),
          ],
        ),
        const JSectionFooter(
          'Informados pela própria empresa. O Rota Verde não os confere.',
        ),
        const SizedBox(height: 18),
      ],
      _Avaliacoes(perfil: perfil),
      if (perfil.vazio)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: JBanner(
            tone: JTone.info,
            text: 'Este perfil ainda não foi completado.',
          ),
        ),
    ];
  }

  List<JKeyValue> _dados(PerfilPublico perfil) {
    final empresa = perfil.empresa;
    return [
      if (empresa?.razaoSocial != null)
        JKeyValue('Razão social', value: empresa!.razaoSocial),
      if (empresa?.nomeFantasia != null)
        JKeyValue('Nome fantasia', value: empresa!.nomeFantasia),
      if (empresa == null) JKeyValue('Nome', value: perfil.nomeCompleto),
      JKeyValue('Localização', value: perfil.localizacao ?? 'Não informada'),
      if (perfil.fundadaEmTexto != null)
        JKeyValue(
          perfil.ehEmpresa ? 'Fundada em' : 'Data de nascimento',
          value: perfil.fundadaEmTexto,
        ),
      if (perfil.anoNoApp != null)
        JKeyValue('No app desde', value: perfil.anoNoApp),
    ];
  }
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho({
    required this.nome,
    required this.papeis,
    this.razaoSocial,
    this.local,
    this.tipo,
  });

  final String nome;
  final String? razaoSocial;
  final String? local;
  final String? tipo;
  final Iterable<String> papeis;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        children: [
          JAvatar(iniciais(nome), size: 84),
          const SizedBox(height: 10),
          Text(
            nome,
            textAlign: TextAlign.center,
            style: AppTypography.displayMedium.copyWith(color: p.fg),
          ),
          if (razaoSocial != null)
            Text(
              razaoSocial!,
              textAlign: TextAlign.center,
              style: AppTypography.bodySmall.copyWith(color: p.fg2),
            ),
          if (local != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                local!,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium.copyWith(color: p.fg2),
              ),
            ),
          if (tipo != null || papeis.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                if (tipo != null) JPill(tipo!, tone: JTone.neutral),
                for (final papel in papeis) JPill(papel),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SemPerfil extends StatelessWidget {
  const _SemPerfil({required this.controller});

  final PerfilPublicoController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.estado == EstadoDoPerfilPublico.erro) {
      return JEmpty(
        icon: Icons.cloud_off_rounded,
        title: 'Não foi possível carregar o perfil',
        text: controller.erro ?? 'Tente de novo em instantes.',
        action: 'Tentar de novo',
        onAction: () => unawaited(controller.carregar()),
      );
    }
    return const Padding(
      padding: EdgeInsets.only(top: 40),
      child: JLoading(label: 'Carregando o perfil…'),
    );
  }
}

class _Avaliacoes extends StatelessWidget {
  const _Avaliacoes({required this.perfil});

  final PerfilPublico perfil;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final media = perfil.notaTexto;
    final n = perfil.avaliacoes.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JSectionHeader('Avaliações recebidas'),
        if (n == 0)
          JGroup(
            children: [
              JRow(
                leading: Icon(Icons.star_border_rounded, color: p.fg3),
                title: 'Nenhuma avaliação ainda',
              ),
            ],
          )
        else
          JGroup(
            children: [
              JRow(
                leading: const Icon(
                  Icons.star_rounded,
                  size: 26,
                  color: Color(0xFFE58A00),
                ),
                title: media == null ? 'Sem nota' : '$media de 5',
                subtitle: n == 1
                    ? 'Média de 1 avaliação'
                    : 'Média das $n últimas avaliações',
              ),
              for (final a in perfil.avaliacoes)
                _LinhaDeAvaliacao(avaliacao: a),
            ],
          ),
      ],
    );
  }
}

class _LinhaDeAvaliacao extends StatelessWidget {
  const _LinhaDeAvaliacao({required this.avaliacao});

  final AvaliacaoRecebida avaliacao;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final quando = avaliacao.criadaEm?.toLocal();
    String dois(int n) => n.toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  avaliacao.avaliador.isEmpty
                      ? 'Avaliação anônima'
                      : avaliacao.avaliador,
                  style: AppTypography.bodyLarge.copyWith(color: p.fg),
                ),
              ),
              Text(
                '${avaliacao.nota} ★',
                semanticsLabel: '${avaliacao.nota} de 5 estrelas',
                style: AppTypography.bodyMedium.copyWith(
                  color: const Color(0xFFE58A00),
                ),
              ),
            ],
          ),
          if (avaliacao.comentario != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                avaliacao.comentario!,
                style: AppTypography.bodyMedium.copyWith(color: p.fg2),
              ),
            ),
          if (quando != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${dois(quando.day)}/${dois(quando.month)}/${quando.year}',
                style: AppTypography.bodySmall.copyWith(color: p.fg3),
              ),
            ),
        ],
      ),
    );
  }
}
