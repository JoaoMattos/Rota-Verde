import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/documentos_api.dart';
import '../../../core/device/compartilhador.dart';
import '../data/documento.dart';
import 'minhas_compras_controller.dart' show EstadoDaLista;

/// Os documentos (NF-e e MTR) de uma compra.
///
/// São **simulados** enquanto não houver emissor real. O aviso vem do servidor
/// (`GET /documentos/provedor`), nunca escrito aqui: a faixa só afirma algo
/// quando o servidor já respondeu, e some sozinha quando o emissor for real.
class DocumentosController extends ChangeNotifier {
  DocumentosController({
    required this.coletaId,
    required this._api,
    required this._compartilhador,
  });

  final int coletaId;
  final DocumentosApi _api;
  final Compartilhador _compartilhador;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<DocumentoDaCompra> _documentos = const [];
  ProvedorDeDocumentos? _provedor;
  bool _reemitindo = false;
  int? _compartilhando;
  String? _erroDeAcao;
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<DocumentoDaCompra> get documentos => _documentos;
  ProvedorDeDocumentos? get provedor => _provedor;
  bool get reemitindo => _reemitindo;

  /// O documento que está sendo preparado para compartilhar, se houver.
  int? get compartilhando => _compartilhando;

  /// O erro da última ação (reemitir ou compartilhar), separado do da lista.
  String? get erroDeAcao => _erroDeAcao;

  /// Alguma emissão pode ser refeita (e a pessoa é comprador desta compra).
  bool get temReemitivel => _documentos.any((d) => d.situacao.reemitivel);

  /// A faixa e a tarja de simulação: valem enquanto o servidor não disser que
  /// o emissor é real. Sem resposta do servidor, a tarja fica (lado seguro).
  bool get simulado => _provedor?.simulado ?? true;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  String _mensagem(Object e, String padrao) =>
      e is ApiException ? e.message : padrao;

  Future<void> carregar() async {
    _estado = EstadoDaLista.carregando;
    _erro = null;
    _avisar();
    try {
      try {
        final p = await _api.provedor();
        if (p is Map) {
          _provedor = ProvedorDeDocumentos.fromJson(p.cast<String, dynamic>());
        }
      } on Object {
        // O aviso é um complemento: sem ele a tarja de simulação continua.
      }
      final r = await _api.listar(coletaId);
      final lista = r is List ? r : const [];
      final lidos = <DocumentoDaCompra>[];
      for (final item in lista) {
        if (item is! Map) continue;
        try {
          lidos.add(DocumentoDaCompra.fromJson(item.cast<String, dynamic>()));
        } on Object {
          // Linha ilegível: segue com as outras.
        }
      }
      _documentos = lidos;
      _estado = EstadoDaLista.pronto;
    } on Object catch (e) {
      _erro = _mensagem(e, 'Não foi possível consultar os documentos.');
      _estado = EstadoDaLista.erro;
    }
    _avisar();
  }

  /// Manda emitir de novo o que falhou ou foi rejeitado.
  Future<void> reemitir() async {
    if (_reemitindo) return;
    _reemitindo = true;
    _erroDeAcao = null;
    _avisar();
    try {
      await _api.reemitir(coletaId);
      _reemitindo = false;
      await carregar();
    } on Object catch (e) {
      _erroDeAcao = _mensagem(e, 'Não foi possível emitir de novo.');
      _reemitindo = false;
      _avisar();
    }
  }

  /// O conteúdo (XML ou JSON) de um documento, para ver na tela.
  Future<ConteudoDoDocumento> conteudoDe(DocumentoDaCompra d) async {
    final r = await _api.conteudo(d.id);
    if (r is! Map) {
      throw const ApiException('O documento não tem conteúdo para mostrar.');
    }
    return ConteudoDoDocumento.fromJson(r.cast<String, dynamic>());
  }

  /// Abre a folha de compartilhamento com o PDF do documento.
  Future<void> compartilharPdf(DocumentoDaCompra d) async {
    await _compartilhar(d, () async {
      final bytes = await _api.downloadDocumento(d.id);
      await _compartilhador.arquivo(
        bytes: bytes,
        nome: '${_nomeBase(d)}.pdf',
        mime: 'application/pdf',
        texto: d.simulado ? 'Documento simulado, sem valor fiscal.' : null,
      );
    });
  }

  /// Abre a folha de compartilhamento com o arquivo do documento (XML ou JSON).
  Future<void> compartilharArquivo(DocumentoDaCompra d) async {
    await _compartilhar(d, () async {
      final c = await conteudoDe(d);
      await _compartilhador.arquivo(
        bytes: Uint8List.fromList(utf8.encode(c.conteudo)),
        nome: c.nomeArquivo,
        mime: c.contentType,
        texto: c.simulado ? (c.aviso ?? 'Documento simulado.') : null,
      );
    });
  }

  Future<void> _compartilhar(
    DocumentoDaCompra d,
    Future<void> Function() acao,
  ) async {
    if (_compartilhando != null) return;
    _compartilhando = d.id;
    _erroDeAcao = null;
    _avisar();
    try {
      await acao();
    } on Object catch (e) {
      _erroDeAcao = _mensagem(e, 'Não foi possível compartilhar o documento.');
    } finally {
      _compartilhando = null;
    }
    _avisar();
  }

  /// "nfe-simulada-12", "mtr-simulado-13": o nome já diz que não vale.
  String _nomeBase(DocumentoDaCompra d) {
    final marca = d.simulado
        ? (d.tipo == TipoDeDocumento.nfe ? '-simulada' : '-simulado')
        : '';
    return '${d.tipo.codigo}$marca-${d.id}';
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
