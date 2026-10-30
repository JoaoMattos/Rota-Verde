import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/coletas_api.dart';
import '../../../core/device/compartilhador.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../../mapa/data/oferta.dart';
import '../data/exportacao.dart';
import '../data/periodo.dart';
import '../data/recolha.dart';
import '../data/relatorio_pdf.dart';
import '../data/resumo.dart';

/// Os relatórios da pessoa: o resumo do período, o histórico de recolhas e o
/// que compartilhar.
///
/// **Não existe rota de relatório**: como a web, o app lê `GET /coletas` e
/// agrega aqui. A lista é pública e paginada, sem filtro por comprador nem por
/// transportadora, então o app lê até [paginasMaximas] páginas e fica com as
/// coletas em que a pessoa participa. Se a plataforma tem mais coletas do que
/// isso, [truncado] fica ligado e a tela avisa: as vendas continuam completas
/// (há filtro por vendedor), mas compras e fretes mais antigos podem faltar.
class RelatoriosController extends ChangeNotifier {
  RelatoriosController({
    required this.usuarioId,
    required this._coletas,
    DateTime Function()? agora,
    this.porPagina = 100,
    this.paginasMaximas = 5,
  }) : _agora = agora ?? DateTime.now,
       _periodo = PeriodoDoRelatorio.de((agora ?? DateTime.now)());

  final int usuarioId;
  final ColetasApi _coletas;
  final DateTime Function() _agora;
  final int porPagina;
  final int paginasMaximas;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<Recolha> _recolhas = const [];
  bool _truncado = false;
  DateTime? _atualizadoEm;
  PeriodoDoRelatorio _periodo;
  GrupoDeRecolha? _grupo;
  String _busca = '';
  int _geracao = 0;
  bool _compartilhando = false;
  String? _erroDeAcao;
  bool _descartado = false;

  ResumoDoPeriodo? _resumo;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<Recolha> get recolhas => _recolhas;

  /// A plataforma tem mais coletas do que o app leu: pode faltar compra ou
  /// frete antigo.
  bool get truncado => _truncado;
  DateTime? get atualizadoEm => _atualizadoEm;
  PeriodoDoRelatorio get periodo => _periodo;
  GrupoDeRecolha? get grupo => _grupo;
  String get busca => _busca;

  /// Os números do período escolhido.
  ResumoDoPeriodo get resumo =>
      _resumo ??= ResumoDoPeriodo.calcular(_recolhas, _periodo);

  /// O histórico do período, com o estado e a busca aplicados.
  List<Recolha> get historico {
    final lista = [
      for (final r in resumo.recolhas)
        if ((_grupo == null || r.grupo == _grupo) && r.combinaCom(_busca)) r,
    ];
    lista.sort(comparaPorData);
    return lista;
  }

  /// Quantas recolhas do período há em cada estado (os números dos chips).
  int quantas(GrupoDeRecolha? g) => g == null
      ? resumo.recolhas.length
      : resumo.recolhas.where((r) => r.grupo == g).length;

  /// O mês atual, os meses que têm recolha e "todo o período".
  List<PeriodoDoRelatorio> get periodosDisponiveis {
    final meses = <int>{};
    final agora = _agora();
    meses.add(agora.year * 12 + agora.month - 1);
    for (final r in _recolhas) {
      final d = r.referencia;
      if (d != null) meses.add(d.year * 12 + d.month - 1);
    }
    final ordenados = meses.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final k in ordenados) PeriodoDoRelatorio.mes(k ~/ 12, k % 12 + 1),
      const PeriodoDoRelatorio.tudo(),
    ];
  }

  ExportacaoDoRelatorio get exportacao => ExportacaoDoRelatorio(resumo);

  bool get compartilhando => _compartilhando;

  /// O motivo de o último compartilhamento ter falhado.
  String? get erroDeAcao => _erroDeAcao;

  /// Entrega o relatório do período (o PDF, ou o histórico em CSV) e o resumo
  /// em texto à folha de compartilhamento do sistema. `true` se chegou lá.
  Future<bool> compartilhar(
    Compartilhador compartilhador, {
    FormatoDoRelatorio formato = FormatoDoRelatorio.csv,
    DateTime? agora,
  }) async {
    if (_compartilhando) return false;
    _compartilhando = true;
    _erroDeAcao = null;
    _avisar();
    final e = exportacao;
    var entregue = false;
    try {
      switch (formato) {
        case FormatoDoRelatorio.csv:
          await compartilhador.arquivo(
            bytes: e.csv,
            nome: e.nomeDoArquivo,
            mime: 'text/csv',
            texto: e.texto,
          );
        case FormatoDoRelatorio.pdf:
          final pdf = RelatorioEmPdf(resumo, geradoEm: agora ?? DateTime.now());
          await compartilhador.arquivo(
            bytes: await pdf.gerar(),
            nome: pdf.nomeDoArquivo,
            mime: 'application/pdf',
            texto: e.texto,
          );
      }
      entregue = true;
    } on Object {
      _erroDeAcao = 'Não foi possível compartilhar o relatório.';
    }
    _compartilhando = false;
    _avisar();
    return entregue;
  }

  void escolherPeriodo(PeriodoDoRelatorio p) {
    if (p == _periodo) return;
    _periodo = p;
    _resumo = null;
    // O estado e a busca eram de outro recorte: voltar com eles ligados
    // esconderia as recolhas do mês novo sem dizer por quê.
    _grupo = null;
    _busca = '';
    _avisar();
  }

  /// O estado do filtro; `null` mostra todas.
  void escolherGrupo(GrupoDeRecolha? g) {
    if (g == _grupo) return;
    _grupo = g;
    _avisar();
  }

  void buscar(String texto) {
    if (texto == _busca) return;
    _busca = texto;
    _avisar();
  }

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  String _mensagem(Object e) => e is ApiException
      ? e.message
      : 'Não foi possível carregar o relatório. Tente novamente.';

  /// Lê as coletas e monta as recolhas. [silencioso] não troca a tela por
  /// "carregando" e, se falhar, mantém o que já estava.
  Future<void> carregar({bool silencioso = false}) async {
    final geracao = ++_geracao;
    if (!silencioso || _estado != EstadoDaLista.pronto) {
      _estado = EstadoDaLista.carregando;
      _erro = null;
      _avisar();
    }
    try {
      final todas = await _ler();
      // Por id: um anúncio novo entre duas páginas empurra o último da página
      // anterior para a seguinte, e a mesma coleta chegaria duas vezes.
      final porId = {for (final o in todas.ofertas) o.id: o};
      if (!todas.completo) {
        // As vendas não dependem de a lista inteira ter sido lida.
        final vendas = await _ler(geradorId: usuarioId);
        for (final o in vendas.ofertas) {
          porId[o.id] = o;
        }
      }
      if (_descartado || geracao != _geracao) return;
      _recolhas = [
        for (final o in porId.values)
          if (Recolha.de(o, usuarioId) case final r?) r,
      ];
      _truncado = !todas.completo;
      _resumo = null;
      _estado = EstadoDaLista.pronto;
      _erro = null;
      _atualizadoEm = _agora();
    } on Object catch (e) {
      if (_descartado || geracao != _geracao) return;
      if (_estado == EstadoDaLista.pronto) return;
      _erro = _mensagem(e);
      _estado = EstadoDaLista.erro;
    }
    _avisar();
  }

  Future<({List<Oferta> ofertas, bool completo})> _ler({int? geradorId}) async {
    final ofertas = <Oferta>[];
    for (var pagina = 1; pagina <= paginasMaximas; pagina++) {
      final resposta = await _coletas.getColetas(
        geradorId: geradorId,
        page: pagina,
        limit: porPagina,
      );
      final lista = switch (resposta) {
        {'data': final List<dynamic> d} => d,
        final List<dynamic> d => d,
        _ => throw const ApiException(
          'Resposta inesperada da lista de coletas.',
        ),
      };
      for (final item in lista) {
        if (item is! Map) continue;
        try {
          ofertas.add(Oferta.fromJson(item.cast<String, dynamic>()));
        } on Object {
          // Linha ilegível: segue com as outras.
        }
      }
      final totalDePaginas = switch (resposta) {
        {'meta': {'totalPages': final int n}} => n,
        _ => null,
      };
      final acabou = totalDePaginas != null
          ? pagina >= totalDePaginas
          : lista.length < porPagina;
      if (acabou) return (ofertas: ofertas, completo: true);
    }
    return (ofertas: ofertas, completo: false);
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
