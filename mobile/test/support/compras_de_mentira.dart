import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/device/ajustes_do_aparelho.dart';
import 'package:rota_verde/core/device/compartilhador.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/fila/armazenamento_da_fila.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_screen.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/navegacao_do_shell.dart';

import 'app_harness.dart';
import 'fila_de_mentira.dart';
import 'ofertas.dart';
import 'servidor_de_mentira.dart';

/// A pessoa que compra nos testes de Minhas compras (id 1: é o `compradorId`
/// das coletas de [coleta]).
const usuarioComprador = User(
  id: 1,
  nomeCompleto: 'Ana Souza',
  email: 'ana@example.test',
  roles: [UserRole.comprador],
);

/// Coleta no formato do servidor (valores em **reais**, como o `MoneyCodec` do
/// cliente espera: o lote de R$ 2.220,00 sai `2220`).
Map<String, dynamic> coleta(
  int id, {
  required String status,
  required String titulo,
  String? logistica,
  String? agendadaPara,
  int? comprador = 1,
  String? motivoCancelamento,
}) => ofertaJson(
  id: id,
  titulo: titulo,
  status: status,
  preco: 2220,
  frete: 180,
  compradorId: comprador,
  tipoLogistica: logistica,
  agendadaPara: agendadaPara,
  motivoCancelamento: motivoCancelamento,
  atualizadoEm: '2026-10-25T${10 + id}:00:00.000Z',
);

/// A resposta de `PATCH /compras/:id/logistica`: a conta que o servidor fechou.
Map<String, dynamic> resumo() => {
  'resumoFinanceiro': {
    'valorMaterial': '2220.00',
    'freteCobrado': '180.00',
    'comissaoComprador': '22.20',
    'totalComprador': '2422.20',
  },
  'valorAPagar': '2422.20',
  'proximaEtapa': 'pagamento',
};

/// Uma cobrança como a API a devolve (o id é `70 + coletaId`).
Map<String, dynamic> cobranca(
  int coletaId, {
  String situacao = 'aguardando',
  String meio = 'pix',
  String? motivo,
}) => {
  'id': 70 + coletaId,
  'coletaId': coletaId,
  'situacao': situacao,
  'meio': meio,
  'simulado': true,
  'valorMaterial': '2220.00',
  'valorFrete': '180.00',
  'comissaoComprador': '22.20',
  'valorTotal': '2422.20',
  if (meio == 'pix') 'pixCopiaECola': 'SIMULACAO-00020126580014br.gov.bcb.pix',
  if (motivo != null) 'motivoRecusa': motivo,
};

/// Abre a aba Comprar com [coletas] no servidor de mentira (ou, com `null`, com
/// a rota `GET coletas` que o teste já registrou). [irPara] e [definirSelo]
/// recebem o que a tela pede ao shell.
Future<void> abrirMinhasCompras(
  WidgetTester tester,
  ServidorDeMentira servidor,
  List<Map<String, dynamic>>? coletas, {
  SeletorDeFoto? seletor,
  Compartilhador? compartilhador,
  void Function(AbaId aba)? irPara,
  void Function(AbaId aba, int quantidade)? definirSelo,
  User usuario = usuarioComprador,
  ArmazenamentoDaFila? armazenamento,
  AjustesDoAparelho? ajustes,
}) async {
  if (coletas != null) servidor.json('GET coletas', {'data': coletas});
  usarTelaDeCelular(tester);
  final h = await AppHarness.criar(entrar: false);
  addTearDown(h.dispose);
  final cliente = servidor.cliente();
  addTearDown(cliente.close);
  final servicos = AppServices(
    client: cliente,
    auth: h.auth,
    theme: h.theme,
    seletorDeFoto: seletor,
    compartilhador: compartilhador,
    ajustes: ajustes,
    // A fila nunca grava no disco de verdade nos testes.
    armazenamentoDaFila: armazenamento ?? ArmazenamentoEmMemoria(),
  );
  await tester.pumpWidget(
    h.appCom(
      NavegacaoDoShell(
        irPara: irPara ?? (_) {},
        definirSelo: definirSelo ?? (_, _) {},
        child: Scaffold(
          body: MinhasComprasScreen(usuario: usuario, atualizarACada: null),
        ),
      ),
      servicos: servicos,
    ),
  );
  await tester.pumpAndSettle();
}
