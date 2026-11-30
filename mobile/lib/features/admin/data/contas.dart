import 'package:flutter/material.dart';

import '../../../core/ui/feedback.dart';
import 'dados.dart';
import 'pagina.dart';
import 'secao.dart';
import 'secoes_comuns.dart';

/// As fichas de filtro da lista de contas: todas, ativas, suspensas e uma por
/// papel (`papel:gerador`).
Map<String, int> fichasDeContas(Map<String, dynamic> j) {
  final t = mapaDe(j['totais']);
  return {
    'todas': inteiroDe(t['contas']) ?? 0,
    'ativas': inteiroDe(t['ativas']) ?? 0,
    'suspensas': inteiroDe(t['suspensas']) ?? 0,
    for (final e in mapaDe(t['porPapel']).entries)
      'papel:${e.key}': inteiroDe(e.value) ?? 0,
  };
}

PaginaAdmin<ContaResumo> paginaDeContas(Object? resposta) =>
    PaginaAdmin.fromJson(
      resposta,
      ContaResumo.fromJson,
      fichas: fichasDeContas,
    );

/// "Gerador, Comprador".
String papeisPorExtenso(List<String> papeis) =>
    papeis.isEmpty ? 'sem papel' : papeis.map(rotuloDoPapel).join(', ');

/// Uma linha da lista de contas.
class ContaResumo {
  const ContaResumo({
    required this.id,
    required this.nome,
    this.email,
    this.cidade,
    this.estado,
    this.papeis = const [],
    this.ativo = true,
    this.excluida = false,
    this.criadoEm,
    this.ultimoAcesso,
    this.vendas = 0,
    this.compras = 0,
    this.fretes = 0,
  });

  final int id;
  final String nome;
  final String? email;
  final String? cidade;
  final String? estado;
  final List<String> papeis;
  final bool ativo;
  final bool excluida;
  final DateTime? criadoEm;
  final DateTime? ultimoAcesso;
  final int vendas;
  final int compras;
  final int fretes;

  bool get ehAdmin => papeis.contains('admin');

  String? get local {
    if (cidade == null) return null;
    return estado == null ? cidade : '$cidade/$estado';
  }

  factory ContaResumo.fromJson(Map<String, dynamic> j) => ContaResumo(
    id: inteiroDe(j['id'])!,
    nome: textoDe(j['nome']) ?? 'Conta #${j['id']}',
    email: textoDe(j['email']),
    cidade: textoDe(j['cidade']),
    estado: textoDe(j['estado']),
    papeis: textosDe(j['papeis']),
    ativo: j['ativo'] != false,
    excluida: j['excluida'] == true,
    criadoEm: dataDe(j['criadoEm']),
    ultimoAcesso: dataDe(j['ultimoAcesso']),
    vendas: inteiroDe(j['vendas']) ?? 0,
    compras: inteiroDe(j['compras']) ?? 0,
    fretes: inteiroDe(j['fretes']) ?? 0,
  );
}

/// As abas da conta, na ordem da web.
enum AbaDaConta {
  pedidos('Anúncios e compras'),
  logins('Entradas'),
  trilha('Trilha'),
  api('Chamadas à API'),
  lgpd('Consentimentos');

  const AbaDaConta(this.rotulo);

  final String rotulo;
}

const _papelNaColeta = {
  'vendedor': 'vendeu',
  'comprador': 'comprou',
  'transportadora': 'transportou',
};

/// `GET /admin/contas/:id`: a conta inteira.
class ContaDetalhe {
  ContaDetalhe._(this._j);

  final Map<String, dynamic> _j;

  factory ContaDetalhe.fromJson(Object? resposta) =>
      ContaDetalhe._(mapaDe(resposta));

  Map<String, dynamic> get _conta => mapaDe(_j['conta']);

  int get id => inteiroDe(_conta['id']) ?? 0;
  String get nome => textoDe(_conta['nome']) ?? 'Conta #$id';
  String? get email => textoDe(_conta['email']);
  bool get ativa => _conta['ativo'] != false;
  bool get excluida => _conta['excluida'] == true;
  List<String> get papeis => textosDe(_conta['papeis']);
  bool get ehAdmin => papeis.contains('admin');

  String get subtitulo => '#$id · ${email ?? 'sem e-mail'}';

  SecaoAdmin get cadastro {
    final empresa = mapaDe(_conta['empresa']);
    final nota = numeroDe(_conta['avaliacaoMedia']);
    final cidade = textoDe(_conta['cidade']);
    final estado = textoDe(_conta['estado']);
    final endereco = textoDe(_conta['endereco']);
    final cep = textoDe(_conta['cep']);
    return SecaoAdmin(
      'Cadastro',
      etiqueta: ativa
          ? const EtiquetaAdmin('ativa', JTone.ok)
          : const EtiquetaAdmin('suspensa', JTone.bad),
      aviso: excluida
          ? 'Conta excluída: continua aqui por rastreabilidade.'
          : null,
      campos: [
        campo('Papéis', papeisPorExtenso(papeis)),
        campo('CPF', _conta['cpf']),
        campo('CNPJ', _conta['cnpj']),
        campo(
          'Empresa',
          empresa.isEmpty
              ? null
              : '${textoDe(empresa['nome']) ?? '—'} (${textoDe(empresa['tipo']) ?? '—'})',
        ),
        campo('Telefone', _conta['telefone']),
        campo(
          'Cidade',
          cidade == null ? null : (estado == null ? cidade : '$cidade/$estado'),
        ),
        campo('Endereço', [?endereco, if (cep != null) 'CEP $cep'].join(' · ')),
        campoData('Conta criada', _conta['criadoEm']),
        campo(
          'Vendas · compras · fretes',
          '${inteiroDe(_conta['vendas']) ?? 0} · '
              '${inteiroDe(_conta['compras']) ?? 0} · '
              '${inteiroDe(_conta['fretes']) ?? 0}',
        ),
        campo(
          'Avaliação recebida',
          nota == null
              ? 'nenhuma'
              : '${nota.toString().replaceFirst('.', ',')} / 5 '
                    '(${inteiroDe(_conta['avaliacoes']) ?? 0})',
        ),
      ],
    );
  }

  List<SecaoAdmin> secoes(AbaDaConta aba) => switch (aba) {
    AbaDaConta.pedidos => [
      SecaoAdmin(
        'Anúncios e compras',
        vazio: 'Nenhum anúncio ou compra com esta conta.',
        rodape:
            'Os 30 mais recentes, por anúncio. Os pedidos numerados de cada '
            'um estão no detalhe do anúncio e na tela Pedidos.',
        itens: [
          for (final p in listaDe(_j['pedidos']))
            if (inteiroDe(p['id']) != null)
              ItemAdmin(
                '#${p['id']} · ${textoDe(p['materiais']) ?? 'sem material'}',
                detalhe:
                    '${_papelNaColeta[textoDe(p['papel'])] ?? textoDe(p['papel']) ?? '—'}'
                    ' · ${reais(p['valor'])}',
                quando: dataHora(p['criadoEm']),
                etiqueta: etiquetaDaColeta(textoDe(p['status'])),
                link: LinkAdmin(DestinoDoLink.anuncio, inteiroDe(p['id'])!),
              ),
        ],
      ),
    ],
    AbaDaConta.logins => [
      SecaoAdmin(
        'Entradas',
        vazio: 'Nenhuma tentativa de entrada registrada.',
        itens: [
          for (final l in listaDe(_j['logins']))
            ItemAdmin(
              textoDe(l['resultado']) == 'sucesso'
                  ? 'Entrou'
                  : 'Não entrou · ${textoDe(l['resultado']) ?? 'falhou'}',
              detalhe: [
                ?textoDe(l['motivo']),
                'IP ${textoDe(l['ip']) ?? '—'}',
                ?textoDe(l['navegador']),
              ].join(' · '),
              quando: dataHora(l['em']),
              alerta:
                  textoDe(l['resultado']) != null &&
                  textoDe(l['resultado']) != 'sucesso',
            ),
        ],
      ),
    ],
    AbaDaConta.trilha => [
      SecaoAdmin(
        'Trilha de auditoria',
        vazio: 'Nada na trilha de auditoria.',
        rodape:
            'As 30 mais recentes, sem as entradas (que estão na aba Entradas). '
            'O antes/depois completo está na tela Auditoria.',
        itens: [
          for (final t in listaDe(_j['trilha']))
            ItemAdmin(
              '${textoDe(t['acao']) ?? '—'} ${textoDe(t['entidade']) ?? ''}'
                      '${inteiroDe(t['entidadeId']) == null ? '' : ' #${t['entidadeId']}'}'
                  .trim(),
              detalhe: [
                t['porEstaConta'] == true
                    ? 'feito por esta conta'
                    : 'feito por outra pessoa sobre esta conta',
                if (textoDe(mapaDe(t['dadosDepois'])['motivo']) != null)
                  'motivo: ${textoDe(mapaDe(t['dadosDepois'])['motivo'])}',
              ].join(' · '),
              quando: dataHora(t['em']),
              alerta: t['acao'] == 'deletar' || t['acao'] == 'cancelar',
            ),
        ],
      ),
    ],
    AbaDaConta.api => [
      secaoDeRequisicoes(
        _j['requisicoes'],
        titulo: 'Chamadas à API desta conta',
        vazio: 'Nenhuma chamada registrada desta conta.',
        acoes: [
          const AcaoAdmin(
            AcaoAdmin.verLogs,
            'Ver todas na tela Logs',
            Icons.terminal_rounded,
          ),
        ],
      ),
    ],
    AbaDaConta.lgpd => [
      SecaoAdmin(
        'Consentimentos (LGPD)',
        vazio: 'Nenhum consentimento registrado.',
        itens: [
          for (final k in listaDe(_j['consentimentos']))
            ItemAdmin(
              textoDe(k['tipo']) ?? 'Consentimento',
              detalhe:
                  'versão ${textoDe(k['versao']) ?? '—'} · aceito em '
                  '${dataHora(k['aceitoEm'])}'
                  '${k['revogadoEm'] == null ? '' : ' · revogado em ${dataHora(k['revogadoEm'])}'}',
              etiqueta: k['revogadoEm'] != null
                  ? const EtiquetaAdmin('revogado', JTone.warn)
                  : k['aceito'] == true
                  ? const EtiquetaAdmin('aceito', JTone.ok)
                  : const EtiquetaAdmin('recusado', JTone.bad),
            ),
        ],
      ),
    ],
  };
}

/// O que a folha de ações da conta deixa fazer, em regras puras. O servidor
/// continua sendo a autoridade (e recusa o que descumprir); aqui só se
/// antecipa o aviso, para a pessoa não digitar um motivo à toa.
class RegrasDeAcoesDaConta {
  const RegrasDeAcoesDaConta({
    required this.papeisAtuais,
    required this.ativa,
    required this.ehVoce,
  });

  final List<String> papeisAtuais;
  final bool ativa;

  /// A conta aberta é a de quem está usando o painel.
  final bool ehVoce;

  static const motivoMinimo = 5;
  static const motivoMaximo = 300;

  static bool motivoValido(String motivo) =>
      motivo.trim().length >= motivoMinimo;

  /// Suspender: não a própria conta, e com motivo.
  bool podeSuspender(String motivo) => ativa && !ehVoce && motivoValido(motivo);

  /// Reativar: não a própria conta (sem motivo).
  bool get podeReativar => !ativa && !ehVoce;

  bool get eraAdmin => papeisAtuais.contains('admin');

  /// Os papéis marcados mudaram em relação aos atuais?
  bool mudou(Set<String> escolhidos) =>
      !(escolhidos.length == papeisAtuais.toSet().length &&
          escolhidos.containsAll(papeisAtuais));

  bool mexeNoAdmin(Set<String> escolhidos) =>
      eraAdmin != escolhidos.contains('admin');

  bool concede(Set<String> escolhidos) =>
      mexeNoAdmin(escolhidos) && escolhidos.contains('admin');

  /// Ninguém retira o próprio acesso de administrador.
  bool get caixaDoAdminTravada => ehVoce && eraAdmin;

  int operacaoMarcados(Set<String> escolhidos) =>
      escolhidos.where((p) => p != 'admin').length;

  /// Por que o botão de salvar os papéis está parado, ou `null` se pode salvar.
  String? motivoDoBloqueio(Set<String> escolhidos, String motivo) {
    if (!mudou(escolhidos)) return null;
    if (operacaoMarcados(escolhidos) == 0) {
      return 'A conta precisa de ao menos um papel de operação.';
    }
    if (concede(escolhidos) && !ativa) {
      return 'Reative a conta antes de conceder acesso de administrador.';
    }
    if (mexeNoAdmin(escolhidos) && !motivoValido(motivo)) {
      return 'Escreva o motivo (5 caracteres ou mais).';
    }
    return null;
  }

  bool podeSalvarPapeis(Set<String> escolhidos, String motivo) =>
      mudou(escolhidos) && motivoDoBloqueio(escolhidos, motivo) == null;

  /// Os papéis a enviar: os de operação na ordem de sempre e `admin` no fim.
  List<String> papeisParaEnviar(Set<String> escolhidos) => [
    for (final p in papeisDeOperacao)
      if (escolhidos.contains(p)) p,
    if (escolhidos.contains('admin')) 'admin',
  ];

  /// O que o servidor fez, em palavras, depois de salvar.
  String resultadoDosPapeis(Set<String> escolhidos) {
    if (!mexeNoAdmin(escolhidos)) {
      return 'Papéis atualizados. O menu muda no próximo login da pessoa.';
    }
    return concede(escolhidos)
        ? 'Acesso de administrador concedido. O painel aparece no próximo '
              'login da pessoa.'
        : 'Acesso de administrador retirado. Vale já na próxima ação da '
              'pessoa.';
  }
}
