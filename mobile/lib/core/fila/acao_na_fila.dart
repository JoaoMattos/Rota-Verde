import 'dart:convert';

/// O que pode esperar na fila quando falta sinal.
///
/// A regra para entrar aqui é estreita de propósito: só o que **pode esperar
/// sem enganar ninguém** e **não depende do estado atual do servidor para
/// fazer sentido**. Pagar, aceitar uma compra, escolher data ou enviar proposta
/// ficam de fora: dependem de prazo, de horário livre ou de preço, e um envio
/// atrasado mostraria à pessoa uma coisa e faria outra.
enum TipoDeAcao {
  /// Uma mensagem do chat (com ou sem imagem). Só entra na fila se o servidor
  /// reconhece o código único por ação: sem ele, um reenvio duplicaria a
  /// mensagem.
  mensagem('mensagem', 'Mensagem'),

  /// O comprador confirma o recebimento, com a foto. O servidor recusa repetir.
  confirmarRecebimento('confirmar_recebimento', 'Confirmar recebimento'),

  /// A carga sai (vendedor ou transportadora). O servidor recusa repetir.
  iniciarViagem('iniciar_viagem', 'Iniciar viagem');

  const TipoDeAcao(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  static TipoDeAcao? doCodigo(Object? codigo) {
    for (final t in values) {
      if (t.codigo == codigo) return t;
    }
    return null;
  }
}

/// Em que ponto está uma ação da fila.
enum EstadoDaAcao {
  /// Esperando a conexão (ou a vez).
  naFila('na_fila'),

  /// Sendo enviada agora.
  enviando('enviando'),

  /// O servidor recusou: não adianta reenviar sem a pessoa decidir (tentar de
  /// novo ou descartar). O motivo fica em [AcaoNaFila.motivo].
  falhou('falhou');

  const EstadoDaAcao(this.codigo);

  final String codigo;

  static EstadoDaAcao? doCodigo(Object? codigo) {
    for (final e in values) {
      if (e.codigo == codigo) return e;
    }
    return null;
  }
}

/// Uma ação guardada no aparelho, à espera de ir ao servidor.
///
/// Guarda a **requisição inteira** (método, caminho e corpo): o que sai é
/// exatamente o que foi guardado, sem recalcular nada. O [id] é o código único
/// da ação: vai no cabeçalho `Idempotency-Key`, então um reenvio depois de a
/// conexão cair no meio não repete a operação.
class AcaoNaFila {
  const AcaoNaFila({
    required this.id,
    required this.usuarioId,
    required this.tipo,
    required this.coletaId,
    required this.titulo,
    required this.detalhe,
    required this.metodo,
    required this.caminho,
    required this.corpo,
    required this.criadaEm,
    this.estado = EstadoDaAcao.naFila,
    this.tentativas = 0,
    this.incerta = false,
    this.motivo,
  });

  /// O código único: identifica a ação aqui e no servidor.
  final String id;
  final int usuarioId;
  final TipoDeAcao tipo;
  final int coletaId;

  /// O que a lista da fila mostra ("Confirmar recebimento") e a linha de baixo
  /// ("Lote um · com foto"). Guardados prontos, para a lista não depender de
  /// nenhuma outra consulta.
  final String titulo;
  final String detalhe;

  final String metodo;
  final String caminho;
  final Object? corpo;
  final DateTime criadaEm;
  final EstadoDaAcao estado;

  /// Quantas vezes o servidor respondeu com um erro passageiro (5xx, ou "a
  /// original ainda está em andamento"). Ficar sem conexão **não** conta.
  final int tentativas;

  /// Uma tentativa anterior pode ter chegado ao servidor sem a resposta voltar
  /// (a conexão caiu no meio): se o servidor recusar agora, vale conferir se a
  /// operação já tinha sido feita.
  final bool incerta;

  /// Por que o servidor recusou (só em [EstadoDaAcao.falhou]).
  final String? motivo;

  bool get pendente => estado != EstadoDaAcao.falhou;

  AcaoNaFila copiarCom({
    EstadoDaAcao? estado,
    int? tentativas,
    bool? incerta,
    String? motivo,
    bool limparMotivo = false,
  }) => AcaoNaFila(
    id: id,
    usuarioId: usuarioId,
    tipo: tipo,
    coletaId: coletaId,
    titulo: titulo,
    detalhe: detalhe,
    metodo: metodo,
    caminho: caminho,
    corpo: corpo,
    criadaEm: criadaEm,
    estado: estado ?? this.estado,
    tentativas: tentativas ?? this.tentativas,
    incerta: incerta ?? this.incerta,
    motivo: limparMotivo ? null : (motivo ?? this.motivo),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'usuarioId': usuarioId,
    'tipo': tipo.codigo,
    'coletaId': coletaId,
    'titulo': titulo,
    'detalhe': detalhe,
    'metodo': metodo,
    'caminho': caminho,
    'corpo': corpo,
    'criadaEm': criadaEm.toUtc().toIso8601String(),
    'estado': estado.codigo,
    'tentativas': tentativas,
    'incerta': incerta,
    'motivo': motivo,
  };

  /// Lê uma ação do arquivo; `null` se estiver estragada (a fila a ignora em
  /// vez de travar o aplicativo inteiro).
  static AcaoNaFila? tentarLer(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final usuarioId = json['usuarioId'];
    final tipo = TipoDeAcao.doCodigo(json['tipo']);
    final coletaId = json['coletaId'];
    final metodo = json['metodo'];
    final caminho = json['caminho'];
    final criada = json['criadaEm'];
    if (id is! String ||
        usuarioId is! int ||
        tipo == null ||
        coletaId is! int ||
        metodo is! String ||
        caminho is! String ||
        criada is! String) {
      return null;
    }
    final criadaEm = DateTime.tryParse(criada);
    if (criadaEm == null) return null;
    return AcaoNaFila(
      id: id,
      usuarioId: usuarioId,
      tipo: tipo,
      coletaId: coletaId,
      titulo: json['titulo'] is String ? json['titulo'] as String : tipo.rotulo,
      detalhe: json['detalhe'] is String ? json['detalhe'] as String : '',
      metodo: metodo,
      caminho: caminho,
      corpo: json['corpo'],
      criadaEm: criadaEm,
      estado: EstadoDaAcao.doCodigo(json['estado']) ?? EstadoDaAcao.naFila,
      tentativas: json['tentativas'] is int ? json['tentativas'] as int : 0,
      incerta: json['incerta'] == true,
      motivo: json['motivo'] is String ? json['motivo'] as String : null,
    );
  }

  /// A lista inteira como texto do arquivo.
  static String codificar(List<AcaoNaFila> acoes) => jsonEncode({
    'versao': 1,
    'acoes': [for (final a in acoes) a.toJson()],
  });

  /// O arquivo como lista; ignora o que estiver estragado.
  static List<AcaoNaFila> decodificar(String? texto) {
    if (texto == null || texto.trim().isEmpty) return const [];
    try {
      final json = jsonDecode(texto);
      if (json is! Map || json['acoes'] is! List) return const [];
      return [for (final item in json['acoes'] as List) ?tentarLer(item)];
    } on FormatException {
      return const [];
    }
  }
}
