import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/mensagens_api.dart';
import '../../../core/device/seletor_de_foto.dart';
import '../../../core/fila/acao_na_fila.dart';
import '../../../core/fila/fila_de_acoes.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/mensagem.dart';

/// Em que ponto está a imagem de uma mensagem.
enum SituacaoDoAnexo { carregando, pronto, falhou }

class EstadoDoAnexo {
  const EstadoDoAnexo(this.situacao, [this.anexo]);

  final SituacaoDoAnexo situacao;
  final AnexoDaMensagem? anexo;
}

/// Tipos de imagem que o servidor aceita num anexo.
const tiposDeAnexoAceitos = ['image/jpeg', 'image/png', 'image/webp'];

/// O teto de caracteres do anexo em data URL: a mesma conta do servidor (2 MB
/// decodificados em base64, mais folga para o prefixo). Conferir aqui evita a
/// viagem até o servidor só para ele recusar.
final int limiteDoAnexoEmCaracteres = 4 * ((2 * 1024 * 1024) / 3).ceil() + 64;

const _imagemGrandeDemais =
    'A imagem deve ter no máximo 2 MB. Reduza a resolução e tente novamente.';

/// Uma conversa: as mensagens, os recibos de leitura, as imagens (uma por vez, a
/// pedido), o que se escreve e se anexa, a busca e o polling.
///
/// **Polling, não tempo real:** a infraestrutura de tempo real do servidor é
/// outra tarefa (#13). A rota de delta é barata e o app a consulta de 5 em 5
/// segundos, recuando para 10, 20 e 30 quando a conversa está parada, e voltando
/// a 5 quando chega mensagem ou a pessoa escreve. Só com o app à frente: em
/// segundo plano o chamador chama [pausar].
///
/// A leitura é marcada quando a conversa abre (o próprio servidor o faz ao
/// devolvê-la), quando o app volta à frente e quando chega mensagem de outra
/// pessoa **com o app à frente**. O delta do servidor nunca marca leitura.
class ConversaController extends ChangeNotifier {
  ConversaController({
    required this.coletaId,
    required this.usuarioId,
    required this._api,
    this._fila,
    this._podeEnfileirar,
    this.rotuloDaFila = '',
    this.intervaloMinimo = const Duration(seconds: 5),
    this.intervaloMaximo = const Duration(seconds: 30),
  }) : _intervalo = intervaloMinimo {
    final fila = _fila;
    if (fila != null) {
      fila.addListener(_avisar);
      // Uma mensagem da fila chegou ao servidor: busca já, para a mensagem
      // aparecer no lugar do balão "na fila" sem esperar o próximo ciclo.
      _concluidasNaFila = fila.concluidas.listen((a) {
        if (a.coletaId == coletaId && a.tipo == TipoDeAcao.mensagem) {
          unawaited(buscarNovas());
        }
      });
    }
  }

  final int coletaId;
  final int usuarioId;
  final MensagensApi _api;
  final FilaDeAcoes? _fila;

  /// Diz se o servidor reconhece o código único por ação: **só então** uma
  /// mensagem entra na fila. Sem ele, um reenvio depois de a conexão cair no
  /// meio duplicaria a mensagem.
  final bool Function()? _podeEnfileirar;

  /// Quem escreve para quem, na linha da fila ("Plasmar Embalagens").
  final String rotuloDaFila;
  StreamSubscription<AcaoNaFila>? _concluidasNaFila;
  final Duration intervaloMinimo;
  final Duration intervaloMaximo;

  /// Ciclos seguidos sem novidade que passam antes de o intervalo recuar.
  static const ciclosVaziosParaRecuar = 2;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<Mensagem> _lista = const [];
  List<ReciboDeLeitura> _recibos = const [];
  bool _truncado = false;
  int _ultimoId = 0;
  final Map<int, EstadoDoAnexo> _anexos = {};
  AnexoDaMensagem? _pendente;
  String? _erroDoAnexo;

  /// O texto do erro do anexo que veio de uma permissão negada.
  String? _erroDePermissao;
  bool _enviando = false;
  String? _erroDeEnvio;
  String _termo = '';

  Timer? _timer;
  Duration _intervalo;
  int _ciclosVazios = 0;
  bool _pausado = false;
  bool _buscandoNovas = false;
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<Mensagem> get mensagens => _lista;
  List<ReciboDeLeitura> get recibos => _recibos;
  bool get truncado => _truncado;
  AnexoDaMensagem? get anexoPendente => _pendente;
  String? get erroDoAnexo => _erroDoAnexo;

  /// O erro do anexo é a câmera ou a galeria sem permissão: a pessoa a liga de
  /// novo nos ajustes do aparelho (tela 12.5).
  bool get anexoPrecisaDosAjustes =>
      _erroDoAnexo != null && _erroDoAnexo == _erroDePermissao;
  bool get enviando => _enviando;
  String? get erroDeEnvio => _erroDeEnvio;

  /// O intervalo do próximo ciclo do polling (para os testes e a tela).
  Duration get intervaloAtual => _intervalo;
  bool get pausado => _pausado;

  /// O termo da busca dentro da conversa, já sem espaços nas pontas.
  String get termo => _termo;
  bool get buscando => _termo.isNotEmpty;

  /// As mensagens da busca (ou todas, sem busca). A busca é feita nas mensagens
  /// já carregadas, que são as mais recentes (até 500).
  List<Mensagem> get visiveis {
    if (!buscando) return _lista;
    final t = _termo.toLowerCase();
    return _lista
        .where((m) => (m.texto ?? '').toLowerCase().contains(t))
        .toList(growable: false);
  }

  EstadoDoAnexo? anexoDe(int mensagemId) => _anexos[mensagemId];

  /// Quem escreveu pode ainda não ter ninguém para ler: a conversa de quem
  /// acabou de comprar começa vazia.
  bool get vazia => _lista.isEmpty;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  // ===================== abrir e polling =====================

  /// Abre a conversa (o servidor a marca como lida) e começa o polling.
  Future<void> abrir() async {
    _estado = EstadoDaLista.carregando;
    _erro = null;
    _avisar();
    try {
      final aberta = ConversaAberta.fromJson(await _api.getMensagens(coletaId));
      if (_descartado) return;
      _lista = aberta.mensagens;
      _recibos = aberta.recibos;
      _truncado = aberta.truncado;
      _ultimoId = _lista.isEmpty ? 0 : _lista.last.id;
      _estado = EstadoDaLista.pronto;
      _intervalo = intervaloMinimo;
      _ciclosVazios = 0;
    } on Object catch (e) {
      if (_descartado) return;
      _erro = e is ApiException
          ? e.message
          : 'Não foi possível carregar as mensagens.';
      _estado = EstadoDaLista.erro;
    }
    _avisar();
    if (_estado == EstadoDaLista.pronto) {
      _pedirAnexos();
      _agendar();
    }
  }

  void _agendar() {
    _timer?.cancel();
    _timer = null;
    if (_descartado || _pausado || _estado != EstadoDaLista.pronto) return;
    _timer = Timer(_intervalo, () => unawaited(_ciclo()));
  }

  Future<void> _ciclo() async {
    await buscarNovas();
    _agendar();
  }

  /// Um ciclo do polling: busca o que chegou depois da última mensagem que o app
  /// tem. Falha **em silêncio**: erro de rede a cada 5 segundos encheria a tela
  /// de aviso, e só a abertura (onde a pessoa espera uma resposta) o mostra.
  Future<void> buscarNovas() async {
    if (_buscandoNovas || _estado != EstadoDaLista.pronto || _descartado) {
      return;
    }
    _buscandoNovas = true;
    var chegouDeOutro = false;
    try {
      var continuar = true;
      while (continuar && !_descartado) {
        final delta = MensagensNovas.fromJson(
          await _api.novas(coletaId, depoisDe: _ultimoId),
          depoisDe: _ultimoId,
        );
        if (_descartado) return;
        _recibos = delta.recibos;
        final conhecidas = {for (final m in _lista) m.id};
        final ineditas = delta.mensagens
            .where((m) => !conhecidas.contains(m.id))
            .toList();
        if (ineditas.isNotEmpty) {
          _lista = [..._lista, ...ineditas];
          _ciclosVazios = 0;
          _intervalo = intervaloMinimo;
          chegouDeOutro =
              chegouDeOutro || ineditas.any((m) => !m.ehMinha(usuarioId));
        } else {
          _ciclosVazios++;
          if (_ciclosVazios >= ciclosVaziosParaRecuar) {
            _intervalo = Duration(
              milliseconds: math.min(
                _intervalo.inMilliseconds * 2,
                intervaloMaximo.inMilliseconds,
              ),
            );
          }
        }
        _ultimoId = math.max(_ultimoId, delta.ultimoId);
        // O lote encheu o limite e há mais esperando: pede já, sem esperar.
        continuar = !delta.completo && delta.mensagens.isNotEmpty;
      }
    } on Object {
      // Silêncio de propósito (ver acima).
    } finally {
      _buscandoNovas = false;
    }
    _avisar();
    _pedirAnexos();
    // Mensagem de outra pessoa chegou com a conversa à vista: a leitura é dela.
    if (chegouDeOutro && !_pausado) unawaited(marcarLida());
  }

  /// Marca a conversa como lida agora (alguém está olhando) e atualiza os
  /// recibos. Falha em silêncio.
  Future<void> marcarLida() async {
    try {
      final r = await _api.marcarLida(coletaId);
      if (_descartado) return;
      if (r is Map && r['leitura'] is List) {
        _recibos = recibosDaLista(r['leitura']);
        _avisar();
      }
    } on Object {
      // O servidor também marca ao abrir; perder este aviso não é grave.
    }
  }

  /// O app foi para segundo plano: para o polling (não gasta requisição).
  void pausar() {
    _pausado = true;
    _timer?.cancel();
    _timer = null;
  }

  /// O app voltou à frente: marca a leitura, volta ao ritmo rápido e busca já.
  void retomar() {
    if (!_pausado || _descartado) return;
    _pausado = false;
    _intervalo = intervaloMinimo;
    _ciclosVazios = 0;
    if (_estado != EstadoDaLista.pronto) return;
    unawaited(marcarLida());
    unawaited(_ciclo());
  }

  // ===================== imagens das mensagens =====================

  /// Pede o conteúdo das imagens que ainda não se conhece, uma chamada por
  /// imagem (não vêm junto da lista).
  void _pedirAnexos() {
    for (final m in _lista) {
      if (m.temAnexo && !_anexos.containsKey(m.id)) {
        _anexos[m.id] = const EstadoDoAnexo(SituacaoDoAnexo.carregando);
        unawaited(_carregarAnexo(m.id));
      }
    }
  }

  Future<void> _carregarAnexo(int mensagemId) async {
    EstadoDoAnexo resultado;
    try {
      final r = await _api.anexo(mensagemId);
      if (r is! Map) throw const ApiException('Anexo ilegível.');
      resultado = EstadoDoAnexo(
        SituacaoDoAnexo.pronto,
        AnexoDaMensagem.fromJson(r.cast<String, dynamic>()),
      );
    } on Object {
      resultado = const EstadoDoAnexo(SituacaoDoAnexo.falhou);
    }
    if (_descartado) return;
    _anexos[mensagemId] = resultado;
    _avisar();
  }

  /// "Tentar de novo" numa imagem que não carregou.
  void recarregarAnexo(int mensagemId) {
    _anexos[mensagemId] = const EstadoDoAnexo(SituacaoDoAnexo.carregando);
    _avisar();
    unawaited(_carregarAnexo(mensagemId));
  }

  // ===================== escrever e enviar =====================

  /// Põe uma foto como anexo pendente, se o servidor a aceitar (tipo e 2 MB).
  void anexar(FotoEscolhida foto) {
    _erroDoAnexo = null;
    if (!tiposDeAnexoAceitos.contains(foto.mime)) {
      _erroDoAnexo = 'Escolha uma imagem JPEG, PNG ou WebP.';
      _avisar();
      return;
    }
    final extensao = foto.mime.split('/').last == 'jpeg'
        ? 'jpg'
        : foto.mime.split('/').last;
    final anexo = AnexoDaMensagem.deImagem(
      tipo: foto.mime,
      nome: 'foto.$extensao',
      bytes: foto.bytes,
    );
    if (anexo.conteudo.length > limiteDoAnexoEmCaracteres) {
      _erroDoAnexo = _imagemGrandeDemais;
    } else {
      _pendente = anexo;
    }
    _avisar();
  }

  /// A câmera ou a galeria não deram a foto (permissão negada, por exemplo).
  void falhouAoEscolher(String mensagem, {bool permissaoNegada = false}) {
    _erroDoAnexo = mensagem;
    _erroDePermissao = permissaoNegada ? mensagem : null;
    _avisar();
  }

  void removerAnexo() {
    if (_pendente == null && _erroDoAnexo == null) return;
    _pendente = null;
    _erroDoAnexo = null;
    _avisar();
  }

  /// Envia o [texto] e/ou o anexo pendente. Devolve `true` se foi; se não, o
  /// motivo fica em [erroDeEnvio] e o que a pessoa escreveu continua com ela.
  Future<bool> enviar(String texto) async {
    final t = texto.trim();
    final anexo = _pendente;
    if ((t.isEmpty && anexo == null) || _enviando) return false;
    _enviando = true;
    _erroDeEnvio = null;
    _avisar();
    // Com o servidor reconhecendo o código único, ele vai já nesta primeira
    // tentativa: se a resposta se perder, a fila reenvia com o mesmo código e a
    // mensagem não se duplica. Sem esse reconhecimento a mensagem nem entra na
    // fila (ver [_guardarNaFila]).
    final fila = _fila;
    final codigo = fila != null && (_podeEnfileirar?.call() ?? false)
        ? fila.novoCodigo()
        : null;
    try {
      final r = await _api.enviarMensagem(
        coletaId,
        texto: t.isEmpty ? null : t,
        anexo: anexo?.paraEnvio(),
        chaveUnica: codigo,
      );
      if (r is! Map) throw const ApiException('Resposta inesperada do envio.');
      final nova = Mensagem.fromJson(r.cast<String, dynamic>());
      if (_descartado) return true;
      if (!_lista.any((m) => m.id == nova.id)) _lista = [..._lista, nova];
      _ultimoId = math.max(_ultimoId, nova.id);
      // A imagem enviada já está na mão: não precisa buscá-la de volta.
      if (anexo != null && nova.temAnexo) {
        _anexos[nova.id] = EstadoDoAnexo(SituacaoDoAnexo.pronto, anexo);
      }
      _pendente = null;
      _erroDoAnexo = null;
      _enviando = false;
      // Escreveu: volta ao ritmo rápido do polling.
      _intervalo = intervaloMinimo;
      _ciclosVazios = 0;
      _avisar();
      _agendar();
      return true;
    } on NetworkException catch (e) {
      if (_descartado) return false;
      final guardada = await _guardarNaFila(t, anexo, codigo);
      if (_descartado) return false;
      if (guardada) {
        // Devolve `true`: a mensagem saiu da caixa de texto e está na conversa,
        // como "na fila", até o servidor receber.
        _pendente = null;
        _erroDoAnexo = null;
        _enviando = false;
        _avisar();
        return true;
      }
      _erroDeEnvio ??= e.message;
      _enviando = false;
      _avisar();
      return false;
    } on Object catch (e) {
      if (_descartado) return false;
      _erroDeEnvio = e is ApiException
          ? e.message
          : 'Não foi possível enviar a mensagem.';
      _enviando = false;
      _avisar();
      return false;
    }
  }

  /// As mensagens desta conversa que estão na fila (esperando a conexão, sendo
  /// enviadas ou recusadas), da mais antiga para a mais nova.
  List<AcaoNaFila> get naFila =>
      _fila?.daColeta(coletaId, tipo: TipoDeAcao.mensagem) ?? const [];

  /// Guarda a mensagem na fila. `false` se o servidor não aceita o código único
  /// (a mensagem não entra, e o erro de rede é mostrado) ou se não coube no
  /// aparelho.
  Future<bool> _guardarNaFila(
    String texto,
    AnexoDaMensagem? anexo,
    String? codigo,
  ) async {
    final fila = _fila;
    // Sem código (o servidor não reconhece a chave única quando a mensagem
    // saiu), a mensagem não entra: um reenvio poderia duplicá-la.
    if (fila == null || codigo == null) return false;
    final resumo = texto.isEmpty
        ? 'imagem'
        : (texto.length > 40 ? '${texto.substring(0, 40)}…' : texto);
    try {
      await fila.enfileirar(
        tipo: TipoDeAcao.mensagem,
        coletaId: coletaId,
        titulo: 'Mensagem',
        detalhe: [
          if (rotuloDaFila.isNotEmpty) rotuloDaFila,
          if (texto.isNotEmpty && anexo != null) '“$resumo” com imagem',
          if (texto.isNotEmpty && anexo == null) '“$resumo”',
          if (texto.isEmpty) resumo,
        ].join(' · '),
        metodo: 'POST',
        caminho: 'mensagens/$coletaId',
        corpo: {
          if (texto.isNotEmpty) 'texto': texto,
          if (anexo != null) 'anexo': anexo.paraEnvio(),
        },
        codigo: codigo,
      );
      return true;
    } on FilaIndisponivel catch (e) {
      _erroDeEnvio = e.mensagem;
      return false;
    }
  }

  void limparErroDeEnvio() {
    if (_erroDeEnvio == null) return;
    _erroDeEnvio = null;
    _avisar();
  }

  // ===================== busca =====================

  void buscar(String texto) {
    final novo = texto.trim();
    if (novo == _termo) return;
    _termo = novo;
    _avisar();
  }

  @override
  void dispose() {
    _descartado = true;
    _timer?.cancel();
    _fila?.removeListener(_avisar);
    unawaited(_concluidasNaFila?.cancel());
    super.dispose();
  }
}
