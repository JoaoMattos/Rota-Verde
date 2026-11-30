import 'dart:convert';

import '../api_exceptions.dart';

enum UserRole {
  gerador,
  comprador,
  transportadora,
  cooperativa,

  /// Administrador da plataforma. A API só o concede pelo script
  /// `admin:criar` ou pelo painel de administração; o cadastro nunca o dá.
  admin;

  String get label => switch (this) {
    gerador => 'Gerador',
    comprador => 'Comprador',
    transportadora => 'Transportadora',
    cooperativa => 'Cooperativa',
    admin => 'Administrador',
  };

  static UserRole fromString(String role) {
    for (final value in values) {
      if (value.name == role) return value;
    }
    throw UnknownRoleException(role);
  }
}

class User {
  const User({
    required this.id,
    required this.nomeCompleto,
    required this.email,
    required this.roles,
    this.empresaId,
    this.cpf,
    this.cnpj,
    this.endereco,
    this.cep,
    this.numero,
    this.cidade,
    this.estado,
    this.latitude,
    this.longitude,
    this.sobre,
    this.avatarUrl,
    this.fundadaEm,
    this.noAppDesde,
    this.certificados,
    this.documentos,
  });

  final int id;
  final int? empresaId;
  final String nomeCompleto;
  final String email;
  final List<UserRole> roles;
  final String? cpf;
  final String? cnpj;
  final String? endereco;
  final String? cep;
  final String? numero;
  final String? cidade;
  final String? estado;
  final double? latitude;
  final double? longitude;
  final String? sobre;
  final String? avatarUrl;
  final DateTime? fundadaEm;
  final DateTime? noAppDesde;
  final Object? certificados;
  final Object? documentos;

  factory User.fromJson(Map<String, dynamic> json) {
    Object? rawRoles = json['roles'];
    if (rawRoles is String) {
      try {
        rawRoles = jsonDecode(rawRoles);
      } on FormatException {
        throw UnknownRoleException(rawRoles.toString());
      }
    }
    if (rawRoles is! List || rawRoles.isEmpty) {
      throw UnknownRoleException(rawRoles.toString());
    }
    return User(
      id: json['id'] as int,
      empresaId: json['empresaId'] as int?,
      nomeCompleto: json['nomeCompleto'] as String,
      email: json['email'] as String,
      roles: List.unmodifiable(
        rawRoles.map((role) => UserRole.fromString(role.toString())),
      ),
      cpf: json['cpf'] as String?,
      cnpj: json['cnpj'] as String?,
      endereco: json['endereco'] as String?,
      cep: json['cep'] as String?,
      numero: json['numero'] as String?,
      cidade: json['cidade'] as String?,
      estado: json['estado'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      sobre: json['sobre'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      fundadaEm: json['fundadaEm'] == null
          ? null
          : DateTime.parse(json['fundadaEm'] as String),
      noAppDesde: json['noAppDesde'] == null
          ? null
          : DateTime.parse(json['noAppDesde'] as String),
      certificados: _jsonField(json['certificados']),
      documentos: _jsonField(json['documentos']),
    );
  }

  static Object? _jsonField(Object? value) =>
      value is String ? jsonDecode(value) : value;

  Map<String, dynamic> toJson() => {
    'id': id,
    'empresaId': empresaId,
    'nomeCompleto': nomeCompleto,
    'email': email,
    'roles': roles.map((role) => role.name).toList(),
    'cpf': cpf,
    'cnpj': cnpj,
    'endereco': endereco,
    'cep': cep,
    'numero': numero,
    'cidade': cidade,
    'estado': estado,
    'latitude': latitude,
    'longitude': longitude,
    'sobre': sobre,
    'avatarUrl': avatarUrl,
    'fundadaEm': fundadaEm?.toIso8601String(),
    'noAppDesde': noAppDesde?.toIso8601String(),
    'certificados': certificados,
    'documentos': documentos,
  };
}
