import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/features/mapa/presentation/mapa_screen.dart';

import '../support/app_harness.dart';
import '../support/capturas.dart';
import '../support/fontes.dart';
import '../support/ofertas.dart';
import '../support/servidor_de_mentira.dart';

/// Capturas do fluxo de compra (telas 4.3 a 4.6 e 4.17). Pulado sem `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  Map<String, dynamic> janela(
    int id, {
    String dia = '2026-10-29T00:00:00.000Z',
    String inicio = '09:00',
    String fim = '11:00',
    Object? tipos = const ['retirada', 'terceirizada'],
  }) => {
    'id': id,
    'dia': dia,
    'horaInicio': '1970-01-01T$inicio:00.000Z',
    'horaFim': '1970-01-01T$fim:00.000Z',
    'tiposLogistica': tipos,
    'reservado': false,
  };

  const usuario = User(
    id: 1,
    nomeCompleto: 'Ana Souza',
    email: 'ana@example.test',
    roles: [UserRole.comprador],
    latitude: -22.9056,
    longitude: -47.0608,
  );

  Future<void> abrir(WidgetTester tester, {required bool escuro}) async {
    usarTelaDeCelular(tester);
    tester.platformDispatcher.platformBrightnessTestValue = escuro
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final servidor = ServidorDeMentira()
      ..json('POST compras/1/aceitar', {'id': 1})
      ..json('GET coletas/1/disponibilidades', {
        'data': [
          janela(11),
          janela(12, inicio: '14:00', fim: '16:00', tipos: ['retirada']),
          janela(13, dia: '2026-10-30T00:00:00.000Z', tipos: ['terceirizada']),
        ],
      })
      ..json('POST compras/1/agendar', {
        'expiraEm': '2026-10-31T12:00:00.000Z',
        'prazoAceiteHoras': 48,
      })
      ..json('PATCH compras/1/desistir', {'id': 1})
      ..json('POST compras/2/proposta', {'id': 5});
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    await tester.pumpWidget(
      h.appCom(
        MapaScreen(
          usuario: usuario,
          repositorio: RepositorioDeMentira([
            oferta(id: 1),
            oferta(
              id: 2,
              titulo: 'Filme stretch PEBD',
              preco: 96000,
              quantidade: 'Aprox. 800 kg',
              modelo: 'fixo_negociavel',
              lat: -22.8219,
              lng: -47.2669,
            ),
          ]),
        ),
        servicos: AppServices(client: cliente, auth: h.auth, theme: h.theme),
      ),
    );
    await tester.pumpAndSettle();
    await tester.fling(
      find.text('Buscar material ou empresa').first,
      const Offset(0, -700),
      3000,
    );
    await tester.pumpAndSettle();
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  for (final escuro in [false, true]) {
    final s = escuro ? 'escuro' : 'claro';
    testWidgets('compra $s', (tester) async {
      await abrir(tester, escuro: escuro);
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comprar por R\$ 2.220,00'));
      await tester.pumpAndSettle();
      await foto(tester, '4.4-data-e-horario-$s');
      await tester.tap(find.text('09:00 às 11:00'));
      await tester.pumpAndSettle();
      // Retirada e transportadora: a pergunta do transporte próprio.
      await tester.ensureVisible(find.text('Não, quero uma transportadora'));
      await foto(tester, '4.5-como-chega-$s');
      await tester.tap(find.text('Não, quero uma transportadora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar data'));
      await tester.pumpAndSettle();
      await foto(tester, '4.6-aguardando-vendedor-$s');
    }, skip: pular != null);
  }

  testWidgets('sair sem agendar e proposta', (tester) async {
    await abrir(tester, escuro: false);
    await tester.tap(find.text('Aparas de PEAD'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comprar por R\$ 2.220,00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Fechar'));
    await foto(tester, '4.17-sair-sem-agendar');
    await tester.tap(find.text('Desfazer a compra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filme stretch PEBD'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar proposta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '82000');
    await tester.enterText(
      find.byType(TextField).last,
      'Retiramos no mesmo dia e pagamos à vista.',
    );
    await foto(tester, '4.3-proposta');
  }, skip: pular != null);
}
