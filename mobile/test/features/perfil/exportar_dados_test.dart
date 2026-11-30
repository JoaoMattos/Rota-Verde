import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/api_exceptions.dart';
import 'package:rota_verde/features/perfil/data/arquivo_de_dados.dart';
import 'package:rota_verde/features/perfil/presentation/exportar_dados_row.dart';
import 'package:rota_verde/features/perfil/presentation/privacidade_screen.dart';

import '../../support/dispositivos.dart';
import '../../support/fila_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/perfil_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

/// Exportar os dados da conta (LGPD, art. 18): a linha só existe quando o
/// servidor anuncia `recursos.exportacaoDeDados`; antes disso a tela diz que a
/// exportação está prevista.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;
  late CompartilhadorDeMentira compartilhador;

  setUp(() {
    servidor = servidorDoPerfil();
    compartilhador = CompartilhadorDeMentira();
  });

  Future<void> abrir(WidgetTester tester, {required bool exporta}) async {
    servidor.json('GET health', {
      'status': 'ok',
      'recursos': {'exportacaoDeDados': exporta},
    });
    await abrirTelaDoPerfil(
      tester,
      servidor,
      (_, _) => const PrivacidadeScreen(),
      compartilhador: compartilhador,
    );
    final s = servicosDa<PrivacidadeScreen>(tester);
    await s.conexao.sondar();
    await tester.pumpAndSettle();
    addTearDown(() => encerrarFilaDe(s));
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  group('o arquivo', () {
    test('tem o dia no nome e o conteúdo com recuo, em UTF-8', () {
      final arquivo = ArquivoDeDados.deResposta({
        'nome': 'Fernanda Alves',
        'coletas': [1, 2],
      }, DateTime(2026, 10, 28));

      expect(arquivo.nome, 'rota-verde-meus-dados-2026-10-28.json');
      final texto = utf8.decode(arquivo.bytes);
      expect(texto, contains('\n  "nome": "Fernanda Alves"'));
      expect(jsonDecode(texto), {
        'nome': 'Fernanda Alves',
        'coletas': [1, 2],
      });
    });

    test('uma resposta que não é JSON de objeto ou lista não vira arquivo', () {
      expect(
        () => ArquivoDeDados.deResposta('texto solto', DateTime(2026)),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => ArquivoDeDados.deResposta(null, DateTime(2026)),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('na tela de privacidade', () {
    testWidgets('sem o recurso, diz que está previsto e não tem botão', (
      tester,
    ) async {
      await abrir(tester, exporta: false);

      expect(find.byType(ExportarMeusDados), findsNothing);
      expect(find.text('Previsto'), findsOneWidget);
    });

    testWidgets('com o recurso, a linha aparece no lugar do aviso', (
      tester,
    ) async {
      await abrir(tester, exporta: true);

      expect(find.text('Exportar meus dados'), findsOneWidget);
      expect(find.text('Previsto'), findsNothing);
    });

    testWidgets('tocar pede os dados e entrega o arquivo à folha do sistema', (
      tester,
    ) async {
      servidor.json('GET users/me/dados', {
        'nome': 'Fernanda Alves',
        'preco': '2220.00',
      });
      await abrir(tester, exporta: true);

      await tocar(tester, find.text('Exportar meus dados'));

      expect(servidor.de('GET users/me/dados'), hasLength(1));
      final enviado = compartilhador.enviados.single;
      expect(enviado.mime, 'application/json');
      expect(enviado.nome, startsWith('rota-verde-meus-dados-'));
      expect(enviado.nome, endsWith('.json'));
      // O dinheiro não passa pelo conversor: o arquivo é o retrato do servidor.
      expect(utf8.decode(enviado.bytes), contains('"preco": "2220.00"'));
      expect(find.text('Arquivo pronto'), findsOneWidget);
    });

    testWidgets(
      'o servidor recusa: a mensagem aparece e nada é compartilhado',
      (tester) async {
        servidor.erro('GET users/me/dados', 'Tente de novo em instantes.');
        await abrir(tester, exporta: true);

        await tocar(tester, find.text('Exportar meus dados'));

        expect(compartilhador.enviados, isEmpty);
        expect(find.text('Não foi possível exportar'), findsOneWidget);
        expect(find.text('Tente de novo em instantes.'), findsOneWidget);
      },
    );

    testWidgets('a folha do sistema que falha também avisa', (tester) async {
      servidor.json('GET users/me/dados', {'nome': 'Fernanda Alves'});
      compartilhador.erro = StateError('sem folha');
      await abrir(tester, exporta: true);

      await tocar(tester, find.text('Exportar meus dados'));

      expect(find.text('Não foi possível exportar'), findsOneWidget);
      expect(find.text('Tente novamente.'), findsOneWidget);
    });
  });
}
