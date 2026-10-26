import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/ui/fields.dart';
import 'package:rota_verde/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rota_verde/features/auth/presentation/screens/register_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/termos_screen.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/vendas_de_mentira.dart' show cepDeMentira;

/// O cadastro de ponta a ponta: os dois passos, o CEP que preenche o endereço,
/// o que vai ao servidor e o que acontece quando ele recusa.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;
  late AppHarness h;

  Future<void> abrir(WidgetTester tester, {bool cepEncontrado = true}) async {
    usarTelaDeCelular(tester);
    servidor = ServidorDeMentira()
      ..json('POST auth/register', {
        'access_token': 'token',
        'user': AppHarness.perfil([UserRole.gerador]),
      })
      ..json('GET users/me', AppHarness.perfil([UserRole.gerador]));
    h = await AppHarness.criar(entrar: false, handler: servidor.atender);
    addTearDown(h.dispose);
    await tester.pumpWidget(
      h.appCom(
        RegisterScreen(
          controller: h.auth,
          cepService: cepDeMentira(encontra: cepEncontrado),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder campos() => find.byType(TextField);

  Future<void> passo1(WidgetTester tester, {bool empresa = false}) async {
    if (empresa) await tocar(tester, find.text('Empresa'));
    var i = 0;
    await tester.enterText(campos().at(i++), 'Ana Souza');
    if (empresa) await tester.enterText(campos().at(i++), 'Recicla Norte Ltda');
    await tester.enterText(
      campos().at(i++),
      empresa ? '12.345.678/0001-99' : '123.456.789-00',
    );
    await tester.enterText(campos().at(i++), 'ana@example.test');
    await tocar(tester, find.text('Gerador'));
    await tocar(tester, find.text('Continuar'));
    expect(find.text('Passo 2 de 2'), findsOneWidget);
  }

  Future<void> passo2(WidgetTester tester, {String cep = '13015904'}) async {
    await tester.enterText(campos().at(0), cep);
    await tester.pumpAndSettle();
    await tester.enterText(campos().at(2), '10');
    await tester.enterText(campos().at(3), 'Senha123!');
    await tester.enterText(campos().at(4), 'Senha123!');
    await tocar(tester, find.byType(JCheck));
  }

  testWidgets(
    'pessoa física: o CEP preenche o endereço e o cadastro vai completo',
    (tester) async {
      await abrir(tester);
      await passo1(tester);
      await passo2(tester);

      // O CEP achado preencheu o endereço e ganhou o ✓.
      expect(
        tester.widget<TextField>(campos().at(1)).controller!.text,
        'Rua Barão de Jaguara, Cambuí, Campinas',
      );
      expect(find.byIcon(Icons.check_circle_rounded), findsWidgets);

      await tocar(tester, find.text('Criar conta'));

      final corpo = servidor.de('POST auth/register').single.corpo as Map;
      expect(corpo['nomeCompleto'], 'Ana Souza');
      expect(corpo['email'], 'ana@example.test');
      expect(corpo['cpf'], '123.456.789-00');
      expect(corpo.containsKey('cnpj'), isFalse);
      expect(corpo.containsKey('razaoSocial'), isFalse);
      expect(corpo['userType'], 'Pessoa Fisica');
      expect(corpo['endereco'], 'Rua Barão de Jaguara, Cambuí, Campinas');
      expect(corpo['cep'], '13015904');
      expect(corpo['numero'], '10');
      expect(corpo['perfis'], ['geradora']);
      expect(h.auth.state.status, AuthStatus.authenticated);
    },
  );

  testWidgets('empresa: vai CNPJ e razão social, sem CPF', (tester) async {
    await abrir(tester);
    await passo1(tester, empresa: true);
    await passo2(tester);
    await tocar(tester, find.text('Criar conta'));

    final corpo = servidor.de('POST auth/register').single.corpo as Map;
    expect(corpo['userType'], 'Empresa');
    expect(corpo['cnpj'], '12.345.678/0001-99');
    expect(corpo['razaoSocial'], 'Recicla Norte Ltda');
    expect(corpo.containsKey('cpf'), isFalse);
  });

  testWidgets('"Dados" volta ao passo 1 sem perder o que foi digitado', (
    tester,
  ) async {
    await abrir(tester);
    await passo1(tester);

    await tocar(tester, find.text('Dados'));

    expect(find.text('Passo 1 de 2'), findsOneWidget);
    expect(
      tester.widget<TextField>(campos().at(0)).controller!.text,
      'Ana Souza',
    );
    expect(servidor.de('POST auth/register'), isEmpty);
  });

  testWidgets('o servidor recusar mostra o motivo e fica no passo 2', (
    tester,
  ) async {
    await abrir(tester);
    servidor.erro('POST auth/register', 'E-mail já cadastrado.', status: 409);
    await passo1(tester);
    await passo2(tester);

    await tocar(tester, find.text('Criar conta'));

    expect(find.text('E-mail já cadastrado.'), findsOneWidget);
    expect(find.text('Passo 2 de 2'), findsOneWidget);
    expect(h.auth.state.status, isNot(AuthStatus.authenticated));
  });

  testWidgets('CEP que o serviço não acha pede o endereço à mão', (
    tester,
  ) async {
    await abrir(tester, cepEncontrado: false);
    await passo1(tester);

    await tester.enterText(campos().at(0), '13015904');
    await tester.pumpAndSettle();

    expect(find.text('CEP não localizado: escreva o endereço'), findsOneWidget);
    expect(tester.widget<TextField>(campos().at(1)).controller!.text, isEmpty);
  });

  testWidgets('apagar o CEP tira o ✓ e não busca de novo', (tester) async {
    await abrir(tester);
    await passo1(tester);
    await tester.enterText(campos().at(0), '13015904');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle_rounded), findsWidgets);

    await tester.enterText(campos().at(0), '1301');
    await tester.pumpAndSettle();

    // Só sobram os ✓ dos requisitos de senha, que ainda estão vazios.
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
  });

  testWidgets('"Termos de Uso" abre a tela dos termos', (tester) async {
    await abrir(tester);
    await passo1(tester);

    await tocar(tester, find.text('Termos de Uso'));

    expect(find.byType(TermosScreen), findsOneWidget);
  });
}
