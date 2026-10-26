import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/preferencias_api.dart';
import 'package:rota_verde/core/api/endpoints/usuarios_api.dart';
import 'package:rota_verde/core/cep/cep_service.dart';
import 'package:rota_verde/core/theme/tema_da_conta.dart';
import 'package:rota_verde/core/theme/theme_controller.dart';
import 'package:rota_verde/features/perfil/data/diagnostico.dart';
import 'package:rota_verde/features/perfil/data/perfil.dart';
import 'package:rota_verde/features/perfil/presentation/editar_perfil_controller.dart';
import 'package:rota_verde/features/perfil/presentation/perfil_controller.dart';
import 'package:rota_verde/features/perfil/presentation/sobre_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/perfil_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/vendas_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
    SharedPreferences.setMockInitialValues({});
  });

  group('o perfil da conta', () {
    test('empresa: CNPJ, papéis sem o legado e os dados formatados', () {
      final p = PerfilDaConta(
        usuarioDaConta(
          contaJson(roles: ['comprador', 'gerador', 'cooperativa']),
        ),
      );

      expect(p.ehEmpresa, isTrue);
      expect(p.tipo, 'Empresa');
      expect(p.papeis, ['Comprador', 'Gerador']);
      expect(p.rotuloDoDocumento, 'CNPJ');
      expect(p.documento, '12.345.678/0001-99');
      expect(p.endereco, 'Rua Barão de Jaguara, Centro, Campinas, 1250');
      expect(p.localizacao, 'Campinas, SP');
      expect(p.cep, '13015-904');
      expect(p.rotuloDaData, 'Fundada em');
      // A data é uma data: o dia não anda para trás no fuso do aparelho.
      expect(p.fundadaEm, '03/05/2016');
      expect(p.noAppDesde, '2025');
    });

    test('pessoa física: CPF e data de nascimento', () {
      final p = PerfilDaConta(
        usuarioDaConta(contaJson(cnpj: null, cpf: '123.456.789-09')),
      );

      expect(p.ehEmpresa, isFalse);
      expect(p.tipo, 'Pessoa física');
      expect(p.rotuloDoDocumento, 'CPF');
      expect(p.documento, '123.456.789-09');
      expect(p.rotuloDaData, 'Data de nascimento');
    });

    test('o que falta: o sobre e o endereço completo', () {
      expect(PerfilDaConta(usuarioDaConta()).faltando, [
        'contar um pouco sobre a empresa',
      ]);
      expect(
        PerfilDaConta(
          usuarioDaConta(
            contaJson(cnpj: null, cpf: '1', sobre: 'Oi', cep: null),
          ),
        ).faltando,
        ['informar o endereço completo'],
      );
      expect(
        PerfilDaConta(usuarioDaConta(contaJson(sobre: 'Oi'))).faltando,
        isEmpty,
      );
      // Texto em branco conta como ausente.
      expect(
        PerfilDaConta(usuarioDaConta(contaJson(sobre: '   '))).faltando,
        isNotEmpty,
      );
    });

    test('certificados e documentos: lê o que dá e ignora o resto', () {
      final p = PerfilDaConta(
        usuarioDaConta(
          contaJson(
            certificados: [
              'ISO 14001',
              '',
              {'nome': 'Selo Verde'},
              7,
            ],
            documentos: [
              {'nome': 'Alvará.pdf', 'tipo': 'pdf'},
              {'tipo': 'sem nome'},
              'texto solto',
            ],
          ),
        ),
      );

      expect(p.certificados, ['ISO 14001', 'Selo Verde']);
      expect(p.documentos.map((d) => (d.nome, d.tipo)), [
        ('Alvará.pdf', 'pdf'),
      ]);
    });

    test('sem endereço nem cidade, nada é inventado', () {
      final p = PerfilDaConta(
        usuarioDaConta(
          contaJson(endereco: null, numero: null, cidade: null, estado: null),
        ),
      );

      expect(p.endereco, isNull);
      expect(p.localizacao, isNull);
    });

    test('o diagnóstico não leva dado da pessoa', () {
      final texto = textoDeDiagnostico(
        versao: '1.0.0',
        ambiente: 'DEV',
        apiUrl: 'https://api.example/api',
        servidor: 'Operando',
        sistema: 'Android 14',
        geradoEm: DateTime(2026, 10, 26, 14, 5),
      );

      expect(texto, contains('Versão do aplicativo: 1.0.0'));
      expect(texto, contains('Gerado em: 26/10/2026 14:05'));
      expect(texto, isNot(contains('@')));
    });
  });

  group('ler o perfil', () {
    PerfilController criar() {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      final c = PerfilController(
        inicial: usuarioDaConta(contaJson(nome: 'Nome de antes')),
        api: UsuariosApi(cliente),
      );
      addTearDown(c.dispose);
      return c;
    }

    test(
      'começa com a conta que tem e troca pela que o servidor manda',
      () async {
        servidor.json('GET users/me', contaJson(sobre: 'Triamos papelão.'));
        final c = criar();
        expect(c.usuario.nomeCompleto, 'Nome de antes');

        await c.carregar();

        expect(c.usuario.nomeCompleto, 'Fernanda Alves');
        expect(c.perfil.sobre, 'Triamos papelão.');
        expect(c.erro, isNull);
        expect(c.atualizando, isFalse);
      },
    );

    test(
      'se a leitura falha, fica com a conta de antes e diz que falhou',
      () async {
        servidor.erro('GET users/me', 'Fora do ar.', status: 500);
        final c = criar();

        await c.carregar();

        expect(c.usuario.nomeCompleto, 'Nome de antes');
        expect(c.erro, 'Fora do ar.');
      },
    );

    test('resposta que não é uma conta é erro', () async {
      servidor.json('GET users/me', ['qualquer coisa']);
      final c = criar();
      await c.carregar();

      expect(c.erro, 'Resposta inesperada do perfil.');
    });

    test('usar a conta gravada limpa o aviso', () async {
      servidor.erro('GET users/me', 'Fora do ar.', status: 500);
      final c = criar();
      await c.carregar();

      c.usar(usuarioDaConta());

      expect(c.erro, isNull);
      expect(c.usuario.nomeCompleto, 'Fernanda Alves');
    });
  });

  group('editar o perfil', () {
    EditarPerfilController criar({CepService? cep}) {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      final c = EditarPerfilController(
        original: usuarioDaConta(),
        api: UsuariosApi(cliente),
        cep: cep ?? cepDeMentira(),
      );
      addTearDown(c.dispose);
      return c;
    }

    const igual = CamposDoPerfil(
      nome: 'Fernanda Alves',
      cep: '13015-904',
      endereco: 'Rua Barão de Jaguara, Centro, Campinas',
      numero: '1250',
      sobre: '',
    );

    CamposDoPerfil com({
      String? nome,
      String? cep,
      String? endereco,
      String? numero,
      String? sobre,
    }) => CamposDoPerfil(
      nome: nome ?? igual.nome,
      cep: cep ?? igual.cep,
      endereco: endereco ?? igual.endereco,
      numero: numero ?? igual.numero,
      sobre: sobre ?? igual.sobre,
    );

    test('nada mudou: nada a mandar', () {
      expect(criar().corpoDoPatch(igual), isNull);
      // Espaço nas pontas não é mudança.
      expect(criar().corpoDoPatch(com(nome: '  Fernanda Alves ')), isNull);
    });

    test('só vai ao servidor o que mudou', () {
      final c = criar();

      expect(c.corpoDoPatch(com(nome: 'Fernanda A. Souza')), {
        'nomeCompleto': 'Fernanda A. Souza',
      });
      expect(c.corpoDoPatch(com(numero: '1300')), {'numero': '1300'});
      expect(c.corpoDoPatch(com(sobre: 'Triamos papelão.')), {
        'sobre': 'Triamos papelão.',
      });
    });

    test('apagar o sobre manda nulo, e não texto vazio', () {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      final c = EditarPerfilController(
        original: usuarioDaConta(contaJson(sobre: 'Texto de antes')),
        api: UsuariosApi(cliente),
        cep: cepDeMentira(),
      );
      addTearDown(c.dispose);

      expect(c.corpoDoPatch(com(sobre: '   ')), {'sobre': null});
    });

    test(
      'CEP novo com consulta: leva cidade, estado e a coordenada nova',
      () async {
        final c = criar();
        await c.buscarCep('13010-111');

        expect(c.cepAchado, isTrue);
        expect(
          c.corpoDoPatch(com(cep: '13010-111', endereco: 'Rua Nova, Centro')),
          {
            'cep': '13010-111',
            'cidade': 'Campinas',
            'estado': 'SP',
            'latitude': -22.9056,
            'longitude': -47.0608,
            'endereco': 'Rua Nova, Centro',
          },
        );
      },
    );

    test(
      'CEP novo sem consulta: apaga a coordenada em vez de manter a velha',
      () async {
        final c = criar(cep: cepDeMentira(encontra: false));
        await c.buscarCep('13010-111');

        expect(c.cepAchado, isFalse);
        expect(c.corpoDoPatch(com(cep: '13010-111', endereco: 'Rua Nova')), {
          'cep': '13010-111',
          'cidade': null,
          'estado': null,
          'latitude': null,
          'longitude': null,
          'endereco': 'Rua Nova',
        });
      },
    );

    test('a consulta de outro CEP não vale para este', () async {
      final c = criar();
      await c.buscarCep('13010-111');

      // A pessoa mudou o CEP depois da consulta: ela era de outro.
      expect(
        c.corpoDoPatch(com(cep: '13099-999', endereco: 'Rua Outra')),
        containsPair('latitude', null),
      );
    });

    test('CEP incompleto limpa a consulta', () async {
      final c = criar();
      await c.buscarCep('13010-111');
      expect(c.cepAchado, isTrue);

      await c.buscarCep('13010');

      expect(c.cepAchado, isNull);
    });

    test('valida o que o servidor não olha', () {
      final c = criar();
      final erros = c.validar(
        const CamposDoPerfil(
          nome: '  ',
          cep: '123',
          endereco: '',
          numero: ' ',
          sobre: '',
        ),
      );

      expect(erros.keys, ['nome', 'cep', 'endereco', 'numero']);
      expect(c.validar(igual), isEmpty);
      expect(c.validar(com(sobre: 'x' * 501)), {
        'sobre': 'No máximo 500 caracteres.',
      });
    });

    test('salvar devolve a conta que o servidor devolveu', () async {
      servidor.json('PATCH users/me', contaJson(nome: 'Fernanda A. Souza'));
      final c = criar();

      final u = await c.salvar(com(nome: 'Fernanda A. Souza'));

      expect(u?.nomeCompleto, 'Fernanda A. Souza');
      expect(servidor.de('PATCH users/me').single.corpo, {
        'nomeCompleto': 'Fernanda A. Souza',
      });
      expect(c.salvando, isFalse);
    });

    test(
      'sem mudança, devolve a própria conta e não chama o servidor',
      () async {
        final c = criar();

        final u = await c.salvar(igual);

        expect(u, same(c.original));
        expect(servidor.chamadas, isEmpty);
      },
    );

    test('se o servidor recusa, diz por quê', () async {
      servidor.erro('PATCH users/me', 'Dados inválidos.', status: 400);
      final c = criar();

      expect(await c.salvar(com(nome: 'Outro nome')), isNull);

      expect(c.erro, 'Dados inválidos.');
      expect(c.salvando, isFalse);
    });
  });

  group('o estado do servidor', () {
    SobreController criar() {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      final c = SobreController(cliente);
      addTearDown(c.dispose);
      return c;
    }

    test('lê o /health', () async {
      servidor.json('GET health', {'status': 'ok', 'database': 'connected'});
      final c = criar();
      expect(c.servidor, EstadoDoServidor.consultando);

      await c.consultar();

      expect(c.servidor, EstadoDoServidor.operando);
      expect(c.consultadoEm, isNotNull);
    });

    test('banco fora é "com falhas"; erro e lixo são "sem resposta"', () async {
      servidor.json('GET health', {'status': 'degraded', 'database': 'error'});
      final c = criar();
      await c.consultar();
      expect(c.servidor, EstadoDoServidor.comFalhas);

      servidor.erro('GET health', 'Caiu.', status: 500);
      await c.consultar();
      expect(c.servidor, EstadoDoServidor.semResposta);

      servidor.json('GET health', {'qualquer': 'coisa'});
      await c.consultar();
      expect(c.servidor, EstadoDoServidor.semResposta);
    });
  });

  group('o tema que acompanha a conta', () {
    late ThemeController tema;

    TemaDaConta criar() {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      return TemaDaConta(
        theme: tema,
        api: PreferenciasApi(cliente),
        usuarioId: 5,
      );
    }

    Map<String, dynamic> prefsComTema(String? tema) => {
      'aparencia': {'tema': ?tema},
    };

    setUp(() {
      tema = ThemeController();
      addTearDown(tema.dispose);
    });

    test('os valores do servidor viram o tema do aparelho e voltam', () {
      expect(ThemeController.doServidor('claro'), ThemeMode.light);
      expect(ThemeController.doServidor('escuro'), ThemeMode.dark);
      expect(ThemeController.doServidor('sistema'), ThemeMode.system);
      expect(ThemeController.doServidor('roxo'), isNull);
      expect(ThemeController.doServidor(null), isNull);
      expect(ThemeController.paraServidor(ThemeMode.light), 'claro');
      expect(ThemeController.paraServidor(ThemeMode.dark), 'escuro');
      expect(ThemeController.paraServidor(ThemeMode.system), 'sistema');
    });

    test('conta nova no aparelho: o servidor manda', () async {
      servidor.json('GET preferencias', prefsComTema('escuro'));

      await criar().reconciliar();

      expect(tema.themeMode, ThemeMode.dark);
      expect(servidor.de('PATCH preferencias'), isEmpty);
    });

    test(
      'escolha antiga só deste aparelho: sobe, em vez de ser desfeita',
      () async {
        await tema.setThemeMode(ThemeMode.dark);
        // O servidor ainda não tem nada e responde o padrão, "sistema".
        servidor
          ..json('GET preferencias', prefsComTema('sistema'))
          ..json('PATCH preferencias', prefsComTema('escuro'));

        await criar().reconciliar();

        expect(tema.themeMode, ThemeMode.dark);
        expect(servidor.de('PATCH preferencias').single.corpo, {
          'aparencia': {'tema': 'escuro'},
        });
      },
    );

    test(
      'depois de sincronizado, o servidor vence (outro aparelho trocou)',
      () async {
        await tema.setThemeMode(ThemeMode.dark);
        servidor
          ..json('GET preferencias', prefsComTema('sistema'))
          ..json('PATCH preferencias', prefsComTema('escuro'));
        await criar().reconciliar();
        expect(servidor.de('PATCH preferencias'), hasLength(1));

        // Em outro aparelho, a pessoa escolheu claro.
        servidor.json('GET preferencias', prefsComTema('claro'));
        await criar().reconciliar();

        expect(tema.themeMode, ThemeMode.light);
        expect(servidor.de('PATCH preferencias'), hasLength(1));
      },
    );

    test('servidor fora ou sem tema: o aparelho segue como está', () async {
      await tema.setThemeMode(ThemeMode.dark);

      // Sem rota: 404.
      await criar().reconciliar();
      expect(tema.themeMode, ThemeMode.dark);

      servidor.json('GET preferencias', {'notificacoes': {}});
      await criar().reconciliar();
      expect(tema.themeMode, ThemeMode.dark);

      servidor.json('GET preferencias', prefsComTema('roxo'));
      await criar().reconciliar();
      expect(tema.themeMode, ThemeMode.dark);
    });

    test('salvar diz se o servidor confirmou', () async {
      servidor.erro('PATCH preferencias', 'Não deu.', status: 400);
      expect(await criar().salvar(ThemeMode.light), isFalse);

      servidor.json('PATCH preferencias', prefsComTema('claro'));
      expect(await criar().salvar(ThemeMode.light), isTrue);
      expect(servidor.de('PATCH preferencias').last.corpo, {
        'aparencia': {'tema': 'claro'},
      });
    });
  });
}
