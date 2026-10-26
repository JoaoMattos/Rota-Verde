import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/device/abridor_de_links.dart';
import 'package:rota_verde/core/device/ajustes_do_aparelho.dart';
import 'package:rota_verde/core/device/compartilhador.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/fila/armazenamento_da_fila.dart';
import 'package:rota_verde/features/mensagens/data/conversa.dart';
import 'package:rota_verde/features/mensagens/presentation/conversa_screen.dart';
import 'package:rota_verde/features/mensagens/presentation/mensagens_screen.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/navegacao_do_shell.dart';

import 'app_harness.dart';
import 'dispositivos.dart';
import 'fila_de_mentira.dart';
import 'servidor_de_mentira.dart';
import 'vendas_de_mentira.dart' show cepDeMentira;

/// Quem lê o chat nos testes (id 9: o comprador das coletas de mentira).
const usuarioDoChat = User(
  id: 9,
  nomeCompleto: 'Coop. Recicla Norte',
  email: 'recicla@example.test',
  roles: [UserRole.comprador],
);

/// "Domingo, 25/10/2026, 15h" no relógio do aparelho. As mensagens de teste
/// ficam por volta do meio-dia UTC, no mesmo dia em qualquer fuso.
DateTime agoraDoChat() => DateTime.utc(2026, 10, 25, 18).toLocal();

/// A hora ("09:00") que o aparelho mostra para um instante em UTC.
String horaDoAparelho(String iso) {
  final d = DateTime.parse(iso).toLocal();
  return '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';
}

Map<String, dynamic> parteJson(
  int id,
  String nome, {
  String papel = 'gerador',
}) => {'id': id, 'nomeCompleto': nome, 'avatarUrl': null, 'papel': papel};

Map<String, dynamic> ultimaJson({
  String? texto,
  int? remetenteId = 2,
  String tipo = 'usuario',
  String? evento,
  String? anexoTipo,
  String criadoEm = '2026-10-25T12:00:00.000Z',
}) => {
  'texto': texto,
  'criadoEm': criadoEm,
  'remetenteId': remetenteId,
  'tipo': tipo,
  'evento': evento,
  'anexoTipo': anexoTipo,
};

/// Uma linha de `GET /mensagens/conversas`.
Map<String, dynamic> conversaJson(
  int coletaId, {
  String papel = 'comprador',
  String status = 'agendada',
  String resumo = 'Aparas de PEAD',
  List<Map<String, dynamic>>? outras,
  Map<String, dynamic>? ultima,
  int naoLidas = 0,
  bool novo = false,
}) => {
  'coletaId': coletaId,
  'papel': papel,
  'statusColeta': status,
  'resumoMaterial': resumo,
  'outrasPartes': outras ?? [parteJson(2, 'Plasmar Embalagens')],
  'ultimaMensagem': ultima,
  'naoLidas': naoLidas,
  'novo': novo,
};

/// Uma mensagem como `GET /mensagens/:coletaId` a devolve (sem o conteúdo da
/// imagem).
Map<String, dynamic> mensagemJson(
  int id, {
  int coletaId = 11,
  int? remetenteId = 2,
  String nome = 'Plasmar Embalagens',
  String? texto,
  String tipo = 'usuario',
  String? evento,
  String? anexoTipo,
  String? anexoNome,
  String criadoEm = '2026-10-25T12:00:00.000Z',
}) => {
  'id': id,
  'coletaId': coletaId,
  'remetenteId': remetenteId,
  'tipo': tipo,
  'evento': evento,
  'texto': texto,
  'temAnexo': anexoTipo != null,
  'anexoTipo': anexoTipo,
  'anexoNome': anexoNome,
  'criadoEm': criadoEm,
  'remetente': remetenteId == null
      ? null
      : {'id': remetenteId, 'nomeCompleto': nome, 'avatarUrl': null},
};

/// Uma mensagem do sistema (sem remetente, com o evento).
Map<String, dynamic> eventoJson(
  int id,
  String evento,
  String texto, {
  String criadoEm = '2026-10-25T11:00:00.000Z',
}) => mensagemJson(
  id,
  remetenteId: null,
  tipo: 'sistema',
  evento: evento,
  texto: texto,
  criadoEm: criadoEm,
);

Map<String, dynamic> reciboJson(
  int usuarioId,
  String nome, {
  String? ultimaLeituraEm,
  String papel = 'gerador',
}) => {
  'usuarioId': usuarioId,
  'nome': nome,
  'avatarUrl': null,
  'papel': papel,
  'ultimaLeituraEm': ultimaLeituraEm,
};

/// A resposta de abrir a conversa.
Map<String, dynamic> aberturaJson(
  List<Map<String, dynamic>> mensagens, {
  List<Map<String, dynamic>>? leitura,
  bool truncado = false,
}) => {
  'data': mensagens,
  'leitura': leitura ?? [reciboJson(2, 'Plasmar Embalagens')],
  'truncado': truncado,
  'busca': null,
};

/// A resposta do delta do polling.
Map<String, dynamic> novasJson(
  List<Map<String, dynamic>> mensagens, {
  required int ultimoId,
  bool completo = true,
  List<Map<String, dynamic>>? leitura,
}) => {
  'data': mensagens,
  'leitura': leitura ?? [reciboJson(2, 'Plasmar Embalagens')],
  'ultimoId': ultimoId,
  'completo': completo,
};

/// `GET /mensagens/anexo/:id` com o PNG de 1 × 1 pixel.
Map<String, dynamic> anexoJson({String nome = 'foto.png'}) => {
  'tipo': 'image/png',
  'nome': nome,
  'conteudo': 'data:image/png;base64,${base64Encode(pngMinimo)}',
};

/// Abre a aba Mensagens com [conversas] no servidor de mentira (a pessoa é
/// [usuarioDoChat]). `null` deixa a rota que o teste já registrou.
Future<void> abrirMensagens(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  List<Map<String, dynamic>>? conversas,
  void Function(AbaId aba)? irPara,
  void Function(AbaId aba, int quantidade)? definirSelo,
  AbaId? abaAtiva,
}) async {
  if (conversas != null) {
    servidor.json('GET mensagens/conversas', {'data': conversas});
  }
  await _montar(
    tester,
    servidor,
    tela: const MensagensScreen(
      usuario: usuarioDoChat,
      atualizarACada: null,
      agora: agoraDoChat,
    ),
    envolver: (filho) => NavegacaoDoShell(
      irPara: irPara ?? (_) {},
      definirSelo: definirSelo ?? (_, _) {},
      abaAtiva: abaAtiva,
      child: Scaffold(body: filho),
    ),
  );
}

/// Abre a tela de uma conversa (a de [coletaId], 11 por padrão) no servidor de
/// mentira.
Future<void> abrirConversaDeTeste(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  int coletaId = 11,
  PapelNaConversa? papel = PapelNaConversa.comprador,
  String? nome = 'Plasmar Embalagens',
  String? detalhe = 'Aparas de PEAD',
  String? statusColeta = 'agendada',
  SeletorDeFoto? seletor,
  Compartilhador? compartilhador,
  ArmazenamentoDaFila? armazenamento,
  AjustesDoAparelho? ajustes,
  AbridorDeLinks? abridor,
  Duration intervaloMinimo = const Duration(seconds: 5),
  Duration intervaloMaximo = const Duration(seconds: 30),
}) async {
  await _montar(
    tester,
    servidor,
    seletor: seletor,
    compartilhador: compartilhador,
    armazenamento: armazenamento,
    ajustes: ajustes,
    abridor: abridor,
    tela: ConversaScreen(
      coletaId: coletaId,
      usuarioId: usuarioDoChat.id,
      papel: papel,
      nome: nome,
      detalhe: detalhe,
      statusColeta: statusColeta,
      agora: agoraDoChat,
      intervaloMinimo: intervaloMinimo,
      intervaloMaximo: intervaloMaximo,
    ),
  );
}

/// Desmonta as telas: cancela o polling que ficou agendado.
Future<void> desmontar(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

Future<void> _montar(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  required Widget tela,
  Widget Function(Widget filho)? envolver,
  SeletorDeFoto? seletor,
  Compartilhador? compartilhador,
  ArmazenamentoDaFila? armazenamento,
  AjustesDoAparelho? ajustes,
  AbridorDeLinks? abridor,
}) async {
  usarTelaDeCelular(tester);
  final h = await AppHarness.criar(entrar: false);
  addTearDown(h.dispose);
  final cliente = servidor.cliente();
  addTearDown(cliente.close);
  await tester.pumpWidget(
    h.appCom(
      envolver == null ? tela : envolver(tela),
      servicos: AppServices(
        client: cliente,
        auth: h.auth,
        theme: h.theme,
        seletorDeFoto: seletor,
        compartilhador: compartilhador,
        ajustes: ajustes,
        abridorDeLinks: abridor,
        cep: cepDeMentira(),
        // A fila nunca grava no disco de verdade nos testes.
        armazenamentoDaFila: armazenamento ?? ArmazenamentoEmMemoria(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
