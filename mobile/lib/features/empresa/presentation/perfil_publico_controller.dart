import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/usuarios_api.dart';
import '../data/perfil_publico.dart';

enum EstadoDoPerfilPublico { carregando, pronto, erro }

/// O perfil público de uma empresa (`GET /users/:id/profile`), para a ficha no
/// mapa e para o perfil completo.
///
/// **Um perfil que não carrega não pode impedir ninguém de comprar:** em erro,
/// o controlador guarda a mensagem e as telas seguem com o que já têm (o nome e
/// a cidade que o anúncio traz).
class PerfilPublicoController extends ChangeNotifier {
  PerfilPublicoController({
    required this.usuarioId,
    required this._api,
    PerfilPublico? inicial,
  }) : _perfil = inicial,
       _estado = inicial == null
           ? EstadoDoPerfilPublico.carregando
           : EstadoDoPerfilPublico.pronto;

  final int usuarioId;
  final UsuariosApi _api;
  PerfilPublico? _perfil;
  EstadoDoPerfilPublico _estado;
  String? _erro;
  bool _lendo = false;
  bool _descartado = false;

  PerfilPublico? get perfil => _perfil;
  EstadoDoPerfilPublico get estado => _estado;
  String? get erro => _erro;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  Future<void> carregar() async {
    if (_lendo) return;
    _lendo = true;
    _erro = null;
    if (_perfil == null) _estado = EstadoDoPerfilPublico.carregando;
    _avisar();
    try {
      final r = await _api.perfilPublico(usuarioId);
      if (_descartado) return;
      if (r is! Map) {
        throw const ApiException('Resposta inesperada do perfil.');
      }
      _perfil = PerfilPublico.fromJson(r.cast<String, dynamic>());
      _estado = EstadoDoPerfilPublico.pronto;
    } on Object catch (e) {
      if (_descartado) return;
      _erro = e is ApiException && e.message.isNotEmpty
          ? e.message
          : 'Não foi possível carregar o perfil.';
      if (_perfil == null) _estado = EstadoDoPerfilPublico.erro;
    } finally {
      _lendo = false;
    }
    _avisar();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
