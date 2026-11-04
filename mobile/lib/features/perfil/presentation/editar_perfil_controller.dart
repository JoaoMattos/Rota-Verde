import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/usuarios_api.dart';
import '../../../core/api/models/user.dart';
import '../../../core/cep/cep_service.dart';

/// Os campos do formulário de edição, como a pessoa os digitou.
class CamposDoPerfil {
  const CamposDoPerfil({
    required this.nome,
    required this.cep,
    required this.endereco,
    required this.numero,
    required this.sobre,
  });

  final String nome;
  final String cep;
  final String endereco;
  final String numero;
  final String sobre;
}

/// Editar o perfil (tela 11.2): os mesmos campos da web (nome, CEP, endereço e
/// número), mais o "sobre" que o perfil mostra aos outros.
///
/// **E-mail, CPF e CNPJ não se editam aqui.** O servidor ignora o `email` em
/// `PATCH /users/me` (a web o manda e nada acontece), e o documento é a base
/// de NF-e e MTR já emitidos: nenhum dos dois é um campo que o app finja
/// aceitar. Só vai ao servidor o que mudou.
///
/// Quando o CEP muda, a latitude e a longitude também: com a coordenada da
/// consulta de CEP, ou **apagadas** se a consulta não deu resposta. A web as
/// mantinha como estavam, e o mapa passava a medir distância de um endereço
/// em que a pessoa já não mora; sem coordenada, o servidor geocodifica o
/// endereço da coleta.
class EditarPerfilController extends ChangeNotifier {
  EditarPerfilController({
    required this.original,
    required this._api,
    required this._cep,
  });

  /// O limite do "sobre": é o que os outros leem no perfil.
  static const limiteDoSobre = 500;

  final User original;
  final UsuariosApi _api;
  final CepService _cep;

  bool _salvando = false;
  bool _buscandoCep = false;
  bool? _cepAchado;
  CepResultado? _ultimaConsulta;
  String? _erro;
  bool _descartado = false;

  bool get salvando => _salvando;
  bool get buscandoCep => _buscandoCep;

  /// A consulta do CEP digitado achou (`true`), não achou (`false`) ou ainda
  /// não houve consulta (`null`).
  bool? get cepAchado => _cepAchado;

  /// O motivo de o salvar ter falhado.
  String? get erro => _erro;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Consulta o CEP digitado. Devolve o resultado, para a tela preencher o
  /// endereço; `null` se o CEP está incompleto ou não existe.
  Future<CepResultado?> buscarCep(String texto) async {
    if (CepService.normalizar(texto) == null) {
      if (_cepAchado != null || _ultimaConsulta != null) {
        _cepAchado = null;
        _ultimaConsulta = null;
        _avisar();
      }
      return null;
    }
    _buscandoCep = true;
    _avisar();
    final r = await _cep.buscar(texto);
    if (_descartado) return r;
    _buscandoCep = false;
    _cepAchado = r != null;
    _ultimaConsulta = r;
    _avisar();
    return r;
  }

  /// Os erros de cada campo, por nome; vazio quando está tudo certo.
  Map<String, String> validar(CamposDoPerfil c) => {
    if (c.nome.trim().isEmpty) 'nome': 'Informe o seu nome.',
    if (CepService.normalizar(c.cep) == null) 'cep': 'Informe um CEP válido.',
    if (c.endereco.trim().isEmpty) 'endereco': 'Informe o endereço.',
    if (c.numero.trim().isEmpty) 'numero': 'Informe o número.',
    if (c.sobre.trim().length > limiteDoSobre)
      'sobre': 'No máximo $limiteDoSobre caracteres.',
  };

  static String _digitos(String? t) => (t ?? '').replaceAll(RegExp(r'\D'), '');

  /// O corpo do `PATCH`: só o que mudou, `null` quando nada mudou.
  Map<String, Object?>? corpoDoPatch(CamposDoPerfil c) {
    final corpo = <String, Object?>{};
    if (c.nome.trim() != original.nomeCompleto.trim()) {
      corpo['nomeCompleto'] = c.nome.trim();
    }
    final cepMudou = _digitos(c.cep) != _digitos(original.cep);
    if (cepMudou) {
      corpo['cep'] = CepService.formatar(c.cep);
      // A consulta só vale se for a deste CEP: uma anterior, de outro CEP
      // digitado antes, daria a cidade e a coordenada erradas.
      final consulta = _ultimaConsulta;
      final r = consulta != null && consulta.cep == _digitos(c.cep)
          ? consulta
          : null;
      final uf = r?.uf.trim() ?? '';
      corpo['cidade'] = (r?.cidade.trim().isEmpty ?? true)
          ? null
          : r!.cidade.trim();
      corpo['estado'] = uf.length == 2 ? uf.toUpperCase() : null;
      corpo['latitude'] = r?.latitude;
      corpo['longitude'] = r?.longitude;
    }
    if (cepMudou || c.endereco.trim() != (original.endereco ?? '').trim()) {
      corpo['endereco'] = c.endereco.trim();
    }
    if (c.numero.trim() != (original.numero ?? '').trim()) {
      corpo['numero'] = c.numero.trim();
    }
    final sobre = c.sobre.trim();
    if (sobre != (original.sobre ?? '').trim()) {
      corpo['sobre'] = sobre.isEmpty ? null : sobre;
    }
    return corpo.isEmpty ? null : corpo;
  }

  /// Grava. Devolve a conta que o servidor devolveu, ou `null` se falhou
  /// ([erro] diz por quê). Sem nada mudado, devolve a própria conta sem
  /// chamar o servidor.
  Future<User?> salvar(CamposDoPerfil campos) async {
    if (_salvando) return null;
    final corpo = corpoDoPatch(campos);
    if (corpo == null) return original;
    _salvando = true;
    _erro = null;
    _avisar();
    User? atualizado;
    try {
      final r = await _api.atualizarPerfil(corpo);
      if (r is! Map) {
        throw const ApiException('Resposta inesperada ao salvar o perfil.');
      }
      atualizado = User.fromJson(r.cast<String, dynamic>());
    } on Object catch (e) {
      _erro = e is ApiException && e.message.isNotEmpty
          ? e.message
          : 'Não foi possível salvar. Tente novamente.';
    }
    _salvando = false;
    _avisar();
    return atualizado;
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
