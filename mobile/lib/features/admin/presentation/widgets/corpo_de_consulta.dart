import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/app_scope.dart';
import '../../../../core/ui/feedback.dart';
import '../consulta_admin.dart';
import 'admin_widgets.dart';

/// A rolagem de uma tela de leitura única (Torre, Dinheiro, Saúde, Ajustes): o
/// [cabecalho] fica sempre à vista, e logo abaixo vêm, conforme o estado, o
/// carregando, o erro, o "sem acesso" ou o [construir] com os dados.
///
/// Puxar para baixo lê de novo. Se uma atualização automática falhar, os dados
/// antigos continuam e um aviso diz que podem estar desatualizados.
class CorpoDeConsulta<T> extends StatelessWidget {
  const CorpoDeConsulta({
    super.key,
    required this.consulta,
    required this.cabecalho,
    required this.construir,
    this.rotuloCarregando = 'Carregando…',
  });

  final ConsultaAdmin<T> consulta;
  final List<Widget> cabecalho;
  final List<Widget> Function(BuildContext context, T dados) construir;
  final String rotuloCarregando;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: consulta,
      builder: (context, _) {
        final c = consulta;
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

  List<Widget> _corpo(BuildContext context, ConsultaAdmin<T> c) {
    switch (c.estado) {
      case EstadoDaConsulta.carregando:
        return [
          SizedBox(height: 220, child: JLoading(label: rotuloCarregando)),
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
      ...construir(context, c.dados as T),
    ];
  }
}
