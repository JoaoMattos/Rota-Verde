import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/admin_api.dart';
import '../../../core/device/compartilhador.dart';
import '../data/dados.dart';
import '../data/secoes_comuns.dart';

/// Baixa o PDF ou o arquivo (XML da NF-e, JSON do MTR) de um documento do
/// pedido e o entrega à folha de compartilhamento do sistema. Cada download
/// fica na trilha de auditoria do servidor. Os documentos são **simulados**
/// enquanto não houver emissor real, e o nome do arquivo e o texto do
/// compartilhamento dizem isso.
class DocumentosDoPedidoAdmin extends ChangeNotifier {
  DocumentosDoPedidoAdmin({
    required this._api,
    required this._compartilhador,
    required this.pedidoId,
    required this.numeroDoPedido,
  });

  final AdminApi _api;
  final Compartilhador _compartilhador;
  final int pedidoId;

  /// "PED-0012": entra no nome do arquivo.
  final String numeroDoPedido;

  String? _compartilhando;
  String? _erro;
  bool _descartado = false;

  /// A chave da ação que está sendo preparada, se houver.
  String? get compartilhando => _compartilhando;
  String? get erro => _erro;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// `true` se o arquivo foi entregue à folha de compartilhamento.
  Future<bool> compartilhar(String chaveDaAcao) async {
    final acao = AcaoDeDocumento.de(chaveDaAcao);
    if (acao == null || _compartilhando != null) return false;
    _compartilhando = chaveDaAcao;
    _erro = null;
    _avisar();
    var entregue = false;
    try {
      if (acao.pdf) {
        final Uint8List bytes = await _api.pdfDoDocumento(
          pedidoId,
          acao.documentoId,
        );
        await _compartilhador.arquivo(
          bytes: bytes,
          nome: acao.nomeDoArquivo(numeroDoPedido, extensao: 'pdf'),
          mime: 'application/pdf',
          texto: acao.simulado ? 'Documento simulado, sem valor fiscal.' : null,
        );
      } else {
        final r = mapaDe(
          await _api.documentoDoPedido(pedidoId, acao.documentoId),
        );
        final conteudo = r['conteudo'];
        if (conteudo is! String || conteudo.isEmpty) {
          throw const ApiException('O documento não tem conteúdo para baixar.');
        }
        final contentType = textoDe(r['contentType']) ?? 'text/plain';
        await _compartilhador.arquivo(
          bytes: Uint8List.fromList(utf8.encode(conteudo)),
          nome:
              textoDe(r['nomeArquivo']) ??
              acao.nomeDoArquivo(
                numeroDoPedido,
                extensao: contentType.contains('json') ? 'json' : 'xml',
              ),
          mime: contentType.split(';').first.trim(),
          texto: acao.simulado
              ? (textoDe(r['aviso']) ?? 'Documento simulado.')
              : null,
        );
      }
      entregue = true;
    } on Object catch (e) {
      _erro = e is ApiException && e.message.isNotEmpty
          ? e.message
          : 'Não foi possível baixar o documento. Tente novamente.';
    }
    _compartilhando = null;
    _avisar();
    return entregue;
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
