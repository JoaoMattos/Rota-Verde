import 'dados.dart';

/// `GET /admin/acesso`: o servidor confirma que o token ainda vale como
/// administrador.
class AcessoAdmin {
  const AcessoAdmin({required this.admin, this.id, this.nome});

  final bool admin;
  final int? id;
  final String? nome;

  factory AcessoAdmin.fromJson(Object? resposta) {
    final j = mapaDe(resposta);
    final usuario = mapaDe(j['usuario']);
    return AcessoAdmin(
      admin: j['admin'] == true,
      id: inteiroDe(usuario['id']),
      nome: textoDe(usuario['nome']),
    );
  }
}
