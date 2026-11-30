import '../../../core/api/models/user.dart';

/// Um documento anexado ao cadastro (`usuario.documentos`).
class DocumentoDoPerfil {
  const DocumentoDoPerfil({required this.nome, this.tipo});

  final String nome;
  final String? tipo;
}

/// A conta da pessoa como o perfil a mostra (tela 11.1): o que os outros veem
/// (sobre, certificados, papéis) e os dados do cadastro.
///
/// Sai de `GET /users/me`, que devolve a conta inteira. O perfil **público**
/// (`GET /users/:id/profile`) não traz e-mail, CEP nem número, então não serve
/// para a própria pessoa se ver.
class PerfilDaConta {
  const PerfilDaConta(this.usuario);

  final User usuario;

  /// Empresa quando tem CNPJ; senão, pessoa física (a web decide igual).
  bool get ehEmpresa => (usuario.cnpj ?? '').trim().isNotEmpty;

  String get tipo => ehEmpresa ? 'Empresa' : 'Pessoa física';

  /// Os papéis de atuação, sem o legado "cooperativa" (como em Mais).
  List<String> get papeis => [
    for (final r in usuario.roles)
      if (r != UserRole.cooperativa) r.label,
  ];

  String get rotuloDoDocumento => ehEmpresa ? 'CNPJ' : 'CPF';

  String? get documento => _texto(ehEmpresa ? usuario.cnpj : usuario.cpf);

  String? get sobre => _texto(usuario.sobre);

  /// "Rua Barão de Jaguara, Centro, Campinas, 1250".
  String? get endereco {
    final rua = _texto(usuario.endereco);
    final numero = _texto(usuario.numero);
    if (rua == null) return null;
    return numero == null ? rua : '$rua, $numero';
  }

  /// "Campinas, SP", quando o servidor sabe.
  String? get localizacao {
    final partes = [
      _texto(usuario.cidade),
      _texto(usuario.estado),
    ].whereType<String>().toList();
    return partes.isEmpty ? null : partes.join(', ');
  }

  String? get cep => _texto(usuario.cep);

  String get rotuloDaData => ehEmpresa ? 'Fundada em' : 'Data de nascimento';

  /// "03/05/2016". É uma data, sem hora: lida em UTC para não andar um dia
  /// para trás no fuso do aparelho.
  String? get fundadaEm {
    final d = usuario.fundadaEm?.toUtc();
    if (d == null) return null;
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(d.day)}/${dois(d.month)}/${d.year}';
  }

  /// O ano em que a conta nasceu ("2025").
  String? get noAppDesde {
    final d = usuario.noAppDesde?.toLocal();
    return d == null ? null : '${d.year}';
  }

  /// Os certificados: o servidor guarda uma lista de textos (ou de objetos com
  /// `nome`); o que não der para ler é ignorado.
  List<String> get certificados => [
    for (final c in _lista(usuario.certificados))
      if (c is String && c.trim().isNotEmpty)
        c.trim()
      else if (c is Map && _texto(c['nome']) != null)
        _texto(c['nome'])!,
  ];

  List<DocumentoDoPerfil> get documentos => [
    for (final d in _lista(usuario.documentos))
      if (d is Map && _texto(d['nome']) != null)
        DocumentoDoPerfil(nome: _texto(d['nome'])!, tipo: _texto(d['tipo'])),
  ];

  /// O que falta para o perfil ficar completo, em frases para "falta …".
  List<String> get faltando => [
    if (sobre == null)
      'contar um pouco sobre ${ehEmpresa ? 'a empresa' : 'você'}',
    if (cep == null || endereco == null) 'informar o endereço completo',
  ];

  static List<Object?> _lista(Object? v) => v is List ? v : const [];

  static String? _texto(Object? v) {
    final t = v?.toString().trim() ?? '';
    return t.isEmpty ? null : t;
  }
}
