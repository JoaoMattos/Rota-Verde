import 'dart:async';

import 'package:flutter/material.dart';

import '../../shell/models/modos.dart';
import '../../shell/widgets/navegacao_do_shell.dart';

/// A atualização automática de uma tela do painel: lê de novo a cada
/// [intervaloDeAtualizacao], **só com a tela à vista**. Escondida (outra aba, ou
/// outra tela por cima), não consulta nada: o painel não gasta bateria nem enche
/// o registro de chamadas com leituras que ninguém vê. Ao voltar, lê na hora.
///
/// Quem usa implementa [aoAtualizar] (a leitura silenciosa) e chama
/// [iniciarAtualizacao] depois de criar os controladores.
mixin AtualizacaoAutomatica<T extends StatefulWidget> on State<T> {
  /// De quanto em quanto tempo ler; `null` desliga (testes).
  Duration? get intervaloDeAtualizacao;

  /// A aba do shell a que esta tela pertence, se for uma aba.
  AbaId? get abaDaTela => null;

  /// Lê de novo, em silêncio.
  Future<void> aoAtualizar();

  /// Parar de ler (a conta perdeu o acesso, por exemplo).
  bool get atualizacaoPausada => false;

  Timer? _timer;
  bool _naFrente = true;
  bool _abaAtiva = true;
  bool _iniciada = false;
  bool _primeiraLeituraPendente = false;

  /// A tela está à vista agora.
  bool get aVista => mounted && _naFrente && _abaAtiva;

  /// Liga a atualização automática.
  ///
  /// Com [primeiraLeitura] (o normal), a primeira leitura também é daqui e só
  /// acontece quando a tela estiver à vista: as quatro abas do painel ficam
  /// vivas juntas, e cada uma só consulta o servidor quando a pessoa chega a
  /// ela. Quem faz a primeira leitura por conta própria passa `false`.
  void iniciarAtualizacao({bool primeiraLeitura = true}) {
    _iniciada = true;
    _primeiraLeituraPendente = primeiraLeitura;
    if (primeiraLeitura) _lerSePrecisar(estavaAVista: false);
    final intervalo = intervaloDeAtualizacao;
    _timer?.cancel();
    if (intervalo == null) return;
    _timer = Timer.periodic(intervalo, (_) {
      if (!aVista || atualizacaoPausada) return;
      unawaited(aoAtualizar());
    });
  }

  /// A primeira leitura, ou a de quem voltou à tela: muita coisa pode ter
  /// mudado enquanto ela estava escondida.
  void _lerSePrecisar({required bool estavaAVista}) {
    if (!_iniciada || !aVista || atualizacaoPausada) return;
    if (_primeiraLeituraPendente || !estavaAVista) {
      _primeiraLeituraPendente = false;
      unawaited(aoAtualizar());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final estavaAVista = aVista;
    _naFrente = ModalRoute.of(context)?.isCurrent ?? true;
    final aba = abaDaTela;
    _abaAtiva = aba == null
        ? true
        : (NavegacaoDoShell.maybeOf(context)?.estaAtiva(aba) ?? true);
    if (estavaAVista) return;
    _lerSePrecisar(estavaAVista: false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
