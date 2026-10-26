import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/features/relatorios/presentation/relatorios_screen.dart';

import 'app_harness.dart';
import 'dispositivos.dart';
import 'ofertas.dart';
import 'servidor_de_mentira.dart';

/// A pessoa dos testes do relatório (id 5).
const usuarioDoRelatorio = User(
  id: 5,
  nomeCompleto: 'Ana Souza',
  email: 'ana@example.test',
  roles: [UserRole.gerador, UserRole.comprador],
);

/// O "agora" do relatório: 26/10/2026, ao meio-dia.
final agoraDoRelatorio = DateTime(2026, 10, 26, 12);

/// Uma coleta no formato que `GET /coletas` devolve. Os horários caem ao
/// meio-dia no fuso do Brasil, para o dia não mudar com o fuso da máquina.
Map<String, dynamic> coletaDoRelatorio(
  int id, {
  String status = 'finalizada',
  String titulo = 'Aparas de PEAD',
  String? quantidade = 'Aprox. 1.200 kg',
  int geradorId = 5,
  String geradorNome = 'Ana Souza',
  int? compradorId,
  int? transportadoraId,
  String? finalizadaEm,
  String? canceladaEm,
  String? agendadaPara,
  String criadoEm = '2026-10-01T15:00:00.000Z',
  double? pesoEstimadoKg,
  double? pesoRealKg,
  String? tipoLogistica,
  String? motivoCancelamento,
}) {
  final base = ofertaJson(
    id: id,
    titulo: titulo,
    status: status,
    preco: null,
    frete: null,
    quantidade: quantidade,
    geradorId: geradorId,
    geradorNome: geradorNome,
    compradorId: compradorId,
    agendadaPara: agendadaPara,
    tipoLogistica: tipoLogistica,
    motivoCancelamento: motivoCancelamento,
    pesoKg: pesoEstimadoKg,
  );
  return {
    ...base,
    'materiais': [
      {
        ...(base['materiais'] as List).first as Map<String, dynamic>,
        'quantidadeRealKg': pesoRealKg,
      },
    ],
    'transportadoraId': transportadoraId,
    'finalizadaEm': finalizadaEm,
    'canceladaEm': canceladaEm,
    'criadoEm': criadoEm,
    'atualizadoEm': finalizadaEm ?? canceladaEm ?? criadoEm,
  };
}

/// As coletas do relatório de outubro de 2026 da pessoa 5: cinco recolhidas
/// (uma sem peso), duas pendentes, uma cancelada, uma de setembro e uma de
/// outra pessoa.
List<Map<String, dynamic>> coletasDeOutubro() => [
  coletaDoRelatorio(
    1,
    titulo: 'Papelão OCC',
    quantidade: 'Aprox. 1.800 kg',
    finalizadaEm: '2026-10-03T15:00:00.000Z',
    compradorId: 9,
  ),
  coletaDoRelatorio(
    2,
    titulo: 'Aparas de PEAD',
    quantidade: 'Aprox. 1.000 kg',
    pesoRealKg: 1200,
    finalizadaEm: '2026-10-12T15:00:00.000Z',
    compradorId: 9,
  ),
  coletaDoRelatorio(
    3,
    titulo: 'Papelão OCC',
    quantidade: 'Aprox. 2.400 kg',
    geradorId: 2,
    geradorNome: 'Vale Verde Papéis',
    compradorId: 5,
    finalizadaEm: '2026-10-19T15:00:00.000Z',
    tipoLogistica: 'retirada',
  ),
  coletaDoRelatorio(
    4,
    titulo: 'Filme PEBD',
    quantidade: 'Aprox. 800 kg',
    finalizadaEm: '2026-10-24T15:00:00.000Z',
    compradorId: 9,
  ),
  coletaDoRelatorio(
    5,
    status: 'agendada',
    titulo: 'Aparas de PEAD',
    geradorId: 2,
    geradorNome: 'Plasmar Embalagens',
    compradorId: 5,
    agendadaPara: '2026-10-29T09:00:00.000Z',
    tipoLogistica: 'terceirizada',
  ),
  coletaDoRelatorio(
    6,
    status: 'disponivel',
    titulo: 'PET cristal',
    quantidade: 'Aprox. 3.000 kg',
    criadoEm: '2026-10-20T15:00:00.000Z',
  ),
  coletaDoRelatorio(
    7,
    status: 'cancelada',
    titulo: 'Vidro plano',
    quantidade: 'Aprox. 500 kg',
    geradorId: 2,
    geradorNome: 'EcoPack Indústria',
    compradorId: 5,
    canceladaEm: '2026-10-16T15:00:00.000Z',
    motivoCancelamento: 'O vendedor desistiu da venda.',
  ),
  coletaDoRelatorio(
    8,
    titulo: 'Sucata mista',
    quantidade: 'algumas sacolas',
    finalizadaEm: '2026-10-15T15:00:00.000Z',
    compradorId: 9,
  ),
  coletaDoRelatorio(
    10,
    titulo: 'Papel branco',
    quantidade: 'Aprox. 900 kg',
    finalizadaEm: '2026-09-10T15:00:00.000Z',
    compradorId: 9,
  ),
  // De outra pessoa: o app não a mostra.
  coletaDoRelatorio(
    11,
    status: 'disponivel',
    titulo: 'Óleo usado',
    geradorId: 2,
    geradorNome: 'Plasmar Embalagens',
  ),
];

/// O fechamento de uma venda concluída, em **reais**, como o servidor o manda.
Map<String, dynamic> transacaoDeVenda() => {
  'valorCompra': 1152,
  'comissaoComprador': 11.52,
  'comissaoVendedor': 23.04,
  'valorFrete': null,
  'freteAbsorvidoVendedor': null,
  'freteCobrado': 0,
  'comissaoTransporte': null,
  'totalPlataforma': 34.56,
  'liquidoVendedor': 1128.96,
  'liquidoTransportadora': 0,
  'totalComprador': 1163.52,
  'tipoLogistica': 'retirada',
};

/// Abre o relatório da pessoa 5 com [coletas] no servidor de mentira.
Future<CompartilhadorDeMentira> abrirRelatorios(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  List<Map<String, dynamic>>? coletas,
  Map<String, dynamic>? meta,
  Widget? tela,
}) async {
  if (coletas != null) {
    servidor.json('GET coletas', {'data': coletas, 'meta': ?meta});
  }
  usarTelaDeCelular(tester);
  final h = await AppHarness.criar(entrar: false);
  addTearDown(h.dispose);
  final cliente = servidor.cliente();
  addTearDown(cliente.close);
  final compartilhador = CompartilhadorDeMentira();
  await tester.pumpWidget(
    h.appCom(
      tela ??
          RelatoriosScreen(
            usuario: usuarioDoRelatorio,
            agora: () => agoraDoRelatorio,
          ),
      servicos: AppServices(
        client: cliente,
        auth: h.auth,
        theme: h.theme,
        compartilhador: compartilhador,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return compartilhador;
}
