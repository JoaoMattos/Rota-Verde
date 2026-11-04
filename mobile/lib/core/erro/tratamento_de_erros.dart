import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'registro_de_erros.dart';
import 'tela_com_erro.dart';

/// Liga o tratamento de erros do aplicativo (tela 12.7): o que o Flutter pega
/// ao desenhar e o que escapa de código assíncrono vão para o [registro], e um
/// trecho de tela que quebra vira a [TelaComErro] em vez de uma caixa cinza.
///
/// Devolve a função que **desfaz** tudo (devolve os tratadores de antes): os
/// testes a chamam, o aplicativo não precisa.
VoidCallback instalarTratamentoDeErros({RegistroDeErros? registro}) {
  final r = registro ?? RegistroDeErros.instancia;
  final antesDoFlutter = FlutterError.onError;
  final antesDaPlataforma = PlatformDispatcher.instance.onError;
  final antesDoWidget = ErrorWidget.builder;

  FlutterError.onError = (detalhes) {
    r.registrar(detalhes.exception, detalhes.stack);
    FlutterError.presentError(detalhes);
  };
  PlatformDispatcher.instance.onError = (erro, pilha) {
    r.registrar(erro, pilha);
    // Tratado: o aplicativo continua em vez de encerrar.
    return true;
  };
  ErrorWidget.builder = (detalhes) =>
      TelaComErro(erro: detalhes.exception, pilha: detalhes.stack);

  return () {
    FlutterError.onError = antesDoFlutter;
    PlatformDispatcher.instance.onError = antesDaPlataforma;
    ErrorWidget.builder = antesDoWidget;
  };
}
