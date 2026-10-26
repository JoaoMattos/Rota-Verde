import 'dados.dart';
import 'pedidos.dart';
import 'secao.dart';
import 'secoes_comuns.dart';

/// Uma linha da lista de anúncios (a coleta: a oferta de resíduo).
class AnuncioResumo {
  const AnuncioResumo({
    required this.id,
    required this.status,
    this.modeloPreco,
    this.valor,
    this.frete,
    this.logistica,
    this.materiais,
    this.pesoKg,
    this.endereco,
    this.vendedor,
    this.comprador,
    this.transportadora,
    this.pagamento,
    this.documentos = const [],
    this.propostas = 0,
    this.mensagens = 0,
    this.criadoEm,
    this.excluida = false,
  });

  final int id;
  final String status;
  final String? modeloPreco;
  final num? valor;
  final num? frete;
  final String? logistica;
  final String? materiais;
  final num? pesoKg;
  final String? endereco;
  final ParteAdmin? vendedor;
  final ParteAdmin? comprador;
  final ParteAdmin? transportadora;
  final PagamentoResumo? pagamento;
  final List<DocumentoResumo> documentos;
  final int propostas;
  final int mensagens;
  final DateTime? criadoEm;
  final bool excluida;

  factory AnuncioResumo.fromJson(Map<String, dynamic> j) => AnuncioResumo(
    id: inteiroDe(j['id'])!,
    status: textoDe(j['status']) ?? '',
    modeloPreco: textoDe(j['modeloPreco']),
    valor: numeroDe(j['valor']),
    frete: numeroDe(j['frete']),
    logistica: textoDe(j['logistica']),
    materiais: textoDe(j['materiais']),
    pesoKg: numeroDe(j['pesoKg']),
    endereco: textoDe(j['endereco']),
    vendedor: ParteAdmin.de(j['vendedor']),
    comprador: ParteAdmin.de(j['comprador']),
    transportadora: ParteAdmin.de(j['transportadora']),
    pagamento: PagamentoResumo.de(j['pagamento']),
    documentos: DocumentoResumo.lista(j['documentos']),
    propostas: inteiroDe(j['propostas']) ?? 0,
    mensagens: inteiroDe(j['mensagens']) ?? 0,
    criadoEm: dataDe(j['criadoEm']),
    excluida: j['excluida'] == true,
  );
}

/// As abas do anúncio, na ordem da web.
enum AbaDoAnuncio {
  tempo('Linha do tempo'),
  api('Chamadas à API'),
  dinheiro('Dinheiro'),
  negociacao('Negociação e frete'),
  documentos('Documentos');

  const AbaDoAnuncio(this.rotulo);

  final String rotulo;
}

/// `GET /admin/anuncios/:id`: o anúncio inteiro.
class AnuncioDetalhe {
  AnuncioDetalhe._(this._j);

  final Map<String, dynamic> _j;

  factory AnuncioDetalhe.fromJson(Object? resposta) =>
      AnuncioDetalhe._(mapaDe(resposta));

  Map<String, dynamic> get _resumo => mapaDe(_j['resumo']);
  Map<String, dynamic> get _detalhes => mapaDe(_j['detalhes']);

  int? get id => inteiroDe(_resumo['id']);
  String get status => textoDe(_resumo['status']) ?? '';
  bool get excluida => _resumo['excluida'] == true;
  String get titulo => 'Anúncio #${id ?? '—'}';

  /// "Aparas de PEAD · 1.200 kg".
  String get subtitulo {
    final materiais = textoDe(_resumo['materiais']) ?? 'sem material';
    final peso = numeroDe(_resumo['pesoKg']);
    return peso == null ? materiais : '$materiais · ${numeroBr(peso)} kg';
  }

  SecaoAdmin get resumo {
    final conversa = mapaDe(_j['conversa']);
    final avaliacoes = listaDe(_j['avaliacoes']);
    return SecaoAdmin(
      'Resumo',
      etiqueta: etiquetaDaColeta(status),
      aviso: excluida
          ? 'Anúncio excluído pelo vendedor. Continua aqui para manter a '
                'rastreabilidade.'
          : null,
      campos: [
        campoConta('Vendedor', _resumo['vendedor']),
        campoConta(
          'Comprador',
          _resumo['comprador'],
          vazio: 'ainda sem comprador',
        ),
        campoConta('Transportadora', _resumo['transportadora']),
        campoReais('Valor', _resumo['valor']),
        campo(
          'Frete',
          _resumo['frete'] == null ? null : reais(_resumo['frete']),
        ),
        campo('Logística', modalidades[textoDe(_resumo['logistica'])]),
        campo('Modelo de preço', _resumo['modeloPreco']),
        campo('Endereço de origem', _resumo['endereco']),
        campoData('Criado', _resumo['criadoEm']),
        campoData('Agendado para', _resumo['agendadaPara']),
        campoData('Finalizado', _resumo['finalizadaEm']),
        campoData('Cancelado', _resumo['canceladaEm']),
        if (textoDe(_detalhes['motivoCancelamento']) != null)
          campo('Motivo do cancelamento', _detalhes['motivoCancelamento']),
        campo(
          'Conversa',
          '${numeroBr(conversa['mensagensDasPartes'] ?? 0)} mensagens das '
              'partes · ${numeroBr(conversa['mensagensDoSistema'] ?? 0)} do '
              'sistema',
        ),
        if (avaliacoes.isNotEmpty)
          campo(
            'Avaliações',
            avaliacoes
                .map(
                  (a) =>
                      '${textoDe(a['nota']) ?? '—'}/5 de '
                      '${ParteAdmin.de(a['avaliador'])?.nome ?? '?'}',
                )
                .join(' · '),
          ),
      ],
    );
  }

  /// As compras que nasceram deste anúncio (ele volta ao mercado quando uma
  /// compra é desfeita, então pode ter várias).
  SecaoAdmin get pedidos {
    final lista = listaDe(_j['pedidos']);
    return SecaoAdmin(
      'Pedidos deste anúncio',
      subtitulo: '${lista.length}',
      vazio: 'Nenhuma compra fechada neste anúncio.',
      itens: [
        for (final p in lista)
          if (inteiroDe(p['id']) != null)
            ItemAdmin(
              textoDe(p['numero']) ?? 'Pedido ${p['id']}',
              detalhe:
                  '${ParteAdmin.de(p['comprador'])?.nome ?? '—'} · desde '
                  '${dataHora(p['iniciadoEm'])}',
              etiqueta: etiquetaDoPedido(textoDe(p['status'])),
              link: LinkAdmin(DestinoDoLink.pedido, inteiroDe(p['id'])!),
            ),
      ],
    );
  }

  List<SecaoAdmin> secoes(AbaDoAnuncio aba) => switch (aba) {
    AbaDoAnuncio.tempo => [
      SecaoAdmin(
        'Linha do tempo',
        subtitulo: 'do mais recente para o mais antigo',
        vazio: 'Nenhum evento registrado.',
        itens: itensDaLinhaDoTempo(_j['linhaDoTempo']),
        rodape:
            'Montada a partir das tabelas de cada processo (coleta, '
            'negociação, reserva de horário, pagamento, frete, documento, '
            'avaliação e trilha de auditoria).',
      ),
    ],
    AbaDoAnuncio.api => [
      secaoDeRequisicoes(
        _j['requisicoes'],
        titulo: 'Chamadas à API deste anúncio',
        vazio:
            'Nenhuma chamada registrada para este anúncio. O registro só '
            'existe a partir da migração de 22/10/2026.',
      ),
    ],
    AbaDoAnuncio.dinheiro => _dinheiro(),
    AbaDoAnuncio.negociacao => _negociacao(),
    AbaDoAnuncio.documentos => _documentos(),
  };

  List<SecaoAdmin> _dinheiro() {
    final cobrancas = listaDe(_j['pagamentos']);
    return [
      secaoDeComissao(_j['transacao'], titulo: 'Comissões registradas'),
      if (cobrancas.isEmpty)
        const SecaoAdmin('Cobranças', vazio: 'Nenhuma cobrança criada.')
      else
        for (final c in cobrancas) secaoDeCobranca(c),
    ];
  }

  List<SecaoAdmin> _negociacao() {
    final negociacoes = listaDe(_j['negociacoes']);
    final horarios = listaDe(_j['horarios']);
    final fretes = listaDe(_j['fretes']);
    return [
      SecaoAdmin(
        'Propostas de preço',
        subtitulo: '${negociacoes.length}',
        vazio: 'Nenhuma proposta.',
        itens: [
          for (final n in negociacoes)
            ItemAdmin(
              '${ParteAdmin.de(n['proponente'])?.nome ?? '—'} · '
              '${reais(n['valor'])}',
              detalhe:
                  'rodada ${textoDe(n['rodada']) ?? '1'}'
                  '${n['respondidaEm'] == null ? '' : ' · respondida ${dataHora(n['respondidaEm'])}'}',
              quando: dataHora(n['criadoEm']),
              etiqueta: EtiquetaAdmin(textoDe(n['status']) ?? '—'),
              link: switch (ParteAdmin.de(n['proponente'])) {
                final p? => LinkAdmin(DestinoDoLink.conta, p.id),
                _ => null,
              },
            ),
        ],
      ),
      SecaoAdmin(
        'Horários oferecidos',
        vazio: 'Nenhum horário cadastrado.',
        itens: [
          for (final h in horarios)
            ItemAdmin(
              '${diaDaChave(h['dia'])} · ${textoDe(h['inicio']) ?? '—'}–${textoDe(h['fim']) ?? '—'}',
              detalhe: textosDe(
                h['modalidades'],
              ).map((m) => modalidades[m] ?? m).join(', '),
              quando: h['reservado'] == true
                  ? 'reservado em ${dataHora(h['reservadoEm'])}'
                  : null,
              etiqueta: EtiquetaAdmin(
                h['reservado'] == true ? 'reservado' : 'livre',
              ),
            ),
        ],
      ),
      SecaoAdmin(
        'Fretes',
        vazio: 'Nenhum frete aberto (só existe na modalidade Transportadora).',
        itens: [
          for (final f in fretes)
            ItemAdmin(
              numeroDe(f['valorProposto']) != null
                  ? '${reais(f['valorProposto'])} (proposto)'
                  : (numeroDe(f['valor']) != null ? reais(f['valor']) : '—'),
              detalhe: [
                textoDe(f['modelo']) == 'negociavel' ? 'Leilão' : 'Preço fixo',
                ParteAdmin.de(f['transportadora'])?.nome ?? 'ninguém ainda',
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

  List<SecaoAdmin> _documentos() {
    final docs = listaDe(_j['documentos']);
    if (docs.isEmpty) {
      return const [
        SecaoAdmin(
          'Documentos',
          vazio:
              'Nenhum documento: eles são emitidos quando o pagamento entra '
              'em custódia.',
        ),
      ];
    }
    return [for (final d in docs) secaoDeDocumento(d)];
  }
}
