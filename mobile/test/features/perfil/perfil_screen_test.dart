import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';
import 'package:rota_verde/features/perfil/presentation/aparencia_screen.dart';
import 'package:rota_verde/features/perfil/presentation/conta_screen.dart';
import 'package:rota_verde/features/perfil/presentation/perfil_screen.dart';
import 'package:rota_verde/features/perfil/presentation/privacidade_screen.dart';
import 'package:rota_verde/features/perfil/presentation/sessoes_screen.dart';
import 'package:rota_verde/features/perfil/presentation/sobre_screen.dart';
import 'package:rota_verde/features/shell/screens/configuracoes_screen.dart';

import '../../support/fontes.dart';
import '../../support/notificacoes_de_mentira.dart';
import '../../support/perfil_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/vendas_de_mentira.dart';

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = servidorDoPerfil();
  });

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// O campo de texto de um [JTextField] pelo rótulo dele.
  Finder campo(String rotulo) => find.descendant(
    of: find.byWidgetPredicate((w) => w is JTextField && w.label == rotulo),
    matching: find.byType(TextField),
  );

  /// O que foi para a área de transferência.
  List<String> copiados(WidgetTester tester) {
    final lista = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          lista.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return lista;
  }

  group('meu perfil (tela 11.1)', () {
    testWidgets('como a conta aparece, com sobre, dados e certificados', (
      tester,
    ) async {
      servidor = servidorDoPerfil(
        conta: contaJson(sobre: 'Cooperativa de catadores de Campinas.'),
      );
      await abrirTelaDoPerfil(
        tester,
        servidor,
        (u, _) => PerfilScreen(usuario: u),
      );

      expect(find.text('Fernanda Alves'), findsOneWidget);
      expect(find.text('Empresa'), findsOneWidget);
      expect(find.text('Comprador'), findsOneWidget);
      expect(find.text('Gerador'), findsOneWidget);
      expect(
        find.text('Cooperativa de catadores de Campinas.'),
        findsOneWidget,
      );
      expect(find.text('fernanda@reciclanorte.com.br'), findsOneWidget);
      expect(find.text('CNPJ'), findsOneWidget);
      expect(find.text('12.345.678/0001-99'), findsOneWidget);
      expect(
        find.text('Rua Barão de Jaguara, Centro, Campinas, 1250'),
        findsOneWidget,
      );
      expect(find.text('Campinas, SP'), findsOneWidget);
      expect(find.text('13015-904'), findsOneWidget);
      expect(find.text('Fundada em'), findsOneWidget);
      expect(find.text('03/05/2016'), findsOneWidget);
      expect(find.text('No app desde'), findsOneWidget);
      expect(find.text('2025'), findsOneWidget);
      expect(find.text('Nenhum ainda'), findsOneWidget);
      // Perfil completo: sem aviso do que falta.
      expect(find.text('Perfil incompleto'), findsNothing);
    });

    testWidgets('perfil incompleto diz o que falta', (tester) async {
      await abrirTelaDoPerfil(
        tester,
        servidor,
        (u, _) => PerfilScreen(usuario: u),
      );

      expect(find.text('Perfil incompleto'), findsOneWidget);
      expect(
        find.text('Falta contar um pouco sobre a empresa.'),
        findsOneWidget,
      );
    });

    testWidgets('certificados e documentos, sem fingir que abrem', (
      tester,
    ) async {
      servidor = servidorDoPerfil(
        conta: contaJson(
          sobre: 'Oi',
          certificados: ['ISO 14001'],
          documentos: [
            {'nome': 'Alvará.pdf', 'tipo': 'pdf'},
          ],
        ),
      );
      await abrirTelaDoPerfil(
        tester,
        servidor,
        (u, _) => PerfilScreen(usuario: u),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.text('ISO 14001'), findsOneWidget);
      expect(find.text('Alvará.pdf'), findsOneWidget);
      expect(find.text('PDF'), findsOneWidget);
      expect(find.textContaining('ainda não está disponível'), findsOneWidget);
      expect(find.text('Nenhum ainda'), findsNothing);
    });

    testWidgets('pessoa física: CPF e data de nascimento', (tester) async {
      servidor = servidorDoPerfil(
        conta: contaJson(cnpj: null, cpf: '123.456.789-09', sobre: 'Oi'),
      );
      await abrirTelaDoPerfil(
        tester,
        servidor,
        (u, _) => PerfilScreen(usuario: u),
      );

      expect(find.text('Pessoa física'), findsOneWidget);
      expect(find.text('CPF'), findsOneWidget);
      expect(find.text('Data de nascimento'), findsOneWidget);
    });

    testWidgets('traz do servidor o que mudou desde o login', (tester) async {
      var leituras = 0;
      servidor.rota('GET users/me', (_) {
        leituras++;
        // A primeira leitura é a do login; a segunda, a do perfil.
        return jsonResposta(
          leituras == 1
              ? contaJson()
              : contaJson(sobre: 'Texto que a conta ganhou depois.'),
        );
      });
      await abrirTelaDoPerfil(
        tester,
        servidor,
        (u, _) => PerfilScreen(usuario: u),
      );

      expect(find.text('Texto que a conta ganhou depois.'), findsOneWidget);
    });

    testWidgets('se não atualiza, mostra o que tinha e diz isso', (
      tester,
    ) async {
      var leituras = 0;
      servidor.rota('GET users/me', (_) {
        leituras++;
        return leituras == 1
            ? jsonResposta(contaJson())
            : jsonResposta({'message': 'Fora do ar.'}, status: 500);
      });
      await abrirTelaDoPerfil(
        tester,
        servidor,
        (u, _) => PerfilScreen(usuario: u),
      );

      expect(find.textContaining('Fora do ar.'), findsOneWidget);
      expect(find.textContaining('o aplicativo já tinha'), findsOneWidget);
      expect(find.text('Fernanda Alves'), findsOneWidget);
    });
  });

  group('editar perfil (tela 11.2)', () {
    Future<dynamic> abrirEdicao(
      WidgetTester tester, {
      Map<String, dynamic>? conta,
    }) async {
      if (conta != null) servidor = servidorDoPerfil(conta: conta);
      final h = await abrirTelaDoPerfil(
        tester,
        servidor,
        (u, _) => PerfilScreen(usuario: u),
      );
      await tocar(tester, find.text('Editar'));
      return h;
    }

    testWidgets('abre com os dados, e e-mail e CNPJ só para leitura', (
      tester,
    ) async {
      await abrirEdicao(tester);

      expect(find.text('Editar perfil'), findsOneWidget);
      expect(
        tester.widget<TextField>(campo('Nome completo')).controller?.text,
        'Fernanda Alves',
      );
      expect(
        tester.widget<TextField>(campo('CEP')).controller?.text,
        '13015-904',
      );
      expect(tester.widget<TextField>(campo('E-mail')).enabled, isFalse);
      expect(tester.widget<TextField>(campo('CNPJ')).enabled, isFalse);
      expect(
        tester.widget<TextField>(campo('Nome completo')).enabled,
        isNot(false),
      );
      expect(find.textContaining('não se alteram por aqui'), findsOneWidget);
    });

    testWidgets('trocar o nome manda só o nome, e o app todo passa a usá-lo', (
      tester,
    ) async {
      servidor.json('PATCH users/me', contaJson(nome: 'Fernanda A. Souza'));
      final h = await abrirEdicao(tester);

      await tester.enterText(campo('Nome completo'), 'Fernanda A. Souza');
      await tocar(tester, find.text('Salvar'));

      expect(servidor.de('PATCH users/me').single.corpo, {
        'nomeCompleto': 'Fernanda A. Souza',
      });
      // Voltou ao perfil, já com o nome novo, e a sessão também mudou.
      expect(find.text('Salvar'), findsNothing);
      expect(find.text('Fernanda A. Souza'), findsOneWidget);
      expect(h.auth.state.user?.nomeCompleto, 'Fernanda A. Souza');
    });

    testWidgets('sem mudança, salvar só fecha', (tester) async {
      await abrirEdicao(tester);

      await tocar(tester, find.text('Salvar'));

      expect(servidor.de('PATCH users/me'), isEmpty);
      expect(find.text('Salvar'), findsNothing);
    });

    testWidgets('cancelar fecha sem mandar nada', (tester) async {
      await abrirEdicao(tester);
      await tester.enterText(campo('Nome completo'), 'Outro nome');

      await tocar(tester, find.text('Cancelar'));

      expect(servidor.de('PATCH users/me'), isEmpty);
      expect(find.text('Fernanda Alves'), findsOneWidget);
    });

    testWidgets(
      'CEP novo: preenche o endereço e leva a cidade e a coordenada',
      (tester) async {
        servidor.json('PATCH users/me', contaJson(cep: '13010-111'));
        await abrirEdicao(tester);

        await tester.enterText(campo('CEP'), '13010111');
        await tester.pumpAndSettle();

        expect(
          tester.widget<TextField>(campo('Endereço')).controller?.text,
          'Rua Barão de Jaguara, Cambuí, Campinas',
        );
        await tocar(tester, find.text('Salvar'));

        expect(servidor.de('PATCH users/me').single.corpo, {
          'cep': '13010-111',
          'cidade': 'Campinas',
          'estado': 'SP',
          'latitude': -22.9056,
          'longitude': -47.0608,
          'endereco': 'Rua Barão de Jaguara, Cambuí, Campinas',
        });
      },
    );

    testWidgets(
      'CEP que não existe: pede o endereço à mão e apaga a coordenada',
      (tester) async {
        servidor.json('PATCH users/me', contaJson(cep: '13010-111'));
        await abrirTelaDoPerfil(
          tester,
          servidor,
          (u, _) => PerfilScreen(usuario: u),
          cep: cepDeMentira(encontra: false),
        );
        await tocar(tester, find.text('Editar'));

        await tester.enterText(campo('CEP'), '13010111');
        await tester.pumpAndSettle();
        // O endereço de antes fica, para a pessoa corrigir à mão.
        expect(
          tester.widget<TextField>(campo('Endereço')).controller?.text,
          'Rua Barão de Jaguara, Centro, Campinas',
        );
        await tester.enterText(campo('Endereço'), 'Rua que o CEP não achou');
        await tocar(tester, find.text('Salvar'));

        final corpo = servidor.de('PATCH users/me').single.corpo as Map;
        expect(corpo['latitude'], isNull);
        expect(corpo['longitude'], isNull);
        expect(corpo['cidade'], isNull);
        expect(corpo['endereco'], 'Rua que o CEP não achou');
      },
    );

    testWidgets('campo vazio: diz o que falta e não manda nada', (
      tester,
    ) async {
      await abrirEdicao(tester);

      await tester.enterText(campo('Nome completo'), '   ');
      await tester.enterText(campo('Número'), '');
      await tocar(tester, find.text('Salvar'));

      expect(find.text('Informe o seu nome.'), findsOneWidget);
      expect(find.text('Informe o número.'), findsOneWidget);
      expect(servidor.de('PATCH users/me'), isEmpty);
      expect(find.text('Editar perfil'), findsOneWidget);
    });

    testWidgets('se o servidor recusa, fica na tela com o motivo', (
      tester,
    ) async {
      servidor.erro('PATCH users/me', 'Dados inválidos.', status: 400);
      await abrirEdicao(tester);

      await tester.enterText(campo('Nome completo'), 'Outro nome');
      await tocar(tester, find.text('Salvar'));

      expect(find.text('Não foi possível salvar'), findsOneWidget);
      expect(find.text('Dados inválidos.'), findsOneWidget);
      expect(find.text('Editar perfil'), findsOneWidget);
    });
  });

  group('configurações (tela 11.3)', () {
    Future<dynamic> abrirConfiguracoes(WidgetTester tester) =>
        abrirTelaDoPerfil(
          tester,
          servidor,
          (u, tema) => ConfiguracoesScreen(user: u, theme: tema),
        );

    testWidgets('as cinco seções da web e o Sobre, com Sessões marcada', (
      tester,
    ) async {
      await abrirConfiguracoes(tester);

      for (final t in [
        'Conta',
        'Aparência',
        'Notificações',
        'Sessões',
        'Privacidade',
        'Sobre o app',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('Indisponível por enquanto'), findsOneWidget);
      expect(find.text('Do aparelho'), findsOneWidget);
    });

    testWidgets('cada linha abre a sua tela', (tester) async {
      await abrirConfiguracoes(tester);

      await tocar(tester, find.text('Conta'));
      expect(find.text('Alterar senha'), findsOneWidget);
      await tocar(tester, find.text('Configurações'));

      await tocar(tester, find.text('Sessões'));
      expect(find.text('Este aparelho'), findsOneWidget);
      await tocar(tester, find.text('Configurações'));

      await tocar(tester, find.text('Privacidade'));
      expect(find.text('Quais dados guardamos.'), findsOneWidget);
    });
  });

  group('conta (tela 11.4)', () {
    testWidgets('e-mail e documento só para leitura, e os atalhos', (
      tester,
    ) async {
      await abrirTelaDoPerfil(tester, servidor, (u, _) => const ContaScreen());

      expect(find.text('fernanda@reciclanorte.com.br'), findsOneWidget);
      expect(find.text('12.345.678/0001-99'), findsOneWidget);
      expect(find.text('Editar perfil'), findsOneWidget);
      expect(find.text('Alterar senha'), findsOneWidget);

      await tocar(tester, find.text('Editar perfil'));
      expect(find.text('Salvar'), findsOneWidget);
    });

    testWidgets('trocar a senha pede a confirmação, como a web', (
      tester,
    ) async {
      servidor.json('PATCH auth/senha', {'message': 'Senha alterada.'});
      await abrirTelaDoPerfil(tester, servidor, (u, _) => const ContaScreen());
      await tocar(tester, find.text('Alterar senha'));
      expect(find.text('Confirmar nova senha'), findsOneWidget);

      final campos = find.byType(TextField);
      await tester.enterText(campos.at(0), 'SenhaAntiga@1');
      await tester.enterText(campos.at(1), 'Senha@123');
      await tester.enterText(campos.at(2), 'Senha@124');
      await tocar(tester, find.widgetWithText(JButton, 'Alterar senha'));

      expect(
        find.text('A confirmação não é igual à nova senha.'),
        findsOneWidget,
      );
      expect(servidor.de('PATCH auth/senha'), isEmpty);

      await tester.enterText(campos.at(2), 'Senha@123');
      await tocar(tester, find.widgetWithText(JButton, 'Alterar senha'));

      expect(servidor.de('PATCH auth/senha').single.corpo, {
        'senhaAtual': 'SenhaAntiga@1',
        'novaSenha': 'Senha@123',
      });
    });
  });

  group('aparência (tela 11.5)', () {
    Future<dynamic> abrir(WidgetTester tester) => abrirTelaDoPerfil(
      tester,
      servidor,
      (u, _) => AparenciaScreen(usuario: u),
    );

    testWidgets('as três opções, e "do aparelho" diz qual é o tema agora', (
      tester,
    ) async {
      await abrir(tester);

      expect(find.text('Claro'), findsOneWidget);
      expect(find.text('Escuro'), findsOneWidget);
      expect(find.text('Do aparelho'), findsOneWidget);
      expect(find.textContaining('Agora: claro.'), findsOneWidget);
    });

    testWidgets('escolher vale na hora e sobe para a conta', (tester) async {
      servidor.json('PATCH preferencias', preferenciasJson());
      final h = await abrir(tester);

      await tocar(tester, find.text('Escuro'));

      expect(h.theme.themeMode, ThemeMode.dark);
      expect(servidor.de('PATCH preferencias').single.corpo, {
        'aparencia': {'tema': 'escuro'},
      });
      expect(find.textContaining('não foi possível salvar'), findsNothing);
    });

    testWidgets('se não sobe, o tema fica e a tela avisa, com nova tentativa', (
      tester,
    ) async {
      servidor.erro('PATCH preferencias', 'Não deu.', status: 500);
      final h = await abrir(tester);

      await tocar(tester, find.text('Escuro'));

      expect(h.theme.themeMode, ThemeMode.dark);
      expect(
        find.textContaining(
          'O tema já está aplicado aqui, mas não foi possível',
        ),
        findsOneWidget,
      );

      servidor.json('PATCH preferencias', preferenciasJson());
      await tocar(tester, find.text('Tentar de novo'));

      expect(find.textContaining('não foi possível salvar'), findsNothing);
      expect(servidor.de('PATCH preferencias'), hasLength(2));
    });
  });

  group('sessões (tela 11.7)', () {
    testWidgets(
      'explica a limitação em vez de oferecer um botão que não faz nada',
      (tester) async {
        await abrirTelaDoPerfil(
          tester,
          servidor,
          (_, _) => const SessoesScreen(),
        );

        expect(find.text('Este aparelho'), findsOneWidget);
        expect(find.text('Atual'), findsOneWidget);
        expect(
          find.textContaining('o servidor não tem como derrubá-lo antes'),
          findsOneWidget,
        );
        final botao = tester.widget<JButton>(
          find.widgetWithText(JButton, 'Encerrar outras sessões'),
        );
        expect(botao.onPressed, isNull);
      },
    );
  });

  group('privacidade (tela 11.8)', () {
    testWidgets('o texto, os termos, o contato e o que ainda não existe', (
      tester,
    ) async {
      final area = copiados(tester);
      await abrirTelaDoPerfil(
        tester,
        servidor,
        (_, _) => const PrivacidadeScreen(),
      );

      expect(
        find.textContaining('Guardamos os dados do seu cadastro'),
        findsOneWidget,
      );
      expect(find.text('Previsto'), findsOneWidget);
      expect(find.textContaining('Exportar os meus dados'), findsOneWidget);

      await tocar(tester, find.text('Excluir minha conta'));
      expect(find.text('Excluir conta'), findsOneWidget);
      await tocar(tester, find.text('Privacidade'));

      await tocar(tester, find.text('Dúvida sobre seus dados?'));
      expect(area, ['contato@rotaverde.com.br']);
      expect(find.text('E-mail copiado'), findsOneWidget);

      await tocar(tester, find.text('Termos de Uso'));
      expect(find.text('Textos completos em preparação'), findsOneWidget);
    });
  });

  group('sobre o app (tela 11.9)', () {
    testWidgets('versão, ambiente, servidor e aparelho', (tester) async {
      servidor.json('GET health', {'status': 'ok', 'database': 'connected'});
      await abrirTelaDoPerfil(tester, servidor, (_, _) => const SobreScreen());

      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.text('DEV'), findsOneWidget);
      expect(find.text('Operando'), findsOneWidget);
      expect(
        find.text('O mesmo servidor atende DEV, QAS e PRD.'),
        findsOneWidget,
      );
    });

    testWidgets('servidor que não responde aparece como tal', (tester) async {
      servidor.erro('GET health', 'Caiu.', status: 500);
      await abrirTelaDoPerfil(tester, servidor, (_, _) => const SobreScreen());

      expect(find.text('Sem resposta'), findsOneWidget);
    });

    testWidgets('copia o diagnóstico, sem dado nenhum da pessoa', (
      tester,
    ) async {
      final area = copiados(tester);
      servidor.json('GET health', {'status': 'ok', 'database': 'connected'});
      await abrirTelaDoPerfil(tester, servidor, (_, _) => const SobreScreen());

      await tocar(tester, find.text('Copiar informações de diagnóstico'));

      expect(area, hasLength(1));
      expect(area.single, contains('Versão do aplicativo: 1.0.0'));
      expect(area.single, contains('Servidor: Operando'));
      expect(area.single, contains('Ambiente: DEV'));
      expect(area.single, isNot(contains('fernanda')));
      expect(find.text('Informações copiadas'), findsOneWidget);
    });

    testWidgets('as licenças de código aberto abrem a página do sistema', (
      tester,
    ) async {
      servidor.json('GET health', {'status': 'ok'});
      await abrirTelaDoPerfil(tester, servidor, (_, _) => const SobreScreen());

      await tocar(tester, find.text('Licenças de código aberto'));

      expect(find.byType(LicensePage), findsOneWidget);
    });
  });

  group('no aplicativo inteiro', () {
    testWidgets(
      'Mais abre o perfil, e depois de editar o nome a casca já o usa',
      (tester) async {
        servidor.json('PATCH users/me', contaJson(nome: 'Fernanda A. Souza'));
        await abrirAppDoPerfil(tester, servidor);
        await tester.tap(find.text('Mais'));
        await tester.pumpAndSettle();

        await tocar(tester, find.text('Fernanda Alves'));
        await tocar(tester, find.text('Editar'));
        await tester.enterText(campo('Nome completo'), 'Fernanda A. Souza');
        await tocar(tester, find.text('Salvar'));
        await tocar(tester, find.text('Mais'));

        expect(find.text('Fernanda A. Souza'), findsOneWidget);
        expect(find.text('Fernanda Alves'), findsNothing);
      },
    );

    testWidgets('Termos e Ajuda de Mais abrem as telas que já existiam', (
      tester,
    ) async {
      await abrirAppDoPerfil(tester, servidor);
      await tester.tap(find.text('Mais'));
      await tester.pumpAndSettle();

      await tocar(tester, find.text('Termos e privacidade'));
      expect(find.text('Textos completos em preparação'), findsOneWidget);
      await tocar(tester, find.text('Voltar'));

      await tocar(tester, find.text('Ajuda e suporte'));
      expect(find.text('Agente Rota Verde'), findsOneWidget);
    });

    testWidgets('ao entrar, o tema da conta vence o do aparelho', (
      tester,
    ) async {
      servidor.json('GET preferencias', {
        ...preferenciasJson(),
        'aparencia': {'tema': 'escuro'},
      });
      final h = await abrirAppDoPerfil(tester, servidor);

      expect(h.theme.themeMode, ThemeMode.dark);
    });
  });
}
