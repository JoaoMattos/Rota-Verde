import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/feedback.dart';
import 'package:rota_verde/features/admin/data/anuncios.dart';
import 'package:rota_verde/features/admin/data/pedidos.dart';
import 'package:rota_verde/features/admin/data/secao.dart';
import 'package:rota_verde/features/admin/data/secoes_comuns.dart';

import '../../support/admin_de_mentira.dart';

SecaoAdmin _unica(List<SecaoAdmin> s) {
  expect(s, hasLength(1));
  return s.single;
}

String? _campo(SecaoAdmin s, String rotulo) {
  for (final c in s.campos) {
    if (c.rotulo == rotulo) return c.valor;
  }
  return null;
}

void main() {
  group('o pedido (a compra numerada)', () {
    final d = PedidoDetalhe.fromJson(pedidoDetalheJson());

    test('a situação resume o número, as datas, a origem e o anúncio', () {
      final s = d.situacao;
      expect(s.etiqueta!.texto, 'Aguardando pagamento');
      expect(s.etiqueta!.tom, JTone.warn);
      expect(_campo(s, 'Número'), 'PED-000012');
      expect(_campo(s, 'Encerrado'), 'em andamento');
      expect(_campo(s, 'Origem do preço'), 'Preço fixo aceito');
      final anuncio = s.campos.firstWhere((c) => c.rotulo == 'Anúncio');
      expect(anuncio.valor, '#42');
      expect(anuncio.link, const LinkAdmin(DestinoDoLink.anuncio, 42));
      expect(
        d.subtitulo,
        'Coop. Recicla Norte compra de Plasmar Embalagens · Aparas de PEAD',
      );
    });

    test('tem as nove abas da web, na ordem', () {
      expect(AbaDoPedido.values.map((a) => a.rotulo), [
        'Geral',
        'Vendedor',
        'Comprador',
        'Transporte',
        'Entrega',
        'Pagamento',
        'Comissão',
        'Documentos',
        'Histórico',
      ]);
    });

    test('Geral: valores em reais, negociação e materiais', () {
      final s = d.secoes(AbaDoPedido.geral);
      final dados = s.first;
      expect(_campo(dados, 'Valor do material'), 'R\$ 2.220,50');
      expect(_campo(dados, 'Valor negociado'), 'sem negociação');
      expect(_campo(dados, 'Frete'), 'R\$ 180,00');
      expect(_campo(dados, 'Total cobrado'), 'R\$ 2.422,70');
      expect(_campo(dados, 'Observações'), 'Retirar pelo portão 2.');
      expect(s[1].itens.single.titulo, 'Aparas de PEAD');
      expect(s[1].itens.single.detalhe, contains('estimado 1.200 kg'));
      expect(s[2].itens.single.titulo, 'comprador · R\$ 2.100,00');
      expect(s[2].itens.single.etiqueta!.texto, 'recusada');
    });

    test(
      'Vendedor e Comprador: CPF mascarado, CNPJ inteiro, link da conta',
      () {
        final v = _unica(d.secoes(AbaDoPedido.vendedor));
        expect(_campo(v, 'CNPJ'), '12.345.678/0001-90');
        expect(_campo(v, 'Inscrição estadual'), 'não cadastrada');
        expect(v.campos.first.link, const LinkAdmin(DestinoDoLink.conta, 2));
        final c = _unica(d.secoes(AbaDoPedido.comprador));
        expect(_campo(c, 'CPF'), '***.***.789-00');
        expect(_campo(c, 'Razão social'), isNull);
      },
    );

    test('Transporte: sem transportadora ainda, e o frete aberto', () {
      final s = d.secoes(AbaDoPedido.transporte);
      expect(_campo(s[0], 'Modalidade'), 'Transportadora');
      expect(_campo(s[0], 'Quem transporta'), contains('aguardando aceite'));
      expect(s[1].titulo, 'Transportadora');
      expect(s[1].vazio, contains('Nenhuma transportadora'));
      final frete = s[2].itens.single;
      expect(frete.titulo, 'R\$ 180,00');
      expect(frete.detalhe, contains('Preço fixo'));
      expect(frete.detalhe, contains('ninguém ainda'));
    });

    test('Entrega: janela reservada e confirmada', () {
      final s = _unica(d.secoes(AbaDoPedido.entrega));
      expect(_campo(s, 'Janela reservada'), '29/10/2026 · 08:00–12:00');
      expect(_campo(s, 'Vendedor confirmou o horário'), 'sim');
      expect(_campo(s, 'Recebimento confirmado'), 'ainda não');
    });

    test('Pagamento: a cobrança, o cartão e as transições', () {
      final s = _unica(d.secoes(AbaDoPedido.pagamento));
      expect(s.titulo, 'Cobrança #7');
      expect(s.subtitulo, contains('simulada'));
      expect(s.etiqueta!.texto, 'em_custodia');
      expect(s.etiqueta!.tom, JTone.info);
      expect(_campo(s, 'Total cobrado'), 'R\$ 2.422,70');
      expect(_campo(s, 'Cartão'), 'visa final 4242 · 3x');
      expect(s.itens.map((i) => i.titulo), [
        'criado → aguardando',
        'aguardando → em_custodia',
      ]);
    });

    test('Pagamento sem cobrança diz quando ela aparece', () {
      final sem = PedidoDetalhe.fromJson(
        pedidoDetalheJson(comPagamento: false),
      );
      final s = _unica(sem.secoes(AbaDoPedido.pagamento));
      expect(s.vazio, contains('depois que o vendedor aceita'));
      expect(_unica(sem.secoes(AbaDoPedido.comissao)).campos, isEmpty);
    });

    test('Comissão: a regra e o que foi registrado, sem refazer a conta', () {
      final s = _unica(d.secoes(AbaDoPedido.comissao));
      expect(s.subtitulo, contains('1,0% da compra'));
      expect(_campo(s, 'Total da plataforma'), 'R\$ 46,20');
      expect(_campo(s, 'Líquido do vendedor'), 'R\$ 2.198,30');
      expect(_campo(s, 'Repasse à transportadora'), 'R\$ 178,20');
      expect(
        s.campos.firstWhere((c) => c.rotulo == 'Total da plataforma').tom,
        JTone.ok,
      );
    });

    test('Documentos: baixar só quando há arquivo', () {
      final s = d.secoes(AbaDoPedido.documentos);
      expect(s, hasLength(2));
      expect(s[0].titulo, 'Nota fiscal (NF-e)');
      expect(s[0].aviso, 'Documento simulado, sem valor fiscal.');
      expect(s[0].acoes.map((a) => a.chave), [
        'pdf:31:nfe:s',
        'arquivo:31:nfe:s',
      ]);
      expect(s[0].acoes.map((a) => a.rotulo), [
        'Baixar DANFE (PDF)',
        'Baixar XML',
      ]);
      expect(_campo(s[0], 'Pendências de cadastro'), '1');
      expect(s[1].etiqueta!.tom, JTone.bad);
      expect(s[1].acoes, isEmpty);
      expect(s[1].itens.last.alerta, isTrue);
    });

    test('Histórico: mudanças de status, linha do tempo e chamadas', () {
      final s = d.secoes(AbaDoPedido.historico);
      expect(s[0].itens[0].titulo, 'Pedido aberto: Aguardando agendamento');
      expect(
        s[0].itens[1].titulo,
        'Aguardando agendamento → Aguardando aceite do vendedor',
      );
      // Do mais recente para o mais antigo.
      expect(s[1].itens.first.titulo, 'Pagamento recusado');
      expect(s[1].itens.first.alerta, isTrue);
      expect(s[1].itens.first.detalhe, 'pelo sistema · cartão sem limite');
      expect(s[1].itens.last.link, const LinkAdmin(DestinoDoLink.conta, 9));
      expect(s[2].itens, hasLength(2));
      expect(s[2].itens.last.alerta, isTrue);
      expect(s[2].itens.last.etiqueta!.tom, JTone.bad);
    });

    test('o andamento diz a situação de cada etapa em palavras', () {
      expect(d.fluxo, hasLength(7));
      expect(d.fluxo.first.texto, quando('2026-10-25T12:00:00.000Z'));
      final atual = d.fluxo.firstWhere((e) => e.situacao == 'atual');
      expect(atual.status, 'aguardando_pagamento');
      expect(atual.texto, 'etapa atual');
      expect(d.fluxo.last.texto, 'a fazer');
      const nao = EtapaDoFluxo(
        status: 'x',
        rotulo: 'x',
        situacao: 'nao_se_aplica',
      );
      expect(nao.texto, 'não se aplica');
      const pulada = EtapaDoFluxo(status: 'x', rotulo: 'x', situacao: 'pulada');
      expect(pulada.texto, 'sem registro');
      const cancelada = EtapaDoFluxo(
        status: 'cancelado',
        rotulo: 'Cancelado',
        situacao: 'atual',
      );
      expect(cancelada.cancelada, isTrue);
      expect(cancelada.texto, 'encerrado');
    });

    test('resposta vazia não derruba a leitura', () {
      final vazio = PedidoDetalhe.fromJson(<String, dynamic>{});
      for (final aba in AbaDoPedido.values) {
        expect(vazio.secoes(aba), isNotEmpty);
      }
      expect(vazio.fluxo, isEmpty);
      expect(vazio.numero, 'Pedido');
    });
  });

  group('os botões de baixar documento', () {
    test('a chave leva formato, id, tipo e se é simulado', () {
      final a = AcaoDeDocumento.de('pdf:31:nfe:s')!;
      expect(a.pdf, isTrue);
      expect(a.documentoId, 31);
      expect(a.tipo, 'nfe');
      expect(a.simulado, isTrue);
      expect(
        a.nomeDoArquivo('PED-000012', extensao: 'pdf'),
        'ped-000012-nfe-simulada-31.pdf',
      );
      final m = AcaoDeDocumento.de('arquivo:32:mtr:s')!;
      expect(m.pdf, isFalse);
      expect(
        m.nomeDoArquivo('PED-000012', extensao: 'json'),
        'ped-000012-mtr-simulado-32.json',
      );
      final real = AcaoDeDocumento.de('pdf:5:nfe:r')!;
      expect(real.simulado, isFalse);
      expect(
        real.nomeDoArquivo('PED-000012', extensao: 'pdf'),
        'ped-000012-nfe-5.pdf',
      );
    });

    test('chave estranha não vira ação', () {
      expect(AcaoDeDocumento.de('logs'), isNull);
      expect(AcaoDeDocumento.de('pdf:x:nfe:s'), isNull);
      expect(AcaoDeDocumento.de('apagar:1:nfe:s'), isNull);
      expect(AcaoDeDocumento.de('pdf:1:nfe'), isNull);
    });
  });

  group('a sincronização', () {
    test('conta o que mudou, ou diz que o rastreio está desligado', () {
      final ok = ResultadoDaSincronizacao.fromJson({
        'verificadas': 10,
        'criados': 2,
        'atualizados': 3,
        'encerrados': 1,
        'ativo': true,
      });
      expect(
        ok.mensagem,
        'Sincronizado: 10 compras verificadas, 2 pedidos novos, 3 atualizados, 1 encerrados.',
      );
      final off = ResultadoDaSincronizacao.fromJson({
        'ativo': false,
        'ultimoErro': 'Tabela pedido ausente.',
      });
      expect(off.ativo, isFalse);
      expect(off.mensagem, 'Tabela pedido ausente.');
      expect(
        ResultadoDaSincronizacao.fromJson({'ativo': false}).mensagem,
        'O rastreio de pedidos está desligado.',
      );
    });
  });

  group('o anúncio (a coleta)', () {
    final d = AnuncioDetalhe.fromJson(anuncioDetalheJson());

    test('o resumo mostra as partes, o valor e a conversa', () {
      final s = d.resumo;
      expect(d.titulo, 'Anúncio #42');
      expect(d.subtitulo, 'Aparas de PEAD, Papelão · 1.501 kg');
      expect(s.etiqueta!.texto, 'Negociando');
      expect(_campo(s, 'Valor'), 'R\$ 2.220,50');
      expect(_campo(s, 'Frete'), '—');
      expect(_campo(s, 'Logística'), 'Retirada pelo comprador');
      expect(_campo(s, 'Conversa'), '5 mensagens das partes · 3 do sistema');
      expect(_campo(s, 'Avaliações'), '5/5 de Coop. Recicla Norte');
      expect(s.campos.first.link, const LinkAdmin(DestinoDoLink.conta, 2));
      expect(s.aviso, isNull);
    });

    test('anúncio excluído continua à vista, com o aviso', () {
      final ex = AnuncioDetalhe.fromJson({
        ...anuncioDetalheJson(),
        'resumo': anuncioJson(42, excluida: true),
      });
      expect(ex.excluida, isTrue);
      expect(ex.resumo.aviso, contains('excluído'));
    });

    test('os pedidos do anúncio abrem o detalhe de cada um', () {
      final p = d.pedidos;
      expect(p.subtitulo, '1');
      expect(p.itens.single.titulo, 'PED-000012');
      expect(p.itens.single.link, const LinkAdmin(DestinoDoLink.pedido, 12));
      expect(p.itens.single.etiqueta!.texto, 'Aguardando pagamento');
    });

    test('tem as cinco abas da web', () {
      expect(AbaDoAnuncio.values.map((a) => a.rotulo), [
        'Linha do tempo',
        'Chamadas à API',
        'Dinheiro',
        'Negociação e frete',
        'Documentos',
      ]);
    });

    test('Linha do tempo: a mais recente primeiro', () {
      final s = _unica(d.secoes(AbaDoAnuncio.tempo));
      expect(s.itens.first.titulo, 'Pagamento recusado');
      expect(s.itens.first.alerta, isTrue);
      expect(s.itens.last.titulo, 'Anúncio publicado');
      expect(s.rodape, contains('trilha de auditoria'));
    });

    test('Chamadas: registro ausente é dito, não vira lista vazia', () {
      final s = _unica(d.secoes(AbaDoAnuncio.api));
      expect(s.aviso, startsWith('Registro indisponível.'));
      expect(s.aviso, contains('log_requisicao'));
      expect(s.itens, isEmpty);
    });

    test('Dinheiro: sem transação e com a cobrança recusada', () {
      final s = d.secoes(AbaDoAnuncio.dinheiro);
      expect(s[0].titulo, 'Comissões registradas');
      expect(s[0].campos, isEmpty);
      expect(s[1].etiqueta!.texto, 'recusado');
      expect(s[1].etiqueta!.tom, JTone.bad);
    });

    test('Negociação e frete: propostas, horários e leilão', () {
      final s = d.secoes(AbaDoAnuncio.negociacao);
      expect(s[0].itens.single.titulo, 'Coop. Recicla Norte · R\$ 2.100,00');
      expect(s[0].itens.single.detalhe, startsWith('rodada 1 · respondida'));
      expect(s[1].itens.map((i) => i.etiqueta!.texto), ['reservado', 'livre']);
      expect(s[1].itens.first.titulo, '29/10/2026 · 08:00–12:00');
      expect(
        s[1].itens.first.detalhe,
        'Retirada pelo comprador, Transportadora',
      );
      final frete = s[2].itens.single;
      expect(frete.titulo, 'R\$ 190,00 (proposto)');
      expect(frete.detalhe, 'Leilão · TransLog Express');
      expect(frete.link, const LinkAdmin(DestinoDoLink.conta, 30));
    });

    test('Documentos do anúncio não oferecem download', () {
      final s = _unica(d.secoes(AbaDoAnuncio.documentos));
      expect(s.acoes, isEmpty);
      expect(_campo(s, 'Pendências de cadastro'), '1');
    });
  });

  test('etiquetas de status: tom por situação e texto sempre', () {
    expect(etiquetaDoPedido('concluido').tom, JTone.ok);
    expect(etiquetaDoPedido('cancelado').tom, JTone.bad);
    expect(etiquetaDoPedido('novo').texto, 'novo');
    expect(etiquetaDaColeta('em_transito').texto, 'Em trânsito');
    expect(etiquetaDaColeta(null).texto, '—');
  });
}
