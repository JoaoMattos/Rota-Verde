import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/admin_api.dart';
import '../../../core/device/compartilhador.dart';

/// Baixa o CSV de uma lista do painel (com os mesmos filtros da tela) e o
/// entrega à folha de compartilhamento do sistema. A exportação fica na trilha
/// de auditoria: é dado de terceiros saindo do sistema, e o servidor registra.
class ExportacaoAdmin extends ChangeNotifier {
  ExportacaoAdmin({
    required this._api,
    required this._compartilhador,
    required this.recurso,
    required this.nomeBase,
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  final AdminApi _api;
  final Compartilhador _compartilhador;
  final DateTime Function() _agora;

  /// O trecho da rota depois de `admin/`: `pedidos`, `anuncios`, `logs/api`…
  final String recurso;

  /// O começo do nome do arquivo: `pedidos` vira `pedidos-2026-10-26.csv`.
  final String nomeBase;

  bool _exportando = false;
  String? _erro;
  bool _descartado = false;

  bool get exportando => _exportando;
  String? get erro => _erro;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  String get nomeDoArquivo {
    final d = _agora();
    String dois(int n) => n.toString().padLeft(2, '0');
    return '$nomeBase-${d.year}-${dois(d.month)}-${dois(d.day)}.csv';
  }

  /// `true` se o arquivo foi entregue à folha de compartilhamento.
  Future<bool> exportar(Map<String, Object?> filtros) async {
    if (_exportando) return false;
    _exportando = true;
    _erro = null;
    _avisar();
    var entregue = false;
    try {
      final bytes = await _api.exportar(recurso, filtros);
      await _compartilhador.arquivo(
        bytes: bytes,
        nome: nomeDoArquivo,
        mime: 'text/csv',
      );
      entregue = true;
    } on Object catch (e) {
      _erro = e is ApiException && e.message.isNotEmpty
          ? e.message
          : 'Não foi possível exportar. Tente novamente.';
    }
    _exportando = false;
    _avisar();
    return entregue;
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
