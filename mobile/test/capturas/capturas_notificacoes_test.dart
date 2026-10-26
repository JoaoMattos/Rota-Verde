import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/features/notificacoes/presentation/preferencias_de_avisos_screen.dart';

import '../support/app_harness.dart';
import '../support/capturas.dart';
import '../support/fontes.dart';
import '../support/notificacoes_de_mentira.dart';
import '../support/servidor_de_mentira.dart';

/// Capturas do módulo de notificações: a central, o banner dentro do app, a
/// aba Mais com o número e as preferências (telas 10.1, 10.3 e 11.6). Pulado
/// sem `CAPTURAS`. O push (10.2) e o pedido de permissão (10.4) não existem:
/// dependem de um serviço de envio que o projeto ainda não tem.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  void escuro(WidgetTester tester, bool valor) {
    tester.platformDispatcher.platformBrightnessTestValue = valor
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  final avisos = [
    avisoJson(
      1,
      'nova_negociacao',
      titulo: 'Proposta recebida',
      mensagem: 'Coop. Recicla Norte propôs R\$ 820,00 em Filme stretch PEBD.',
      coletaId: 4,
      minutosAtras: 12,
    ),
    avisoJson(
      2,
      'mensagem_chat',
      titulo: 'Nova mensagem',
      mensagem: 'Plasmar Embalagens: Pode retirar às 9h.',
      coletaId: 5,
      minutosAtras: 168,
    ),
    avisoJson(
      3,
      'pagamento_confirmado',
      titulo: 'Pagamento confirmado',
      mensagem: 'R\$ 2.422,20 em custódia. O transporte já pode seguir.',
      coletaId: 6,
      lida: true,
      minutosAtras: 60 * 20,
    ),
    avisoJson(
      4,
      'documento_emitido',
      titulo: 'NF-e e MTR emitidos',
      mensagem: 'Os documentos do anúncio 6 estão prontos.',
      coletaId: 6,
      lida: true,
      minutosAtras: 60 * 20 + 9,
    ),
    avisoJson(
      5,
      'transporte_aceito',
      titulo: 'Transporte aceito',
      mensagem: 'A TransLog Express aceitou levar o anúncio 6.',
      coletaId: 6,
      lida: true,
      minutosAtras: 60 * 21,
    ),
    avisoJson(
      6,
      'alerta_sistema',
      titulo: 'Novo acesso à sua conta',
      mensagem: 'Entrada em Campinas, SP.',
      lida: true,
      minutosAtras: 60 * 27,
    ),
  ];

  for (final modoEscuro in [false, true]) {
    final s = modoEscuro ? 'escuro' : 'claro';

    testWidgets('central $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirNotificacoes(
        tester,
        ServidorDeMentira(),
        avisos: avisos,
        naoLidas: 2,
      );
      await foto(tester, '10.1-central-$s');
    }, skip: pular != null);

    testWidgets('central vazia $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirNotificacoes(tester, ServidorDeMentira(), avisos: const []);
      await foto(tester, '10.1-central-vazia-$s');
    }, skip: pular != null);

    testWidgets('preferências $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = ServidorDeMentira()
        ..json('GET preferencias', preferenciasJson(desligadas: {'mensagem'}));
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      await tester.pumpWidget(
        h.appCom(
          const PreferenciasDeAvisosScreen(),
          servicos: AppServices(client: cliente, auth: h.auth, theme: h.theme),
        ),
      );
      await foto(tester, '11.6-preferencias-$s');
    }, skip: pular != null);

    testWidgets('banner e Mais $s', (tester) async {
      escuro(tester, modoEscuro);
      var rodada = 0;
      final servidor = ServidorDeMentira()
        ..json('GET coletas', {'data': []})
        ..json('GET compras/propostas-recebidas', {'data': []})
        ..rota('GET notificacoes', (_) {
          rodada++;
          return jsonResposta(
            listaDeAvisosJson([
              if (rodada > 1) avisos.first,
              ...avisos.skip(1).take(1),
            ], naoLidas: rodada > 1 ? 4 : 3),
          );
        });
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(
        roles: [UserRole.gerador],
        handler: servidor.atender,
      );
      addTearDown(h.dispose);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();

      await tester.pump(const Duration(seconds: 20));
      await tester.pumpAndSettle();
      await foto(tester, '10.3-banner-$s');

      // O banner some sozinho; a aba Mais mostra o número.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mais'));
      await foto(tester, '2.1-mais-com-avisos-$s');
    }, skip: pular != null);
  }
}
