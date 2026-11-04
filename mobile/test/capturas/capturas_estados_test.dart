import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/erro/tela_com_erro.dart';
import 'package:rota_verde/features/auth/presentation/screens/boas_vindas_screen.dart';
import 'package:rota_verde/features/shell/widgets/atualizacao_obrigatoria.dart';

import '../support/app_harness.dart';
import '../support/capturas.dart';
import '../support/dispositivos.dart';
import '../support/fontes.dart';
import '../support/mensagens_de_mentira.dart';
import '../support/perfil_de_mentira.dart';
import '../support/servidor_de_mentira.dart';

/// Capturas dos estados do aparelho: sessão expirada (12.4), permissão de
/// câmera (12.5), erro na tela (12.7), atualização com o botão da loja (12.10)
/// e a denúncia. Pulado sem `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  void escuro(WidgetTester tester, bool valor) {
    tester.platformDispatcher.platformBrightnessTestValue = valor
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  for (final modoEscuro in [false, true]) {
    final s = modoEscuro ? 'escuro' : 'claro';

    testWidgets('sessão expirada $s', (tester) async {
      escuro(tester, modoEscuro);
      usarTelaDeCelular(tester);
      final servidor = servidorDoPerfil()
        ..erro('GET qualquer', 'Sessão vencida', status: 401);
      final h = await AppHarness.criar(
        entrar: false,
        handler: servidor.atender,
      );
      addTearDown(h.dispose);
      await h.auth.login(
        email: 'fernanda@reciclanorte.com.br',
        password: 'Senha123!',
      );
      await expectLater(h.client.get('qualquer'), throwsA(anything));
      await tester.pumpWidget(h.appCom(BoasVindasScreen(controller: h.auth)));
      await foto(tester, '12.4-sessao-expirada-$s');
    }, skip: pular != null);

    testWidgets('erro na tela $s', (tester) async {
      escuro(tester, modoEscuro);
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);
      await tester.pumpWidget(
        h.appCom(
          Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: TelaComErro(erro: StateError('falhou ao montar')),
                ),
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('(a barra de abas continua aqui)'),
                ),
              ],
            ),
          ),
        ),
      );
      await foto(tester, '12.7-erro-na-tela-$s');
    }, skip: pular != null);

    testWidgets('atualização com a loja $s', (tester) async {
      escuro(tester, modoEscuro);
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);
      await tester.pumpWidget(
        h.appCom(
          const TelaDeAtualizacao(
            versaoDoApp: '1.0.0',
            versaoMinima: '1.2.0',
            acoesNaFila: 2,
            urlDaLoja: 'https://play.google.com/store/apps/details?id=rota',
          ),
          servicos: AppServices(
            client: h.client,
            auth: h.auth,
            theme: h.theme,
            abridorDeLinks: AbridorDeMentira(),
          ),
        ),
      );
      await foto(tester, '12.10-atualizacao-com-loja-$s');
    }, skip: pular != null);

    testWidgets('denúncia e câmera sem permissão $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = ServidorDeMentira()
        ..json(
          'GET mensagens/11',
          aberturaJson([
            mensagemJson(
              3,
              texto: 'Faça um Pix antes da retirada.',
              criadoEm: '2026-10-25T12:00:00.000Z',
            ),
          ]),
        );
      final seletor = SeletorDeMentira(
        erro: const FotoIndisponivel(
          'O aplicativo não tem permissão para a câmera. Libere nas '
          'configurações do aparelho.',
          permissaoNegada: true,
        ),
      );
      await abrirConversaDeTeste(tester, servidor, seletor: seletor);
      await tocar(tester, find.byTooltip('Anexar imagem'));
      await tocar(tester, find.text('Tirar foto'));
      await foto(tester, '12.5-camera-sem-permissao-$s');
      await tester.longPress(find.text('Faça um Pix antes da retirada.'));
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Golpe, fraude ou spam'));
      await foto(tester, 'denuncia-$s');
      await desmontar(tester);
    }, skip: pular != null);
  }
}
