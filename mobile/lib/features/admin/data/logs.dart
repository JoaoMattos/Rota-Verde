import '../../../core/ui/feedback.dart';
import 'dados.dart';
import 'pagina.dart';

// ===================== o que o servidor registra =====================

/// O estado do registro (de chamadas ou de erros do navegador): se está
/// gravando, a política e os contadores desde a última partida da API.
class RegistroDeLog {
  const RegistroDeLog({
    this.ativo = true,
    this.politica,
    this.retencaoDias,
    this.gravados = 0,
    this.descartados,
    this.falhas = 0,
    this.ultimaGravacao,
    this.ultimoErro,
  });

  final bool ativo;
  final String? politica;
  final int? retencaoDias;
  final int gravados;

  /// Só o registro do navegador descarta (cota por minuto, envio inválido).
  final int? descartados;
  final int falhas;
  final DateTime? ultimaGravacao;
  final String? ultimoErro;

  static RegistroDeLog? de(Object? v) {
    final j = mapaDe(v);
    if (j.isEmpty) return null;
    return RegistroDeLog(
      ativo: j['ativo'] != false,
      politica: textoDe(j['politica']),
      retencaoDias: inteiroDe(j['retencaoDias']),
      gravados:
          inteiroDe(j['gravadasDesdeInicio']) ??
          inteiroDe(j['gravadosDesdeInicio']) ??
          0,
      descartados: inteiroDe(j['descartadosDesdeInicio']),
      falhas: inteiroDe(j['falhasDesdeInicio']) ?? 0,
      ultimaGravacao: dataDe(j['ultimaGravacao']),
      ultimoErro: textoDe(j['ultimoErro']),
    );
  }
}

// ===================== chamadas à API =====================

/// Os estados que o filtro de chamadas entende (`?status=`).
const situacoesDeChamada = [
  ('', 'Qualquer situação'),
  ('erro', 'Só erros (4xx e 5xx)'),
  ('2xx', '2xx · deu certo'),
  ('4xx', '4xx · recusada'),
  ('5xx', '5xx · falha do servidor'),
  ('401', '401 · sem login'),
  ('403', '403 · sem permissão'),
  ('404', '404 · não encontrado'),
  ('500', '500 · erro interno'),
];

const metodosDeChamada = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'];

/// Sobre o que uma chamada foi (a entidade que o servidor deduz da rota).
const entidadesDeChamada = {
  'coleta': 'Pedido',
  'negociacao': 'Proposta de preço',
  'pagamento': 'Pagamento',
  'documento': 'Documento',
  'mensagem': 'Mensagem',
  'proposta_transporte': 'Frete',
  'usuario': 'Conta',
};

/// Os períodos dos filtros de log. `horas == null` é "desde o início".
class PeriodoDeLog {
  const PeriodoDeLog(this.chave, this.rotulo, this.horas);

  final String chave;
  final String rotulo;
  final int? horas;

  /// O `desde` que a API recebe, ou `null` para "desde o início".
  DateTime? desde(DateTime agora) =>
      horas == null ? null : agora.subtract(Duration(hours: horas!));
}

const periodosDeLog = [
  PeriodoDeLog('24h', 'Últimas 24 horas', 24),
  PeriodoDeLog('7d', 'Últimos 7 dias', 24 * 7),
  PeriodoDeLog('30d', 'Últimos 30 dias', 24 * 30),
  PeriodoDeLog('90d', 'Últimos 90 dias', 24 * 90),
  PeriodoDeLog('tudo', 'Desde o início', null),
];

/// O registro de chamadas guarda 90 dias; "desde o início" não faz sentido.
List<PeriodoDeLog> get periodosDoRegistro => [
  for (final p in periodosDeLog)
    if (p.horas != null) p,
];

PeriodoDeLog periodoDeLogPorChave(String chave) => periodosDeLog.firstWhere(
  (p) => p.chave == chave,
  orElse: () => periodosDeLog.first,
);

/// Uma chamada à API registrada.
class ChamadaDaApi {
  const ChamadaDaApi({
    required this.id,
    required this.em,
    required this.metodo,
    required this.caminho,
    required this.status,
    this.rota,
    this.duracaoMs,
    this.entidade,
    this.entidadeId,
    this.erro,
    this.ip,
    this.navegador,
    this.usuario,
  });

  final int id;
  final DateTime? em;
  final String metodo;
  final String caminho;
  final int status;
  final String? rota;
  final int? duracaoMs;
  final String? entidade;
  final int? entidadeId;
  final String? erro;
  final String? ip;
  final String? navegador;
  final ParteAdmin? usuario;

  bool get falhou => status >= 400;
  bool get lenta => (duracaoMs ?? 0) >= 2000;

  factory ChamadaDaApi.fromJson(Map<String, dynamic> j) => ChamadaDaApi(
    id: inteiroDe(j['id']) ?? 0,
    em: dataDe(j['em']),
    metodo: textoDe(j['metodo']) ?? '',
    caminho: textoDe(j['caminho']) ?? '',
    status: inteiroDe(j['status']) ?? 0,
    rota: textoDe(j['rota']),
    duracaoMs: inteiroDe(j['duracaoMs']),
    entidade: textoDe(j['entidade']),
    entidadeId: inteiroDe(j['entidadeId']),
    erro: textoDe(j['erro']),
    ip: textoDe(j['ip']),
    navegador: textoDe(j['navegador']),
    usuario: ParteAdmin.de(j['usuario']),
  );
}

PaginaAdmin<ChamadaDaApi> paginaDeChamadas(Object? resposta) =>
    PaginaAdmin.fromJson(resposta, ChamadaDaApi.fromJson);

/// `GET /admin/logs/api/resumo`: o histograma das 24 h e as rotas que mais
/// falham.
class ResumoDasChamadas {
  const ResumoDasChamadas({
    required this.disponivel,
    required this.horas,
    required this.porHora,
    required this.errosPorHora,
    required this.registradas,
    required this.erros4xx,
    required this.erros5xx,
    required this.rotasComMaisErros,
    this.registro,
  });

  final bool disponivel;
  final List<DateTime> horas;
  final List<double> porHora;
  final List<double> errosPorHora;
  final int registradas;
  final int erros4xx;
  final int erros5xx;
  final List<({String rota, int erros})> rotasComMaisErros;
  final RegistroDeLog? registro;

  factory ResumoDasChamadas.fromJson(Object? resposta) {
    final j = mapaDe(resposta);
    final t = mapaDe(j['totais']);
    return ResumoDasChamadas(
      disponivel: j['disponivel'] != false,
      horas: [
        for (final h in (j['horas'] is List ? j['horas'] as List : const []))
          ?dataDe(h),
      ],
      porHora: numerosDe(j['porHora']),
      errosPorHora: numerosDe(j['errosPorHora']),
      registradas: inteiroDe(t['registradas']) ?? 0,
      erros4xx: inteiroDe(t['erros4xx']) ?? 0,
      erros5xx: inteiroDe(t['erros5xx']) ?? 0,
      rotasComMaisErros: [
        for (final r in listaDe(j['rotasComMaisErros']))
          (rota: textoDe(r['rota']) ?? '—', erros: inteiroDe(r['erros']) ?? 0),
      ],
      registro: RegistroDeLog.de(j['registro']),
    );
  }
}

/// "POST /api/coletas/:id/status" vira o filtro: método POST, caminho que
/// começa por `/api/coletas`, só erros.
({String metodo, String rota}) filtroDaRota(String rotaComMetodo) {
  final partes = rotaComMetodo.split(' ');
  final caminho = partes.length > 1 ? partes[1] : '';
  return (metodo: partes.first, rota: caminho.split('/:').first);
}

// ===================== erros do navegador =====================

/// Os tipos de erro do navegador: nome, e se quebra a tela (vermelho) ou só
/// atrapalha (âmbar) ou informa.
class TipoDeErro {
  const TipoDeErro(this.rotulo, this.tom);

  final String rotulo;
  final JTone tom;
}

const tiposDeErroDoNavegador = {
  'tela': TipoDeErro('Tela quebrou', JTone.bad),
  'erro_js': TipoDeErro('Erro de JavaScript', JTone.bad),
  'carregamento': TipoDeErro('Componente não carregou', JTone.bad),
  'promessa': TipoDeErro('Promessa sem tratamento', JTone.warn),
  'rede': TipoDeErro('Chamada que não chegou', JTone.warn),
  'servico_externo': TipoDeErro('Serviço externo', JTone.info),
  'recurso': TipoDeErro('Arquivo não carregou', JTone.neutral),
};

TipoDeErro tipoDeErro(String tipo) =>
    tiposDeErroDoNavegador[tipo] ?? TipoDeErro(tipo, JTone.neutral);

class ErroDoNavegador {
  const ErroDoNavegador({
    required this.id,
    required this.em,
    required this.tipo,
    required this.mensagem,
    this.recebidoEm,
    this.detalhe,
    this.url,
    this.metodo,
    this.status,
    this.tela,
    this.pagina,
    this.versao,
    this.ocorrencias = 1,
    this.ip,
    this.navegador,
    this.usuario,
  });

  final int id;

  /// A hora do relógio do aparelho (o servidor corrige se vinha absurda).
  final DateTime? em;
  final DateTime? recebidoEm;
  final String tipo;
  final String mensagem;
  final String? detalhe;
  final String? url;
  final String? metodo;
  final int? status;
  final String? tela;
  final String? pagina;
  final String? versao;
  final int ocorrencias;
  final String? ip;
  final String? navegador;
  final ParteAdmin? usuario;

  factory ErroDoNavegador.fromJson(Map<String, dynamic> j) => ErroDoNavegador(
    id: inteiroDe(j['id']) ?? 0,
    em: dataDe(j['em']),
    recebidoEm: dataDe(j['recebidoEm']),
    tipo: textoDe(j['tipo']) ?? '',
    mensagem: textoDe(j['mensagem']) ?? '',
    detalhe: textoDe(j['detalhe']),
    url: textoDe(j['url']),
    metodo: textoDe(j['metodo']),
    status: inteiroDe(j['status']),
    tela: textoDe(j['tela']),
    pagina: textoDe(j['pagina']),
    versao: textoDe(j['versao']),
    ocorrencias: inteiroDe(j['ocorrencias']) ?? 1,
    ip: textoDe(j['ip']),
    navegador: textoDe(j['navegador']),
    usuario: ParteAdmin.de(j['usuario']),
  );
}

PaginaAdmin<ErroDoNavegador> paginaDeErros(Object? resposta) =>
    PaginaAdmin.fromJson(resposta, ErroDoNavegador.fromJson);

/// Quantos registros (e quantas vezes) há de cada tipo, para as fichas.
Map<String, ({int registros, int ocorrencias})> contagemPorTipo(
  Map<String, dynamic> bruto,
) => {
  for (final e in mapaDe(bruto['porTipo']).entries)
    e.key: (
      registros: inteiroDe(mapaDe(e.value)['registros']) ?? 0,
      ocorrencias: inteiroDe(mapaDe(e.value)['ocorrencias']) ?? 0,
    ),
};

// ===================== processos =====================

/// Os processos da linha do tempo de negócio, com o tom do selo.
class ProcessoDoPainel {
  const ProcessoDoPainel(this.rotulo, this.tom);

  final String rotulo;
  final JTone tom;
}

const processosDoPainel = {
  'cadastro': ProcessoDoPainel('Cadastro', JTone.info),
  'oferta': ProcessoDoPainel('Oferta', JTone.ok),
  'negociacao': ProcessoDoPainel('Negociação', JTone.warn),
  'agendamento': ProcessoDoPainel('Agendamento', JTone.info),
  'compra': ProcessoDoPainel('Compra', JTone.info),
  'pagamento': ProcessoDoPainel('Pagamento', JTone.ok),
  'transporte': ProcessoDoPainel('Transporte', JTone.info),
  'entrega': ProcessoDoPainel('Entrega', JTone.ok),
  'documentos': ProcessoDoPainel('Documentos', JTone.neutral),
  'avaliacao': ProcessoDoPainel('Avaliação', JTone.warn),
  'administracao': ProcessoDoPainel('Administração', JTone.bad),
};

ProcessoDoPainel processoDoPainel(String processo) =>
    processosDoPainel[processo] ?? ProcessoDoPainel(processo, JTone.neutral);

class EventoDeProcesso {
  const EventoDeProcesso({
    required this.chave,
    required this.em,
    required this.processo,
    required this.titulo,
    this.detalhe,
    this.coletaId,
    this.ator,
    this.alerta = false,
  });

  /// Única entre as origens: serve para descartar repetidos entre páginas.
  final String chave;
  final DateTime? em;
  final String processo;
  final String titulo;
  final String? detalhe;
  final int? coletaId;
  final ParteAdmin? ator;
  final bool alerta;

  factory EventoDeProcesso.fromJson(Map<String, dynamic> j) => EventoDeProcesso(
    chave: textoDe(j['chave']) ?? '${j['em']}:${j['titulo']}',
    em: dataDe(j['em']),
    processo: textoDe(j['processo']) ?? '',
    titulo: textoDe(j['titulo']) ?? 'Evento',
    detalhe: textoDe(j['detalhe']),
    coletaId: inteiroDe(j['coletaId']),
    ator: ParteAdmin.de(j['ator']),
    alerta: j['severidade'] == 'alerta',
  );
}

/// Uma página da linha do tempo dos processos. A paginação é por tempo:
/// [proximoAte] é o instante do último item, e a próxima página o pede como
/// `ate`. O mesmo segundo pode repetir, então a [chave] descarta duplicados.
class PaginaDeProcessos {
  const PaginaDeProcessos({required this.itens, this.proximoAte});

  final List<EventoDeProcesso> itens;
  final String? proximoAte;

  factory PaginaDeProcessos.fromJson(Object? resposta) {
    final j = mapaDe(resposta);
    return PaginaDeProcessos(
      itens: lerLinhas(j['itens'], EventoDeProcesso.fromJson),
      proximoAte: textoDe(j['proximoAte']),
    );
  }

  /// Junta esta página com as seguintes, sem repetir evento.
  static List<EventoDeProcesso> unir(Iterable<PaginaDeProcessos> paginas) {
    final vistos = <String>{};
    return [
      for (final p in paginas)
        for (final e in p.itens)
          if (vistos.add(e.chave)) e,
    ];
  }
}
