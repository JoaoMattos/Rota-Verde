import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/app_scope.dart';
import '../../../../core/ui/feedback.dart';
import '../consulta_admin.dart';
import 'admin_widgets.dart';

/// A rolagem de uma lista paginada do painel: o [cabecalho] (título, fichas,
/// busca) fica na mesma rolagem, e logo abaixo vêm, conforme o estado, o
/// carregando, o erro, o "sem acesso" ou os itens com o rodapé "Carregar mais".
///
/// O cabeçalho é montado por quem usa e **não é refeito** a cada leitura: o
/// campo de busca não perde o texto nem o foco.
class ListaPaginada<T> extends StatelessWidget {
  const ListaPaginada({
    super.key,
    required this.controller,
    required this.cabecalho,
    required this.itemBuilder,
    required this.vazioTitulo,
    required this.vazioTexto,
    this.vazioIcone = Icons.inbox_rounded,
    this.tituloIndisponivel = 'Registro indisponível',
  });

  final ListaAdminController<T> controller;
  final List<Widget> cabecalho;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final String vazioTitulo;
  final String vazioTexto;
  final IconData vazioIcone;

  /// O título do aviso quando o servidor diz que a tabela não existe ainda.
  final String tituloIndisponivel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        return RefreshIndicator(
          onRefresh: () => c.carregar(silencioso: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 16,
            ),
            children: [...cabecalho, ..._corpo(context, c)],
          ),
        );
      },
    );
  }

  List<Widget> _corpo(BuildContext context, ListaAdminController<T> c) {
    switch (c.estado) {
      case EstadoDaConsulta.carregando:
        return const [
          SizedBox(height: 220, child: JLoading(label: 'Carregando…')),
        ];
      case EstadoDaConsulta.erro:
        return [
          ErroAdmin(
            mensagem: c.erro ?? 'Tente novamente.',
            aoTentar: () => unawaited(c.carregar()),
          ),
        ];
      case EstadoDaConsulta.semAcesso:
        return [
          SemAcessoAdmin(
            aoSair: () => unawaited(AppScope.of(context).auth.logout()),
          ),
        ];
      case EstadoDaConsulta.pronto:
        break;
    }
    return [
      if (c.erroDaAtualizacao != null) AvisoDeAtualizacao(c.erroDaAtualizacao!),
      if (!c.disponivel)
        TabelaAusente(titulo: tituloIndisponivel, motivo: c.motivo),
      if (c.disponivel && c.itens.isEmpty)
        JEmpty(icon: vazioIcone, title: vazioTitulo, text: vazioTexto),
      for (final item in c.itens) itemBuilder(context, item),
      if (c.itens.isNotEmpty)
        RodapeDaLista(
          mostrando: c.itens.length,
          total: c.total,
          temMais: c.temMais,
          carregandoMais: c.carregandoMais,
          erro: c.erroAoCarregarMais,
          aoCarregarMais: () => unawaited(c.carregarMais()),
        ),
    ];
  }
}
