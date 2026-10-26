import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/device/localizacao.dart';
import 'package:rota_verde/core/fila/armazenamento_da_fila.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/navegacao_do_shell.dart';
import 'package:rota_verde/features/transporte/presentation/fretes_screen.dart';
import 'package:rota_verde/features/transporte/presentation/rota_screen.dart';

import 'app_harness.dart';
import 'dispositivos.dart';
import 'fila_de_mentira.dart';
import 'servidor_de_mentira.dart';
import 'vendas_de_mentira.dart' show cepDeMentira;

/// A transportadora dos testes do módulo (id 30).
const usuarioTransportadora = User(
  id: 30,
  nomeCompleto: 'TransLog Express',
  email: 'translog@example.test',
  roles: [UserRole.transportadora],
);

/// Uma proposta de transporte no formato do servidor (valores em **reais**).
///
/// [minha] devolve o recorte de `GET /transporte/minhas-propostas` (a coleta
/// sem vendedor, posição nem quantidade, mas com o estado); sem ele, o de `GET
/// /transporte/disponiveis`.
Map<String, dynamic> propostaDeFrete(
  int id, {
  int coletaId = 1,
  String modelo = 'fixo',
  String status = 'pendente',
  String? valorFrete = '180.00',
  String? proposto,
  int? transportadoraId,
  String? prazo,
  String? observacoes,
  String titulo = 'Aparas de PEAD',
  String categoria = 'plastico',
  String? quantidade = 'Aprox. 1.200 kg',
  String origem = 'Rua Barão de Jaguara, 215, Cambuí',
  String? destino,
  double? latDestino,
  double? lngDestino,
  String? agendadaPara = '2026-10-29T09:00:00.000Z',
  String coletaStatus = 'agendada',
  bool minha = false,
  String? respondidaEm,
  String criadoEm = '2026-10-25T10:00:00.000Z',
}) => {
  'id': id,
  'coletaId': coletaId,
  'solicitanteId': 9,
  'transportadoraId': transportadoraId,
  'modeloPrecoTransporte': modelo,
  'modeloPreco': modelo,
  'valorFrete': valorFrete,
  'valorFreteDefinido': valorFrete == null ? null : double.parse(valorFrete),
  'valorFretePropostos': proposto,
  'prazoEstimado': prazo,
  'observacoes': observacoes,
  'status': status,
  'respondidaEm': respondidaEm,
  'criadoEm': criadoEm,
  'coleta': {
    'id': coletaId,
    'enderecoOrigem': origem,
    'enderecoDestino': destino,
    'agendadaPara': agendadaPara,
    'status': coletaStatus,
    'materiais': <Map<String, dynamic>>[
      {
        'categoria': categoria,
        'descricao': titulo,
        if (!minha) 'quantidadeEstimadaKg': null,
      },
    ],
    if (!minha) ...{
      'latOrigem': -22.9056,
      'lngOrigem': -47.0608,
      'latDestino': latDestino,
      'lngDestino': lngDestino,
      'quantidadeEstimada': quantidade,
      'gerador': {
        'id': 2,
        'nomeCompleto': 'Plasmar Embalagens',
        'cidade': 'Campinas',
        'estado': 'SP',
      },
    },
  },
};

/// `GET /coletas/:id` como a transportadora o lê: o vendedor com contato, o
/// comprador e o estado.
Map<String, dynamic> coletaDaViagem(
  int id, {
  String status = 'agendada',
  String? telefone = '(19) 99999-0000',
  String? email = 'vendas@plasmar.example',
  String? observacoes = 'Portão 2, falar com o Sr. Paulo.',
  String? motivoCancelamento,
  String? finalizadaEm,
}) => {
  'id': id,
  'status': status,
  'observacoes': observacoes,
  'quantidadeEstimada': 'Aprox. 1.200 kg',
  'materiais': <Map<String, dynamic>>[
    {'categoria': 'plastico', 'descricao': 'Aparas de PEAD'},
  ],
  'enderecoDestino': null,
  'motivoCancelamento': motivoCancelamento,
  'finalizadaEm': finalizadaEm,
  'gerador': {
    'id': 2,
    'nomeCompleto': 'Plasmar Embalagens',
    'telefone': telefone,
    'email': email,
    'cidade': 'Campinas',
    'estado': 'SP',
  },
  'comprador': {
    'id': 9,
    'nomeCompleto': 'Coop. Recicla Norte',
    'cidade': 'Sumaré',
    'estado': 'SP',
  },
};

/// O fechamento de uma compra concluída, com o repasse da transportadora
/// (valores em **reais**, como o servidor os manda).
Map<String, dynamic> fechamentoDa(int coletaId) => {
  'coletaId': coletaId,
  'valorCompra': '2220.00',
  'comissaoComprador': '22.20',
  'freteCobrado': '180.00',
  'totalComprador': '2422.20',
  'liquidoVendedor': '2197.80',
  'liquidoTransportadora': '178.20',
  'tipoLogistica': 'terceirizada',
};

/// Abre a aba Fretes com [disponiveis] e [propostas] no servidor de mentira (a
/// transportadora é [usuarioTransportadora]). `null` deixa a rota que o teste
/// já registrou.
Future<void> abrirFretes(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  List<Map<String, dynamic>>? disponiveis,
  List<Map<String, dynamic>>? propostas,
  void Function(AbaId aba)? irPara,
  void Function(AbaId aba, int quantidade)? definirSelo,
}) async {
  if (disponiveis != null) {
    servidor.json('GET transporte/disponiveis', {'data': disponiveis});
  }
  if (propostas != null) {
    servidor.json('GET transporte/minhas-propostas', {'data': propostas});
  }
  await _montar(
    tester,
    servidor,
    irPara: irPara,
    definirSelo: definirSelo,
    tela: const FretesScreen(
      usuario: usuarioTransportadora,
      atualizarACada: null,
    ),
  );
}

/// Abre a aba Rota com [propostas] (`minhas-propostas`) no servidor de mentira.
Future<void> abrirRota(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  List<Map<String, dynamic>>? propostas,
  void Function(AbaId aba)? irPara,
  void Function(AbaId aba, int quantidade)? definirSelo,
  Localizacao? localizacao,
  ArmazenamentoDaFila? armazenamento,
}) async {
  if (propostas != null) {
    servidor.json('GET transporte/minhas-propostas', {'data': propostas});
  }
  await _montar(
    tester,
    servidor,
    irPara: irPara,
    definirSelo: definirSelo,
    localizacao: localizacao,
    armazenamento: armazenamento,
    tela: RotaScreen(
      usuario: usuarioTransportadora,
      atualizarACada: null,
      // Domingo, 25/10/2026, 10h: a quinta 29/10 está a quatro dias.
      agora: () => DateTime(2026, 10, 25, 10),
    ),
  );
}

Future<void> _montar(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  required Widget tela,
  void Function(AbaId aba)? irPara,
  void Function(AbaId aba, int quantidade)? definirSelo,
  Localizacao? localizacao,
  ArmazenamentoDaFila? armazenamento,
}) async {
  usarTelaDeCelular(tester);
  final h = await AppHarness.criar(entrar: false);
  addTearDown(h.dispose);
  final cliente = servidor.cliente();
  addTearDown(cliente.close);
  final servicos = AppServices(
    client: cliente,
    auth: h.auth,
    theme: h.theme,
    cep: cepDeMentira(),
    // Nenhum teste de tela toca o GPS nem o disco de verdade.
    localizacao: localizacao ?? LocalizacaoDeMentira(),
    armazenamentoDaFila: armazenamento ?? ArmazenamentoEmMemoria(),
  );
  addTearDown(servicos.gerenteDePosicao.dispose);
  await tester.pumpWidget(
    h.appCom(
      NavegacaoDoShell(
        irPara: irPara ?? (_) {},
        definirSelo: definirSelo ?? (_, _) {},
        child: Scaffold(body: tela),
      ),
      servicos: servicos,
    ),
  );
  await tester.pumpAndSettle();
}
