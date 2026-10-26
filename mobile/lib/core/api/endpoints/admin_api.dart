import 'dart:typed_data';

import '../api_client.dart';

/// O painel de administração (`/admin/*`).
///
/// **Esconder a tela não é controle de acesso:** o servidor confere o papel
/// `admin` em toda rota, a cada requisição. O que o app faz é mostrar o estado
/// "sem acesso" quando o servidor recusa, e nunca guardar o que o painel leu.
///
/// Todas as chamadas vão **sem o `MoneyCodec`**: as respostas misturam campos
/// que ele converteria com somas que ele não reconhece, e os valores chegam em
/// reais (número ou texto). Quem lê converte para exibir, sem refazer conta.
class AdminApi {
  const AdminApi(this._client);

  final ApiClient _client;

  /// Os filtros sem o que está vazio: `false` e `''` não vão na URL.
  static Map<String, Object?> _limpos(Map<String, Object?>? filtros) => {
    for (final e in (filtros ?? const <String, Object?>{}).entries)
      if (e.value != null && e.value != '' && e.value != false) e.key: e.value,
  };

  Future<dynamic> _ler(String caminho, [Map<String, Object?>? filtros]) =>
      _client.get(caminho, query: _limpos(filtros), decodeMoney: false);

  /// Confirma que o token ainda vale como administrador: `{ admin, usuario }`.
  Future<dynamic> acesso() => _ler('admin/acesso');

  Future<dynamic> torre() => _ler('admin/torre');
  Future<dynamic> saude() => _ler('admin/saude');
  Future<dynamic> ajustes() => _ler('admin/ajustes');

  /// [periodo]: `24h`, `7d`, `30d` ou `12m`.
  Future<dynamic> financeiro(String periodo) =>
      _ler('admin/financeiro', {'periodo': periodo});

  // ---- Pedidos e anúncios ----
  Future<dynamic> pedidos(Map<String, Object?> filtros) =>
      _ler('admin/pedidos', filtros);
  Future<dynamic> pedido(int id) => _ler('admin/pedidos/$id');
  Future<dynamic> sincronizarPedidos() =>
      _client.post('admin/pedidos/sincronizar', decodeMoney: false);

  /// O XML da NF-e ou o JSON do MTR, com o aviso de simulação:
  /// `{ conteudo, nomeArquivo, contentType, aviso, simulado }`.
  Future<dynamic> documentoDoPedido(int pedidoId, int documentoId) =>
      _ler('admin/pedidos/$pedidoId/documentos/$documentoId');

  /// O PDF (DANFE ou MTR impresso) de um documento do pedido.
  Future<Uint8List> pdfDoDocumento(int pedidoId, int documentoId) =>
      _client.download('admin/pedidos/$pedidoId/documentos/$documentoId/pdf');

  Future<dynamic> anuncios(Map<String, Object?> filtros) =>
      _ler('admin/anuncios', filtros);
  Future<dynamic> anuncio(int id) => _ler('admin/anuncios/$id');

  // ---- Contas ----
  Future<dynamic> contas(Map<String, Object?> filtros) =>
      _ler('admin/contas', filtros);
  Future<dynamic> conta(int id) => _ler('admin/contas/$id');

  /// Suspende ou reativa. Suspender exige [motivo] de 5 caracteres ou mais; o
  /// servidor recusa suspender a própria conta e a única conta de administrador
  /// ativa.
  Future<dynamic> alterarSituacao(
    int id, {
    required bool ativo,
    String? motivo,
  }) => _client.patch(
    'admin/contas/$id/situacao',
    body: {'ativo': ativo, if (motivo != null) 'motivo': motivo},
    decodeMoney: false,
  );

  /// Troca os papéis da conta. Conceder ou retirar `admin` exige [motivo].
  Future<dynamic> alterarPapeis(
    int id, {
    required List<String> papeis,
    String? motivo,
  }) => _client.patch(
    'admin/contas/$id/papeis',
    body: {'papeis': papeis, if (motivo != null) 'motivo': motivo},
    decodeMoney: false,
  );

  // ---- Logs e auditoria ----
  Future<dynamic> logsApi(Map<String, Object?> filtros) =>
      _ler('admin/logs/api', filtros);
  Future<dynamic> logsApiResumo() => _ler('admin/logs/api/resumo');
  Future<dynamic> logsNavegador(Map<String, Object?> filtros) =>
      _ler('admin/logs/navegador', filtros);
  Future<dynamic> processos(Map<String, Object?> filtros) =>
      _ler('admin/logs/processos', filtros);
  Future<dynamic> auditoria(Map<String, Object?> filtros) =>
      _ler('admin/auditoria', filtros);
  Future<dynamic> auditoriaResumo() => _ler('admin/auditoria/resumo');

  /// O CSV de uma lista (`pedidos`, `anuncios`, `logs/api`, `logs/navegador` ou
  /// `auditoria`), com os mesmos filtros da tela. A exportação fica registrada
  /// na trilha de auditoria: é dado de terceiros saindo do sistema.
  Future<Uint8List> exportar(String recurso, Map<String, Object?> filtros) =>
      _client.download('admin/$recurso/exportar', query: _limpos(filtros));
}
