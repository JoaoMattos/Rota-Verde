import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../../shell/models/modos.dart';
import '../data/contas.dart';
import '../data/dados.dart';
import '../data/secao.dart';
import 'atualizacao_automatica.dart';
import 'consulta_admin.dart';
import 'link_admin.dart';
import 'widgets/admin_widgets.dart';
import 'widgets/lista_paginada.dart';

/// A aba Contas (telas 13.7 a 13.9): quem usa o sistema, com que papéis e o que
/// fez. Filtra por situação, papel e texto; o toque abre a conta, de onde se
/// suspende, reativa e troca papéis. Atualiza a cada 60 s com a aba à vista.
class ContasScreen extends StatefulWidget {
  const ContasScreen({
    super.key,
    this.atualizarACada = const Duration(seconds: 60),
  });

  final Duration? atualizarACada;

  @override
  State<ContasScreen> createState() => _ContasScreenState();
}

class _ContasScreenState extends State<ContasScreen>
    with AtualizacaoAutomatica<ContasScreen> {
  ListaAdminController<ContaResumo>? _c;
  final _busca = TextEditingController();
  String _situacao = 'todas';
  String _papel = '';

  @override
  Duration? get intervaloDeAtualizacao => widget.atualizarACada;

  @override
  AbaId? get abaDaTela => AbaId.contas;

  @override
  bool get atualizacaoPausada => _c?.semAcesso ?? false;

  @override
  Future<void> aoAtualizar() => _c?.atualizarSeguro() ?? Future.value();

  Map<String, Object?> _filtrosDaApi() => {
    'busca': _busca.text.trim(),
    'papel': _papel,
    'situacao': _situacao,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = ListaAdminController<ContaResumo>(
      buscar: AppScope.of(context).admin.contas,
      ler: paginaDeContas,
      filtros: _filtrosDaApi(),
    );
    iniciarAtualizacao();
  }

  @override
  void dispose() {
    _c?.dispose();
    _busca.dispose();
    super.dispose();
  }

  void _aplicar() => unawaited(_c!.aplicar(_filtrosDaApi()));

  /// Lê de novo quando a pessoa volta de uma conta (pode ter sido suspensa).
  Future<void> _abrir(ContaResumo conta) async {
    abrirLinkAdmin(context, LinkAdmin(DestinoDoLink.conta, conta.id));
  }

  @override
  Widget build(BuildContext context) {
    final c = _c!;
    return TickerMode(
      enabled: aVista,
      child: ColoredBox(
        color: context.j.bg,
        child: SafeArea(
          bottom: false,
          child: ListaPaginada<ContaResumo>(
            controller: c,
            vazioTitulo: 'Nenhuma conta',
            vazioTexto: 'Nenhuma conta com esses filtros.',
            vazioIcone: Icons.groups_rounded,
            cabecalho: _cabecalho(c),
            itemBuilder: (context, conta) => _CartaoDaConta(
              conta: conta,
              aoTocar: () => unawaited(_abrir(conta)),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _cabecalho(ListaAdminController<ContaResumo> c) {
    return [
      const SizedBox(height: 8),
      const JLargeTitle(
        'Contas',
        subtitle: 'Quem usa o sistema, com que papéis',
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => IndicadorAoVivo(
            atualizadoEm: c.atualizadoEm,
            falhou: c.erroDaAtualizacao != null,
            aCada: widget.atualizarACada,
          ),
        ),
      ),
      ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          int? n(String chave) => c.fichas.isEmpty ? null : c.fichas[chave];
          return Column(
            children: [
              FichasDeFiltro(
                fichas: [
                  FichaAdmin('todas', 'Todas', n('todas')),
                  FichaAdmin('ativas', 'Ativas', n('ativas')),
                  FichaAdmin('suspensas', 'Suspensas', n('suspensas')),
                ],
                selecionada: _situacao,
                aoEscolher: (k) {
                  setState(() => _situacao = k);
                  _aplicar();
                },
              ),
              const SizedBox(height: 8),
              FichasDeFiltro(
                fichas: [
                  for (final papel in papeisDaConta.keys)
                    FichaAdmin(papel, rotuloDoPapel(papel), n('papel:$papel')),
                ],
                selecionada: _papel,
                aoEscolher: (k) {
                  setState(() => _papel = k == _papel ? '' : k);
                  _aplicar();
                },
              ),
              const SizedBox(height: 10),
            ],
          );
        },
      ),
      CampoDeBuscaAdmin(
        controller: _busca,
        dica: 'Nº da conta, nome, e-mail, CNPJ ou cidade',
        aoBuscar: _aplicar,
        aoLimpar: _aplicar,
      ),
    ];
  }
}

class _CartaoDaConta extends StatelessWidget {
  const _CartaoDaConta({required this.conta, required this.aoTocar});

  final ContaResumo conta;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final c = conta;
    return CartaoDeItem(
      rotulo: 'Conta de ${c.nome}',
      alerta: !c.ativo,
      aoTocar: aoTocar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: LinhaDeCartao(c.nome, forte: true, topo: 0)),
              const SizedBox(width: 8),
              SeloAdmin(
                c.ativo
                    ? const EtiquetaAdmin('ativa', JTone.ok)
                    : const EtiquetaAdmin('suspensa', JTone.bad),
              ),
            ],
          ),
          LinhaDeCartao('#${c.id} · ${c.email ?? 'sem e-mail'}'),
          LinhaDeCartao(
            papeisPorExtenso(c.papeis),
            tom: c.ehAdmin ? JTone.bad : null,
          ),
          if (c.local != null) LinhaDeCartao(c.local!),
          LinhaDeCartao(
            'Vendas ${c.vendas} · compras ${c.compras} · fretes ${c.fretes}',
          ),
          LinhaDeCartao(
            'Último acesso ${c.ultimoAcesso == null ? 'nunca' : dataHora(c.ultimoAcesso)}'
            ' · criada ${dataHora(c.criadoEm)}'
            '${c.excluida ? ' · excluída' : ''}',
          ),
        ],
      ),
    );
  }
}
