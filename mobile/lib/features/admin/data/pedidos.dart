import 'dados.dart';
import 'pagina.dart';
import 'secao.dart';
import 'secoes_comuns.dart';

/// Pagamento resumido que a lista mostra ao lado do pedido ou do anúncio.
class PagamentoResumo {
  const PagamentoResumo({required this.situacao, this.meio, this.valor});

  final String situacao;
  final String? meio;
  final num? valor;

  static PagamentoResumo? de(Object? v) {
    final m = mapaDe(v);
    final situacao = textoDe(m['situacao']);
    if (situacao == null) return null;
    return PagamentoResumo(
      situacao: situacao,
      meio: textoDe(m['meio']),
      valor: numeroDe(m['valor']),
    );
  }
}

/// Um documento fiscal na linha da lista (NF-e ou MTR).
class DocumentoResumo {
  const DocumentoResumo({required this.tipo, required this.situacao});

  final String tipo;
  final String situacao;

  String get sigla => tipo == 'nfe' ? 'NF-e' : 'MTR';

  static List<DocumentoResumo> lista(Object? v) => [
    for (final d in listaDe(v))
      DocumentoResumo(
        tipo: textoDe(d['tipo']) ?? '',
        situacao: textoDe(d['situacao']) ?? '',
      ),
  ];
}

/// Uma linha da lista de pedidos (a compra, numerada).
class PedidoResumo {
  const PedidoResumo({
    required this.id,
    required this.numero,
    required this.status,
    this.materiais,
    this.comprador,
    this.vendedor,
    this.transportadora,
    this.logistica,
    this.motivoEncerramento,
    this.valorMaterial,
    this.frete,
    this.pagamento,
    this.documentos = const [],
    this.iniciadoEm,
    this.atualizadoEm,
  });

  final int id;
  final String numero;
  final String status;
  final String? materiais;
  final ParteAdmin? comprador;
  final ParteAdmin? vendedor;
  final ParteAdmin? transportadora;
  final String? logistica;
  final String? motivoEncerramento;
  final num? valorMaterial;
  final num? frete;
  final PagamentoResumo? pagamento;
  final List<DocumentoResumo> documentos;
  final DateTime? iniciadoEm;
  final DateTime? atualizadoEm;

  factory PedidoResumo.fromJson(Map<String, dynamic> j) => PedidoResumo(
    id: inteiroDe(j['id'])!,
    numero: textoDe(j['numero']) ?? 'PED-${j['id']}',
    status: textoDe(j['status']) ?? '',
    materiais: textoDe(j['materiais']),
    comprador: ParteAdmin.de(j['comprador']),
    vendedor: ParteAdmin.de(j['vendedor']),
    transportadora: ParteAdmin.de(j['transportadora']),
    logistica: textoDe(j['logistica']),
    motivoEncerramento: textoDe(j['motivoEncerramento']),
    valorMaterial: numeroDe(j['valorMaterial']),
    frete: numeroDe(j['frete']),
    pagamento: PagamentoResumo.de(j['pagamento']),
    documentos: DocumentoResumo.lista(j['documentos']),
    iniciadoEm: dataDe(j['iniciadoEm']),
    atualizadoEm: dataDe(j['atualizadoEm']),
  );
}

/// As abas do pedido, na ordem da web.
enum AbaDoPedido {
  geral('Geral'),
  vendedor('Vendedor'),
  comprador('Comprador'),
  transporte('Transporte'),
  entrega('Entrega'),
  pagamento('Pagamento'),
  comissao('Comissão'),
  documentos('Documentos'),
  historico('Histórico');

  const AbaDoPedido(this.rotulo);

  final String rotulo;
}

/// Uma etapa do andamento do pedido (feita, atual, a fazer, pulada…).
class EtapaDoFluxo {
  const EtapaDoFluxo({
    required this.status,
    required this.rotulo,
    required this.situacao,
    this.descricao,
    this.em,
  });

  final String status;
  final String rotulo;

  /// `feita`, `atual`, `pendente`, `nao_se_aplica` ou `pulada`.
  final String situacao;
  final String? descricao;
  final DateTime? em;

  bool get cancelada => status == 'cancelado';

  /// O que a etapa diz em palavras (o ícone e a cor nunca são a única pista).
  String get texto => switch (situacao) {
    'feita' => em == null ? 'feita' : dataHora(em),
    'atual' =>
      cancelada ? (em == null ? 'encerrado' : dataHora(em)) : 'etapa atual',
    'pendente' => 'a fazer',
    'nao_se_aplica' => 'não se aplica',
    'pulada' => 'sem registro',
    _ => situacao,
  };

  factory EtapaDoFluxo.fromJson(Map<String, dynamic> j) => EtapaDoFluxo(
    status: textoDe(j['status']) ?? '',
    rotulo: textoDe(j['rotulo']) ?? textoDe(j['status']) ?? '',
    situacao: textoDe(j['situacao']) ?? 'pendente',
    descricao: textoDe(j['descricao']),
    em: dataDe(j['em']),
  );
}

/// `GET /admin/pedidos/:id`: o pedido inteiro, em nove abas.
class PedidoDetalhe {
  PedidoDetalhe._(this._j)
    : fluxo = lerLinhas(_j['fluxo'], EtapaDoFluxo.fromJson);

  final Map<String, dynamic> _j;
  final List<EtapaDoFluxo> fluxo;

  factory PedidoDetalhe.fromJson(Object? resposta) =>
      PedidoDetalhe._(mapaDe(resposta));

  Map<String, dynamic> get _pedido => mapaDe(_j['pedido']);

  String get numero => textoDe(_pedido['numero']) ?? 'Pedido';
  String get status => textoDe(_pedido['status']) ?? '';
  String? get statusDescricao => textoDe(_pedido['statusDescricao']);
  int? get coletaId => inteiroDe(_pedido['coletaId']);
  DateTime? get iniciadoEm => dataDe(_pedido['iniciadoEm']);
  DateTime? get encerradoEm => dataDe(_pedido['encerradoEm']);
  String? get origemRotulo => textoDe(_pedido['origemRotulo']);
  String? get motivoEncerramento => textoDe(_pedido['motivoEncerramento']);

  /// "Coop. Recicla Norte compra de Plasmar · Aparas de PEAD".
  String get subtitulo {
    final comprador = ParteAdmin.de(_j['comprador'])?.nome ?? '?';
    final vendedor = ParteAdmin.de(_j['vendedor'])?.nome ?? '?';
    final materiais = listaDe(
      mapaDe(_j['geral'])['materiais'],
    ).map((m) => textoDe(m['descricao'])).whereType<String>().join(', ');
    return '$comprador compra de $vendedor · '
        '${materiais.isEmpty ? 'sem material' : materiais}';
  }

  /// O resumo do alto da tela, sempre à vista.
  SecaoAdmin get situacao => SecaoAdmin(
    'Situação',
    etiqueta: etiquetaDoPedido(status),
    campos: [
      campo('Número', numero),
      campoData('Iniciado', iniciadoEm),
      campo(
        'Encerrado',
        encerradoEm == null ? 'em andamento' : dataHora(encerradoEm),
      ),
      campo('Origem do preço', origemRotulo),
      if (coletaId != null)
        campo(
          'Anúncio',
          '#$coletaId',
          link: LinkAdmin(DestinoDoLink.anuncio, coletaId!),
        ),
      if (motivoEncerramento != null)
        campo('Motivo do encerramento', motivoEncerramento),
    ],
  );

  List<SecaoAdmin> secoes(AbaDoPedido aba) => switch (aba) {
    AbaDoPedido.geral => _geral(),
    AbaDoPedido.vendedor => [secaoDeParte('Vendedor', _j['vendedor'])],
    AbaDoPedido.comprador => [secaoDeParte('Comprador', _j['comprador'])],
    AbaDoPedido.transporte => _transporte(),
    AbaDoPedido.entrega => _entrega(),
    AbaDoPedido.pagamento => _pagamento(),
    AbaDoPedido.comissao => [
      secaoDeComissao(
        mapaDe(_j['comissao'])['transacao'],
        regra: mapaDe(_j['comissao'])['regra'],
      ),
    ],
    AbaDoPedido.documentos => _documentos(),
    AbaDoPedido.historico => _historico(),
  };

  List<SecaoAdmin> _geral() {
    final g = mapaDe(_j['geral']);
    final transporte = mapaDe(_j['transporte']);
    final cobrancas = listaDe(mapaDe(_j['pagamento'])['cobrancas']);
    final negociacoes = listaDe(g['negociacoes']);
    return [
      SecaoAdmin(
        'Dados da compra',
        campos: [
          campoReais('Valor do material', g['valorMaterial']),
          campo(
            'Preço anunciado',
            g['precoAnunciado'] == null ? null : reais(g['precoAnunciado']),
          ),
          campo(
            'Valor negociado',
            g['valorNegociado'] == null
                ? 'sem negociação'
                : reais(g['valorNegociado']),
          ),
          campoReais('Frete', transporte['valorFrete']),
          campo(
            'Total cobrado',
            cobrancas.isEmpty
                ? 'sem cobrança'
                : reais(cobrancas.last['valorTotal']),
          ),
          campo('Modelo de preço', g['modeloPreco']),
          campo('Quantidade anunciada', g['quantidadeEstimada']),
          campoData('Anunciado em', g['anunciadoEm']),
          campo(
            'Situação do anúncio',
            etiquetaDaColeta(textoDe(g['coletaStatus'])).texto,
          ),
          if (textoDe(g['observacoes']) != null)
            campo('Observações', g['observacoes']),
        ],
      ),
      SecaoAdmin(
        'Materiais',
        vazio: 'Nenhum material.',
        itens: [
          for (final m in listaDe(g['materiais']))
            ItemAdmin(
              textoDe(m['descricao']) ?? 'Material',
              detalhe:
                  '${textoDe(m['categoria']) ?? '—'} · estimado '
                  '${numeroDe(m['estimadoKg']) == null ? '—' : '${numeroBr(m['estimadoKg'])} kg'}'
                  ' · real '
                  '${numeroDe(m['realKg']) == null ? '—' : '${numeroBr(m['realKg'])} kg'}',
            ),
        ],
      ),
      if (negociacoes.isNotEmpty)
        SecaoAdmin(
          'Negociação de preço',
          subtitulo: '${negociacoes.length}',
          itens: [
            for (final n in negociacoes)
              ItemAdmin(
                '${textoDe(n['proponente']) ?? '—'} · ${reais(n['valor'])}',
                detalhe: 'rodada ${textoDe(n['rodada']) ?? '1'}',
                quando: dataHora(n['criadoEm']),
                etiqueta: EtiquetaAdmin(textoDe(n['status']) ?? '—'),
              ),
          ],
        ),
    ];
  }

  List<SecaoAdmin> _transporte() {
    final t = mapaDe(_j['transporte']);
    final propostas = listaDe(t['propostas']);
    return [
      SecaoAdmin(
        'Transporte',
        campos: [
          campo('Modalidade', t['modalidadeRotulo']),
          campo(
            'Quem transporta',
            textoDe(t['responsavel']) ?? 'ainda não definido',
          ),
          campoReais('Valor do frete', t['valorFrete']),
        ],
      ),
      if (t['modalidade'] == 'terceirizada')
        secaoDeParte(
          'Transportadora',
          t['transportadora'],
          vazio: 'Nenhuma transportadora aceitou o frete ainda.',
        ),
      SecaoAdmin(
        'Propostas de frete',
        subtitulo: '${propostas.length}',
        vazio:
            'Nenhum card de frete: só existe na modalidade Transportadora, '
            'depois do pagamento.',
        itens: [
          for (final f in propostas)
            ItemAdmin(
              numeroDe(f['valorProposto']) != null
                  ? '${reais(f['valorProposto'])} (proposto)'
                  : reais(f['valor']),
              detalhe: [
                textoDe(f['modelo']) ?? '—',
                ParteAdmin.de(f['transportadora'])?.nome ?? 'ninguém ainda',
                if (textoDe(f['prazo']) != null) 'prazo ${textoDe(f['prazo'])}',
              ].join(' · '),
              quando: dataHora(f['criadoEm']),
              etiqueta: EtiquetaAdmin(textoDe(f['status']) ?? '—'),
              link: switch (ParteAdmin.de(f['transportadora'])) {
                final p? => LinkAdmin(DestinoDoLink.conta, p.id),
                _ => null,
              },
            ),
        ],
      ),
    ];
  }

  List<SecaoAdmin> _entrega() {
    final e = mapaDe(_j['entrega']);
    final janela = mapaDe(e['janela']);
    final avaliacoes = listaDe(e['avaliacoes']);
    return [
      SecaoAdmin(
        'Entrega',
        campos: [
          campo(
            'Janela reservada',
            janela.isEmpty
                ? 'ainda não reservada'
                : '${diaDaChave(janela['dia'])} · ${textoDe(janela['inicio']) ?? '—'}–${textoDe(janela['fim']) ?? '—'}',
          ),
          campo(
            'Vendedor confirmou o horário',
            janela.isEmpty
                ? null
                : (janela['confirmada'] == true ? 'sim' : 'não'),
          ),
          campoData('Agendada para', e['agendadaPara']),
          campo('Origem (retirada)', e['origem']),
          campo('Destino', e['destino']),
          campoData('Em transporte desde', e['emTransporteDesde']),
          campo(
            'Recebimento confirmado',
            e['finalizadaEm'] == null
                ? 'ainda não'
                : '${dataHora(e['finalizadaEm'])} por ${textoDe(e['confirmadaPor']) ?? '—'}',
          ),
          campo('Fotos do recebimento', numeroBr(e['fotosDeEntrega'])),
          campo(
            'Peso real',
            numeroDe(e['pesoRealKg']) == null
                ? null
                : '${numeroBr(e['pesoRealKg'])} kg',
          ),
        ],
      ),
      if (avaliacoes.isNotEmpty)
        SecaoAdmin(
          'Avaliações',
          itens: [
            for (final a in avaliacoes)
              ItemAdmin(
                '${textoDe(a['nota']) ?? '—'}/5 de ${ParteAdmin.de(a['avaliador'])?.nome ?? '?'}',
                detalhe: textoDe(a['comentario']),
              ),
          ],
        ),
    ];
  }

  List<SecaoAdmin> _pagamento() {
    final cobrancas = listaDe(mapaDe(_j['pagamento'])['cobrancas']);
    if (cobrancas.isEmpty) {
      return const [
        SecaoAdmin(
          'Pagamento',
          vazio:
              'Nenhuma cobrança aberta: o comprador paga depois que o '
              'vendedor aceita a compra.',
        ),
      ];
    }
    return [for (final c in cobrancas) secaoDeCobranca(c)];
  }

  List<SecaoAdmin> _documentos() {
    final docs = listaDe(_j['documentos']);
    if (docs.isEmpty) {
      return const [
        SecaoAdmin(
          'Documentos',
          vazio:
              'Nenhum documento: NF-e e MTR são emitidos quando o pagamento '
              'entra em custódia.',
        ),
      ];
    }
    return [for (final d in docs) secaoDeDocumento(d)];
  }

  List<SecaoAdmin> _historico() => [
    SecaoAdmin(
      'Mudanças de status do pedido',
      vazio: 'Nenhuma mudança registrada.',
      itens: [
        for (final h in listaDe(_j['historico']))
          ItemAdmin(
            textoDe(h['deRotulo']) == null
                ? 'Pedido aberto: ${textoDe(h['paraRotulo']) ?? '—'}'
                : '${textoDe(h['deRotulo'])} → ${textoDe(h['paraRotulo']) ?? '—'}',
            detalhe: textoDe(h['detalhe']),
            quando: dataHora(h['em']),
            alerta: h['para'] == 'cancelado',
          ),
      ],
    ),
    SecaoAdmin(
      'Tudo o que aconteceu na compra',
      subtitulo:
          'negociação, horário, pagamento, frete, documentos, avaliações',
      vazio: 'Nenhum evento no período do pedido.',
      itens: itensDaLinhaDoTempo(_j['linhaDoTempo']),
    ),
    secaoDeRequisicoes(
      _j['requisicoes'],
      titulo: 'Chamadas à API deste pedido',
      vazio: 'Nenhuma chamada registrada no período do pedido.',
    ),
  ];
}

/// O que `POST /admin/pedidos/sincronizar` devolve: quantas compras o servidor
/// conferiu e o que mudou.
class ResultadoDaSincronizacao {
  const ResultadoDaSincronizacao({
    this.verificadas = 0,
    this.criados = 0,
    this.atualizados = 0,
    this.encerrados = 0,
    this.ativo = true,
    this.ultimoErro,
  });

  final int verificadas;
  final int criados;
  final int atualizados;
  final int encerrados;

  /// `false`: o rastreio de pedidos está desligado no servidor.
  final bool ativo;
  final String? ultimoErro;

  factory ResultadoDaSincronizacao.fromJson(Object? resposta) {
    final j = mapaDe(resposta);
    return ResultadoDaSincronizacao(
      verificadas: inteiroDe(j['verificadas']) ?? 0,
      criados: inteiroDe(j['criados']) ?? 0,
      atualizados: inteiroDe(j['atualizados']) ?? 0,
      encerrados: inteiroDe(j['encerrados']) ?? 0,
      ativo: j['ativo'] != false,
      ultimoErro: textoDe(j['ultimoErro']),
    );
  }

  String get mensagem => ativo
      ? 'Sincronizado: $verificadas compras verificadas, $criados pedidos '
            'novos, $atualizados atualizados, $encerrados encerrados.'
      : (ultimoErro ?? 'O rastreio de pedidos está desligado.');
}
