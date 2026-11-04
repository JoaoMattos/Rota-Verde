import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/feedback.dart';
import 'package:rota_verde/features/admin/data/contas.dart';
import 'package:rota_verde/features/admin/data/dados.dart';
import 'package:rota_verde/features/admin/data/secao.dart';

import '../../support/admin_de_mentira.dart';

String? _campo(SecaoAdmin s, String rotulo) {
  for (final c in s.campos) {
    if (c.rotulo == rotulo) return c.valor;
  }
  return null;
}

void main() {
  group('a lista de contas', () {
    test('lê o resumo e as fichas (todas, ativas, suspensas e por papel)', () {
      final p = paginaDeContas(
        contasJson([
          contaJson(2, 'Plasmar Embalagens', papeis: ['gerador', 'admin']),
          contaJson(7, 'Marcos Dias', ativo: false, ultimoAcesso: null),
        ]),
      );
      expect(p.itens, hasLength(2));
      expect(p.fichas['todas'], 12);
      expect(p.fichas['ativas'], 10);
      expect(p.fichas['suspensas'], 2);
      expect(p.fichas['papel:gerador'], 5);
      expect(p.fichas['papel:admin'], 1);
      final plasmar = p.itens.first;
      expect(plasmar.ehAdmin, isTrue);
      expect(plasmar.local, 'Belo Horizonte/MG');
      expect(plasmar.ultimoAcesso, isNotNull);
      final marcos = p.itens.last;
      expect(marcos.ativo, isFalse);
      expect(marcos.ultimoAcesso, isNull);
    });

    test('papéis por extenso, e "sem papel" quando não há nenhum', () {
      expect(
        papeisPorExtenso(['gerador', 'admin']),
        'Vendedor (gerador), Administrador',
      );
      expect(papeisPorExtenso([]), 'sem papel');
    });

    test('cidade sem estado, e sem cidade', () {
      final a = ContaResumo.fromJson({...contaJson(1, 'A'), 'estado': null});
      expect(a.local, 'Belo Horizonte');
      final b = ContaResumo.fromJson(contaJson(1, 'A', cidade: null));
      expect(b.local, isNull);
    });
  });

  group('a conta aberta', () {
    final d = ContaDetalhe.fromJson(contaDetalheJson());

    test('o cadastro mostra papéis, CPF mascarado e a avaliação', () {
      final s = d.cadastro;
      expect(d.subtitulo, '#2 · plasmar@example.test');
      expect(s.etiqueta!.texto, 'ativa');
      expect(s.etiqueta!.tom, JTone.ok);
      expect(_campo(s, 'Papéis'), 'Vendedor (gerador), Comprador');
      expect(_campo(s, 'CPF'), '***.***.789-00');
      expect(_campo(s, 'CNPJ'), '—');
      expect(_campo(s, 'Endereço'), 'Rua das Flores, 100 · CEP 30000-000');
      expect(_campo(s, 'Vendas · compras · fretes'), '3 · 2 · 0');
      expect(_campo(s, 'Avaliação recebida'), '4,5 / 5 (8)');
    });

    test('conta suspensa leva o selo, e a excluída leva o aviso', () {
      final suspensa = ContaDetalhe.fromJson(contaDetalheJson(ativo: false));
      expect(suspensa.cadastro.etiqueta!.texto, 'suspensa');
      expect(suspensa.cadastro.etiqueta!.tom, JTone.bad);
      final excluida = ContaDetalhe.fromJson({
        'conta': {...contaJson(2, 'A'), 'excluida': true},
      });
      expect(excluida.cadastro.aviso, contains('excluída'));
    });

    test('sem avaliação diz "nenhuma"', () {
      final sem = ContaDetalhe.fromJson({
        'conta': {
          ...contaJson(2, 'A'),
          'avaliacaoMedia': null,
          'avaliacoes': 0,
        },
      });
      expect(_campo(sem.cadastro, 'Avaliação recebida'), 'nenhuma');
    });

    test('Anúncios e compras: o papel, o valor e o link do anúncio', () {
      final s = d.secoes(AbaDaConta.pedidos).single;
      final i = s.itens.single;
      expect(i.titulo, '#42 · Aparas de PEAD');
      expect(i.detalhe, 'vendeu · R\$ 2.220,50');
      expect(i.link, const LinkAdmin(DestinoDoLink.anuncio, 42));
      expect(i.etiqueta!.texto, 'Negociando');
    });

    test('Entradas: a falha leva alerta e o motivo', () {
      final s = d.secoes(AbaDaConta.logins).single;
      expect(s.itens[0].titulo, 'Entrou');
      expect(s.itens[0].alerta, isFalse);
      expect(s.itens[1].titulo, 'Não entrou · falha');
      expect(s.itens[1].alerta, isTrue);
      expect(s.itens[1].detalhe, contains('senha_incorreta'));
      expect(s.itens[1].detalhe, contains('IP 177.1.2.9'));
    });

    test('Trilha: quem fez, e o motivo guardado', () {
      final s = d.secoes(AbaDaConta.trilha).single;
      expect(s.itens.single.titulo, 'atualizar usuario #2');
      expect(
        s.itens.single.detalhe,
        'feito por outra pessoa sobre esta conta · motivo: teste encerrado',
      );
    });

    test('Chamadas: leva o atalho para a tela de Logs', () {
      final s = d.secoes(AbaDaConta.api).single;
      expect(s.itens.single.titulo, 'GET /api/coletas');
      expect(s.acoes.single.chave, AcaoAdmin.verLogs);
    });

    test('Consentimentos: aceito, revogado e recusado, em palavras', () {
      final s = d.secoes(AbaDaConta.lgpd).single;
      expect(s.itens[0].etiqueta!.texto, 'aceito');
      expect(s.itens[1].etiqueta!.texto, 'revogado');
      expect(s.itens[1].detalhe, contains('revogado em'));
      final recusado = ContaDetalhe.fromJson({
        'consentimentos': [
          {'tipo': 'termos', 'versao': '2', 'aceito': false, 'aceitoEm': null},
        ],
      });
      expect(
        recusado.secoes(AbaDaConta.lgpd).single.itens.single.etiqueta!.texto,
        'recusado',
      );
    });

    test('resposta vazia não derruba nenhuma aba', () {
      final vazio = ContaDetalhe.fromJson(<String, dynamic>{});
      for (final aba in AbaDaConta.values) {
        expect(vazio.secoes(aba), isNotEmpty);
      }
      expect(vazio.nome, 'Conta #0');
    });
  });

  /// As regras que o servidor impõe, espelhadas na tela (ADM-04). O servidor
  /// continua sendo quem decide; estes testes garantem que o app não deixa a
  /// pessoa digitar um motivo para uma ação que seria recusada.
  group('as regras das ações sobre a conta', () {
    RegrasDeAcoesDaConta regras({
      List<String> papeis = const ['gerador', 'comprador'],
      bool ativa = true,
      bool ehVoce = false,
    }) => RegrasDeAcoesDaConta(
      papeisAtuais: papeis,
      ativa: ativa,
      ehVoce: ehVoce,
    );

    group('suspender e reativar', () {
      test('suspender exige motivo de pelo menos 5 caracteres', () {
        final r = regras();
        expect(r.podeSuspender(''), isFalse);
        expect(r.podeSuspender('abcd'), isFalse);
        expect(
          r.podeSuspender('    a    '),
          isFalse,
          reason: 'espaços não contam',
        );
        expect(r.podeSuspender('abcde'), isTrue);
        expect(r.podeSuspender('  abcde  '), isTrue);
      });

      test('ninguém suspende a própria conta', () {
        expect(regras(ehVoce: true).podeSuspender('motivo de sobra'), isFalse);
      });

      test('conta já suspensa não é suspensa de novo', () {
        expect(regras(ativa: false).podeSuspender('motivo de sobra'), isFalse);
      });

      test('reativar só vale para conta suspensa que não é a própria', () {
        expect(regras(ativa: false).podeReativar, isTrue);
        expect(regras(ativa: true).podeReativar, isFalse);
        expect(regras(ativa: false, ehVoce: true).podeReativar, isFalse);
      });
    });

    group('papéis de operação', () {
      test('sem mudança nada se salva', () {
        final r = regras();
        final iguais = {'gerador', 'comprador'};
        expect(r.mudou(iguais), isFalse);
        expect(r.podeSalvarPapeis(iguais, ''), isFalse);
        expect(r.motivoDoBloqueio(iguais, ''), isNull);
      });

      test('trocar papéis de operação não pede motivo', () {
        final r = regras();
        final novos = {'gerador', 'comprador', 'transportadora'};
        expect(r.mudou(novos), isTrue);
        expect(r.mexeNoAdmin(novos), isFalse);
        expect(r.motivoDoBloqueio(novos, ''), isNull);
        expect(r.podeSalvarPapeis(novos, ''), isTrue);
      });

      test('a conta precisa de pelo menos um papel de operação', () {
        final r = regras();
        expect(r.podeSalvarPapeis(<String>{}, ''), isFalse);
        expect(
          r.motivoDoBloqueio(<String>{}, ''),
          'A conta precisa de ao menos um papel de operação.',
        );
        // Só admin não basta: admin não é papel de operação.
        expect(r.podeSalvarPapeis({'admin'}, 'motivo de sobra'), isFalse);
      });
    });

    group('acesso de administrador', () {
      test('conceder exige motivo, e a mensagem diz isso', () {
        final r = regras();
        final com = {'gerador', 'comprador', 'admin'};
        expect(r.mexeNoAdmin(com), isTrue);
        expect(r.concede(com), isTrue);
        expect(r.podeSalvarPapeis(com, ''), isFalse);
        expect(r.podeSalvarPapeis(com, 'abcd'), isFalse);
        expect(
          r.motivoDoBloqueio(com, 'abcd'),
          'Escreva o motivo (5 caracteres ou mais).',
        );
        expect(
          r.podeSalvarPapeis(com, 'Pedro vai acompanhar os testes'),
          isTrue,
        );
      });

      test('conta suspensa não recebe o acesso', () {
        final r = regras(ativa: false);
        final com = {'gerador', 'comprador', 'admin'};
        expect(r.podeSalvarPapeis(com, 'motivo de sobra'), isFalse);
        expect(
          r.motivoDoBloqueio(com, 'motivo de sobra'),
          'Reative a conta antes de conceder acesso de administrador.',
        );
      });

      test('retirar também exige motivo', () {
        final r = regras(papeis: ['gerador', 'admin']);
        final sem = {'gerador'};
        expect(r.eraAdmin, isTrue);
        expect(r.mexeNoAdmin(sem), isTrue);
        expect(r.concede(sem), isFalse);
        expect(r.podeSalvarPapeis(sem, ''), isFalse);
        expect(r.podeSalvarPapeis(sem, 'fim do período de testes'), isTrue);
      });

      test('retirar de conta suspensa não é barrado pelo app', () {
        final r = regras(papeis: ['gerador', 'admin'], ativa: false);
        expect(
          r.podeSalvarPapeis({'gerador'}, 'fim do período de testes'),
          isTrue,
        );
      });

      test('ninguém retira o próprio acesso: a caixa fica travada', () {
        final eu = regras(papeis: ['gerador', 'admin'], ehVoce: true);
        expect(eu.caixaDoAdminTravada, isTrue);
        // Quem não é administrador, mesmo sendo "você", não tem o que travar.
        expect(regras(ehVoce: true).caixaDoAdminTravada, isFalse);
        expect(
          regras(papeis: ['gerador', 'admin']).caixaDoAdminTravada,
          isFalse,
        );
      });

      test('conceder não conta como mexer se a conta já era admin', () {
        final r = regras(papeis: ['gerador', 'admin']);
        expect(r.mexeNoAdmin({'gerador', 'admin', 'comprador'}), isFalse);
      });
    });

    group('o que é enviado', () {
      test('operação na ordem de sempre e admin no fim', () {
        final r = regras();
        expect(
          r.papeisParaEnviar({'admin', 'comprador', 'cooperado', 'gerador'}),
          ['gerador', 'comprador', 'cooperado', 'admin'],
        );
        expect(r.papeisParaEnviar({'desconhecido'}), isEmpty);
      });

      test('admin nunca vem do editor de operação', () {
        expect(papeisDeOperacao, isNot(contains('admin')));
        expect(papeisDeOperacao, hasLength(7));
      });

      test('a mensagem de sucesso diz o que mudou', () {
        final r = regras();
        expect(
          r.resultadoDosPapeis({'gerador'}),
          contains('O menu muda no próximo login'),
        );
        expect(
          r.resultadoDosPapeis({'gerador', 'admin'}),
          contains('Acesso de administrador concedido'),
        );
        final adm = regras(papeis: ['gerador', 'admin']);
        expect(
          adm.resultadoDosPapeis({'gerador'}),
          contains('Acesso de administrador retirado'),
        );
      });

      test('o motivo mínimo e o máximo são os do servidor', () {
        expect(RegrasDeAcoesDaConta.motivoMinimo, 5);
        expect(RegrasDeAcoesDaConta.motivoMaximo, 300);
      });
    });
  });
}
