import 'package:flutter/material.dart';

import '../../../core/ui/feedback.dart';
import 'dados.dart';
import 'secao.dart';

/// Peças de seção que pedido, anúncio e conta repetem.

/// A linha de uma cobrança ou de um documento: "de → para", quem fez e quando.
List<ItemAdmin> itensDeEventos(
  Object? eventos, {
  required bool Function(String? para) excecao,
  String primeiro = 'criado',
}) => [
  for (final e in listaDe(eventos))
    ItemAdmin(
      '${textoDe(e['de']) ?? primeiro} → ${textoDe(e['para']) ?? '—'}',
      detalhe: [
        'por ${textoDe(e['ator']) ?? 'sistema'}',
        ?textoDe(e['detalhe']),
      ].join(' · '),
      quando: dataHora(e['criadoEm']),
      alerta: excecao(textoDe(e['para'])),
    ),
];

/// Tudo o que aconteceu (negociação, horário, pagamento, frete, documentos,
/// avaliações), do mais recente para o mais antigo.
List<ItemAdmin> itensDaLinhaDoTempo(
  Object? linha, {
  bool maisRecentePrimeiro = true,
}) {
  final itens = [
    for (final e in listaDe(linha))
      ItemAdmin(
        textoDe(e['titulo']) ?? 'Evento',
        detalhe: [
          ParteAdmin.de(e['ator']) == null
              ? 'pelo sistema'
              : 'por ${ParteAdmin.de(e['ator'])!.nome}',
          ?textoDe(e['detalhe']),
        ].join(' · '),
        quando: dataHora(e['em']),
        alerta: e['severidade'] == 'alerta',
        link: switch (ParteAdmin.de(e['ator'])) {
          final p? => LinkAdmin(DestinoDoLink.conta, p.id),
          _ => null,
        },
      ),
  ];
  return maisRecentePrimeiro ? itens.reversed.toList() : itens;
}

/// As chamadas à API ligadas a um pedido, anúncio ou conta. O registro pode não
/// existir ainda no banco (`disponivel: false`): o painel diz isso, em vez de
/// mostrar uma lista vazia como se não tivesse havido chamada.
SecaoAdmin secaoDeRequisicoes(
  Object? requisicoes, {
  String titulo = 'Chamadas à API',
  String vazio = 'Nenhuma chamada registrada.',
  List<AcaoAdmin> acoes = const [],
}) {
  final r = mapaDe(requisicoes);
  if (r['disponivel'] == false) {
    return SecaoAdmin(
      titulo,
      aviso:
          'Registro indisponível. ${textoDe(r['motivo']) ?? 'A tabela do registro de chamadas ainda não existe no banco.'}',
    );
  }
  return SecaoAdmin(
    titulo,
    vazio: vazio,
    acoes: acoes,
    itens: [
      for (final q in listaDe(r['itens']))
        ItemAdmin(
          '${textoDe(q['metodo']) ?? ''} ${textoDe(q['caminho']) ?? ''}'.trim(),
          detalhe: [
            if (ParteAdmin.de(q['usuario']) != null)
              'por ${ParteAdmin.de(q['usuario'])!.nome}',
            if (numeroDe(q['duracaoMs']) != null)
              '${numeroBr(q['duracaoMs'])} ms',
            ?textoDe(q['erro']),
          ].join(' · '),
          quando: dataHora(q['em']),
          etiqueta: EtiquetaAdmin(
            '${inteiroDe(q['status']) ?? '—'}',
            tomDoStatusHttp(inteiroDe(q['status'])),
          ),
          alerta: (inteiroDe(q['status']) ?? 0) >= 400,
        ),
    ],
  );
}

/// Uma pessoa ou empresa (vendedor, comprador, transportadora) do pedido.
SecaoAdmin secaoDeParte(
  String titulo,
  Object? parte, {
  String vazio = 'Sem dados.',
}) {
  final p = mapaDe(parte);
  if (p.isEmpty) return SecaoAdmin(titulo, vazio: vazio);
  final empresa = mapaDe(p['empresa']);
  final id = inteiroDe(p['id']);
  return SecaoAdmin(
    titulo,
    etiqueta: p['ativo'] == false
        ? const EtiquetaAdmin('suspensa', JTone.bad)
        : null,
    campos: [
      campo(
        'Nome',
        p['nome'],
        link: id == null ? null : LinkAdmin(DestinoDoLink.conta, id),
      ),
      campo('Tipo', p['tipoPessoa']),
      campo(textoDe(p['documentoTipo']) ?? 'Documento', p['documento']),
      if (empresa.isNotEmpty) ...[
        campo('Razão social', empresa['razaoSocial']),
        if (textoDe(empresa['nomeFantasia']) != null)
          campo('Nome fantasia', empresa['nomeFantasia']),
        campo(
          'Inscrição estadual',
          textoDe(empresa['inscricaoEstadual']) ?? 'não cadastrada',
        ),
        campo('Tipo de empresa', empresa['tipo']),
      ],
      campo('E-mail', p['email']),
      campo('Telefone', p['telefone']),
      campo(
        'Endereço',
        [
          ?textoDe(p['endereco']),
          if (textoDe(p['cep']) != null) 'CEP ${textoDe(p['cep'])}',
        ].join(' · '),
      ),
      campo('Cidade', p['cidade']),
      campo('Situação da conta', p['ativo'] == false ? 'suspensa' : 'ativa'),
    ],
  );
}

/// Uma cobrança, com as transições do dinheiro.
SecaoAdmin secaoDeCobranca(Map<String, dynamic> c) {
  final situacao = textoDe(c['situacao']);
  return SecaoAdmin(
    'Cobrança #${textoDe(c['id']) ?? '—'}',
    subtitulo: [
      textoDe(c['meio']) ?? '—',
      'tentativa ${textoDe(c['tentativa']) ?? '1'}',
      if (c['simulado'] == true) 'simulada',
    ].join(' · '),
    etiqueta: EtiquetaAdmin(situacao ?? '—', tomDoPagamento(situacao)),
    campos: [
      campoReais('Material', c['valorMaterial']),
      campoReais('Frete', c['valorFrete']),
      campoReais('Comissão do comprador', c['comissaoComprador']),
      campoReais('Total cobrado', c['valorTotal']),
      if (textoDe(c['cartao']) != null)
        campo(
          'Cartão',
          '${textoDe(c['cartao'])}'
              '${inteiroDe(c['parcelas']) != null ? ' · ${inteiroDe(c['parcelas'])}x' : ''}',
        ),
      campoData('Pago em', c['pagoEm']),
      campoData('Liberado ao vendedor', c['liberadoEm']),
      if (textoDe(c['motivoRecusa']) != null)
        campo('Motivo da recusa', c['motivoRecusa']),
    ],
    itens: itensDeEventos(
      c['eventos'],
      excecao: (s) => situacoesDeExcecao.contains(s),
    ),
  );
}

/// O que um botão de baixar documento pede, lido da chave da [AcaoAdmin]:
/// `pdf:12:nfe:s` (formato, id do documento, tipo, `s`imulado ou `r`eal).
class AcaoDeDocumento {
  const AcaoDeDocumento({
    required this.pdf,
    required this.documentoId,
    required this.tipo,
    required this.simulado,
  });

  final bool pdf;
  final int documentoId;

  /// `nfe` ou `mtr`.
  final String tipo;
  final bool simulado;

  /// O nome do arquivo já diz que um documento simulado não vale.
  String nomeDoArquivo(String numeroDoPedido, {required String extensao}) {
    final marca = simulado ? (tipo == 'nfe' ? '-simulada' : '-simulado') : '';
    return '${numeroDoPedido.toLowerCase()}-$tipo$marca-$documentoId.$extensao';
  }

  static AcaoDeDocumento? de(String chave) {
    final p = chave.split(':');
    if (p.length != 4) return null;
    final id = int.tryParse(p[1]);
    if (id == null || (p[0] != 'pdf' && p[0] != 'arquivo')) return null;
    return AcaoDeDocumento(
      pdf: p[0] == 'pdf',
      documentoId: id,
      tipo: p[2],
      simulado: p[3] == 's',
    );
  }
}

/// Os botões de baixar de um documento: o PDF e o arquivo (XML da NF-e ou JSON
/// do MTR). As chaves seguem [AcaoDeDocumento].
SecaoAdmin secaoDeDocumento(Map<String, dynamic> d) {
  final tipo = textoDe(d['tipo']);
  final nfe = tipo == 'nfe';
  final id = inteiroDe(d['id']);
  final marca = '${nfe ? 'nfe' : 'mtr'}:${d['simulado'] == true ? 's' : 'r'}';
  final situacao = textoDe(d['situacao']);
  final pendencias = d['pendencias'];
  return SecaoAdmin(
    nfe ? 'Nota fiscal (NF-e)' : 'Manifesto de resíduos (MTR)',
    subtitulo:
        '#${id ?? '—'} · ambiente ${textoDe(d['ambiente']) ?? '—'}'
        ' · tentativa ${textoDe(d['tentativa']) ?? '1'}',
    etiqueta: EtiquetaAdmin(situacao ?? '—', tomDoDocumento(situacao)),
    aviso: d['simulado'] == true ? textoDe(d['aviso']) : null,
    campos: [
      campo(
        'Número / série',
        textoDe(d['numero']) == null
            ? null
            : '${textoDe(d['numero'])} / ${textoDe(d['serie']) ?? '—'}',
      ),
      campo('Chave de acesso', d['chaveAcesso']),
      campoData('Emitido em', d['emitidoEm']),
      campo(
        'Pendências de cadastro',
        pendencias is List ? pendencias.length : (inteiroDe(pendencias) ?? 0),
      ),
      if (textoDe(d['motivoRecusa']) != null)
        campo('Motivo', d['motivoRecusa']),
    ],
    itens: itensDeEventos(
      d['eventos'],
      excecao: (s) => s == 'falhou' || s == 'rejeitado',
    ),
    acoes: [
      if (d['temConteudo'] == true && id != null) ...[
        AcaoAdmin(
          'pdf:$id:$marca',
          nfe ? 'Baixar DANFE (PDF)' : 'Baixar MTR (PDF)',
          Icons.picture_as_pdf_rounded,
        ),
        AcaoAdmin(
          'arquivo:$id:$marca',
          nfe ? 'Baixar XML' : 'Baixar JSON',
          Icons.code_rounded,
        ),
      ],
    ],
    vazio: d['temConteudo'] == true ? null : 'A emissão não produziu arquivo.',
  );
}

/// As comissões registradas no fechamento (`transacao`).
SecaoAdmin secaoDeComissao(
  Object? transacao, {
  Object? regra,
  String titulo = 'Comissão da plataforma',
}) {
  final t = mapaDe(transacao);
  final r = mapaDe(regra);
  return SecaoAdmin(
    titulo,
    subtitulo: r.isEmpty
        ? null
        : 'regra: ${percentual(r['compra'])} da compra + '
              '${percentual(r['venda'])} da venda + '
              '${percentual(r['transporte'])} do frete terceirizado',
    vazio: 'A comissão é registrada quando o pagamento entra em custódia.',
    campos: t.isEmpty
        ? const []
        : [
            campoReais('Valor da compra', t['valorCompra']),
            campoReais('Comissão do comprador', t['comissaoComprador']),
            campoReais('Comissão do vendedor', t['comissaoVendedor']),
            campoReais('Frete terceirizado', t['valorFrete']),
            campoReais('Comissão do transporte', t['comissaoTransporte']),
            if (t.containsKey('freteAbsorvidoVendedor'))
              campoReais(
                'Frete bancado pelo vendedor',
                t['freteAbsorvidoVendedor'],
              ),
            campoReais(
              'Total da plataforma',
              t['totalPlataforma'],
              tom: JTone.ok,
            ),
            if (t.containsKey('liquidoVendedor'))
              campoReais('Líquido do vendedor', t['liquidoVendedor']),
            if (t.containsKey('repasseTransportadora'))
              campoReais(
                'Repasse à transportadora',
                t['repasseTransportadora'],
              ),
            if (t.containsKey('registradaEm'))
              campoData('Registrada em', t['registradaEm']),
          ],
  );
}
