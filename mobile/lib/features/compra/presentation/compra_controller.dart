import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/coletas_api.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../mapa/data/modo_de_transporte.dart';
import '../../mapa/data/oferta.dart';
import '../data/janela.dart';
import '../data/pagamento.dart';

/// Em que passo da compra a pessoa está.
enum EtapaDaCompra {
  /// Reservando a oferta no servidor (a coleta vira "negociando").
  reservando,

  /// Compra já reservada (retomada por Minhas compras): só carrega os horários.
  carregandoHorarios,

  /// Escolhendo data, horário e como o material chega.
  escolhendoData,

  /// Enviando a data ao vendedor.
  enviando,

  /// A data foi enviada; o vendedor tem 48 h para aceitar.
  aguardandoVendedor,

  /// Desfazendo a compra.
  desistindo,

  /// A compra foi desfeita e a oferta voltou ao mapa.
  desfeita,

  /// Algo falhou antes de a compra andar; dá para tentar de novo.
  erro,
}

/// O passo a passo da compra pelo preço anunciado, até o vendedor receber o
/// pedido:
///
/// 1. `POST /compras/:id/aceitar`: a oferta fica reservada para quem comprou,
///    com 30 minutos para escolher a data;
/// 2. `GET /coletas/:id/disponibilidades`: as janelas livres;
/// 3. `POST /compras/:id/agendar`: data, hora e modalidade; o relógio passa
///    para o vendedor, que tem 48 h;
/// 4. `PATCH /compras/:id/desistir`: sair antes disso devolve a oferta ao mapa.
///
/// Nenhum valor é calculado aqui: o preço é o do lote que o servidor anunciou.
class CompraController extends ChangeNotifier {
  CompraController({
    required this.oferta,
    required this._compras,
    required this._coletas,
  });

  final Oferta oferta;
  final ComprasApi _compras;
  final ColetasApi _coletas;

  EtapaDaCompra _etapa = EtapaDaCompra.reservando;
  String? _erro;
  List<Janela> _janelas = const [];
  DateTime? _dia;
  Janela? _janela;
  Modalidade? _modalidade;
  DateTime? _prazoDoVendedor;
  int _prazoHoras = 48;
  bool _reservada = false;
  bool _descartado = false;

  EtapaDaCompra get etapa => _etapa;
  String? get erro => _erro;
  List<Janela> get janelas => _janelas;
  DateTime? get diaEscolhido => _dia;
  Janela? get janelaEscolhida => _janela;

  /// Horas que o vendedor tem para aceitar, como o servidor respondeu.
  int get prazoHoras => _prazoHoras;

  /// `true` depois de o servidor reservar a oferta (e até ela ser desfeita).
  bool get reservada => _reservada;

  /// Dias que têm pelo menos uma janela livre.
  Map<DateTime, List<Janela>> get porDia => agruparPorDia(_janelas);

  /// As janelas do dia escolhido.
  List<Janela> get janelasDoDia =>
      _dia == null ? const [] : (porDia[_dia] ?? const []);

  /// A modalidade que vale: a escolhida, se a janela a oferece; a única da
  /// janela, se só há uma; senão `null` (e a pessoa precisa escolher).
  Modalidade? get modalidade {
    final j = _janela;
    if (j == null) return null;
    if (_modalidade != null && j.modalidades.contains(_modalidade)) {
      return _modalidade;
    }
    return j.modalidadeUnica;
  }

  /// A pessoa ainda precisa escolher como o material chega.
  bool get precisaEscolherModalidade =>
      _janela != null && _janela!.modalidades.length > 1;

  /// Quem faz o transporte na janela escolhida, quando ela é uma das três
  /// combinações novas. No modo do comprador, a escolha da modalidade é a
  /// resposta a "Você tem transporte próprio?" (sim é retirada; não,
  /// transportadora). `null` numa janela antiga, que segue com a lista de
  /// modalidades de antes.
  ModoDeTransporte? get modoDaJanela => _janela?.modo;

  /// A conta que o servidor fechou para a modalidade que vale agora
  /// (`previaFechamento`): troca na hora quando a pessoa troca a resposta.
  /// `null` sem modalidade ou sem prévia (anúncio só de proposta).
  ResumoFinanceiro? get previa => oferta.previaDe(modalidade);

  bool get podeConfirmar =>
      _etapa == EtapaDaCompra.escolhendoData &&
      _janela != null &&
      !_janela!.semModalidade &&
      modalidade != null;

  void _set(EtapaDaCompra etapa, {String? erro}) {
    if (_descartado) return;
    _etapa = etapa;
    _erro = erro;
    notifyListeners();
  }

  String _mensagem(Object e, String padrao) =>
      e is ApiException ? e.message : padrao;

  /// Reserva a oferta e carrega as janelas.
  Future<void> iniciar() async {
    _set(EtapaDaCompra.reservando);
    try {
      await _compras.aceitarPrecoFixo(oferta.id);
      _reservada = true;
    } on Object catch (e) {
      _set(
        EtapaDaCompra.erro,
        erro: _mensagem(
          e,
          'Não foi possível reservar a oferta. Tente de novo.',
        ),
      );
      return;
    }
    await carregarJanelas();
  }

  /// Retoma uma compra que já está reservada para a pessoa: não reserva de
  /// novo, só carrega os horários. Se a reserva de 30 minutos já passou, o
  /// servidor recusa a data e a mensagem aparece na tela.
  Future<void> retomar() async {
    _reservada = true;
    _set(EtapaDaCompra.carregandoHorarios);
    await carregarJanelas();
  }

  /// Carrega (ou recarrega) as janelas livres do vendedor.
  Future<void> carregarJanelas() async {
    try {
      final resposta = await _coletas.getDisponibilidades(oferta.id);
      final lista = switch (resposta) {
        {'data': final List<dynamic> d} => d,
        final List<dynamic> d => d,
        _ => const <dynamic>[],
      };
      _janelas = [
        for (final j in lista)
          if (j is Map) Janela.fromJson(j.cast<String, dynamic>()),
      ];
      final dias = porDia.keys.toList()..sort();
      _dia = dias.isEmpty ? null : dias.first;
      _janela = null;
      _modalidade = null;
      _set(EtapaDaCompra.escolhendoData);
    } on Object catch (e) {
      // Falha de rede não pode se disfarçar de "vendedor não cadastrou
      // horários": o texto de erro é outro e há "tentar de novo".
      _set(
        _reservada ? EtapaDaCompra.escolhendoData : EtapaDaCompra.erro,
        erro: _mensagem(e, 'Não foi possível carregar os horários.'),
      );
    }
  }

  void escolherDia(DateTime dia) {
    _dia = DateTime(dia.year, dia.month, dia.day);
    _janela = null;
    _modalidade = null;
    notifyListeners();
  }

  void escolherJanela(Janela janela) {
    _janela = janela;
    // A janela nova pode não oferecer a modalidade que estava escolhida.
    if (_modalidade != null && !janela.modalidades.contains(_modalidade)) {
      _modalidade = null;
    }
    notifyListeners();
  }

  void escolherModalidade(Modalidade modalidade) {
    _modalidade = modalidade;
    notifyListeners();
  }

  /// Envia a data e a modalidade ao vendedor.
  Future<void> confirmar() async {
    final j = _janela;
    final m = modalidade;
    if (!podeConfirmar || j == null || m == null) return;
    _set(EtapaDaCompra.enviando);
    try {
      final r = await _compras.agendar(
        oferta.id,
        disponibilidadeId: j.id,
        tipoLogistica: m.codigo,
      );
      if (r is Map) {
        _prazoHoras = (r['prazoAceiteHoras'] as num?)?.toInt() ?? _prazoHoras;
        final e = r['expiraEm'];
        if (e is String) _prazoDoVendedor = DateTime.tryParse(e)?.toLocal();
      }
      _set(EtapaDaCompra.aguardandoVendedor);
    } on Object catch (e) {
      // A compra continua reservada: volta a escolher, com o motivo na tela.
      _set(
        EtapaDaCompra.escolhendoData,
        erro: _mensagem(e, 'Não foi possível enviar a data. Tente de novo.'),
      );
    }
  }

  /// Quando o prazo do vendedor termina, como o servidor respondeu.
  DateTime? get prazoDoVendedor => _prazoDoVendedor;

  /// Desfaz a compra e devolve a oferta ao mapa. Devolve `true` se desfez.
  Future<bool> desistir() async {
    if (!_reservada) {
      _set(EtapaDaCompra.desfeita);
      return true;
    }
    final antes = _etapa;
    _set(EtapaDaCompra.desistindo);
    try {
      await _compras.desistir(oferta.id);
      _reservada = false;
      _set(EtapaDaCompra.desfeita);
      return true;
    } on Object catch (e) {
      _set(
        antes == EtapaDaCompra.desistindo
            ? EtapaDaCompra.escolhendoData
            : antes,
        erro: _mensagem(e, 'Não foi possível desfazer a compra.'),
      );
      return false;
    }
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
