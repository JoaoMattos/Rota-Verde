import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/cep/cep_service.dart';
import 'package:rota_verde/core/device/abridor_de_links.dart';
import 'package:rota_verde/core/device/compartilhador.dart';
import 'package:rota_verde/core/theme/theme_controller.dart';

import 'app_harness.dart';
import 'notificacoes_de_mentira.dart';
import 'servidor_de_mentira.dart';
import 'vendas_de_mentira.dart';

/// A conta da pessoa como `GET /users/me` a devolve (uma empresa em Campinas).
Map<String, dynamic> contaJson({
  int id = 5,
  String nome = 'Fernanda Alves',
  String email = 'fernanda@reciclanorte.com.br',
  String? cnpj = '12.345.678/0001-99',
  String? cpf,
  String? endereco = 'Rua Barão de Jaguara, Centro, Campinas',
  String? numero = '1250',
  String? cep = '13015-904',
  String? cidade = 'Campinas',
  String? estado = 'SP',
  String? sobre,
  List<String> roles = const ['comprador', 'gerador'],
  String? fundadaEm = '2016-05-03T00:00:00.000Z',
  Object? certificados = const <String>[],
  Object? documentos,
}) => {
  'id': id,
  'nomeCompleto': nome,
  'email': email,
  'roles': roles,
  'cnpj': cnpj,
  'cpf': cpf,
  'endereco': endereco,
  'numero': numero,
  'cep': cep,
  'cidade': cidade,
  'estado': estado,
  'latitude': -22.9056,
  'longitude': -47.0608,
  'sobre': sobre,
  'avatarUrl': null,
  'fundadaEm': fundadaEm,
  'noAppDesde': '2025-03-10T12:00:00.000Z',
  'certificados': certificados,
  'documentos': documentos,
  'empresaId': null,
  'senhaHash': null,
};

User usuarioDaConta([Map<String, dynamic>? json]) =>
    User.fromJson(json ?? contaJson());

/// Um servidor de mentira em que a conta [conta] entra e se lê.
ServidorDeMentira servidorDoPerfil({Map<String, dynamic>? conta}) {
  final c = conta ?? contaJson();
  return ServidorDeMentira()
    ..json('POST auth/login', {'access_token': 'token', 'user': c})
    ..json('GET users/me', c)
    ..json('GET preferencias', preferenciasJson())
    ..json('GET coletas', {'data': []})
    ..json('GET compras/propostas-recebidas', {'data': []})
    ..json('GET notificacoes', listaDeAvisosJson([]));
}

/// Entra com a conta do servidor de mentira e devolve o app montado. A tela
/// que o teste quer ver é [tela], uma rota solta com o escopo do app.
Future<AppHarness> abrirTelaDoPerfil(
  WidgetTester tester,
  ServidorDeMentira servidor,
  Widget Function(User usuario, ThemeController tema) tela, {
  CepService? cep,
  AbridorDeLinks? abridor,
  Compartilhador? compartilhador,
}) async {
  usarTelaDeCelular(tester);
  final h = await AppHarness.criar(entrar: false, handler: servidor.atender);
  addTearDown(h.dispose);
  await h.auth.login(
    email: 'fernanda@reciclanorte.com.br',
    password: 'Senha123!',
  );
  expect(h.auth.state.user, isNotNull);
  await tester.pumpWidget(
    h.appCom(
      tela(h.auth.state.user!, h.theme),
      servicos: AppServices(
        client: h.client,
        auth: h.auth,
        theme: h.theme,
        cep: cep ?? cepDeMentira(),
        abridorDeLinks: abridor,
        compartilhador: compartilhador,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return h;
}

/// Entra com a conta e abre o aplicativo inteiro, na aba inicial.
Future<AppHarness> abrirAppDoPerfil(
  WidgetTester tester,
  ServidorDeMentira servidor,
) async {
  usarTelaDeCelular(tester);
  final h = await AppHarness.criar(entrar: false, handler: servidor.atender);
  addTearDown(h.dispose);
  await h.auth.login(
    email: 'fernanda@reciclanorte.com.br',
    password: 'Senha123!',
  );
  await tester.pumpWidget(h.app());
  await tester.pumpAndSettle();
  return h;
}
