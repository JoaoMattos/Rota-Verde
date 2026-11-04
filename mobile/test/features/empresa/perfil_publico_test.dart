import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/endpoints/usuarios_api.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/features/empresa/data/perfil_publico.dart';
import 'package:rota_verde/features/empresa/presentation/perfil_publico_controller.dart';

import '../../support/empresa_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  group('PerfilPublico.fromJson', () {
    test('lê o perfil completo de uma empresa', () {
      final p = PerfilPublico.fromJson(perfilPublicoJson());

      expect(p.id, 2);
      expect(p.ehEmpresa, isTrue);
      expect(p.nome, 'Plasmar Embalagens');
      expect(p.razaoSocial, 'Plasmar Embalagens Industriais Ltda');
      expect(p.localizacao, 'Campinas, SP');
      expect(p.sobre, startsWith('Fabricamos embalagens'));
      expect(p.papeis, [UserRole.gerador]);
      expect(p.certificados, ['ISO 14001']);
      expect(p.anoNoApp, '2025');
      expect(p.vazio, isFalse);
    });

    test('a data de fundação é uma data, sem andar um dia no fuso', () {
      final p = PerfilPublico.fromJson(
        perfilPublicoJson(fundadaEm: '2016-05-03T00:00:00.000Z'),
      );
      expect(p.fundadaEmTexto, '03/05/2016');
    });

    test('o nome é a fantasia, senão a razão social, senão o da conta', () {
      expect(
        PerfilPublico.fromJson(
          perfilPublicoJson(nomeFantasia: null, razaoSocial: 'Plasmar Ltda'),
        ).nome,
        'Plasmar Ltda',
      );
      final pessoa = PerfilPublico.fromJson(
        perfilPublicoJson(comEmpresa: false, nomeCompleto: 'João Catador'),
      );
      expect(pessoa.nome, 'João Catador');
      expect(pessoa.ehEmpresa, isFalse);
      expect(pessoa.razaoSocial, isNull);
    });

    test('a razão social igual ao nome não se repete', () {
      final p = PerfilPublico.fromJson(
        perfilPublicoJson(nomeFantasia: 'Plasmar', razaoSocial: 'Plasmar'),
      );
      expect(p.razaoSocial, isNull);
    });

    test(
      'nota: média das avaliações, com vírgula, e sem nota quando não há',
      () {
        final p = PerfilPublico.fromJson(perfilPublicoJson());
        expect(p.notaMedia, 4.5);
        expect(p.notaTexto, '4,5');
        expect(p.avaliacoes.first.avaliador, 'Coop. Recicla Norte');
        expect(p.avaliacoes.first.comentario, startsWith('Entrega no prazo'));

        final sem = PerfilPublico.fromJson(perfilPublicoJson(avaliacoes: []));
        expect(sem.notaMedia, isNull);
        expect(sem.notaTexto, isNull);
      },
    );

    test('nota fora de 1 a 5 ou ilegível não entra na média', () {
      final p = PerfilPublico.fromJson(
        perfilPublicoJson(
          avaliacoes: [
            avaliacaoJson(nota: 5, avaliador: 'A'),
            {'nota': 'abc', 'avaliador': <String, dynamic>{}},
            avaliacaoJson(nota: 0, avaliador: 'B'),
          ],
        ),
      );
      expect(p.notaMedia, 5);
    });

    test('o administrador não é anunciado e o papel antigo some', () {
      final p = PerfilPublico.fromJson(
        perfilPublicoJson(
          roles: ['admin', 'cooperativa', 'gerador', 'comprador', 'marciano'],
        ),
      );
      expect(p.papeis, [UserRole.gerador, UserRole.comprador]);
    });

    test('certificados: texto ou objeto com nome; o resto é ignorado', () {
      final p = PerfilPublico.fromJson(
        perfilPublicoJson(
          certificados: [
            'ISO 9001',
            {'nome': 'Licença CETESB'},
            '  ',
            42,
            {'sem': 'nome'},
          ],
        ),
      );
      expect(p.certificados, ['ISO 9001', 'Licença CETESB']);
    });

    test('um perfil só com o nome é "vazio" e não quebra', () {
      final p = PerfilPublico.fromJson({'id': 9, 'nomeCompleto': 'Fulano'});
      expect(p.nome, 'Fulano');
      expect(p.vazio, isTrue);
      expect(p.localizacao, isNull);
      expect(p.anoNoApp, isNull);
      expect(p.papeis, isEmpty);
      expect(p.avaliacoes, isEmpty);
    });

    test('lixo no JSON não derruba a leitura', () {
      final p = PerfilPublico.fromJson({
        'id': 'x',
        'nomeCompleto': 7,
        'roles': 'gerador',
        'certificados': 'ISO',
        'avaliacoesRecebidas': [1, 'a', null],
        'fundadaEm': 'ontem',
        'empresa': 'Plasmar',
      });
      expect(p.id, 0);
      expect(p.papeis, isEmpty);
      expect(p.certificados, isEmpty);
      expect(p.avaliacoes, isEmpty);
      expect(p.fundadaEm, isNull);
      expect(p.empresa, isNull);
    });
  });

  group('PerfilPublicoController', () {
    late ServidorDeMentira servidor;

    PerfilPublicoController novo({PerfilPublico? inicial}) {
      final cliente = servidor.cliente();
      addTearDown(cliente.close);
      final c = PerfilPublicoController(
        usuarioId: 2,
        api: UsuariosApi(cliente),
        inicial: inicial,
      );
      addTearDown(c.dispose);
      return c;
    }

    setUp(() => servidor = ServidorDeMentira());

    test('carrega o perfil público do usuário', () async {
      servidor.json('GET users/2/profile', perfilPublicoJson());
      final c = novo();
      expect(c.estado, EstadoDoPerfilPublico.carregando);

      await c.carregar();

      expect(c.estado, EstadoDoPerfilPublico.pronto);
      expect(c.perfil!.nome, 'Plasmar Embalagens');
      expect(c.erro, isNull);
    });

    test(
      'sem perfil e com erro do servidor: estado de erro com a mensagem',
      () async {
        servidor.erro(
          'GET users/2/profile',
          'Usuário não encontrado',
          status: 404,
        );
        final c = novo();

        await c.carregar();

        expect(c.estado, EstadoDoPerfilPublico.erro);
        expect(c.erro, 'Usuário não encontrado');
        expect(c.perfil, isNull);
      },
    );

    test('com perfil já lido, uma falha nova mantém o que tinha', () async {
      final inicial = PerfilPublico.fromJson(perfilPublicoJson());
      servidor.rota(
        'GET users/2/profile',
        (_) => throw http.ClientException('sem rede'),
      );
      final c = novo(inicial: inicial);
      expect(c.estado, EstadoDoPerfilPublico.pronto);

      await c.carregar();

      expect(c.estado, EstadoDoPerfilPublico.pronto);
      expect(c.perfil, same(inicial));
      expect(c.erro, isNotNull);
    });

    test('resposta que não é um objeto vira erro', () async {
      servidor.json('GET users/2/profile', ['não', 'é', 'perfil']);
      final c = novo();
      await c.carregar();
      expect(c.estado, EstadoDoPerfilPublico.erro);
      expect(c.erro, 'Resposta inesperada do perfil.');
    });

    test('tentar de novo depois do erro funciona', () async {
      servidor.erro('GET users/2/profile', 'Fora do ar', status: 500);
      final c = novo();
      await c.carregar();
      expect(c.estado, EstadoDoPerfilPublico.erro);

      servidor.json('GET users/2/profile', perfilPublicoJson());
      await c.carregar();

      expect(c.estado, EstadoDoPerfilPublico.pronto);
      expect(c.erro, isNull);
    });

    test('duas leituras ao mesmo tempo viram uma só chamada', () async {
      servidor.json('GET users/2/profile', perfilPublicoJson());
      final c = novo();
      await Future.wait([c.carregar(), c.carregar()]);
      expect(servidor.de('GET users/2/profile'), hasLength(1));
    });
  });
}
