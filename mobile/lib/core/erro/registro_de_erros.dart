import 'package:flutter/foundation.dart';

/// Um erro que o aplicativo pegou.
class RegistroDeErro {
  const RegistroDeErro({
    required this.quando,
    required this.resumo,
    required this.detalhes,
  });

  final DateTime quando;

  /// A primeira linha do erro, para o que for curto.
  final String resumo;

  /// O erro inteiro e a pilha, para quem for diagnosticar.
  final String detalhes;
}

/// Os últimos erros do aplicativo, **só na memória**: nada é gravado nem
/// enviado a ninguém. A pessoa copia os detalhes de uma tela que quebrou se
/// quiser mandá-los à equipe (tela 12.7).
///
/// Enviar os erros ao servidor é uma decisão do João (item 0o de *Pendências e
/// Decisões*): muda a política de privacidade e as respostas de "Segurança dos
/// dados" das lojas, e o servidor guarda hoje só o que a web manda.
class RegistroDeErros {
  RegistroDeErros({this.maximo = 20, DateTime Function()? agora})
    : _agora = agora ?? DateTime.now;

  /// O registro do aplicativo, o que o `main` instala.
  static final RegistroDeErros instancia = RegistroDeErros();

  /// Quanto texto de erro e pilha vale guardar: o suficiente para diagnosticar,
  /// sem encher a memória nem o e-mail de quem o copia.
  static const limiteDoTexto = 4000;

  final int maximo;
  final DateTime Function() _agora;
  final List<RegistroDeErro> _lista = [];

  /// Do mais recente para o mais antigo.
  List<RegistroDeErro> get recentes => List.unmodifiable(_lista.reversed);

  void registrar(Object erro, StackTrace? pilha) {
    final texto = '$erro${pilha == null ? '' : '\n\n$pilha'}';
    final primeiraLinha = erro.toString().split('\n').first.trim();
    _lista.add(
      RegistroDeErro(
        quando: _agora(),
        resumo: primeiraLinha.isEmpty
            ? erro.runtimeType.toString()
            : primeiraLinha,
        detalhes: texto.length > limiteDoTexto
            ? '${texto.substring(0, limiteDoTexto)}…'
            : texto,
      ),
    );
    if (_lista.length > maximo) _lista.removeAt(0);
    if (kDebugMode) debugPrint('Erro registrado: $erro');
  }

  void limpar() => _lista.clear();
}
