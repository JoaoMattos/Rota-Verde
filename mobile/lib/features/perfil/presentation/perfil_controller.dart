import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/usuarios_api.dart';
import '../../../core/api/models/user.dart';
import '../data/perfil.dart';

/// O perfil da própria conta (tela 11.1).
///
/// Abre na hora com a conta que a sessão já tem e lê `GET /users/me` por
/// baixo, para trazer o que mudou (sobre, certificados, documentos). Se a
/// leitura falhar, a tela continua com o que tinha e diz que não atualizou.
class PerfilController extends ChangeNotifier {
  PerfilController({required User inicial, required this._api})
    : _usuario = inicial;

  final UsuariosApi _api;
  User _usuario;
  bool _atualizando = false;
  String? _erro;
  bool _descartado = false;

  User get usuario => _usuario;
  PerfilDaConta get perfil => PerfilDaConta(_usuario);
  bool get atualizando => _atualizando;

  /// A atualização falhou (a conta mostrada é a de antes).
  String? get erro => _erro;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  Future<void> carregar() async {
    if (_atualizando) return;
    _atualizando = true;
    _erro = null;
    _avisar();
    try {
      final r = await _api.meuPerfil();
      if (_descartado) return;
      if (r is! Map) {
        throw const ApiException('Resposta inesperada do perfil.');
      }
      _usuario = User.fromJson(r.cast<String, dynamic>());
    } on Object catch (e) {
      if (_descartado) return;
      _erro = e is ApiException && e.message.isNotEmpty
          ? e.message
          : 'Não foi possível atualizar o perfil.';
    } finally {
      _atualizando = false;
    }
    _avisar();
  }

  /// Passa a mostrar a conta que a edição acabou de gravar.
  void usar(User user) {
    _usuario = user;
    _erro = null;
    _avisar();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
