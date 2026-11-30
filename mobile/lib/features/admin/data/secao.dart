import 'package:flutter/material.dart';

import '../../../core/ui/feedback.dart';
import 'dados.dart';

/// Para onde um toque num nome ou num número leva dentro do painel.
enum DestinoDoLink { conta, anuncio, pedido }

class LinkAdmin {
  const LinkAdmin(this.destino, this.id);

  final DestinoDoLink destino;
  final int id;

  @override
  bool operator ==(Object other) =>
      other is LinkAdmin && other.destino == destino && other.id == id;

  @override
  int get hashCode => Object.hash(destino, id);
}

/// Um selo: sempre com texto, nunca só cor.
class EtiquetaAdmin {
  const EtiquetaAdmin(this.texto, [this.tom = JTone.neutral]);

  final String texto;
  final JTone tom;
}

/// Um par "rótulo → valor" de uma ficha.
class CampoAdmin {
  const CampoAdmin(this.rotulo, this.valor, {this.link, this.tom});

  final String rotulo;
  final String valor;
  final LinkAdmin? link;
  final JTone? tom;
}

/// Uma linha de lista ou de linha do tempo.
class ItemAdmin {
  const ItemAdmin(
    this.titulo, {
    this.detalhe,
    this.quando,
    this.etiqueta,
    this.alerta = false,
    this.link,
    this.campos = const [],
  });

  final String titulo;
  final String? detalhe;
  final String? quando;
  final EtiquetaAdmin? etiqueta;

  /// Destaca a linha em vermelho (falha, recusa, cancelamento).
  final bool alerta;
  final LinkAdmin? link;

  /// Os detalhes que aparecem ao abrir a linha.
  final List<CampoAdmin> campos;
}

/// Um botão de uma seção (baixar o PDF de um documento, por exemplo). A tela
/// que mostra a seção sabe o que cada [chave] faz.
class AcaoAdmin {
  const AcaoAdmin(this.chave, this.rotulo, this.icone);

  /// A chave do atalho "Ver todas na tela Logs" da conta.
  static const verLogs = 'logs';

  final String chave;
  final String rotulo;
  final IconData icone;
}

/// Um bloco de uma tela de detalhe: título, ficha de campos e/ou lista de
/// itens. As telas de pedido, anúncio e conta são montadas só com isto, para
/// que cada aba do painel da web caiba no celular com a mesma cara.
class SecaoAdmin {
  const SecaoAdmin(
    this.titulo, {
    this.subtitulo,
    this.etiqueta,
    this.aviso,
    this.campos = const [],
    this.itens = const [],
    this.vazio,
    this.rodape,
    this.acoes = const [],
  });

  final String titulo;
  final String? subtitulo;
  final EtiquetaAdmin? etiqueta;

  /// Um aviso em caixa, no alto (o texto de "documento simulado", por exemplo).
  final String? aviso;
  final List<CampoAdmin> campos;
  final List<ItemAdmin> itens;

  /// O texto de quando não há campo nem item.
  final String? vazio;
  final String? rodape;
  final List<AcaoAdmin> acoes;

  bool get semConteudo => campos.isEmpty && itens.isEmpty && acoes.isEmpty;
}

// ===================== construtores de campo =====================

/// O valor como texto: ausente vira travessão.
String _valor(Object? v) => textoDe(v) ?? '—';

CampoAdmin campo(String rotulo, Object? valor, {LinkAdmin? link, JTone? tom}) =>
    CampoAdmin(rotulo, _valor(valor), link: link, tom: tom);

CampoAdmin campoReais(String rotulo, Object? valor, {JTone? tom}) =>
    CampoAdmin(rotulo, reais(valor), tom: tom);

CampoAdmin campoData(String rotulo, Object? valor) =>
    CampoAdmin(rotulo, dataHora(valor));

CampoAdmin campoConta(String rotulo, Object? parte, {String vazio = '—'}) {
  final p = ParteAdmin.de(parte);
  if (p == null) return CampoAdmin(rotulo, vazio);
  return CampoAdmin(rotulo, p.nome, link: LinkAdmin(DestinoDoLink.conta, p.id));
}

/// A etiqueta de um estado de coleta ("Em trânsito").
EtiquetaAdmin etiquetaDaColeta(String? status) {
  final info = statusDeColeta[status];
  return EtiquetaAdmin(info?.$1 ?? (status ?? '—'), info?.$2 ?? JTone.neutral);
}

EtiquetaAdmin etiquetaDoPedido(String? status) {
  final info = statusDoPedido[status];
  return EtiquetaAdmin(info?.$1 ?? (status ?? '—'), info?.$2 ?? JTone.neutral);
}
