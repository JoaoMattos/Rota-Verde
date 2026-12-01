import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/device/abridor_de_links.dart';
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

/// Uma parada como `GET /rota/minha` a devolve.
Map<String, dynamic> paradaDoDia(
  int ordem, {
  int coletaId = 11,
  String tipo = 'retirada',
  String papel = 'transportadora',
  String status = 'agendada',
  String endereco = 'Rua Barão de Jaguara, 215, Cambuí',
  String inicio = '09:00',
  String? fim = '11:00',
  List<String> materiais = const ['Aparas de PEAD'],
  String? quantidade = 'Aprox. 1.200 kg',
  Map<String, dynamic>? contato = const {
    'papel': 'vendedor',
    'nome': 'Paulo Lima',
    'empresa': 'Plasmar Embalagens',
    'telefone': '(19) 99999-0000',
    'email': 'vendas@plasmar.example',
  },
  double? distancia,
}) => {
  'ordem': ordem,
  'chave': 'coleta-$coletaId-$tipo',
  'coletaId': coletaId,
  'tipo': tipo,
  'papel': papel,
  'tipoLogistica': 'terceirizada',
  'status': status,
  'endereco': endereco,
  'latitude': -22.9056,
  'longitude': -47.0608,
  'janela': {'horaInicio': inicio, 'horaFim': fim},
  'materiais': materiais,
  'quantidadeEstimada': quantidade,
  'contato': contato,
  'distanciaDaAnteriorKm': distancia,
};

/// A resposta de `GET /rota/minha` para [dia] (AAAA-MM-DD).
Map<String, dynamic> rotaDoDia(
  List<Map<String, dynamic>> paradas, {
  String dia = '2026-10-25',
}) => {
  'dia': dia,
  'fusoHorario': 'America/Sao_Paulo',
  'total': paradas.length,
  'paradas': paradas,
};

/// Abre a aba Rota com [propostas] (`minhas-propostas`) no servidor de mentira.
///
/// A aba abre na rota do dia (RF32); [rota] é a resposta de `GET /rota/minha`
/// (sem ela, um dia sem paradas, a menos que o teste já tenha registrado a
/// rota e passe [registrarRota] falso). Com [todasAsViagens], o teste segue na
/// parte "Todas as viagens", a lista de fretes de qualquer dia.
Future<void> abrirRota(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  List<Map<String, dynamic>>? propostas,
  Map<String, dynamic>? rota,
  bool registrarRota = true,
  bool todasAsViagens = true,
  void Function(AbaId aba)? irPara,
  void Function(AbaId aba, int quantidade)? definirSelo,
  Localizacao? localizacao,
  ArmazenamentoDaFila? armazenamento,
  AbridorDeLinks? abridor,
}) async {
  if (propostas != null) {
    servidor.json('GET transporte/minhas-propostas', {'data': propostas});
  }
  if (registrarRota) servidor.json('GET rota/minha', rota ?? rotaDoDia([]));
  await _montar(
    tester,
    servidor,
    irPara: irPara,
    definirSelo: definirSelo,
    localizacao: localizacao,
    armazenamento: armazenamento,
    abridor: abridor,
    tela: RotaScreen(
      usuario: usuarioTransportadora,
      atualizarACada: null,
      // Domingo, 25/10/2026, 10h: a quinta 29/10 está a quatro dias.
      agora: () => DateTime(2026, 10, 25, 10),
    ),
  );
  if (todasAsViagens) {
    await tester.tap(find.text('Todas as viagens'));
    await tester.pumpAndSettle();
  }
}

Future<void> _montar(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  required Widget tela,
  void Function(AbaId aba)? irPara,
  void Function(AbaId aba, int quantidade)? definirSelo,
  Localizacao? localizacao,
  ArmazenamentoDaFila? armazenamento,
  AbridorDeLinks? abridor,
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
    abridorDeLinks: abridor ?? AbridorDeMentira(),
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
