import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/admin_api.dart';

/// Suspender, reativar e trocar os papéis de uma conta. Cada chamada fica na
/// trilha de auditoria com o nome de quem fez, e **o servidor é quem decide**:
/// as regras espelhadas em `RegrasDeAcoesDaConta` só poupam a pessoa de digitar
/// um motivo que seria recusado.
class AcoesDaContaController extends ChangeNotifier {
  AcoesDaContaController({required this._api, required this.contaId});

  final AdminApi _api;
  final int contaId;

  String? _enviando;
  String? _erro;
  String? _resultado;
  bool _descartado = false;

  /// `situacao` ou `papeis` enquanto a chamada está no ar.
  String? get enviando => _enviando;
  String? get erro => _erro;

  /// O que o servidor fez, em palavras, depois da última ação que deu certo.
  String? get resultado => _resultado;
  bool get ocupado => _enviando != null;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Limpa o aviso da última ação (a pessoa voltou a mexer no formulário).
  void esquecerAviso() {
    if (_erro == null && _resultado == null) return;
    _erro = null;
    _resultado = null;
    _avisar();
  }

  Future<bool> _executar(
    String tipo,
    Future<void> Function() chamada,
    String sucesso,
  ) async {
    if (_enviando != null) return false;
    _enviando = tipo;
    _erro = null;
    _resultado = null;
    _avisar();
    var deuCerto = false;
    try {
      await chamada();
      _resultado = sucesso;
      deuCerto = true;
    } on Object catch (e) {
      _erro = e is ApiException && e.message.isNotEmpty
          ? e.message
          : 'O servidor recusou a alteração. Tente novamente.';
    }
    _enviando = null;
    _avisar();
    return deuCerto;
  }

  Future<bool> suspender(String motivo) => _executar(
    'situacao',
    () => _api.alterarSituacao(contaId, ativo: false, motivo: motivo.trim()),
    'Conta suspensa. A pessoa perde o acesso na próxima ação que fizer.',
  );

  Future<bool> reativar() => _executar(
    'situacao',
    () => _api.alterarSituacao(contaId, ativo: true),
    'Conta reativada.',
  );

  /// [mensagem] é o que a tela mostra se der certo (depende de ter mexido no
  /// acesso de administrador).
  Future<bool> salvarPapeis(
    List<String> papeis, {
    String? motivo,
    required String mensagem,
  }) => _executar(
    'papeis',
    () => _api.alterarPapeis(
      contaId,
      papeis: papeis,
      motivo: motivo?.trim().isEmpty ?? true ? null : motivo!.trim(),
    ),
    mensagem,
  );

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
