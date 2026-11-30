import '../../../core/format/datas.dart';

/// As seis categorias em que os 27 tipos de aviso da API se agrupam, as mesmas
/// que a tela de preferências desenha (`api/src/notificacoes/categorias-notificacao.ts`).
enum CategoriaDeAviso {
  negocio('negocio'),
  pagamento('pagamento'),
  transporte('transporte'),
  documento('documento'),
  mensagem('mensagem'),
  sistema('sistema');

  const CategoriaDeAviso(this.chave);

  /// A chave que o servidor usa em `GET/PATCH /preferencias`.
  final String chave;

  static CategoriaDeAviso? daChave(String? chave) {
    for (final c in values) {
      if (c.chave == chave) return c;
    }
    return null;
  }
}

/// O tipo de cada aviso e a categoria dele, **espelho** de
/// `CATEGORIA_POR_TIPO` do servidor (um teste compara os dois arquivos).
///
/// Um tipo que não está aqui (o servidor ganhou um e o app ainda não) aparece
/// com um sino genérico; nunca é jogado numa categoria por palpite.
const Map<String, CategoriaDeAviso> categoriaPorTipoDeAviso = {
  'nova_coleta': CategoriaDeAviso.negocio,
  'coleta_agendada': CategoriaDeAviso.negocio,
  'coleta_em_transito': CategoriaDeAviso.negocio,
  'coleta_finalizada': CategoriaDeAviso.negocio,
  'coleta_cancelada': CategoriaDeAviso.negocio,
  'coleta_expirada': CategoriaDeAviso.negocio,
  'nova_negociacao': CategoriaDeAviso.negocio,
  'negociacao_aceita': CategoriaDeAviso.negocio,
  'negociacao_recusada': CategoriaDeAviso.negocio,
  'proposta_transporte': CategoriaDeAviso.transporte,
  'transporte_aceito': CategoriaDeAviso.transporte,
  'transporte_recusado': CategoriaDeAviso.transporte,
  'compra_aceita': CategoriaDeAviso.negocio,
  'compra_finalizada': CategoriaDeAviso.negocio,
  'rota_atribuida': CategoriaDeAviso.transporte,
  'rota_concluida': CategoriaDeAviso.transporte,
  'mensagem_chat': CategoriaDeAviso.mensagem,
  'alerta_sistema': CategoriaDeAviso.sistema,
  'lembrete': CategoriaDeAviso.sistema,
  'venda_fechada_outro': CategoriaDeAviso.negocio,
  'pagamento_pendente': CategoriaDeAviso.pagamento,
  'pagamento_confirmado': CategoriaDeAviso.pagamento,
  'pagamento_recusado': CategoriaDeAviso.pagamento,
  'pagamento_liberado': CategoriaDeAviso.pagamento,
  'pagamento_estornado': CategoriaDeAviso.pagamento,
  'documento_emitido': CategoriaDeAviso.documento,
  'documento_falhou': CategoriaDeAviso.documento,
};

/// Um aviso da central (`GET /notificacoes`).
class Aviso {
  const Aviso({
    required this.id,
    required this.tipo,
    required this.titulo,
    required this.mensagem,
    required this.lida,
    required this.criadoEm,
    this.dados = const {},
  });

  final int id;
  final String tipo;
  final String titulo;
  final String mensagem;
  final bool lida;

  /// Quando o aviso foi criado, no horário do aparelho.
  final DateTime criadoEm;

  /// O que o servidor guardou junto (a coleta, a proposta, o pagamento…).
  final Map<String, dynamic> dados;

  CategoriaDeAviso? get categoria => categoriaPorTipoDeAviso[tipo];

  /// A coleta de que o aviso fala, quando ele fala de uma.
  int? get coletaId {
    final v = dados['coletaId'];
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  Aviso comoLida() => Aviso(
    id: id,
    tipo: tipo,
    titulo: titulo,
    mensagem: mensagem,
    lida: true,
    criadoEm: criadoEm,
    dados: dados,
  );

  /// Lê uma linha da lista; `null` se não tem o mínimo (id e data) para ser
  /// mostrada.
  static Aviso? tentar(Object? json) {
    if (json is! Map) return null;
    final m = json.cast<String, dynamic>();
    final id = m['id'];
    final criado = m['criadoEm'] is String
        ? DateTime.tryParse(m['criadoEm'] as String)
        : null;
    if (id is! int || criado == null) return null;
    final dados = m['dados'];
    return Aviso(
      id: id,
      tipo: (m['tipo'] as String?) ?? '',
      titulo: ((m['titulo'] as String?) ?? '').trim(),
      mensagem: ((m['mensagem'] as String?) ?? '').trim(),
      lida: m['lida'] == true,
      criadoEm: criado.toLocal(),
      dados: dados is Map ? dados.cast<String, dynamic>() : const {},
    );
  }
}

/// A resposta de `GET /notificacoes`: os últimos 50 avisos e quantos não foram
/// lidos (no servidor, de todos, não só dos 50).
class ListaDeAvisos {
  const ListaDeAvisos({required this.avisos, required this.naoLidas});

  final List<Aviso> avisos;
  final int naoLidas;

  /// `null` se a resposta não tem a forma `{ data: [...], unreadCount }`.
  static ListaDeAvisos? tentar(Object? json) {
    if (json is! Map) return null;
    final lista = json['data'];
    if (lista is! List) return null;
    final avisos = [
      for (final item in lista)
        if (Aviso.tentar(item) case final a?) a,
    ];
    final n = json['unreadCount'];
    return ListaDeAvisos(
      avisos: avisos,
      naoLidas: n is num ? n.toInt() : avisos.where((a) => !a.lida).length,
    );
  }
}

/// Os avisos de um mesmo dia, com o título da seção.
class GrupoDeAvisos {
  const GrupoDeAvisos(this.titulo, this.avisos);

  final String titulo;
  final List<Aviso> avisos;
}

/// Agrupa por dia, do mais recente para o mais antigo: "Hoje", "Ontem" e, dali
/// para trás, o dia por extenso.
List<GrupoDeAvisos> agruparPorDia(List<Aviso> avisos, DateTime agora) {
  final ordenados = [...avisos]
    ..sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
  final grupos = <GrupoDeAvisos>[];
  DateTime? diaAtual;
  var atuais = <Aviso>[];
  void fechar() {
    if (diaAtual == null || atuais.isEmpty) return;
    grupos.add(GrupoDeAvisos(_tituloDoDia(diaAtual, agora), atuais));
  }

  for (final a in ordenados) {
    final dia = soData(a.criadoEm);
    if (diaAtual != dia) {
      fechar();
      diaAtual = dia;
      atuais = [];
    }
    atuais.add(a);
  }
  fechar();
  return grupos;
}

String _tituloDoDia(DateTime dia, DateTime agora) {
  final dias = soData(agora).difference(dia).inDays;
  return switch (dias) {
    0 => 'Hoje',
    1 => 'Ontem',
    _ => diaExtenso(dia),
  };
}

String _dois(int n) => n.toString().padLeft(2, '0');

/// A hora do aviso na linha: "agora", "há 12 min", "09:12" (hoje) ou
/// "22/10 · 16:11".
String horaDoAviso(DateTime criadoEm, DateTime agora) {
  final minutos = agora.difference(criadoEm).inMinutes;
  if (minutos < 1) return 'agora';
  if (minutos < 60 && soData(criadoEm) == soData(agora)) {
    return 'há $minutos min';
  }
  final hora = '${_dois(criadoEm.hour)}:${_dois(criadoEm.minute)}';
  if (soData(criadoEm) == soData(agora)) return hora;
  return '${_dois(criadoEm.day)}/${_dois(criadoEm.month)} · $hora';
}
