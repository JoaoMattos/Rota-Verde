import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';
import 'package:rota_verde/features/empresa/presentation/ficha_da_empresa_sheet.dart';
import 'package:rota_verde/features/empresa/presentation/perfil_completo_screen.dart';

import '../../support/empresa_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/ofertas.dart';
import '../../support/servidor_de_mentira.dart';

/// A ficha da empresa (3.5) e o perfil completo (3.6): a empresa que anunciou,
/// vista a partir do card da oferta e da busca do mapa.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('GET users/2/profile', perfilPublicoJson());
  });

  final pead = oferta(id: 1);
  final bigbag = oferta(
    id: 2,
    titulo: 'Big bag de PP',
    preco: 38000,
    lat: -22.91,
    lng: -47.07,
    quantidade: 'Aprox. 600 kg',
  );
  final papel = oferta(
    id: 3,
    titulo: 'Papelão OCC',
    categoria: 'papel',
    preco: 52000,
    lat: -22.92,
    lng: -47.08,
    quantidade: 'Aprox. 900 kg',
  );
  final outraEmpresa = oferta(
    id: 4,
    titulo: 'Sucata de alumínio',
    categoria: 'metal',
    preco: 410000,
    geradorId: 5,
    geradorNome: 'Metalúrgica Sul',
    lat: -22.95,
    lng: -47.1,
  );

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> expandirFolha(WidgetTester tester) async {
    await tester.fling(
      find.text('Buscar material ou empresa').first,
      const Offset(0, -700),
      3000,
    );
    await tester.pumpAndSettle();
  }

  /// O que está **dentro da ficha**: o mapa continua montado por baixo dela, e
  /// a lista do mapa repete o nome da empresa e dos lotes.
  Finder naFicha(Finder f) =>
      find.descendant(of: find.byType(FichaDaEmpresa), matching: f);

  Finder noPerfil(Finder f) =>
      find.descendant(of: find.byType(PerfilCompletoScreen), matching: f);

  /// Abre o card de uma oferta e, dele, a ficha da empresa.
  Future<void> abrirFicha(WidgetTester tester, String titulo) async {
    await expandirFolha(tester);
    await tocar(tester, find.text(titulo).first);
    await tocar(tester, find.text('Ver empresa'));
  }

  group('a ficha da empresa (3.5)', () {
    testWidgets('mostra nome, local, três números, sobre e as ofertas dela', (
      tester,
    ) async {
      await abrirMapaComEmpresa(tester, servidor, [pead, bigbag, outraEmpresa]);
      await abrirFicha(tester, 'Aparas de PEAD');

      expect(naFicha(find.text('Plasmar Embalagens')), findsOneWidget);
      expect(
        naFicha(find.text('Plasmar Embalagens Industriais Ltda')),
        findsOneWidget,
      );
      expect(naFicha(find.text('Campinas, SP')), findsOneWidget);
      // Nota (média das avaliações), ofertas dela no mapa e ano de entrada.
      expect(naFicha(find.text('NOTA')), findsOneWidget);
      expect(naFicha(find.text('4,5')), findsOneWidget);
      expect(naFicha(find.text('OFERTAS')), findsOneWidget);
      expect(naFicha(find.text('2')), findsOneWidget);
      expect(naFicha(find.text('NO APP')), findsOneWidget);
      expect(naFicha(find.text('2025')), findsOneWidget);
      expect(
        naFicha(find.textContaining('Fabricamos embalagens')),
        findsOneWidget,
      );
      // As ofertas da empresa, e só as dela.
      expect(naFicha(find.text('Aparas de PEAD')), findsOneWidget);
      expect(naFicha(find.text('Big bag de PP')), findsOneWidget);
      expect(naFicha(find.text('Sucata de alumínio')), findsNothing);
      expect(servidor.de('GET users/2/profile'), hasLength(1));
    });

    testWidgets('as linhas de oferta mostram a quantidade, não o vendedor', (
      tester,
    ) async {
      await abrirMapaComEmpresa(tester, servidor, [pead, bigbag]);
      await abrirFicha(tester, 'Aparas de PEAD');

      expect(naFicha(find.text('Aprox. 1.200 kg')), findsOneWidget);
      expect(naFicha(find.text('Aprox. 600 kg')), findsOneWidget);
    });

    testWidgets('tocar numa oferta da ficha abre o card dela', (tester) async {
      await abrirMapaComEmpresa(tester, servidor, [pead, bigbag]);
      await abrirFicha(tester, 'Aparas de PEAD');

      await tocar(tester, naFicha(find.text('Big bag de PP')));

      expect(find.byType(FichaDaEmpresa), findsNothing);
      expect(find.text('Comprar por R\$ 380,00'), findsOneWidget);
    });

    testWidgets('sem apresentação, diz isso em vez de deixar o espaço vazio', (
      tester,
    ) async {
      servidor.json('GET users/2/profile', perfilPublicoJson(sobre: null));
      await abrirMapaComEmpresa(tester, servidor, [pead]);
      await abrirFicha(tester, 'Aparas de PEAD');

      expect(
        naFicha(find.text('A empresa ainda não escreveu uma apresentação.')),
        findsOneWidget,
      );
    });

    testWidgets('sem avaliação a nota fica "sem nota"', (tester) async {
      servidor.json('GET users/2/profile', perfilPublicoJson(avaliacoes: []));
      await abrirMapaComEmpresa(tester, servidor, [pead]);
      await abrirFicha(tester, 'Aparas de PEAD');

      expect(naFicha(find.text('SEM NOTA')), findsOneWidget);
      expect(naFicha(find.text('—')), findsOneWidget);
    });

    testWidgets('o perfil que não carrega não impede de ver as ofertas', (
      tester,
    ) async {
      servidor.erro('GET users/2/profile', 'Fora do ar', status: 500);
      await abrirMapaComEmpresa(tester, servidor, [pead, bigbag]);
      await abrirFicha(tester, 'Aparas de PEAD');

      // Cai para o que o anúncio já traz.
      expect(naFicha(find.text('Plasmar Embalagens')), findsOneWidget);
      expect(naFicha(find.text('Campinas, SP')), findsOneWidget);
      expect(
        naFicha(
          find.text(
            'Não foi possível carregar o perfil. As ofertas continuam aqui.',
          ),
        ),
        findsOneWidget,
      );
      expect(naFicha(find.text('Big bag de PP')), findsOneWidget);

      // "Tentar de novo" lê outra vez e a ficha se completa.
      servidor.json('GET users/2/profile', perfilPublicoJson());
      await tocar(tester, naFicha(find.text('Tentar de novo')));
      expect(
        naFicha(find.textContaining('Fabricamos embalagens')),
        findsOneWidget,
      );
      expect(naFicha(find.text('4,5')), findsOneWidget);
    });

    testWidgets('filtro por material não aparece com um material só', (
      tester,
    ) async {
      await abrirMapaComEmpresa(tester, servidor, [pead, bigbag]);
      await abrirFicha(tester, 'Aparas de PEAD');
      expect(naFicha(find.text('Todas')), findsNothing);
    });

    testWidgets('com mais de um material, filtra as ofertas por material', (
      tester,
    ) async {
      await abrirMapaComEmpresa(tester, servidor, [pead, bigbag, papel]);
      await abrirFicha(tester, 'Aparas de PEAD');
      expect(naFicha(find.text('Todas')), findsOneWidget);
      expect(naFicha(find.text('Aparas de PEAD')), findsOneWidget);
      expect(naFicha(find.text('Papelão OCC')), findsOneWidget);

      await tocar(tester, naFicha(find.widgetWithText(JChip, 'Papel')));
      expect(naFicha(find.text('Papelão OCC')), findsOneWidget);
      expect(naFicha(find.text('Big bag de PP')), findsNothing);
      expect(naFicha(find.text('Aparas de PEAD')), findsNothing);

      await tocar(tester, naFicha(find.text('Todas')));
      expect(naFicha(find.text('Big bag de PP')), findsOneWidget);
    });

    testWidgets('a busca por empresa abre a ficha dela', (tester) async {
      await abrirMapaComEmpresa(tester, servidor, [pead, bigbag, outraEmpresa]);
      await tester.tap(find.text('Buscar material ou empresa').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'plasmar');
      await tester.pumpAndSettle();

      await tocar(tester, find.textContaining('2 ofertas').first);

      expect(find.byType(FichaDaEmpresa), findsOneWidget);
      expect(
        naFicha(find.textContaining('Fabricamos embalagens')),
        findsOneWidget,
      );
    });

    testWidgets('fechar leva de volta ao mapa', (tester) async {
      await abrirMapaComEmpresa(tester, servidor, [pead]);
      await abrirFicha(tester, 'Aparas de PEAD');

      await tocar(tester, find.byTooltip('Fechar'));

      expect(find.byType(FichaDaEmpresa), findsNothing);
      expect(find.text('1 oferta no mapa'), findsOneWidget);
    });
  });

  group('o perfil completo (3.6)', () {
    Future<void> abrirPerfilCompleto(WidgetTester tester) async {
      await abrirFicha(tester, 'Aparas de PEAD');
      // Uma tela bem alta, para a lista inteira ficar montada: os testes
      // conferem o perfil de ponta a ponta sem depender de rolagem.
      tester.view.physicalSize = const Size(1170, 7200);
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Ver perfil completo'));
    }

    testWidgets('traz sobre, dados, certificados e avaliações', (tester) async {
      await abrirMapaComEmpresa(tester, servidor, [pead]);
      await abrirPerfilCompleto(tester);

      expect(find.byType(PerfilCompletoScreen), findsOneWidget);
      // O título e o valor de "Nome fantasia".
      expect(noPerfil(find.text('Plasmar Embalagens')), findsNWidgets(2));
      expect(noPerfil(find.text('Empresa')), findsOneWidget);
      expect(noPerfil(find.text('Gerador')), findsOneWidget);

      expect(noPerfil(find.text('SOBRE')), findsOneWidget);
      expect(
        noPerfil(find.textContaining('Fabricamos embalagens')),
        findsOneWidget,
      );

      expect(noPerfil(find.text('DADOS')), findsOneWidget);
      expect(noPerfil(find.text('Razão social')), findsOneWidget);
      expect(noPerfil(find.text('Nome fantasia')), findsOneWidget);
      expect(noPerfil(find.text('Localização')), findsOneWidget);
      expect(noPerfil(find.text('Fundada em')), findsOneWidget);
      expect(noPerfil(find.text('03/05/2016')), findsOneWidget);
      expect(noPerfil(find.text('No app desde')), findsOneWidget);

      expect(noPerfil(find.text('CERTIFICADOS')), findsOneWidget);
      expect(noPerfil(find.text('ISO 14001')), findsOneWidget);
      expect(
        noPerfil(
          find.text(
            'Informados pela própria empresa. O Rota Verde não os confere.',
          ),
        ),
        findsOneWidget,
      );

      expect(noPerfil(find.text('AVALIAÇÕES RECEBIDAS')), findsOneWidget);
      expect(noPerfil(find.text('4,5 de 5')), findsOneWidget);
      expect(
        noPerfil(find.text('Média das 2 últimas avaliações')),
        findsOneWidget,
      );
      expect(noPerfil(find.text('Coop. Recicla Norte')), findsOneWidget);
      expect(
        noPerfil(find.text('Entrega no prazo e material como anunciado.')),
        findsOneWidget,
      );
      expect(noPerfil(find.text('12/09/2026')), findsOneWidget);
    });

    testWidgets('não mostra dado que o perfil público não traz', (
      tester,
    ) async {
      await abrirMapaComEmpresa(tester, servidor, [pead]);
      await abrirPerfilCompleto(tester);

      for (final rotulo in [
        'E-mail',
        'CNPJ',
        'CPF',
        'CEP',
        'Telefone',
        'DOCUMENTOS',
      ]) {
        expect(noPerfil(find.text(rotulo)), findsNothing, reason: rotulo);
      }
    });

    testWidgets('perfil sem nada escrito avisa que não foi completado', (
      tester,
    ) async {
      servidor.json(
        'GET users/2/profile',
        perfilPublicoJson(
          sobre: null,
          certificados: [],
          fundadaEm: null,
          avaliacoes: [],
        ),
      );
      await abrirMapaComEmpresa(tester, servidor, [pead]);
      await abrirPerfilCompleto(tester);

      expect(
        noPerfil(find.text('A empresa ainda não escreveu uma apresentação.')),
        findsOneWidget,
      );
      expect(noPerfil(find.text('CERTIFICADOS')), findsNothing);
      expect(
        noPerfil(find.text('Este perfil ainda não foi completado.')),
        findsOneWidget,
      );
      expect(noPerfil(find.text('Nenhuma avaliação ainda')), findsOneWidget);
    });

    testWidgets(
      'sem o perfil, abre com o nome do anúncio e deixa tentar de novo',
      (tester) async {
        servidor.erro('GET users/2/profile', 'Fora do ar', status: 500);
        await abrirMapaComEmpresa(tester, servidor, [pead]);
        // O perfil falha na ficha e de novo no perfil completo.
        await abrirPerfilCompleto(tester);

        expect(
          noPerfil(find.text('Não foi possível carregar o perfil')),
          findsOneWidget,
        );
        expect(noPerfil(find.text('Fora do ar')), findsOneWidget);
        expect(noPerfil(find.text('Plasmar Embalagens')), findsOneWidget);

        servidor.json('GET users/2/profile', perfilPublicoJson());
        await tocar(
          tester,
          noPerfil(find.widgetWithText(JButton, 'Tentar de novo')),
        );
        expect(noPerfil(find.text('SOBRE')), findsOneWidget);
      },
    );

    testWidgets('pessoa física: sem razão social e com "Data de nascimento"', (
      tester,
    ) async {
      servidor.json(
        'GET users/2/profile',
        perfilPublicoJson(comEmpresa: false, nomeCompleto: 'João Catador'),
      );
      await abrirMapaComEmpresa(tester, servidor, [pead]);
      await abrirPerfilCompleto(tester);

      expect(noPerfil(find.text('Empresa')), findsNothing);
      expect(noPerfil(find.text('Razão social')), findsNothing);
      expect(noPerfil(find.text('Nome')), findsOneWidget);
      expect(noPerfil(find.text('Data de nascimento')), findsOneWidget);
    });
  });
}
