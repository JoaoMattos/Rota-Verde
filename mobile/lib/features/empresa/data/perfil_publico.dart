import '../../../core/api/models/user.dart';

/// Uma avaliação que a empresa recebeu (`avaliacoesRecebidas` do servidor).
class AvaliacaoRecebida {
  const AvaliacaoRecebida({
    required this.nota,
    required this.avaliador,
    this.comentario,
    this.criadaEm,
  });

  /// De 1 a 5.
  final int nota;
  final String avaliador;
  final String? comentario;
  final DateTime? criadaEm;

  factory AvaliacaoRecebida.fromJson(Map<String, dynamic> json) {
    final quem = json['avaliador'];
    return AvaliacaoRecebida(
      nota: (_numero(json['nota']) ?? 0).round().clamp(0, 5),
      avaliador: quem is Map ? (_texto(quem['nomeCompleto']) ?? '') : '',
      comentario: _texto(json['comentario']),
      criadaEm: DateTime.tryParse(json['criadoEm']?.toString() ?? ''),
    );
  }
}

/// A empresa por trás da conta (`empresa` do perfil público).
class EmpresaDoPerfil {
  const EmpresaDoPerfil({this.razaoSocial, this.nomeFantasia});

  final String? razaoSocial;
  final String? nomeFantasia;
}

/// O que **qualquer pessoa logada** pode ver de uma empresa: o que
/// `GET /users/:id/profile` devolve (telas 3.5 e 3.6).
///
/// Não traz e-mail, telefone, CEP, número, CPF, CNPJ nem documentos anexados:
/// o servidor os deixa de fora do perfil público, e o app não os inventa. A
/// nota é a média das últimas avaliações que o servidor manda (até 10).
class PerfilPublico {
  const PerfilPublico({
    required this.id,
    required this.nomeCompleto,
    this.sobre,
    this.cidade,
    this.estado,
    this.papeis = const [],
    this.fundadaEm,
    this.noAppDesde,
    this.certificados = const [],
    this.empresa,
    this.avaliacoes = const [],
  });

  final int id;
  final String nomeCompleto;
  final String? sobre;
  final String? cidade;
  final String? estado;
  final List<UserRole> papeis;
  final DateTime? fundadaEm;
  final DateTime? noAppDesde;
  final List<String> certificados;
  final EmpresaDoPerfil? empresa;
  final List<AvaliacaoRecebida> avaliacoes;

  factory PerfilPublico.fromJson(Map<String, dynamic> json) {
    final empresa = json['empresa'];
    return PerfilPublico(
      id: (_numero(json['id']) ?? 0).toInt(),
      nomeCompleto: _texto(json['nomeCompleto']) ?? '',
      sobre: _texto(json['sobre']),
      cidade: _texto(json['cidade']),
      estado: _texto(json['estado']),
      papeis: _papeis(json['roles']),
      fundadaEm: DateTime.tryParse(json['fundadaEm']?.toString() ?? ''),
      noAppDesde: DateTime.tryParse(json['noAppDesde']?.toString() ?? ''),
      certificados: [
        for (final c in _lista(json['certificados']))
          if (c is String && c.trim().isNotEmpty)
            c.trim()
          else if (c is Map && _texto(c['nome']) != null)
            _texto(c['nome'])!,
      ],
      empresa: empresa is Map
          ? EmpresaDoPerfil(
              razaoSocial: _texto(empresa['razaoSocial']),
              nomeFantasia: _texto(empresa['nomeFantasia']),
            )
          : null,
      avaliacoes: [
        for (final a in _lista(json['avaliacoesRecebidas']))
          if (a is Map) AvaliacaoRecebida.fromJson(a.cast<String, dynamic>()),
      ],
    );
  }

  /// Há uma empresa cadastrada por trás da conta (senão é pessoa física ou o
  /// servidor não a vinculou).
  bool get ehEmpresa => empresa != null;

  /// O nome que a empresa usa: fantasia, senão razão social, senão o da conta.
  String get nome =>
      empresa?.nomeFantasia ?? empresa?.razaoSocial ?? nomeCompleto;

  /// A razão social, quando é diferente do nome mostrado.
  String? get razaoSocial {
    final r = empresa?.razaoSocial;
    return r != null && r != nome ? r : null;
  }

  /// "Campinas, SP", quando o servidor sabe.
  String? get localizacao {
    final partes = [?cidade, ?estado];
    return partes.isEmpty ? null : partes.join(', ');
  }

  /// A média das avaliações, ou `null` sem nenhuma.
  double? get notaMedia {
    final dadas = [
      for (final a in avaliacoes)
        if (a.nota > 0) a.nota,
    ];
    if (dadas.isEmpty) return null;
    return dadas.reduce((a, b) => a + b) / dadas.length;
  }

  /// "4,5", com vírgula.
  String? get notaTexto => notaMedia?.toStringAsFixed(1).replaceAll('.', ',');

  /// O ano em que a conta nasceu ("2025").
  String? get anoNoApp {
    final d = noAppDesde?.toLocal();
    return d == null ? null : '${d.year}';
  }

  /// "03/05/2016": data sem hora, lida em UTC para não andar um dia para trás
  /// no fuso do aparelho.
  String? get fundadaEmTexto {
    final d = fundadaEm?.toUtc();
    if (d == null) return null;
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(d.day)}/${dois(d.month)}/${d.year}';
  }

  /// Nada a mostrar além do nome: a pessoa ainda não completou o perfil.
  bool get vazio =>
      sobre == null &&
      certificados.isEmpty &&
      fundadaEm == null &&
      avaliacoes.isEmpty;

  static List<UserRole> _papeis(Object? valor) {
    final lista = <UserRole>[];
    for (final r in _lista(valor)) {
      for (final papel in UserRole.values) {
        // Quem é administrador não é anunciado aos outros; "cooperativa" é o
        // papel antigo, que a tela de Mais também esconde.
        if (papel.name == r &&
            papel != UserRole.admin &&
            papel != UserRole.cooperativa) {
          lista.add(papel);
        }
      }
    }
    return lista;
  }

  static List<Object?> _lista(Object? v) => v is List ? v : const [];
}

String? _texto(Object? v) {
  final t = v?.toString().trim() ?? '';
  return t.isEmpty ? null : t;
}

num? _numero(Object? v) {
  if (v is num) return v;
  return num.tryParse(v?.toString() ?? '');
}
