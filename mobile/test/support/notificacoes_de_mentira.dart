import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/features/notificacoes/presentation/assunto_do_aviso.dart';
import 'package:rota_verde/features/notificacoes/presentation/notificacoes_screen.dart';
import 'package:rota_verde/features/shell/models/modos.dart';

import 'app_harness.dart';
import 'servidor_de_mentira.dart';

/// A pessoa dos testes de notificações (id 5).
const usuarioDosAvisos = User(
  id: 5,
  nomeCompleto: 'Ana Souza',
  email: 'ana@example.test',
  roles: [UserRole.gerador, UserRole.comprador],
);

/// O "agora" dos avisos: 26/10/2026, ao meio-dia.
final agoraDosAvisos = DateTime(2026, 10, 26, 12);

/// Um aviso como `GET /notificacoes` o devolve. [minutosAtras] conta a partir do
/// "agora" dos testes, em UTC real.
Map<String, dynamic> avisoJson(
  int id,
  String tipo, {
  String titulo = 'Aviso',
  String mensagem = 'Texto do aviso.',
  bool lida = false,
  int minutosAtras = 5,
  int? coletaId,
  Map<String, dynamic>? dados,
}) => {
  'id': id,
  'usuarioId': 5,
  'tipo': tipo,
  'titulo': titulo,
  'mensagem': mensagem,
  'dados': dados ?? (coletaId == null ? null : {'coletaId': coletaId}),
  'lida': lida,
  'lidaEm': null,
  'criadoEm': agoraDosAvisos
      .subtract(Duration(minutes: minutosAtras))
      .toUtc()
      .toIso8601String(),
};

Map<String, dynamic> listaDeAvisosJson(
  List<Map<String, dynamic>> avisos, {
  int? naoLidas,
}) => {
  'data': avisos,
  'unreadCount': naoLidas ?? avisos.where((a) => a['lida'] != true).length,
};

/// O catálogo de `GET /preferencias`, com os textos que o servidor manda.
Map<String, dynamic> preferenciasJson({Set<String> desligadas = const {}}) {
  Map<String, dynamic> cat(
    String chave,
    String titulo,
    String descricao, {
    bool podeDesligar = true,
  }) => {
    'chave': chave,
    'titulo': titulo,
    'descricao': descricao,
    'podeDesligar': podeDesligar,
    'ligada': !desligadas.contains(chave),
  };
  return {
    'aparencia': {'tema': 'sistema'},
    'notificacoes': {
      for (final c in const [
        'negocio',
        'pagamento',
        'transporte',
        'documento',
        'mensagem',
        'sistema',
      ])
        c: !desligadas.contains(c),
    },
    'categorias': [
      cat(
        'negocio',
        'Negócios',
        'Coletas novas, propostas, negociações e o andamento das suas compras e vendas.',
      ),
      cat(
        'pagamento',
        'Pagamentos',
        'Cobranças, confirmações, liberações e estornos dos seus pagamentos.',
      ),
      cat(
        'transporte',
        'Transporte',
        'Propostas de frete, rotas atribuídas e entregas concluídas.',
      ),
      cat(
        'documento',
        'Documentos',
        'Emissão de NF-e e MTR das suas compras, e falhas na emissão.',
      ),
      cat('mensagem', 'Mensagens', 'Novas mensagens no chat das suas coletas.'),
      cat(
        'sistema',
        'Segurança e sistema',
        'Avisos de segurança, falhas e lembretes. Não pode ser desligado: é por aqui que você fica sabendo quando algo dá errado na sua conta.',
        podeDesligar: false,
      ),
    ],
    'temas': ['claro', 'escuro', 'sistema'],
  };
}

/// Abre a central de notificações da pessoa 5 com [avisos] no servidor de
/// mentira. Devolve as abas pedidas por quem tocou num aviso.
Future<List<AbaId>> abrirNotificacoes(
  WidgetTester tester,
  ServidorDeMentira servidor, {
  List<Map<String, dynamic>>? avisos,
  int? naoLidas,
  bool resultadoDoIrParaAba = true,
}) async {
  if (avisos != null) {
    servidor.json(
      'GET notificacoes',
      listaDeAvisosJson(avisos, naoLidas: naoLidas),
    );
  }
  usarTelaDeCelular(tester);
  final h = await AppHarness.criar(entrar: false);
  addTearDown(h.dispose);
  final cliente = servidor.cliente();
  addTearDown(cliente.close);
  final abasPedidas = <AbaId>[];
  await tester.pumpWidget(
    h.appCom(
      // Uma tela embaixo da central, para o "voltar" e o "fechar até a raiz" da
      // navegação terem onde pousar.
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => _CentralDeTeste(
                    irParaAba: (aba) {
                      abasPedidas.add(aba);
                      return resultadoDoIrParaAba;
                    },
                  ),
                ),
              ),
              child: const Text('abrir central'),
            ),
          ),
        ),
      ),
      servicos: AppServices(client: cliente, auth: h.auth, theme: h.theme),
    ),
  );
  await tester.tap(find.text('abrir central'));
  await tester.pumpAndSettle();
  return abasPedidas;
}

class _CentralDeTeste extends StatelessWidget {
  const _CentralDeTeste({required this.irParaAba});

  final IrParaAba irParaAba;

  @override
  Widget build(BuildContext context) => NotificacoesScreen(
    usuario: usuarioDosAvisos,
    irParaAba: irParaAba,
    // Sem consulta automática e com o relógio parado: o teste manda no tempo.
    aCada: null,
    agora: () => agoraDosAvisos,
  );
}
