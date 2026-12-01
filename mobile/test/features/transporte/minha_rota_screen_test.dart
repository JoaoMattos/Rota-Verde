import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/screens/mais_screen.dart';
import 'package:rota_verde/features/shell/widgets/navegacao_do_shell.dart';
import 'package:rota_verde/features/transporte/data/rota_do_dia.dart';
import 'package:rota_verde/features/transporte/presentation/minha_rota_screen.dart';

import '../../support/app_harness.dart';
import '../../support/dispositivos.dart';
import '../../support/fila_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/transporte_de_mentira.dart';

/// A minha rota (RF32) para quem não é transportadora: aberta por Mais, só
/// para consulta. A transportadora, pela mesma linha, vai à aba Rota.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
  });

  const compradora = User(
    id: 1,
    nomeCompleto: 'Ana Souza',
    email: 'ana@example.test',
    roles: [UserRole.comprador, UserRole.gerador],
  );

  Future<void> montar(
    WidgetTester tester,
    Widget tela, {
    void Function(AbaId aba)? irPara,
    bool Function(AbaId aba)? temAba,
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
      abridorDeLinks: AbridorDeMentira(),
      armazenamentoDaFila: ArmazenamentoEmMemoria(),
    );
    await tester.pumpWidget(
      h.appCom(
        NavegacaoDoShell(
          irPara: irPara ?? (_) {},
          temAba: temAba ?? (_) => true,
          child: tela,
        ),
        servicos: servicos,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A retirada que a compradora faz com transporte próprio.
  Map<String, dynamic> retiradaDaCompradora() => rotaDoDia([
    paradaDoDia(
      1,
      papel: 'comprador',
      contato: {
        'papel': 'vendedor',
        'nome': 'Paulo Lima',
        'empresa': 'Plasmar Embalagens',
        'telefone': '(19) 99999-0000',
      },
    ),
  ], dia: '2026-11-30');

  testWidgets('a tela solta mostra o dia e as paradas, só para consulta', (
    tester,
  ) async {
    servidor.json('GET rota/minha', retiradaDaCompradora());
    await montar(
      tester,
      MinhaRotaScreen(agora: () => DateTime.utc(2026, 11, 30, 13)),
    );

    expect(find.text('A minha rota'), findsOneWidget);
    expect(find.text('Hoje'), findsOneWidget);
    expect(servidor.de('GET rota/minha').single.consulta['dia'], '2026-11-30');
    expect(find.text('Retirada · 09:00 às 11:00'), findsOneWidget);
    expect(
      find.text('Vendedor: Paulo Lima · Plasmar Embalagens'),
      findsOneWidget,
    );
    // Sem frete a iniciar, e sem "Ver fretes" no vazio.
    expect(find.text('Iniciar viagem'), findsNothing);
    expect(find.text('Agendada'), findsOneWidget);

    servidor.json('GET rota/minha', rotaDoDia([], dia: '2026-12-01'));
    await tester.tap(find.byTooltip('Próximo dia'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhuma parada em ter 01/12'), findsOneWidget);
    expect(find.text('Ver fretes'), findsNothing);
  });

  testWidgets('em Mais, quem compra e vende abre a própria rota', (
    tester,
  ) async {
    servidor.json('GET rota/minha', retiradaDaCompradora());
    await montar(
      tester,
      const MaisScreen(
        user: compradora,
        modo: Modo.empresa,
        modos: [Modo.empresa],
        onTrocarModo: _nada,
      ),
    );

    await tester.ensureVisible(find.text('A minha rota'));
    await tester.tap(find.text('A minha rota'));
    await tester.pumpAndSettle();

    expect(find.byType(MinhaRotaScreen), findsOneWidget);
    final hoje = hojeEmSaoPaulo(DateTime.now());
    final dia =
        '${hoje.year}-${hoje.month.toString().padLeft(2, '0')}-'
        '${hoje.day.toString().padLeft(2, '0')}';
    expect(servidor.de('GET rota/minha').single.consulta['dia'], dia);
  });

  testWidgets('em Mais, a transportadora vai para a aba Rota', (tester) async {
    final destinos = <AbaId>[];
    await montar(
      tester,
      const MaisScreen(
        user: User(
          id: 30,
          nomeCompleto: 'TransLog Express',
          email: 'translog@example.test',
          roles: [UserRole.transportadora],
        ),
        modo: Modo.transportadora,
        modos: [Modo.transportadora],
        onTrocarModo: _nada,
      ),
      irPara: destinos.add,
      temAba: (aba) => aba == AbaId.rota,
    );

    await tester.ensureVisible(find.text('A minha rota'));
    await tester.tap(find.text('A minha rota'));
    await tester.pumpAndSettle();

    expect(destinos, [AbaId.rota]);
    expect(find.byType(MinhaRotaScreen), findsNothing);
    expect(servidor.de('GET rota/minha'), isEmpty);
  });
}

void _nada(Modo _) {}
