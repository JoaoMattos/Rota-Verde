import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/features/admin/presentation/widgets/admin_widgets.dart';

import 'app_harness.dart';
import 'dispositivos.dart';
import 'servidor_de_mentira.dart';
import 'vendas_de_mentira.dart' show cepDeMentira;

// ===================== partes =====================

Map<String, dynamic> parte(int id, String nome) => {'id': id, 'nome': nome};

final plasmar = parte(2, 'Plasmar Embalagens');
final reciclaNorte = parte(9, 'Coop. Recicla Norte');
final transLog = parte(30, 'TransLog Express');

/// "25/10 09:30" no relógio do aparelho, escrito sem usar o código do app.
String quando(String iso) {
  final d = DateTime.parse(iso).toLocal();
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(d.day)}/${dois(d.month)} ${dois(d.hour)}:${dois(d.minute)}';
}

/// "09:30" no relógio do aparelho.
String horaDe(String iso) {
  final d = DateTime.parse(iso).toLocal();
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(d.hour)}:${dois(d.minute)}';
}

// ===================== pedidos =====================

Map<String, dynamic> pedidoJson(
  int id, {
  String status = 'aguardando_pagamento',
  String rotulo = 'Aguardando pagamento',
  String materiais = 'Aparas de PEAD',
  Object? valorMaterial = 2220.5,
  Object? frete = 180,
  String? logistica = 'terceirizada',
  Map<String, dynamic>? pagamento,
  List<Map<String, dynamic>> documentos = const [],
  Map<String, dynamic>? transportadora,
  String? motivoEncerramento,
}) => {
  'id': id,
  'numero': 'PED-${id.toString().padLeft(6, '0')}',
  'status': status,
  'statusRotulo': rotulo,
  'origem': 'preco_fixo',
  'coletaId': 40 + id,
  'comprador': reciclaNorte,
  'vendedor': plasmar,
  'transportadora': transportadora,
  'logistica': logistica,
  'materiais': materiais,
  'valorMaterial': valorMaterial,
  'frete': frete,
  'pagamento':
      pagamento ?? {'situacao': 'aguardando', 'meio': 'pix', 'valor': 2400.5},
  'documentos': documentos,
  'iniciadoEm': '2026-10-25T12:00:00.000Z',
  'encerradoEm': null,
  'atualizadoEm': '2026-10-25T12:30:00.000Z',
  'motivoEncerramento': motivoEncerramento,
};

Map<String, dynamic> pedidosJson(
  List<Map<String, dynamic>> itens, {
  int? total,
  Map<String, int>? porStatus,
  bool disponivel = true,
  String? motivo,
  int pagina = 1,
}) => {
  'disponivel': disponivel,
  'motivo': motivo,
  'sincronizacao': {'ativo': true, 'ultimoErro': null},
  'pagina': pagina,
  'tamanho': 25,
  'total': total ?? itens.length,
  'porStatus':
      porStatus ??
      {
        'aguardando_agendamento': 0,
        'aguardando_aceite': 1,
        'aguardando_pagamento': 2,
        'aguardando_transportadora': 0,
        'pronto_para_coleta': 0,
        'em_transporte': 1,
        'concluido': 3,
        'cancelado': 0,
      },
  'itens': itens,
};

Map<String, dynamic> eventoDeCobranca(
  String? de,
  String para, {
  String ator = 'comprador',
  String? detalhe,
  String criadoEm = '2026-10-25T12:10:00.000Z',
}) => {
  'id': 1,
  'de': de,
  'para': para,
  'ator': ator,
  'detalhe': detalhe,
  'criadoEm': criadoEm,
};

Map<String, dynamic> cobrancaJson({
  int id = 7,
  String situacao = 'em_custodia',
  String meio = 'credito',
  bool simulado = true,
  List<Map<String, dynamic>>? eventos,
}) => {
  'id': id,
  'meio': meio,
  'situacao': situacao,
  'simulado': simulado,
  'provedor': 'simulado',
  'valorMaterial': 2220.5,
  'valorFrete': 180,
  'comissaoComprador': 22.2,
  'valorTotal': 2422.7,
  'cartao': 'visa final 4242',
  'parcelas': 3,
  'tentativa': 1,
  'motivoRecusa': null,
  'criadoEm': '2026-10-25T12:05:00.000Z',
  'pagoEm': '2026-10-25T12:10:00.000Z',
  'liberadoEm': null,
  'encerradoEm': null,
  'eventos':
      eventos ??
      [
        eventoDeCobranca(null, 'aguardando'),
        eventoDeCobranca('aguardando', 'em_custodia'),
      ],
};

Map<String, dynamic> documentoJson({
  int id = 31,
  String tipo = 'nfe',
  String situacao = 'emitido',
  bool temConteudo = true,
  bool simulado = true,
  List<dynamic>? pendencias,
}) => {
  'id': id,
  'tipo': tipo,
  'situacao': situacao,
  'ambiente': 'simulado',
  'simulado': simulado,
  'aviso': 'Documento simulado, sem valor fiscal.',
  'numero': '000123',
  'serie': '1',
  'chaveAcesso': '3126 1000 0000 0000 0000 5500 1000 0001 2310 0000 1234',
  'motivoRecusa': null,
  'pendencias': pendencias ?? ['razão social'],
  'tentativa': 1,
  'emitidoEm': '2026-10-25T12:11:00.000Z',
  'criadoEm': '2026-10-25T12:10:30.000Z',
  'temConteudo': temConteudo,
  'eventos': [
    eventoDeCobranca(null, 'pendente', ator: 'sistema'),
    eventoDeCobranca('pendente', situacao, ator: 'sistema'),
  ],
};

List<Map<String, dynamic>> fluxoJson({String atual = 'aguardando_pagamento'}) {
  const etapas = [
    ('aguardando_agendamento', 'Aguardando agendamento'),
    ('aguardando_aceite', 'Aguardando aceite do vendedor'),
    ('aguardando_pagamento', 'Aguardando pagamento'),
    ('aguardando_transportadora', 'Aguardando transportadora'),
    ('pronto_para_coleta', 'Pronto para coleta'),
    ('em_transporte', 'Em transporte'),
    ('concluido', 'Concluído'),
  ];
  var passou = true;
  return [
    for (final e in etapas)
      () {
        final situacao = e.$1 == atual
            ? 'atual'
            : (passou ? 'feita' : 'pendente');
        if (e.$1 == atual) passou = false;
        return {
          'status': e.$1,
          'rotulo': e.$2,
          'descricao': 'Descrição de ${e.$2}',
          'situacao': situacao,
          'em': situacao == 'pendente' ? null : '2026-10-25T12:00:00.000Z',
        };
      }(),
  ];
}

Map<String, dynamic> parteDetalhadaJson(
  int id,
  String nome, {
  bool pj = true,
  bool ativo = true,
}) => {
  'id': id,
  'nome': nome,
  'tipoPessoa': pj ? 'Pessoa jurídica' : 'Pessoa física',
  'documento': pj ? '12.345.678/0001-90' : '***.***.789-00',
  'documentoTipo': pj ? 'CNPJ' : 'CPF',
  'email': '${nome.split(' ').first.toLowerCase()}@example.test',
  'telefone': '(31) 99999-0000',
  'endereco': 'Rua das Flores, 100',
  'cidade': 'Belo Horizonte/MG',
  'cep': '30000-000',
  'ativo': ativo,
  'empresa': pj
      ? {
          'id': 5,
          'razaoSocial': '$nome Ltda',
          'nomeFantasia': nome,
          'cnpj': '12.345.678/0001-90',
          'inscricaoEstadual': null,
          'tipo': 'industria',
        }
      : null,
};

Map<String, dynamic> pedidoDetalheJson({
  String status = 'aguardando_pagamento',
  String rotulo = 'Aguardando pagamento',
  bool comPagamento = true,
  List<Map<String, dynamic>>? documentos,
}) => {
  'pedido': {
    'id': 12,
    'numero': 'PED-000012',
    'status': status,
    'statusRotulo': rotulo,
    'statusDescricao': 'O comprador precisa pagar.',
    'origem': 'preco_fixo',
    'origemRotulo': 'Preço fixo aceito',
    'coletaId': 42,
    'iniciadoEm': '2026-10-25T12:00:00.000Z',
    'encerradoEm': null,
    'atualizadoEm': '2026-10-25T12:30:00.000Z',
    'motivoEncerramento': null,
  },
  'fluxo': fluxoJson(atual: status),
  'historico': [
    {
      'id': 1,
      'de': null,
      'deRotulo': null,
      'para': 'aguardando_agendamento',
      'paraRotulo': 'Aguardando agendamento',
      'detalhe': 'Comprador aceitou o preço fixo',
      'em': '2026-10-25T12:00:00.000Z',
    },
    {
      'id': 2,
      'de': 'aguardando_agendamento',
      'deRotulo': 'Aguardando agendamento',
      'para': 'aguardando_aceite',
      'paraRotulo': 'Aguardando aceite do vendedor',
      'detalhe': null,
      'em': '2026-10-25T12:20:00.000Z',
    },
  ],
  'geral': {
    'coletaStatus': 'agendada',
    'modeloPreco': 'fixo',
    'valorMaterial': 2220.5,
    'precoAnunciado': 2220.5,
    'valorNegociado': null,
    'freteAnunciado': 180,
    'freteSugerido': 175,
    'quantidadeEstimada': '1200 kg',
    'materiais': [
      {
        'descricao': 'Aparas de PEAD',
        'categoria': 'plastico',
        'estimadoKg': 1200,
        'realKg': null,
      },
    ],
    'observacoes': 'Retirar pelo portão 2.',
    'anunciadoEm': '2026-10-20T10:00:00.000Z',
    'negociacoes': [
      {
        'id': 3,
        'valor': 2100,
        'status': 'recusada',
        'rodada': 1,
        'proponente': 'comprador',
        'criadoEm': '2026-10-24T10:00:00.000Z',
        'respondidaEm': '2026-10-24T11:00:00.000Z',
      },
    ],
  },
  'vendedor': parteDetalhadaJson(2, 'Plasmar Embalagens'),
  'comprador': parteDetalhadaJson(9, 'Coop. Recicla Norte', pj: false),
  'transporte': {
    'modalidade': 'terceirizada',
    'modalidadeRotulo': 'Transportadora',
    'responsavel': 'Transportadora (aguardando aceite do frete)',
    'transportadora': null,
    'valorFrete': 180,
    'propostas': [
      {
        'id': 4,
        'status': 'aberta',
        'modelo': 'Preço fixo',
        'valor': 180,
        'valorProposto': null,
        'prazo': '2 dias',
        'transportadora': null,
        'criadoEm': '2026-10-25T12:40:00.000Z',
        'respondidaEm': null,
      },
    ],
  },
  'entrega': {
    'janela': {
      'dia': '2026-10-29',
      'inicio': '08:00',
      'fim': '12:00',
      'reservadaEm': '2026-10-25T12:15:00.000Z',
      'confirmada': true,
    },
    'agendadaPara': '2026-10-29T08:00:00.000Z',
    'origem': 'Rua das Flores, 100',
    'destino': null,
    'emTransporteDesde': null,
    'finalizadaEm': null,
    'confirmadaPor': null,
    'fotosDeEntrega': 0,
    'pesoRealKg': null,
    'avaliacoes': [],
  },
  'pagamento': {
    'situacaoAtual': comPagamento ? 'em_custodia' : null,
    'cobrancas': comPagamento ? [cobrancaJson()] : [],
  },
  'comissao': {
    'regra': {'compra': 0.01, 'venda': 0.01, 'transporte': 0.01},
    'transacao': comPagamento
        ? {
            'valorCompra': 2220.5,
            'comissaoComprador': 22.2,
            'comissaoVendedor': 22.2,
            'valorFrete': 180,
            'freteAbsorvidoVendedor': null,
            'comissaoTransporte': 1.8,
            'totalPlataforma': 46.2,
            'liquidoVendedor': 2198.3,
            'repasseTransportadora': 178.2,
            'registradaEm': '2026-10-25T12:10:00.000Z',
          }
        : null,
  },
  'documentos':
      documentos ??
      [
        documentoJson(),
        documentoJson(
          id: 32,
          tipo: 'mtr',
          situacao: 'falhou',
          temConteudo: false,
        ),
      ],
  'linhaDoTempo': [
    {
      'chave': 'a',
      'em': '2026-10-25T12:00:00.000Z',
      'titulo': 'Compra iniciada',
      'detalhe': null,
      'ator': reciclaNorte,
      'severidade': 'normal',
    },
    {
      'chave': 'b',
      'em': '2026-10-25T12:10:00.000Z',
      'titulo': 'Pagamento recusado',
      'detalhe': 'cartão sem limite',
      'ator': null,
      'severidade': 'alerta',
    },
  ],
  'requisicoes': {
    'disponivel': true,
    'motivo': null,
    'itens': [
      {
        'id': 1,
        'em': '2026-10-25T12:10:00.000Z',
        'metodo': 'POST',
        'caminho': '/api/pagamentos/42',
        'status': 201,
        'duracaoMs': 320,
        'erro': null,
        'usuario': reciclaNorte,
      },
      {
        'id': 2,
        'em': '2026-10-25T12:11:00.000Z',
        'metodo': 'POST',
        'caminho': '/api/pagamentos/42/confirmar',
        'status': 502,
        'duracaoMs': 5100,
        'erro': 'provedor fora do ar',
        'usuario': reciclaNorte,
      },
    ],
  },
};

// ===================== anúncios =====================

Map<String, dynamic> anuncioJson(
  int id, {
  String status = 'negociando',
  bool excluida = false,
  Map<String, dynamic>? comprador,
}) => {
  'id': id,
  'status': status,
  'modeloPreco': 'fixo',
  'valor': 2220.5,
  'frete': null,
  'logistica': 'retirada',
  'materiais': 'Aparas de PEAD, Papelão',
  'pesoKg': 1500.5,
  'quantidade': '1500 kg',
  'endereco': 'Rua das Flores, 100',
  'vendedor': plasmar,
  'comprador': comprador,
  'transportadora': null,
  'pagamento': null,
  'documentos': [
    {'tipo': 'nfe', 'situacao': 'emitido'},
  ],
  'propostas': 2,
  'mensagens': 5,
  'criadoEm': '2026-10-20T10:00:00.000Z',
  'atualizadoEm': '2026-10-25T10:00:00.000Z',
  'agendadaPara': null,
  'finalizadaEm': null,
  'canceladaEm': null,
  'excluida': excluida,
};

Map<String, dynamic> anunciosJson(
  List<Map<String, dynamic>> itens, {
  int? total,
  bool disponivel = true,
}) => {
  'pagina': 1,
  'tamanho': 25,
  'total': total ?? itens.length,
  'porStatus': {
    'disponivel': 4,
    'negociando': 2,
    'agendada': 1,
    'em_transito': 0,
    'finalizada': 7,
    'cancelada': 1,
  },
  'itens': itens,
};

Map<String, dynamic> anuncioDetalheJson() => {
  'pedidos': [
    {
      'id': 12,
      'numero': 'PED-000012',
      'status': 'aguardando_pagamento',
      'statusRotulo': 'Aguardando pagamento',
      'comprador': reciclaNorte,
      'iniciadoEm': '2026-10-25T12:00:00.000Z',
      'encerradoEm': null,
    },
  ],
  'resumo': anuncioJson(42, comprador: reciclaNorte),
  'detalhes': {
    'observacoes': null,
    'motivoCancelamento': null,
    'formasPagamentoAnunciadas': null,
    'expiraEm': null,
    'enderecoDestino': null,
    'freteSugerido': null,
    'coordenadas': {'lat': -19.9, 'lng': -43.9},
  },
  'horarios': [
    {
      'id': 1,
      'dia': '2026-10-29',
      'inicio': '08:00',
      'fim': '12:00',
      'modalidades': ['retirada', 'terceirizada'],
      'reservado': true,
      'reservadoPor': 9,
      'reservadoEm': '2026-10-25T12:15:00.000Z',
      'confirmado': true,
    },
    {
      'id': 2,
      'dia': '2026-10-30',
      'inicio': '14:00',
      'fim': '16:00',
      'modalidades': ['retirada'],
      'reservado': false,
      'reservadoPor': null,
      'reservadoEm': null,
      'confirmado': false,
    },
  ],
  'negociacoes': [
    {
      'id': 3,
      'valor': 2100,
      'status': 'recusada',
      'rodada': 1,
      'proponente': reciclaNorte,
      'criadoEm': '2026-10-24T10:00:00.000Z',
      'respondidaEm': '2026-10-24T11:00:00.000Z',
    },
  ],
  'fretes': [
    {
      'id': 4,
      'status': 'aberta',
      'modelo': 'negociavel',
      'valor': null,
      'valorProposto': 190,
      'prazo': '2 dias',
      'transportadora': transLog,
      'criadoEm': '2026-10-25T12:40:00.000Z',
      'respondidaEm': null,
    },
  ],
  'transacao': null,
  'pagamentos': [cobrancaJson(situacao: 'recusado')],
  'documentos': [documentoJson(temConteudo: true)..remove('temConteudo')],
  'conversa': {
    'mensagensDasPartes': 5,
    'mensagensDoSistema': 3,
    'primeira': '2026-10-24T09:00:00.000Z',
    'ultima': '2026-10-25T09:00:00.000Z',
  },
  'avaliacoes': [
    {
      'nota': 5,
      'comentario': 'Ótimo',
      'criadoEm': '2026-10-26T09:00:00.000Z',
      'avaliador': reciclaNorte,
      'avaliado': plasmar,
    },
  ],
  'linhaDoTempo': [
    {
      'chave': 'a',
      'em': '2026-10-20T10:00:00.000Z',
      'titulo': 'Anúncio publicado',
      'detalhe': null,
      'ator': plasmar,
      'severidade': 'normal',
    },
    {
      'chave': 'b',
      'em': '2026-10-25T12:10:00.000Z',
      'titulo': 'Pagamento recusado',
      'detalhe': 'cartão sem limite',
      'ator': reciclaNorte,
      'severidade': 'alerta',
    },
  ],
  'requisicoes': {
    'disponivel': false,
    'motivo': 'A tabela log_requisicao não existe.',
    'itens': [],
  },
};

// ===================== contas =====================

Map<String, dynamic> contaJson(
  int id,
  String nome, {
  List<String> papeis = const ['gerador'],
  bool ativo = true,
  bool excluida = false,
  String? ultimoAcesso = '2026-10-25T12:00:00.000Z',
  String? cidade = 'Belo Horizonte',
}) => {
  'id': id,
  'nome': nome,
  'email': '${nome.split(' ').first.toLowerCase()}@example.test',
  'cpf': '***.***.789-00',
  'cnpj': null,
  'telefone': '(31) 99999-0000',
  'cidade': cidade,
  'estado': 'MG',
  'papeis': papeis,
  'ativo': ativo,
  'excluida': excluida,
  'criadoEm': '2026-09-01T10:00:00.000Z',
  'empresa': null,
  'vendas': 3,
  'compras': 2,
  'fretes': 0,
  'ultimoAcesso': ultimoAcesso,
};

Map<String, dynamic> contasJson(
  List<Map<String, dynamic>> itens, {
  int? total,
}) => {
  'pagina': 1,
  'tamanho': 25,
  'total': total ?? itens.length,
  'totais': {
    'contas': 12,
    'ativas': 10,
    'suspensas': 2,
    'porPapel': {'gerador': 5, 'comprador': 4, 'transportadora': 2, 'admin': 1},
  },
  'itens': itens,
};

Map<String, dynamic> contaDetalheJson({
  int id = 2,
  String nome = 'Plasmar Embalagens',
  List<String> papeis = const ['gerador', 'comprador'],
  bool ativo = true,
}) => {
  'conta': {
    ...contaJson(id, nome, papeis: papeis, ativo: ativo),
    'endereco': 'Rua das Flores, 100',
    'cep': '30000-000',
    'noAppDesde': '2026-09-01T10:00:00.000Z',
    'avaliacaoMedia': 4.5,
    'avaliacoes': 8,
  },
  'consentimentos': [
    {
      'tipo': 'termos',
      'versao': '1.0',
      'aceito': true,
      'aceitoEm': '2026-09-01T10:00:00.000Z',
      'revogadoEm': null,
    },
    {
      'tipo': 'marketing',
      'versao': '1.0',
      'aceito': true,
      'aceitoEm': '2026-09-01T10:00:00.000Z',
      'revogadoEm': '2026-10-01T10:00:00.000Z',
    },
  ],
  'pedidos': [
    {
      'id': 42,
      'status': 'negociando',
      'papel': 'vendedor',
      'materiais': 'Aparas de PEAD',
      'valor': 2220.5,
      'criadoEm': '2026-10-20T10:00:00.000Z',
    },
  ],
  'logins': [
    {
      'id': 1,
      'em': '2026-10-25T12:00:00.000Z',
      'resultado': 'sucesso',
      'motivo': null,
      'ip': '177.1.2.3',
      'navegador': 'Mozilla/5.0',
    },
    {
      'id': 2,
      'em': '2026-10-25T11:00:00.000Z',
      'resultado': 'falha',
      'motivo': 'senha_incorreta',
      'ip': '177.1.2.9',
      'navegador': 'curl/8',
    },
  ],
  'trilha': [
    {
      'id': 1,
      'em': '2026-10-24T10:00:00.000Z',
      'acao': 'atualizar',
      'entidade': 'usuario',
      'entidadeId': id,
      'porEstaConta': false,
      'dadosAntes': {'ativo': true},
      'dadosDepois': {'ativo': false, 'motivo': 'teste encerrado'},
    },
  ],
  'requisicoes': {
    'disponivel': true,
    'itens': [
      {
        'id': 1,
        'em': '2026-10-25T12:10:00.000Z',
        'metodo': 'GET',
        'caminho': '/api/coletas',
        'status': 200,
        'duracaoMs': 80,
        'erro': null,
      },
    ],
  },
};

// ===================== torre, saúde, dinheiro, ajustes =====================

Map<String, dynamic> torreJson({
  int pedidosAtivos = 5,
  double taxaErros = 0.0,
  List<Map<String, dynamic>>? mapa,
  List<Map<String, dynamic>>? eventos,
}) => {
  'geradoEm': '2026-10-26T15:00:10.000Z',
  'contadores': {
    'pedidosAtivos': pedidosAtivos,
    'emTransito': 2,
    'usuariosOnline': 7,
    'requisicoesPorMinuto': 12.4,
    'taxaErros5xx': taxaErros,
    'erros5xx': (taxaErros * 1000).round(),
    'requisicoesNaHora': 1000,
    'p95Ms': 410,
  },
  'porStatus': {
    'disponivel': 3,
    'negociando': 1,
    'agendada': 1,
    'em_transito': 2,
  },
  'mapa':
      mapa ??
      [
        {'id': 1, 'status': 'disponivel', 'lat': -19.92, 'lng': -43.94},
        {'id': 2, 'status': 'disponivel', 'lat': -19.85, 'lng': -43.95},
        {'id': 3, 'status': 'negociando', 'lat': -19.97, 'lng': -43.99},
        {'id': 4, 'status': 'agendada', 'lat': -19.88, 'lng': -43.90},
        {'id': 5, 'status': 'em_transito', 'lat': -19.90, 'lng': -43.96},
        {'id': 6, 'status': 'em_transito', 'lat': null, 'lng': null},
      ],
  'eventos':
      eventos ??
      [
        {
          'em': '2026-10-26T14:58:00.000Z',
          'tipo': 'PAGAMENTO',
          'texto': '#42 · aguardando → em_custodia',
          'severidade': 'normal',
          'coletaId': 42,
        },
        {
          'em': '2026-10-26T14:50:00.000Z',
          'tipo': 'LOGIN_FALHO',
          'texto': 'Falha de login na conta #7',
          'severidade': 'alerta',
          'coletaId': null,
        },
        {
          'em': '2026-10-26T14:40:00.000Z',
          'tipo': 'NOVA_COLETA',
          'texto': 'Coleta #43 publicada',
          'severidade': 'normal',
          'coletaId': 43,
        },
      ],
  'series': {
    'requisicoesPorMinuto': [for (var i = 0; i < 60; i++) (i % 7).toDouble()],
    'erros5xxPorMinuto': [for (var i = 0; i < 60; i++) i == 30 ? 2.0 : 0.0],
    'novosPedidosPorHora': [for (var i = 0; i < 12; i++) (i % 3).toDouble()],
    'pagamentosPorHora': [for (var i = 0; i < 12; i++) (i % 2).toDouble()],
  },
};

Map<String, dynamic> saudeJson() => {
  'geradoEm': '2026-10-26T15:00:00.000Z',
  'api': {
    'estado': 'ok',
    'iniciadoEm': '2026-10-26T10:00:00.000Z',
    'uptimeSegundos': 18000,
    'p95Ms': 410,
    'requisicoesNaHora': 1000,
    'erros5xxNaHora': 3,
    'taxaErros5xx': 0.003,
    'versaoNode': 'v20.11.0',
    'memoriaMb': 180,
    'ambiente': 'production',
    'servico': 'rota-verde-api',
    'commit': 'abc1234',
  },
  'banco': {
    'estado': 'atencao',
    'latenciaMs': 620,
    'tamanhoBytes': 52428800,
    'tabelas': 40,
    'maioresTabelas': [
      {'tabela': 'mensagem', 'bytes': 31457280, 'linhas': 900},
      {'tabela': 'coleta', 'bytes': 10485760, 'linhas': 120},
    ],
    'conexoes': {'abertas': 4, 'maximo': 100},
  },
  'provedores': {
    'pagamento': {
      'provedor': 'simulado',
      'simulado': true,
      'aviso': 'Pagamento simulado.',
      'estado': 'simulado',
    },
    'documento': {
      'provedor': 'simulado',
      'simulado': true,
      'aviso': 'Documentos simulados.',
      'ambiente': 'simulado',
      'estado': 'simulado',
    },
  },
  'documentos24h': {'emitido': 5, 'pendente': 1, 'falhou': 2, 'rejeitado': 0},
  'pagamentos24h': {
    'liberado': 2,
    'em_custodia': 3,
    'expirado': 1,
    'recusado': 1,
    'aguardando': 4,
  },
  'rotasMaisLentas': [
    {
      'rota': 'GET /api/coletas',
      'chamadas': 200,
      'p95Ms': 910.4,
      'taxaErros': 0.05,
    },
    {
      'rota': 'POST /api/auth/login',
      'chamadas': 40,
      'p95Ms': 300,
      'taxaErros': 0,
    },
  ],
  'registroRequisicoes': null,
  'armazenamento': {
    'tabelasComBase64': [
      {'tabela': 'mensagem', 'bytes': 31457280, 'linhas': 900},
    ],
    'bytesComBase64': 41943040,
    'tamanhoTotalBytes': 52428800,
  },
  'observacoes': {
    'metricasPorInstancia':
        'Medidas em memória: zeram a cada deploy ou hibernação e valem só '
        'para esta instância.',
  },
};

Map<String, dynamic> financeiroJson({
  String periodo = '30d',
  bool simulado = true,
  int faixas = 6,
}) => {
  'periodo': periodo,
  'desde': '2026-09-26T00:00:00.000Z',
  'ate': '2026-10-26T00:00:00.000Z',
  'indicadores': {
    'receita': {'valor': 4620.5, 'variacao': 12.5},
    'volume': {'valor': 231000, 'variacao': null},
    'taxa': 2.0,
    'emCustodia': {'valor': 8000, 'quantidade': 3},
    'liberado': {'valor': 120000, 'quantidade': 14},
    'estornado': {'valor': 500, 'quantidade': 1},
    'pixAExpirar': {'valor': 900, 'quantidade': 2},
  },
  'serie': [
    for (var i = 0; i < faixas; i++)
      {
        'inicio': '2026-10-${(i + 1).toString().padLeft(2, '0')}T03:00:00.000Z',
        'fim': '2026-10-${(i + 2).toString().padLeft(2, '0')}T03:00:00.000Z',
        'comprador': 10.0 * (i + 1),
        'vendedor': 10.0 * (i + 1),
        'transporte': 2.0 * i,
        'total': 22.0 * (i + 1) + 2.0 * i,
      },
  ],
  'origemReceita': {'comprador': 2300, 'vendedor': 2300, 'transporte': 20.5},
  'funil': {
    'aguardando': 4,
    'em_custodia': 3,
    'liberado': 14,
    'recusado': 2,
    'expirado': 1,
    'estornado': 1,
    'cancelado': 0,
  },
  'meios': {'pix': 10, 'credito': 8, 'debito': 2},
  'livroRazao': [
    {
      'id': 1,
      'em': '2026-10-26T14:00:00.000Z',
      'coletaId': 42,
      'de': 'aguardando',
      'para': 'em_custodia',
      'ator': 'sistema',
      'valor': 2400.5,
      'detalhe': null,
      'simulado': simulado,
    },
    {
      'id': 2,
      'em': '2026-10-26T13:00:00.000Z',
      'coletaId': 43,
      'de': 'aguardando',
      'para': 'recusado',
      'ator': 'comprador',
      'valor': 500,
      'detalhe': 'cartão sem limite',
      'simulado': simulado,
    },
  ],
};

Map<String, dynamic> ajustesJson() => {
  'regrasFinanceiras': [
    {
      'regra': 'Comissão do comprador, sobre o valor do material',
      'valor': '1%',
    },
    {'regra': 'Comissão do vendedor, sobre o valor do material', 'valor': '1%'},
  ],
  'prazos': [
    {'regra': 'Prazo para o vendedor aceitar a compra', 'valor': '48 h'},
    {'regra': 'Validade do código Pix', 'valor': '30 min'},
  ],
  'limites': [
    {'regra': 'Tamanho máximo de imagem no chat', 'valor': '2 MB'},
  ],
  'registroRequisicoes': {
    'ativo': true,
    'politica': 'Chamadas que mudam algo e erros.',
    'gravarTodas': false,
    'retencaoDias': 90,
    'gravadasDesdeInicio': 10,
    'falhasDesdeInicio': 0,
    'ultimaGravacao': null,
    'ultimoErro': null,
  },
  'administradores': [
    {'id': 1, 'nome': 'Ana Souza', 'email': 'ana@example.test', 'ativo': true},
    {
      'id': 5,
      'nome': 'Pedro Lima',
      'email': 'pedro@example.test',
      'ativo': false,
    },
  ],
  'papeisEditaveis': ['gerador', 'comprador', 'admin'],
  'seguranca': [
    {
      'item': 'JWT_SECRET definido no ambiente',
      'ok': true,
      'detalhe': 'O segredo dos tokens vem do ambiente.',
    },
    {
      'item': 'CORS restrito às origens do Rota Verde',
      'ok': false,
      'detalhe': 'Hoje a API aceita qualquer origem com credenciais.',
    },
  ],
  'ambiente': {
    'nodeEnv': 'production',
    'servico': 'rota-verde-api',
    'commit': 'abc1234',
  },
};

Map<String, dynamic> provedorJson({
  bool simulado = true,
  String nome = 'Simulado',
}) => {
  'provedor': 'simulado',
  'nome': nome,
  'simulado': simulado,
  'aviso': simulado ? 'Nenhum dinheiro real se move.' : 'Provedor real.',
};

Map<String, dynamic> acessoJson() => {
  'admin': true,
  'usuario': {'id': 1, 'nome': 'Ana Souza'},
};

// ===================== logs e auditoria =====================

Map<String, dynamic> chamadaJson(
  int id, {
  String metodo = 'POST',
  String caminho = '/api/pagamentos/42',
  int status = 201,
  int duracaoMs = 320,
  String? erro,
  Map<String, dynamic>? usuario,
  String? entidade = 'pagamento',
  int? entidadeId = 7,
}) => {
  'id': id,
  'em': '2026-10-26T14:30:00.000Z',
  'metodo': metodo,
  'rota': '$metodo /api/pagamentos/:id',
  'caminho': caminho,
  'status': status,
  'duracaoMs': duracaoMs,
  'entidade': entidade,
  'entidadeId': entidadeId,
  'erro': erro,
  'ip': '177.1.2.3',
  'navegador': 'okhttp/4',
  'usuario': usuario ?? reciclaNorte,
};

Map<String, dynamic> logsApiJson(
  List<Map<String, dynamic>> itens, {
  bool disponivel = true,
  int? total,
}) => {
  'disponivel': disponivel,
  'motivo': disponivel ? null : 'A tabela log_requisicao ainda não existe.',
  'registro': {
    'ativo': true,
    'politica': 'Chamadas que mudam algo e erros.',
    'gravarTodas': false,
    'retencaoDias': 90,
    'gravadasDesdeInicio': 120,
    'falhasDesdeInicio': 1,
    'ultimaGravacao': '2026-10-26T14:59:00.000Z',
    'ultimoErro': null,
  },
  'pagina': 1,
  'tamanho': 50,
  'total': total ?? itens.length,
  'itens': itens,
};

Map<String, dynamic> logsApiResumoJson({bool disponivel = true}) => {
  'disponivel': disponivel,
  'horas': [
    for (var i = 0; i < 24; i++)
      DateTime.utc(2026, 10, 25, 15).add(Duration(hours: i)).toIso8601String(),
  ],
  'porHora': [for (var i = 0; i < 24; i++) (i % 5 * 3).toDouble()],
  'errosPorHora': [for (var i = 0; i < 24; i++) (i % 7 == 0 ? 2.0 : 0.0)],
  'totais': {'registradas': 300, 'erros4xx': 12, 'erros5xx': 3},
  'rotasComMaisErros': [
    {'rota': 'POST /api/pagamentos/:id/confirmar', 'erros': 5},
    {'rota': 'GET /api/coletas', 'erros': 2},
  ],
  'registro': {
    'ativo': true,
    'politica': 'Chamadas que mudam algo e erros.',
    'gravarTodas': false,
    'retencaoDias': 90,
    'gravadasDesdeInicio': 120,
    'falhasDesdeInicio': 1,
    'ultimaGravacao': '2026-10-26T14:59:00.000Z',
    'ultimoErro': null,
  },
};

Map<String, dynamic> erroNavegadorJson(
  int id, {
  String tipo = 'erro_js',
  String mensagem = 'TypeError: x.toFixed is not a function',
  int ocorrencias = 3,
}) => {
  'id': id,
  'em': '2026-10-26T14:20:00.000Z',
  'recebidoEm': '2026-10-26T14:20:05.000Z',
  'tipo': tipo,
  'mensagem': mensagem,
  'detalhe': 'at Pagamento (pagamento.js:10)\nat render',
  'url': '/api/pagamentos',
  'metodo': 'POST',
  'status': 500,
  'tela': 'pagamento',
  'pagina': '/#/comprar',
  'versao': '20261024c',
  'ocorrencias': ocorrencias,
  'ip': '177.1.2.3',
  'navegador': 'Chrome 120',
  'usuario': reciclaNorte,
};

Map<String, dynamic> logsNavegadorJson(
  List<Map<String, dynamic>> itens, {
  bool disponivel = true,
}) => {
  'disponivel': disponivel,
  'motivo': disponivel ? null : 'A tabela log_navegador ainda não existe.',
  'registro': {
    'ativo': true,
    'politica': 'Telas que quebram e erros de JavaScript.',
    'retencaoDias': 30,
    'gravadosDesdeInicio': 20,
    'descartadosDesdeInicio': 2,
    'falhasDesdeInicio': 0,
    'ultimaGravacao': '2026-10-26T14:20:05.000Z',
    'ultimoErro': null,
  },
  'tipos': {'erro_js': 'Erro de JavaScript'},
  'porTipo': {
    'erro_js': {'registros': 4, 'ocorrencias': 9},
    'tela': {'registros': 1, 'ocorrencias': 1},
  },
  'pagina': 1,
  'tamanho': 50,
  'total': itens.length,
  'itens': itens,
};

Map<String, dynamic> eventoDeProcessoJson(
  String chave, {
  String processo = 'pagamento',
  String titulo = 'Pagamento em custódia',
  String em = '2026-10-26T14:00:00.000Z',
  bool alerta = false,
  int? coletaId = 42,
  Map<String, dynamic>? ator,
}) => {
  'chave': chave,
  'em': em,
  'processo': processo,
  'tipo': 'x',
  'titulo': titulo,
  'detalhe': alerta ? 'cartão sem limite' : null,
  'coletaId': coletaId,
  'atorId': ator?['id'],
  'ator': ator,
  'severidade': alerta ? 'alerta' : 'normal',
};

Map<String, dynamic> processosJson(
  List<Map<String, dynamic>> itens, {
  String? proximoAte,
}) => {
  'desde': '2026-10-19T00:00:00.000Z',
  'ate': '2026-10-26T15:00:00.000Z',
  'itens': itens,
  'proximoAte': proximoAte,
};

Map<String, dynamic> eventoAuditoriaJson(
  int id, {
  String acao = 'atualizar',
  String entidade = 'usuario',
  int? entidadeId = 2,
  Object? antes = const {
    'ativo': true,
    'papeis': ['gerador'],
  },
  Object? depois = const {
    'ativo': false,
    'papeis': ['gerador'],
    'motivo': 'teste encerrado',
  },
  bool falha = false,
}) => {
  'id': id,
  'em': '2026-10-26T14:10:00.000Z',
  'acao': acao,
  'entidade': entidade,
  'entidadeId': entidadeId,
  'usuario': {'id': 1, 'nome': 'Ana Souza', 'email': 'ana@example.test'},
  'ip': '177.1.2.3',
  'userAgent': 'okhttp/4',
  'dadosAntes': antes,
  'dadosDepois': depois,
  'falha': falha,
};

Map<String, dynamic> auditoriaJson(List<Map<String, dynamic>> itens) => {
  'pagina': 1,
  'tamanho': 25,
  'total': itens.length,
  'itens': itens,
};

Map<String, dynamic> auditoriaResumoJson() => {
  'geradoEm': '2026-10-26T15:00:00.000Z',
  'horas': [
    for (var i = 0; i < 24; i++)
      DateTime.utc(2026, 10, 25, 15).add(Duration(hours: i)).toIso8601String(),
  ],
  'eventosPorHora': [for (var i = 0; i < 24; i++) (i % 4).toDouble()],
  'falhasPorHora': [for (var i = 0; i < 24; i++) (i == 10 ? 1.0 : 0.0)],
  'totais': {'eventos': 48, 'falhasDeSeguranca': 2, 'acoesDeAdministrador': 5},
  'porAcao': {'login': 30, 'atualizar': 10, 'exportar': 1},
};

// ===================== o servidor e a tela =====================

/// Um servidor de mentira com **todas** as rotas do painel respondendo o
/// básico; o teste troca a que quiser.
ServidorDeMentira servidorDoAdmin() {
  final s = ServidorDeMentira();
  s.json('GET admin/acesso', acessoJson());
  s.json('GET admin/torre', torreJson());
  s.json('GET admin/saude', saudeJson());
  s.json('GET admin/ajustes', ajustesJson());
  s.json('GET admin/financeiro', financeiroJson());
  s.json(
    'GET admin/pedidos',
    pedidosJson([
      pedidoJson(12),
      pedidoJson(
        11,
        status: 'em_transporte',
        rotulo: 'Em transporte',
        pagamento: {'situacao': 'em_custodia', 'meio': 'credito', 'valor': 900},
        documentos: [
          {'tipo': 'nfe', 'situacao': 'emitido'},
          {'tipo': 'mtr', 'situacao': 'pendente'},
        ],
        transportadora: transLog,
      ),
    ]),
  );
  s.json('GET admin/pedidos/12', pedidoDetalheJson());
  s.json('GET admin/anuncios', anunciosJson([anuncioJson(42)]));
  s.json('GET admin/anuncios/42', anuncioDetalheJson());
  s.json(
    'GET admin/contas',
    contasJson([
      contaJson(2, 'Plasmar Embalagens', papeis: ['gerador', 'comprador']),
      contaJson(7, 'Marcos Dias', ativo: false, ultimoAcesso: null),
    ]),
  );
  s.json('GET admin/contas/2', contaDetalheJson());
  s.json('GET admin/logs/api', logsApiJson([chamadaJson(1)]));
  s.json('GET admin/logs/api/resumo', logsApiResumoJson());
  s.json('GET admin/logs/navegador', logsNavegadorJson([erroNavegadorJson(1)]));
  s.json(
    'GET admin/logs/processos',
    processosJson([eventoDeProcessoJson('a', ator: reciclaNorte)]),
  );
  s.json('GET admin/auditoria', auditoriaJson([eventoAuditoriaJson(1)]));
  s.json('GET admin/auditoria/resumo', auditoriaResumoJson());
  s.json('GET pagamentos/provedor', provedorJson());
  s.json('GET documentos/provedor', provedorJson(nome: 'Emissor simulado'));
  return s;
}

/// Monta [tela] como administradora (a conta de id 1 está logada) falando com
/// o [servidor] de mentira. Devolve o [Compartilhador] de mentira.
Future<CompartilhadorDeMentira> abrirNoAdmin(
  WidgetTester tester,
  ServidorDeMentira servidor,
  Widget tela, {
  Widget Function(Widget filho)? envolver,
  bool entrar = true,
}) async {
  usarTelaDeCelular(tester);
  final h = entrar
      ? await AppHarness.criar(roles: [UserRole.admin])
      : await AppHarness.criar(entrar: false);
  addTearDown(h.dispose);
  final cliente = servidor.cliente();
  addTearDown(cliente.close);
  final compartilhador = CompartilhadorDeMentira();
  await tester.pumpWidget(
    h.appCom(
      envolver == null ? tela : envolver(tela),
      servicos: AppServices(
        client: cliente,
        auth: h.auth,
        theme: h.theme,
        compartilhador: compartilhador,
        cep: cepDeMentira(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return compartilhador;
}

/// Desmonta as telas: cancela as atualizações que ficaram agendadas.
Future<void> desmontarAdmin(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

/// Toca numa ficha (chip) de uma faixa de fichas: rola a faixa até ela, que é
/// uma lista horizontal e só constrói o que está perto da tela.
Future<void> tocarFicha(
  WidgetTester tester,
  String texto, {
  int faixa = 0,
}) async {
  if (find.byType(FichasDeFiltro).evaluate().length <= faixa) {
    // A faixa fica abaixo do que a lista já construiu: rola até ela.
    await tester.scrollUntilVisible(
      find.byType(FichasDeFiltro),
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  final fichas = find.byType(FichasDeFiltro).at(faixa);
  await tester.ensureVisible(fichas);
  await tester.pumpAndSettle();
  final rolagem = find.descendant(
    of: fichas,
    matching: find.byType(Scrollable),
  );
  final chip = find.descendant(of: fichas, matching: find.text(texto));
  await tester.scrollUntilVisible(chip, 100, scrollable: rolagem);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}
