import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/api/api_exceptions.dart';

/// O evento da compra que gerou uma linha escrita pelo sistema (`MensagemEvento`
/// do servidor). A lista é a dos eventos que o código de hoje dispara.
enum EventoDoSistema {
  compraAceita('compra_aceita', 'Compra aceita', Icons.handshake_rounded),
  pagamentoConfirmado(
    'pagamento_confirmado',
    'Pagamento confirmado',
    Icons.payments_rounded,
  ),
  transporteContratado(
    'transporte_contratado',
    'Transporte contratado',
    Icons.local_shipping_rounded,
  ),
  documentosEmitidos(
    'documentos_emitidos',
    'Documentos emitidos',
    Icons.description_rounded,
  ),
  entregaConfirmada(
    'entrega_confirmada',
    'Entrega confirmada',
    Icons.inventory_2_rounded,
  ),
  compraCancelada('compra_cancelada', 'Compra cancelada', Icons.block_rounded),
  transporteACaminho(
    'transporte_a_caminho',
    'Transporte a caminho',
    Icons.route_rounded,
  );

  const EventoDoSistema(this.codigo, this.rotulo, this.icone);

  final String codigo;
  final String rotulo;
  final IconData icone;

  static EventoDoSistema? doCodigo(String? codigo) {
    for (final e in values) {
      if (e.codigo == codigo) return e;
    }
    return null;
  }
}

/// O nome do evento, ou um texto genérico para um evento que o servidor criar
/// antes de o app conhecê-lo: a tela nunca quebra nem mostra o código cru.
String rotuloDoEvento(String? codigo) =>
    EventoDoSistema.doCodigo(codigo)?.rotulo ?? 'Atualização da transação';

IconData iconeDoEvento(String? codigo) =>
    EventoDoSistema.doCodigo(codigo)?.icone ?? Icons.info_rounded;

/// Uma mensagem da conversa: de uma pessoa, ou uma linha do sistema (compra
/// aceita, pagamento confirmado…).
///
/// A imagem **não** vem junto: [temAnexo] só diz que existe, e o conteúdo se
/// busca à parte, uma por vez ([AnexoDaMensagem]).
class Mensagem {
  const Mensagem({
    required this.id,
    required this.coletaId,
    required this.criadoEm,
    this.remetenteId,
    this.remetenteNome,
    this.doSistema = false,
    this.evento,
    this.texto,
    this.temAnexo = false,
    this.anexoTipo,
    this.anexoNome,
  });

  final int id;
  final int coletaId;

  /// Quando o servidor a gravou, já no horário do aparelho.
  final DateTime criadoEm;

  /// Nulo nas linhas do sistema sem ator (a coleta que expira sozinha).
  final int? remetenteId;
  final String? remetenteNome;
  final bool doSistema;
  final String? evento;
  final String? texto;
  final bool temAnexo;
  final String? anexoTipo;
  final String? anexoNome;

  bool ehMinha(int usuarioId) => !doSistema && remetenteId == usuarioId;

  factory Mensagem.fromJson(Map<String, dynamic> json) {
    final remetente = (json['remetente'] as Map?)?.cast<String, dynamic>();
    final texto = (json['texto'] as String?)?.trim();
    final anexoTipo = json['anexoTipo'] as String?;
    return Mensagem(
      id: json['id'] as int,
      coletaId: json['coletaId'] as int,
      criadoEm: DateTime.parse(json['criadoEm'] as String).toLocal(),
      remetenteId: json['remetenteId'] as int?,
      remetenteNome: (remetente?['nomeCompleto'] as String?)?.trim(),
      doSistema: json['tipo'] == 'sistema',
      evento: json['evento'] as String?,
      texto: texto == null || texto.isEmpty ? null : texto,
      temAnexo: json['temAnexo'] == true || anexoTipo != null,
      anexoTipo: anexoTipo,
      anexoNome: json['anexoNome'] as String?,
    );
  }
}

/// Quando uma parte da coleta leu a conversa pela última vez (`null`: nunca
/// abriu). Uma linha por **parte**, não um booleano: com três partes, "visto"
/// sozinho não diz por quem.
class ReciboDeLeitura {
  const ReciboDeLeitura({
    required this.usuarioId,
    required this.nome,
    this.ultimaLeituraEm,
  });

  final int usuarioId;
  final String nome;
  final DateTime? ultimaLeituraEm;

  factory ReciboDeLeitura.fromJson(Map<String, dynamic> json) {
    final quando = json['ultimaLeituraEm'];
    return ReciboDeLeitura(
      usuarioId: json['usuarioId'] as int,
      nome: ((json['nome'] as String?) ?? '').trim(),
      ultimaLeituraEm: quando is String
          ? DateTime.tryParse(quando)?.toLocal()
          : null,
    );
  }
}

enum StatusDeLeitura { enviado, visto }

/// Se uma mensagem **minha** foi vista: só quando **todas** as outras partes já
/// a leram. Com duas outras partes, uma ter lido e a outra não é "enviado":
/// "visto" com metade das partes seria mentir. [detalhe] diz quem viu, e só
/// existe quando há mais de uma outra parte (com uma só, o ícone basta).
({StatusDeLeitura estado, String? detalhe}) statusDeLeitura(
  Mensagem mensagem,
  List<ReciboDeLeitura> recibos,
) {
  if (recibos.isEmpty) return (estado: StatusDeLeitura.enviado, detalhe: null);
  final viram = recibos
      .where(
        (r) =>
            r.ultimaLeituraEm != null &&
            !r.ultimaLeituraEm!.isBefore(mensagem.criadoEm),
      )
      .toList();
  final todas = viram.length == recibos.length;
  final detalhe = recibos.length > 1
      ? (viram.isEmpty
            ? 'Ainda não visto'
            : 'Visto por: ${viram.map((r) => r.nome).join(', ')}')
      : null;
  return (
    estado: todas ? StatusDeLeitura.visto : StatusDeLeitura.enviado,
    detalhe: detalhe,
  );
}

/// A imagem de uma mensagem, já decodificada. [conteudo] é a data URL como o
/// servidor a guarda (e como volta a ir, num novo envio).
class AnexoDaMensagem {
  const AnexoDaMensagem._({
    required this.tipo,
    required this.nome,
    required this.conteudo,
    required this.bytes,
  });

  /// Monta a partir de uma imagem já pronta para enviar.
  factory AnexoDaMensagem.deImagem({
    required String tipo,
    required String nome,
    required Uint8List bytes,
  }) => AnexoDaMensagem._(
    tipo: tipo,
    nome: nome,
    conteudo: 'data:$tipo;base64,${base64Encode(bytes)}',
    bytes: bytes,
  );

  final String tipo;
  final String nome;
  final String conteudo;
  final Uint8List bytes;

  /// O corpo de `POST /mensagens/:coletaId` para este anexo.
  Map<String, dynamic> paraEnvio() => {
    'tipo': tipo,
    'nome': nome,
    'conteudo': conteudo,
  };

  /// `{ tipo, nome, conteudo }` de `GET /mensagens/anexo/:id`. Lança se o
  /// conteúdo não for uma imagem em data URL legível.
  factory AnexoDaMensagem.fromJson(Map<String, dynamic> json) {
    final conteudo = json['conteudo'];
    final tipo = json['tipo'];
    if (conteudo is! String || tipo is! String) {
      throw const ApiException('Anexo ilegível.');
    }
    final virgula = conteudo.indexOf(',');
    if (!conteudo.startsWith('data:image/') || virgula < 0) {
      throw const ApiException('Anexo ilegível.');
    }
    final Uint8List bytes;
    try {
      bytes = base64Decode(conteudo.substring(virgula + 1));
    } on FormatException {
      throw const ApiException('Anexo ilegível.');
    }
    return AnexoDaMensagem._(
      tipo: tipo,
      nome: ((json['nome'] as String?) ?? '').trim().isEmpty
          ? 'imagem'
          : (json['nome'] as String).trim(),
      conteudo: conteudo,
      bytes: bytes,
    );
  }
}

/// O que `GET /mensagens/:coletaId` devolve: as mensagens (as mais recentes,
/// em ordem), os recibos de leitura e o aviso de que a conversa passou do teto.
class ConversaAberta {
  const ConversaAberta({
    required this.mensagens,
    required this.recibos,
    required this.truncado,
  });

  final List<Mensagem> mensagens;
  final List<ReciboDeLeitura> recibos;

  /// A conversa tem mais do que o servidor devolve: só as mais recentes vieram.
  final bool truncado;

  factory ConversaAberta.fromJson(Object? resposta) {
    if (resposta is! Map) {
      throw const ApiException('Resposta inesperada da conversa.');
    }
    return ConversaAberta(
      mensagens: mensagensDaLista(resposta['data']),
      recibos: recibosDaLista(resposta['leitura']),
      truncado: resposta['truncado'] == true,
    );
  }
}

/// O delta do polling (`GET /mensagens/:coletaId/novas`).
class MensagensNovas {
  const MensagensNovas({
    required this.mensagens,
    required this.recibos,
    required this.ultimoId,
    required this.completo,
  });

  final List<Mensagem> mensagens;
  final List<ReciboDeLeitura> recibos;

  /// O id que o app manda de volta no próximo ciclo.
  final int ultimoId;

  /// `false`: o lote encheu o limite e ainda há mensagem esperando.
  final bool completo;

  factory MensagensNovas.fromJson(Object? resposta, {required int depoisDe}) {
    if (resposta is! Map) {
      throw const ApiException('Resposta inesperada das mensagens novas.');
    }
    return MensagensNovas(
      mensagens: mensagensDaLista(resposta['data']),
      recibos: recibosDaLista(resposta['leitura']),
      ultimoId: (resposta['ultimoId'] as int?) ?? depoisDe,
      completo: resposta['completo'] != false,
    );
  }
}

/// As mensagens de uma lista do servidor; uma linha ilegível fica de fora.
List<Mensagem> mensagensDaLista(Object? lista) {
  final mensagens = <Mensagem>[];
  if (lista is! List) return mensagens;
  for (final item in lista) {
    if (item is! Map) continue;
    try {
      mensagens.add(Mensagem.fromJson(item.cast<String, dynamic>()));
    } on Object {
      // Linha ilegível: segue com as outras.
    }
  }
  return mensagens;
}

List<ReciboDeLeitura> recibosDaLista(Object? lista) {
  final recibos = <ReciboDeLeitura>[];
  if (lista is! List) return recibos;
  for (final item in lista) {
    if (item is! Map) continue;
    try {
      recibos.add(ReciboDeLeitura.fromJson(item.cast<String, dynamic>()));
    } on Object {
      // Linha ilegível: segue com as outras.
    }
  }
  return recibos;
}
