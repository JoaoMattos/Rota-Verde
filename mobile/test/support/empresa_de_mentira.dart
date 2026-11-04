import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/mapa/presentation/mapa_screen.dart';

import 'app_harness.dart';
import 'ofertas.dart';
import 'servidor_de_mentira.dart';

/// O JSON de `GET /users/:id/profile` (o perfil público: sem e-mail, CEP,
/// número nem documentos).
Map<String, dynamic> perfilPublicoJson({
  int id = 2,
  String nomeCompleto = 'Maria Plasmar',
  String? sobre = 'Fabricamos embalagens plásticas em Campinas desde 2016.',
  String? nomeFantasia = 'Plasmar Embalagens',
  String? razaoSocial = 'Plasmar Embalagens Industriais Ltda',
  bool comEmpresa = true,
  String cidade = 'Campinas',
  String estado = 'SP',
  List<String> roles = const ['gerador'],
  String? fundadaEm = '2016-05-03T00:00:00.000Z',
  String? noAppDesde = '2025-03-10T12:00:00.000Z',
  List<Object> certificados = const ['ISO 14001'],
  List<Map<String, dynamic>>? avaliacoes,
}) => {
  'id': id,
  'nomeCompleto': nomeCompleto,
  'avatarUrl': null,
  'sobre': sobre,
  'cidade': cidade,
  'estado': estado,
  'roles': roles,
  'fundadaEm': fundadaEm,
  'noAppDesde': noAppDesde,
  'certificados': certificados,
  'empresa': comEmpresa
      ? {
          'id': 10,
          'razaoSocial': razaoSocial,
          'nomeFantasia': nomeFantasia,
          'tipo': 'matriz',
          'cidade': cidade,
          'estado': estado,
        }
      : null,
  'avaliacoesRecebidas':
      avaliacoes ??
      [
        avaliacaoJson(
          nota: 5,
          comentario: 'Entrega no prazo e material como anunciado.',
          avaliador: 'Coop. Recicla Norte',
          criadoEm: '2026-09-12T15:00:00.000Z',
        ),
        avaliacaoJson(
          nota: 4,
          comentario: null,
          avaliador: 'EcoPack Indústria',
          criadoEm: '2026-08-02T15:00:00.000Z',
        ),
      ],
};

Map<String, dynamic> avaliacaoJson({
  required int nota,
  required String avaliador,
  String? comentario,
  String? criadoEm,
}) => {
  'nota': nota,
  'comentario': comentario,
  'criadoEm': criadoEm,
  'avaliador': {'id': 7, 'nomeCompleto': avaliador, 'avatarUrl': null},
};

/// Abre o mapa com [ofertas], falando com [servidor] (onde está o perfil).
Future<RepositorioDeMentira> abrirMapaComEmpresa(
  WidgetTester tester,
  ServidorDeMentira servidor,
  List<Oferta> ofertas, {
  User? quem,
}) async {
  usarTelaDeCelular(tester);
  final h = await AppHarness.criar(entrar: false, handler: servidor.atender);
  addTearDown(h.dispose);
  final repo = RepositorioDeMentira(ofertas);
  await tester.pumpWidget(
    h.appCom(
      MapaScreen(
        usuario:
            quem ??
            const User(
              id: 1,
              nomeCompleto: 'Ana Souza',
              email: 'ana@example.test',
              roles: [UserRole.comprador],
              latitude: -22.9056,
              longitude: -47.0608,
            ),
        repositorio: repo,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}
