import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/feedback.dart';
import 'package:rota_verde/features/admin/data/acesso.dart';
import 'package:rota_verde/features/admin/data/ajustes.dart';
import 'package:rota_verde/features/admin/data/auditoria.dart';
import 'package:rota_verde/features/admin/data/financeiro.dart';
import 'package:rota_verde/features/admin/data/logs.dart';
import 'package:rota_verde/features/admin/data/saude.dart';
import 'package:rota_verde/features/admin/data/secao.dart';
import 'package:rota_verde/features/admin/data/torre.dart';

import '../../support/admin_de_mentira.dart';

String? _campo(SecaoAdmin s, String rotulo) {
  for (final c in s.campos) {
    if (c.rotulo == rotulo) return c.valor;
  }
  return null;
}

CampoAdmin _campoDe(SecaoAdmin s, String rotulo) =>
    s.campos.firstWhere((c) => c.rotulo == rotulo);

void main() {
  group('a Torre de controle', () {
    final d = TorreVisao.fromJson(torreJson());

    test('lê contadores, status, eventos e séries', () {
      expect(d.contadores.pedidosAtivos, 5);
      expect(d.contadores.requisicoesPorMinuto, 12.4);
      expect(d.contadores.p95Ms, 410);
      expect(d.porStatus['em_transito'], 2);
      expect(d.eventos, hasLength(3));
      expect(d.series.requisicoesPorMinuto, hasLength(60));
      expect(SeriesDaTorre.soma(d.series.erros5xxPorMinuto), 2);
    });

    test('erros 5xx só pesam acima de 2% na hora', () {
      expect(d.contadores.errosAltos, isFalse);
      final alto = TorreVisao.fromJson(torreJson(taxaErros: 0.03));
      expect(alto.contadores.errosAltos, isTrue);
      expect(alto.contadores.erros5xx, 30);
    });

    test('coleta sem coordenada não vai para o mapa e não derruba nada', () {
      expect(d.mapa, hasLength(6));
      expect(d.pontos(), hasLength(5));
      expect(d.pontos('disponivel'), hasLength(2));
      expect(d.pontos('em_transito'), hasLength(1));
      expect(
        const PontoDoMapa(id: 1, status: 'x', lat: 120, lng: 0).valido,
        isFalse,
        reason: 'latitude fora do mundo',
      );
      expect(
        const PontoDoMapa(id: 1, status: 'x', lat: double.nan, lng: 0).valido,
        isFalse,
      );
    });

    test('alertas: o total e o filtro', () {
      expect(d.totalAlertas, 1);
      expect(d.eventosVisiveis(soAlertas: false), hasLength(3));
      final so = d.eventosVisiveis(soAlertas: true);
      expect(so.single.tipo, 'LOGIN_FALHO');
      expect(so.single.rotuloDoTipo, 'Login falho');
    });

    test('resposta vazia vira uma Torre zerada', () {
      final v = TorreVisao.fromJson(<String, dynamic>{});
      expect(v.contadores.pedidosAtivos, 0);
      expect(v.mapa, isEmpty);
      expect(v.eventos, isEmpty);
    });
  });

  group('a Saúde do sistema', () {
    final d = SaudeVisao.fromJson(saudeJson());

    test('quatro serviços, cada um com o estado em palavras', () {
      final s = d.servicos;
      expect(s.map((e) => e.titulo), [
        'API (NestJS)',
        'Banco MySQL',
        'Documentos fiscais',
        'Pagamentos',
      ]);
      expect(s[0].etiqueta!.texto, 'OPERANDO');
      expect(s[1].etiqueta!.texto, 'ATENÇÃO');
      expect(s[2].etiqueta!.texto, 'SIMULADO');
      expect(s[3].etiqueta!.texto, 'SIMULADO');
    });

    test('API: uptime, p95, erros e commit', () {
      final api = d.servicos[0];
      expect(api.subtitulo, 'Render · rota-verde-api');
      expect(_campo(api, 'No ar há'), '5 h 0 min');
      expect(_campo(api, 'Latência p95 (1 h)'), '410 ms');
      expect(_campo(api, 'Erros 5xx (1 h)'), '3 de 1.000');
      expect(_campo(api, 'Commit'), 'abc1234');
    });

    test('Banco: tamanho, conexões, e a falta de permissão para ler', () {
      final banco = d.servicos[1];
      expect(_campo(banco, 'Latência'), '620 ms');
      expect(_campo(banco, 'Tamanho'), '50,0 MB');
      expect(_campo(banco, 'Conexões'), '4 de 100');
      final semConexoes = SaudeVisao.fromJson({
        ...saudeJson(),
        'banco': {
          ...(saudeJson()['banco'] as Map<String, dynamic>),
          'conexoes': null,
        },
      });
      expect(
        _campo(semConexoes.servicos[1], 'Conexões'),
        'sem permissão para ler',
      );
    });

    test('banco com erro explica o que houve', () {
      final erro = SaudeVisao.fromJson({
        ...saudeJson(),
        'banco': {
          'estado': 'erro',
          'detalhe': 'Não foi possível consultar o banco.',
          'latenciaMs': null,
          'tamanhoBytes': 0,
          'tabelas': 0,
          'maioresTabelas': [],
          'conexoes': null,
        },
      });
      expect(erro.servicos[1].etiqueta!.texto, 'COM ERRO');
      expect(erro.servicos[1].etiqueta!.tom, JTone.bad);
      expect(erro.servicos[1].subtitulo, 'Não foi possível consultar o banco.');
    });

    test('documentos e pagamentos das últimas 24 h', () {
      final doc = d.servicos[2];
      expect(_campo(doc, 'Emitidos (24 h)'), '5');
      expect(_campoDe(doc, 'Falhas').tom, JTone.bad);
      expect(doc.subtitulo, 'Provedor simulado · ambiente simulado');
      final pag = d.servicos[3];
      expect(_campo(pag, 'Criados (24 h)'), '11');
      expect(_campo(pag, 'Expirados / recusados'), '2');
    });

    test('rota lenta acima de 500 ms ganha tom de atenção', () {
      final itens = d.rotasMaisLentas.itens;
      expect(itens.first.titulo, 'GET /api/coletas');
      expect(itens.first.etiqueta!.texto, '910 ms');
      expect(itens.first.etiqueta!.tom, JTone.warn);
      expect(itens.first.alerta, isTrue, reason: '5% de 5xx');
      expect(itens.last.etiqueta!.tom, JTone.neutral);
      expect(itens.last.alerta, isFalse);
    });

    test('armazenamento: a parte em base64 sobre o total', () {
      expect(d.armazenamento.fracao, closeTo(0.8, 0.0001));
      expect(const ArmazenamentoDoBanco().fracao, 0);
      expect(
        const ArmazenamentoDoBanco(bytesComBase64: 200, bytesTotal: 100).fracao,
        1,
        reason: 'nunca passa de 100%',
      );
    });

    test('estado desconhecido não finge que está tudo bem', () {
      expect(etiquetaDoServico(null).texto, 'SEM DADO');
      expect(etiquetaDoServico('ok').tom, JTone.ok);
    });
  });

  group('o dinheiro', () {
    final d = FinanceiroVisao.fromJson(financeiroJson());

    test('lê os indicadores sem refazer nenhuma conta', () {
      expect(d.periodo, PeriodoDoDinheiro.mes);
      expect(d.receita.valor, 4620.5);
      expect(d.volume.valor, 231000);
      expect(d.taxa, 2.0);
      expect(d.emCustodia.quantidade, 3);
      expect(d.estornado.quantidade, 1);
      expect(d.origemComprador, 2300);
      expect(d.serie, hasLength(6));
    });

    test('a variação diz a direção em palavras, ou que não há comparação', () {
      expect(
        d.receita.textoDaVariacao,
        '▲ aumento de 12,5% sobre o período anterior',
      );
      expect(d.volume.textoDaVariacao, 'sem período anterior para comparar');
      const queda = IndicadorFinanceiro(variacao: -3.25);
      expect(queda.textoDaVariacao, '▼ queda de 3,3% sobre o período anterior');
    });

    test('funil e meios para dimensionar as barras', () {
      expect(d.maiorDoFunil, 14);
      expect(d.totalDeMeios, 20);
      expect(d.maiorFaixa, closeTo(22.0 * 6 + 2.0 * 5, 0.001));
      final vazio = FinanceiroVisao.fromJson(<String, dynamic>{});
      expect(vazio.totalDeMeios, 1, reason: 'sem dividir por zero');
      expect(vazio.maiorDoFunil, 1);
    });

    test('o nome da faixa depende do período', () {
      final d1 = DateTime(2026, 10, 5, 9);
      expect(PeriodoDoDinheiro.dia.rotuloDaFaixa(d1), '09h');
      expect(PeriodoDoDinheiro.semana.rotuloDaFaixa(d1), '05/10');
      expect(PeriodoDoDinheiro.mes.rotuloDaFaixa(d1), '05/10');
      expect(PeriodoDoDinheiro.ano.rotuloDaFaixa(d1), '10/26');
      expect(PeriodoDoDinheiro.values.map((p) => p.chave), [
        '24h',
        '7d',
        '30d',
        '12m',
      ]);
    });

    test('a tarja SIMULADO não some enquanto algum movimento for simulado', () {
      expect(d.simulado, isTrue);
      final real = FinanceiroVisao.fromJson(financeiroJson(simulado: false));
      expect(real.simulado, isFalse);
      // Sem movimento nenhum, a hipótese segura é "simulado".
      final vazio = FinanceiroVisao.fromJson({
        ...financeiroJson(simulado: false),
        'livroRazao': [],
      });
      expect(vazio.simulado, isTrue);
    });

    test('livro-razão: só exceções, com alerta e link do anúncio', () {
      final tudo = secaoDoLivro(d, soExcecoes: false);
      expect(tudo.itens, hasLength(2));
      final recusa = tudo.itens.last;
      expect(recusa.titulo, 'Aguardando → Recusado');
      expect(recusa.alerta, isTrue);
      expect(recusa.etiqueta!.tom, JTone.bad);
      expect(recusa.link, const LinkAdmin(DestinoDoLink.anuncio, 43));
      expect(recusa.detalhe, contains('cartão sem limite'));
      expect(tudo.itens.first.alerta, isFalse);

      final so = secaoDoLivro(d, soExcecoes: true);
      expect(so.itens.single.titulo, 'Aguardando → Recusado');
      final nenhuma = secaoDoLivro(
        FinanceiroVisao.fromJson({...financeiroJson(), 'livroRazao': []}),
        soExcecoes: true,
      );
      expect(nenhuma.vazio, contains('de exceção'));
    });
  });

  group('os ajustes', () {
    final d = AjustesVisao.fromJson(ajustesJson());

    test('comissões, prazos e limites são o que o servidor mandou', () {
      expect(d.comissoes.campos.first.valor, '1%');
      expect(d.prazos.campos.map((c) => c.valor), ['48 h', '30 min']);
      expect(d.limites.campos.single.rotulo, contains('imagem'));
    });

    test('administradores abrem a conta; a suspensa diz que está suspensa', () {
      final a = d.administradores;
      expect(a.subtitulo, '2');
      expect(a.itens.first.link, const LinkAdmin(DestinoDoLink.conta, 1));
      expect(a.itens.first.etiqueta!.texto, 'ativa');
      expect(a.itens.last.etiqueta!.texto, 'suspensa');
      expect(a.itens.last.etiqueta!.tom, JTone.bad);
    });

    test('segurança: ok e pendente, em palavras', () {
      final s = d.seguranca.itens;
      expect(s.first.etiqueta!.texto, 'ok');
      expect(s.last.etiqueta!.texto, 'pendente');
      expect(s.last.etiqueta!.tom, JTone.warn);
    });

    test('o registro de chamadas diz se está gravando', () {
      final r = d.registroDeChamadas;
      expect(r.etiqueta!.texto, 'gravando');
      expect(_campo(r, 'Guardado por'), '90 dias');
      expect(_campo(r, 'Último erro'), isNull);
      final parado = AjustesVisao.fromJson({
        ...ajustesJson(),
        'registroRequisicoes': {
          'ativo': false,
          'ultimoErro': 'Tabela ausente.',
        },
      });
      expect(parado.registroDeChamadas.etiqueta!.texto, 'pausado');
      expect(_campoDe(parado.registroDeChamadas, 'Último erro').tom, JTone.bad);
    });

    test('provedores simulados saem em âmbar, e dão o aviso do servidor', () {
      final s = AjustesVisao.provedores(
        pagamento: provedorJson(),
        documentos: provedorJson(simulado: false, nome: 'Emissor real'),
      );
      expect(s.itens[0].etiqueta!.tom, JTone.warn);
      expect(s.itens[0].detalhe, 'Nenhum dinheiro real se move.');
      expect(s.itens[1].etiqueta!.tom, JTone.ok);
      expect(s.itens[1].etiqueta!.texto, 'Emissor real');
      final sem = AjustesVisao.provedores();
      expect(sem.itens.first.detalhe, 'sem leitura');
    });

    test('papéis editáveis e ambiente', () {
      expect(
        _campo(d.papeisEditaveis, 'Papéis'),
        'Vendedor (gerador), Comprador, Administrador',
      );
      final a = d.ambiente(enderecoDaApi: 'https://api.test/api');
      expect(_campo(a, 'NODE_ENV da API'), 'production');
      expect(_campo(a, 'Endereço da API'), 'https://api.test/api');
      expect(
        d.ambiente().campos.any((c) => c.rotulo == 'Endereço da API'),
        isFalse,
      );
    });
  });

  group('o acesso de administrador', () {
    test('o servidor confirma e diz quem é', () {
      final a = AcessoAdmin.fromJson(acessoJson());
      expect(a.admin, isTrue);
      expect(a.nome, 'Ana Souza');
      expect(a.id, 1);
      expect(AcessoAdmin.fromJson(<String, dynamic>{}).admin, isFalse);
    });
  });

  group('os logs', () {
    test('as chamadas: falha, lentidão e quem chamou', () {
      final p = paginaDeChamadas(
        logsApiJson([
          chamadaJson(1),
          chamadaJson(
            2,
            status: 502,
            duracaoMs: 5100,
            erro: 'provedor fora do ar',
          ),
        ]),
      );
      expect(p.itens, hasLength(2));
      expect(p.itens[0].falhou, isFalse);
      expect(p.itens[0].lenta, isFalse);
      expect(p.itens[1].falhou, isTrue);
      expect(p.itens[1].lenta, isTrue);
      expect(p.itens[1].usuario!.nome, 'Coop. Recicla Norte');
      final registro = RegistroDeLog.de(p.bruto['registro'])!;
      expect(registro.ativo, isTrue);
      expect(registro.gravados, 120);
      expect(registro.retencaoDias, 90);
      expect(registro.descartados, isNull);
    });

    test('registro que não existe ainda vem indisponível', () {
      final p = paginaDeChamadas(logsApiJson([], disponivel: false));
      expect(p.disponivel, isFalse);
      expect(p.motivo, contains('log_requisicao'));
    });

    test('o resumo das 24 h', () {
      final r = ResumoDasChamadas.fromJson(logsApiResumoJson());
      expect(r.horas, hasLength(24));
      expect(r.porHora, hasLength(24));
      expect(r.registradas, 300);
      expect(r.erros4xx, 12);
      expect(r.erros5xx, 3);
      expect(
        r.rotasComMaisErros.first.rota,
        'POST /api/pagamentos/:id/confirmar',
      );
      expect(r.rotasComMaisErros.first.erros, 5);
      expect(
        ResumoDasChamadas.fromJson(
          logsApiResumoJson(disponivel: false),
        ).disponivel,
        isFalse,
      );
    });

    test('tocar numa rota com erros filtra por método, caminho e erros', () {
      final f = filtroDaRota('POST /api/coletas/:id/status');
      expect(f.metodo, 'POST');
      expect(f.rota, '/api/coletas');
      expect(filtroDaRota('GET /api/coletas').rota, '/api/coletas');
      expect(filtroDaRota('GET').rota, '');
    });

    test('erros do navegador: tipo, tom e contagem por tipo', () {
      final p = paginaDeErros(logsNavegadorJson([erroNavegadorJson(1)]));
      expect(p.itens.single.ocorrencias, 3);
      expect(p.itens.single.usuario!.id, 9);
      expect(tipoDeErro('tela').tom, JTone.bad);
      expect(tipoDeErro('rede').tom, JTone.warn);
      expect(tipoDeErro('servico_externo').tom, JTone.info);
      expect(tipoDeErro('novo').rotulo, 'novo');
      final contagem = contagemPorTipo(p.bruto);
      expect(contagem['erro_js']!.registros, 4);
      expect(contagem['erro_js']!.ocorrencias, 9);
      final registro = RegistroDeLog.de(p.bruto['registro'])!;
      expect(registro.gravados, 20);
      expect(registro.descartados, 2);
    });

    test('processos: o rótulo e o tom de cada um', () {
      expect(processosDoPainel, hasLength(11));
      expect(processoDoPainel('pagamento').rotulo, 'Pagamento');
      expect(processoDoPainel('administracao').tom, JTone.bad);
      expect(processoDoPainel('novo').rotulo, 'novo');
    });

    test('processos: páginas por tempo, sem repetir o mesmo evento', () {
      final a = PaginaDeProcessos.fromJson(
        processosJson([
          eventoDeProcessoJson('x:1'),
          eventoDeProcessoJson('x:2', alerta: true, ator: reciclaNorte),
        ], proximoAte: '2026-10-26T13:00:00.000Z'),
      );
      final b = PaginaDeProcessos.fromJson(
        processosJson([
          eventoDeProcessoJson('x:2', alerta: true, ator: reciclaNorte),
          eventoDeProcessoJson('x:3'),
        ]),
      );
      expect(a.proximoAte, '2026-10-26T13:00:00.000Z');
      expect(b.proximoAte, isNull);
      final todos = PaginaDeProcessos.unir([a, b]);
      expect(todos.map((e) => e.chave), ['x:1', 'x:2', 'x:3']);
      expect(todos[1].alerta, isTrue);
      expect(todos[1].ator!.nome, 'Coop. Recicla Norte');
    });

    test('períodos do registro: sem "desde o início" nas chamadas', () {
      expect(periodosDeLog.map((p) => p.chave), [
        '24h',
        '7d',
        '30d',
        '90d',
        'tudo',
      ]);
      expect(periodosDoRegistro.map((p) => p.chave), [
        '24h',
        '7d',
        '30d',
        '90d',
      ]);
      final agora = DateTime.utc(2026, 10, 26, 12);
      expect(
        periodoDeLogPorChave('24h').desde(agora),
        DateTime.utc(2026, 10, 25, 12),
      );
      expect(periodoDeLogPorChave('tudo').desde(agora), isNull);
      expect(periodoDeLogPorChave('xx').chave, '24h');
    });
  });

  group('a auditoria', () {
    test('o resumo do evento: o que mudou, ou o resultado do login', () {
      final muda = EventoDeAuditoria.fromJson(eventoAuditoriaJson(1));
      expect(muda.resumo, 'ativo: true → false');
      expect(muda.alvo, 'usuario #2');
      final login = EventoDeAuditoria.fromJson(
        eventoAuditoriaJson(
          2,
          acao: 'login',
          antes: null,
          depois: {'resultado': 'falha', 'motivo': 'senha_incorreta'},
          falha: true,
        ),
      );
      expect(login.resumo, 'falha · senha incorreta');
      expect(login.falha, isTrue);
      final ok = EventoDeAuditoria.fromJson(
        eventoAuditoriaJson(3, antes: null, depois: {'resultado': 'sucesso'}),
      );
      expect(ok.resumo, 'sucesso');
      final criou = EventoDeAuditoria.fromJson(
        eventoAuditoriaJson(
          4,
          antes: null,
          depois: {'a': 1, 'b': 2, 'c': 3, 'd': 4},
        ),
      );
      expect(criou.resumo, 'a, b, c');
      final nada = EventoDeAuditoria.fromJson(
        eventoAuditoriaJson(5, antes: null, depois: null),
      );
      expect(nada.resumo, '—');
    });

    test('antes e depois: só o que mudou fica marcado', () {
      final e = EventoDeAuditoria.fromJson(eventoAuditoriaJson(1));
      final diff = e.diff;
      expect(diff.vazio, isFalse);
      final ativoAntes = diff.antes.firstWhere((l) => l.chave == 'ativo');
      expect(ativoAntes.valor, 'true');
      expect(ativoAntes.mudou, isTrue);
      final papeis = diff.antes.firstWhere((l) => l.chave == 'papeis');
      expect(papeis.valor, '["gerador"]');
      expect(papeis.mudou, isFalse);
      // O motivo só existe depois.
      expect(diff.antes.any((l) => l.chave == 'motivo'), isFalse);
      final motivo = diff.depois.firstWhere((l) => l.chave == 'motivo');
      expect(motivo.valor, '"teste encerrado"');
      expect(motivo.mudou, isTrue);
    });

    test('evento sem dados não tem diff', () {
      expect(DiffDeAuditoria.de(null, null).vazio, isTrue);
      expect(DiffDeAuditoria.de('texto', 5).vazio, isTrue);
    });

    test('a ação tem tom, e a falha vence', () {
      expect(tomDaAcao('criar'), JTone.ok);
      expect(tomDaAcao('deletar'), JTone.bad);
      expect(tomDaAcao('exportar'), JTone.warn);
      expect(tomDaAcao('logout'), JTone.neutral);
      expect(tomDaAcao('login', falha: true), JTone.bad);
      expect(acoesDeAuditoria, hasLength(10));
    });

    test('o resumo das 24 h', () {
      final r = ResumoDaAuditoria.fromJson(auditoriaResumoJson());
      expect(r.horas, hasLength(24));
      expect(r.eventos, 48);
      expect(r.falhasDeSeguranca, 2);
      expect(r.acoesDeAdministrador, 5);
      expect(r.porAcao['login'], 30);
    });
  });
}
