import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/cep/cep_service.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/fila/armazenamento_da_fila.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/navegacao_do_shell.dart';
import 'package:rota_verde/features/vender/presentation/vender_screen.dart';

import 'app_harness.dart';
import 'dispositivos.dart';
import 'fila_de_mentira.dart';
import 'ofertas.dart';
import 'servidor_de_mentira.dart';

/// O vendedor dos testes de Vender (id 2: é o `geradorId` padrão de
/// `ofertaJson`).
const usuarioVendedor = User(
  id: 2,
  nomeCompleto: 'Plasmar Embalagens',
  email: 'plasmar@example.test',
  roles: [UserRole.gerador],
);

/// Um anúncio do vendedor no formato do servidor (valores em **reais**).
Map<String, dynamic> anuncio(
  int id, {
  required String status,
  required String titulo,
  int? comprador,
  String? agendadaPara,
  String? logistica,
  String? expiraEm,
  String? quantidade = 'Aprox. 1.200 kg',
  int? preco = 2220,
  String modelo = 'fixo',
  String? motivoCancelamento,
  String atualizadoEm = '2026-10-25T12:00:00.000Z',
}) => ofertaJson(
  id: id,
  titulo: titulo,
  status: status,
  preco: preco,
  frete: 180,
  quantidade: quantidade,
  modelo: modelo,
  compradorId: comprador,
  agendadaPara: agendadaPara,
  tipoLogistica: logistica,
  expiraEm: expiraEm,
  motivoCancelamento: motivoCancelamento,
  atualizadoEm: atualizadoEm,
);

/// Uma proposta recebida como `GET /compras/propostas-recebidas` a devolve.
Map<String, dynamic> propostaRecebida(
  int id, {
  int coletaId = 1,
  String status = 'pendente',
  String valor = '820.00',
  String proponente = 'Coop. Recicla Norte',
  String? justificativa = 'Retiramos no mesmo dia e pagamos à vista.',
  String? expiraEm,
  int rodada = 1,
  Map<String, dynamic>? contraproposta,
}) => {
  'id': id,
  'coletaId': coletaId,
  'valorProposto': valor,
  'status': status,
  'rodada': rodada,
  'justificativa': justificativa,
  'expiraEm': expiraEm ?? '2099-01-01T00:00:00.000Z',
  'criadoEm': '2026-10-25T09:00:00.000Z',
  'contraproposta': contraproposta,
  'coleta': {
    'id': coletaId,
    'status': 'negociando',
    'quantidadeEstimada': 'Aprox. 800 kg',
    'materiais': [
      {'categoria': 'plastico', 'descricao': 'Filme stretch PEBD'},
    ],
  },
  'proponente': {
    'id': 9,
    'nomeCompleto': proponente,
    'cidade': 'Sumaré',
    'estado': 'SP',
  },
};

/// Uma rodada da negociação como as listas a aninham (`contraproposta`) e a
/// rota de rodadas a devolve (valores em **reais**).
Map<String, dynamic> rodadaJson(
  int id, {
  int rodada = 2,
  String valor = '900.00',
  String status = 'pendente',
  String? papel,
  String? nome,
  String? justificativa,
  String expiraEm = '2099-01-01T00:00:00.000Z',
}) => {
  'id': id,
  'rodada': rodada,
  'valorProposto': valor,
  'justificativa': justificativa,
  'status': status,
  'expiraEm': expiraEm,
  'criadoEm': '2026-10-25T10:00:00.000Z',
  'respondidaEm': null,
  if (papel != null) 'papel': papel,
  if (nome != null)
    'proponente': {'id': papel == 'vendedor' ? 2 : 9, 'nomeCompleto': nome},
};

/// `GET /compras/negociacao/:id/rodadas`, com [rodadas] na ordem que vier.
Map<String, dynamic> historicoJson(
  List<Map<String, dynamic>> rodadas, {
  int negociacaoId = 10,
  int coletaId = 1,
  Map<String, dynamic>? pendente,
  bool podeResponder = false,
  bool podeContrapropor = false,
}) => {
  'negociacaoId': negociacaoId,
  'coletaId': coletaId,
  'compradorId': 9,
  'vendedorId': 2,
  'maxRodadas': 5,
  'rodadaAtual': rodadas.length,
  'rodadas': rodadas,
  'pendente': pendente,
  'podeResponder': podeResponder,
  'podeContrapropor': podeContrapropor,
};

/// Uma cobrança em custódia (id `70 + coletaId`).
Map<String, dynamic> custodiaDa(int coletaId) => {
  'id': 70 + coletaId,
  'coletaId': coletaId,
  'situacao': 'em_custodia',
  'meio': 'pix',
  'simulado': true,
  'valorMaterial': '2220.00',
  'comissaoComprador': '22.20',
  'valorTotal': '2422.20',
};

/// Um serviço de CEP que responde 13015-904 (Campinas) para qualquer CEP, ou
/// "não encontrado" quando [encontra] é falso. Nenhum teste vai à rede.
CepService cepDeMentira({bool encontra = true}) => CepService(
  client: MockClient((_) async {
    if (!encontra) return http.Response('{}', 404);
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'cep': '13015904',
          'address': 'Rua Barão de Jaguara',
          'district': 'Cambuí',
          'city': 'Campinas',
          'state': 'SP',
          'lat': '-22.9056',
          'lng': '-47.0608',
        }),
      ),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }),
);

/// Abre a aba Vender com [coletas] e [propostas] no servidor de mentira (o
/// vendedor é [usuarioVendedor]). `null` deixa a rota que o teste já registrou.
Future<void> abrirVender(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  List<Map<String, dynamic>>? coletas,
  List<Map<String, dynamic>>? propostas,
  void Function(AbaId aba)? irPara,
  void Function(AbaId aba, int quantidade)? definirSelo,
  CepService? cep,
  ArmazenamentoDaFila? armazenamento,
  SeletorDeFoto? seletor,
}) async {
  if (coletas != null) servidor.json('GET coletas', {'data': coletas});
  if (propostas != null) {
    servidor.json('GET compras/propostas-recebidas', {'data': propostas});
  }
  usarTelaDeCelular(tester);
  final h = await AppHarness.criar(entrar: false);
  addTearDown(h.dispose);
  final cliente = servidor.cliente();
  addTearDown(cliente.close);
  await tester.pumpWidget(
    h.appCom(
      NavegacaoDoShell(
        irPara: irPara ?? (_) {},
        definirSelo: definirSelo ?? (_, _) {},
        child: const Scaffold(
          body: VenderScreen(usuario: usuarioVendedor, atualizarACada: null),
        ),
      ),
      servicos: AppServices(
        client: cliente,
        auth: h.auth,
        theme: h.theme,
        cep: cep ?? cepDeMentira(),
        // A fila nunca grava no disco de verdade nos testes.
        armazenamentoDaFila: armazenamento ?? ArmazenamentoEmMemoria(),
        // A foto do resíduo (RF09) sai de uma câmera de mentira, que devolve
        // um PNG de 1 × 1: o seletor do aparelho chamaria o plugin de verdade.
        seletorDeFoto: seletor ?? fotoDeMentira(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
