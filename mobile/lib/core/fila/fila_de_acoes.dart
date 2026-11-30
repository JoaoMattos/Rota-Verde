import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/api_exceptions.dart';
import '../conexao/conexao_controller.dart';
import 'acao_na_fila.dart';
import 'armazenamento_da_fila.dart';

/// Não foi possível guardar a ação no aparelho (disco cheio, sem permissão).
/// Quem enfileira mostra o motivo: **a fila nunca promete o que não guardou**.
class FilaIndisponivel implements Exception {
  const FilaIndisponivel([
    this.mensagem = 'Não foi possível guardar esta ação neste aparelho.',
  ]);

  final String mensagem;

  @override
  String toString() => mensagem;
}

enum _Desfecho { concluida, semConexao, recusada, sessaoEncerrada, esperar }

class _Resultado {
  const _Resultado(this.desfecho, [this.motivo]);

  final _Desfecho desfecho;
  final String? motivo;
}

/// A fila de ações para quando falta sinal (issue #77, telas 12.1 e 12.2).
///
/// **O que entra:** só o que pode esperar sem enganar ninguém ([TipoDeAcao]).
/// **O que sai:** a requisição guardada, com o código único da ação em
/// `Idempotency-Key`. O servidor executa na primeira vez e, se a conexão cair
/// depois disso e a ação for reenviada, devolve a mesma resposta em vez de
/// repetir a operação.
///
/// **Regras de segurança** (errar aqui duplica a operação de outra pessoa):
/// - uma ação é enviada **uma de cada vez, na ordem**, e nunca em paralelo;
/// - sem resposta do servidor, a ação **continua na fila** com o mesmo código:
///   nunca vira "falhou" por falta de conexão;
/// - só o servidor recusar (4xx) a leva a "falhou", e antes disso, se uma
///   tentativa anterior pode ter chegado, o app confere a coleta para saber se
///   a operação **já tinha sido feita** (e então a ação vale como concluída);
/// - a fila é **por conta**: o arquivo de uma pessoa nunca é enviado com a
///   sessão de outra, e sair da conta a descarta.
class FilaDeAcoes extends ChangeNotifier {
  FilaDeAcoes({
    required this._client,
    required this._armazenamento,
    required this._conexao,
    this.intervalo = const Duration(seconds: 30),
    this.tentativasComErroDoServidor = 5,
    DateTime Function()? agora,
    String Function()? gerarId,
  }) : _agora = agora ?? DateTime.now,
       _gerarId = gerarId ?? _novoId;

  final ApiClient _client;
  final ArmazenamentoDaFila _armazenamento;
  final ConexaoController _conexao;

  /// De quanto em quanto tempo tenta enviar o que está esperando.
  final Duration intervalo;

  /// Quantas vezes seguidas o servidor pode responder erro 5xx antes de a ação
  /// virar "falhou" (um erro 5xx pode ser passageiro, mas não para sempre).
  final int tentativasComErroDoServidor;

  final DateTime Function() _agora;
  final String Function() _gerarId;

  /// O servidor responde assim quando o envio original ainda está rodando.
  static const _aindaEmAndamento =
      'A requisição original ainda está em andamento';

  int? _usuarioId;
  List<AcaoNaFila> _acoes = const [];
  bool _enviando = false;
  Future<void>? _fluxo;
  bool _chegouNova = false;
  bool _descartado = false;
  Timer? _relogio;
  final StreamController<AcaoNaFila> _concluidas =
      StreamController<AcaoNaFila>.broadcast();

  /// A conta de quem é a fila de agora.
  int? get usuarioId => _usuarioId;

  /// Todas as ações, da mais antiga para a mais nova.
  List<AcaoNaFila> get acoes => _acoes;

  /// Esperando a conexão ou sendo enviadas.
  List<AcaoNaFila> get pendentes =>
      _acoes.where((a) => a.pendente).toList(growable: false);

  /// O servidor recusou, esperando a pessoa decidir.
  List<AcaoNaFila> get falhas =>
      _acoes.where((a) => !a.pendente).toList(growable: false);

  /// Quantas ações ainda não foram para o servidor (para o aviso e os números).
  int get quantasPendentes => pendentes.length;

  bool get vazia => _acoes.isEmpty;

  /// Há uma ação sendo enviada neste momento.
  bool get enviando => _enviando;

  /// Cada ação concluída (o servidor aceitou), para as telas relerem o que
  /// mudou.
  Stream<AcaoNaFila> get concluidas => _concluidas.stream;

  /// As ações desta coleta, de um tipo (ou de todos).
  List<AcaoNaFila> daColeta(int coletaId, {TipoDeAcao? tipo}) => _acoes
      .where((a) => a.coletaId == coletaId && (tipo == null || a.tipo == tipo))
      .toList(growable: false);

  /// Há ação desta coleta, deste tipo, que ainda não foi para o servidor.
  bool temPendente(int coletaId, TipoDeAcao tipo) =>
      _acoes.any((a) => a.coletaId == coletaId && a.tipo == tipo && a.pendente);

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Abre a fila desta conta: lê o arquivo e começa a tentar enviar. Uma ação
  /// que estava "enviando" quando o app foi encerrado volta para a fila como
  /// **incerta** (pode ter chegado ao servidor).
  Future<void> abrir(int usuarioId) async {
    if (_usuarioId == usuarioId) return;
    fechar();
    _usuarioId = usuarioId;
    List<AcaoNaFila> lidas;
    try {
      lidas = AcaoNaFila.decodificar(await _armazenamento.ler(usuarioId));
    } on Object {
      lidas = const [];
    }
    if (_descartado || _usuarioId != usuarioId) return;
    _acoes = [
      for (final a in lidas)
        if (a.usuarioId == usuarioId)
          a.estado == EstadoDaAcao.enviando
              ? a.copiarCom(estado: EstadoDaAcao.naFila, incerta: true)
              : a,
    ]..sort((a, b) => a.criadaEm.compareTo(b.criadaEm));
    _relogio = Timer.periodic(intervalo, (_) => unawaited(enviarAgora()));
    _avisar();
    unawaited(enviarAgora());
  }

  /// A sessão acabou (expirou ou o app saiu de cena): para de tentar e solta a
  /// memória. **O arquivo fica**: quem voltar a entrar com a mesma conta
  /// retoma de onde parou.
  void fechar() {
    _relogio?.cancel();
    _relogio = null;
    _usuarioId = null;
    if (_acoes.isNotEmpty) {
      _acoes = const [];
      _avisar();
    }
  }

  /// Sair da conta: **descarta** tudo o que esperava, no aparelho e na
  /// memória. A tela de Mais avisa antes quando há ação na fila.
  Future<void> descartarTudo() async {
    final usuario = _usuarioId;
    _relogio?.cancel();
    _relogio = null;
    _acoes = const [];
    _usuarioId = null;
    _avisar();
    if (usuario == null) return;
    // Não espera o disco: sair da conta não pode depender dele. Se o arquivo
    // não for apagado, ele fica, e só uma conta igual o lê.
    unawaited(_armazenamento.apagar(usuario).catchError((Object _) {}));
  }

  /// Um código único novo para uma ação.
  ///
  /// **A tela pede o código ANTES da primeira tentativa** e o manda nela
  /// (`Idempotency-Key`). Se a conexão cair depois de o servidor executar e
  /// antes da resposta chegar, a ação vai para a fila **com o mesmo código**, e
  /// o servidor reconhece o reenvio. Com o código só no reenvio, o servidor
  /// nunca teria visto a chave da primeira tentativa e executaria de novo.
  String novoCodigo() => _gerarId();

  /// Guarda uma ação. Lança [FilaIndisponivel] se não conseguir guardar no
  /// aparelho. [confirmarRecebimento] e [iniciarViagem] valem uma vez por
  /// coleta: pedir de novo devolve a que já espera. [codigo] é o que a primeira
  /// tentativa mandou (ver [novoCodigo]); sem ele, a fila cria um.
  Future<AcaoNaFila> enfileirar({
    required TipoDeAcao tipo,
    required int coletaId,
    required String titulo,
    required String detalhe,
    required String metodo,
    required String caminho,
    Object? corpo,
    String? codigo,
  }) async {
    final usuario = _usuarioId;
    if (usuario == null) {
      throw const FilaIndisponivel('Entre na conta primeiro.');
    }
    if (tipo != TipoDeAcao.mensagem) {
      for (final a in _acoes) {
        if (a.coletaId == coletaId && a.tipo == tipo && a.pendente) return a;
      }
    }
    final nova = AcaoNaFila(
      id: codigo ?? _gerarId(),
      usuarioId: usuario,
      tipo: tipo,
      coletaId: coletaId,
      titulo: titulo,
      detalhe: detalhe,
      metodo: metodo,
      caminho: caminho,
      corpo: corpo,
      criadaEm: _agora(),
    );
    _acoes = [..._acoes, nova];
    try {
      await _gravar();
    } on Object {
      // Tira só esta: o envio em curso pode ter mexido nas outras.
      _acoes = [
        for (final a in _acoes)
          if (a.id != nova.id) a,
      ];
      _avisar();
      throw const FilaIndisponivel();
    }
    _avisar();
    // Já com conexão (a falha foi passageira): envia sem esperar o relógio.
    if (_fluxo != null) _chegouNova = true;
    if (!_conexao.semConexao) unawaited(enviarAgora());
    return nova;
  }

  /// "Enviar agora" / "Tentar": envia o que está esperando, uma por vez, na
  /// ordem. Para na primeira que ficar sem conexão. Nunca lança.
  ///
  /// Há **um envio só de cada vez**: quem chama enquanto outro está em curso
  /// recebe o mesmo [Future] (e espera o fim dele), em vez de começar um
  /// segundo em paralelo, que mandaria a mesma ação duas vezes.
  Future<void> enviarAgora() {
    final emCurso = _fluxo;
    if (emCurso != null) return emCurso;
    final usuario = _usuarioId;
    if (usuario == null || _conexao.semConexao) return Future<void>.value();
    return _fluxo = _enviarTudo(usuario).whenComplete(() {
      _fluxo = null;
      // Uma ação chegou quando o envio já tinha olhado a fila pela última vez:
      // sem este passo ela esperaria o relógio.
      final repetir = _chegouNova;
      _chegouNova = false;
      if (repetir && !_descartado && _usuarioId == usuario) {
        unawaited(enviarAgora());
      }
    });
  }

  Future<void> _enviarTudo(int usuario) async {
    _enviando = true;
    _avisar();
    try {
      while (!_descartado && _usuarioId == usuario) {
        _chegouNova = false;
        final proxima = _proximaDaVez();
        if (proxima == null) break;
        _trocar(proxima.copiarCom(estado: EstadoDaAcao.enviando));
        await _gravarSemFalhar();
        final r = await _executar(_acoes.firstWhere((a) => a.id == proxima.id));
        if (_descartado || _usuarioId != usuario) return;
        final atual = _acoes.where((a) => a.id == proxima.id).firstOrNull;
        if (atual == null) continue;
        switch (r.desfecho) {
          case _Desfecho.concluida:
            _acoes = [
              for (final a in _acoes)
                if (a.id != atual.id) a,
            ];
            await _gravarSemFalhar();
            _avisar();
            if (!_concluidas.isClosed) _concluidas.add(atual);
          case _Desfecho.recusada:
            _trocar(
              atual.copiarCom(estado: EstadoDaAcao.falhou, motivo: r.motivo),
            );
            await _gravarSemFalhar();
          case _Desfecho.semConexao:
          case _Desfecho.sessaoEncerrada:
          case _Desfecho.esperar:
            // Volta para a fila **incerta**: o envio pode ter chegado. Só a
            // resposta de erro passageiro do servidor conta como tentativa;
            // ficar sem conexão não gasta nenhuma.
            _trocar(
              atual.copiarCom(
                estado: EstadoDaAcao.naFila,
                incerta: true,
                tentativas: r.desfecho == _Desfecho.esperar
                    ? atual.tentativas + 1
                    : atual.tentativas,
              ),
            );
            await _gravarSemFalhar();
            return;
        }
      }
    } finally {
      _enviando = false;
      _avisar();
    }
  }

  /// "Tentar" numa falha: volta para a fila e envia.
  Future<void> tentarDeNovo(String id) async {
    final a = _acoes.where((x) => x.id == id).firstOrNull;
    if (a == null || a.estado != EstadoDaAcao.falhou) return;
    _trocar(
      a.copiarCom(
        estado: EstadoDaAcao.naFila,
        tentativas: 0,
        limparMotivo: true,
        // Recusada antes de chegar a qualquer efeito: a operação não foi feita.
        incerta: false,
      ),
    );
    await _gravarSemFalhar();
    await enviarAgora();
  }

  /// "Descartar": a pessoa desiste da ação (a que falhou, ou uma que ainda
  /// espera). Uma ação que está sendo enviada agora não se descarta.
  Future<void> descartar(String id) async {
    final a = _acoes.where((x) => x.id == id).firstOrNull;
    if (a == null || a.estado == EstadoDaAcao.enviando) return;
    _acoes = [
      for (final x in _acoes)
        if (x.id != id) x,
    ];
    _avisar();
    await _gravarSemFalhar();
  }

  AcaoNaFila? _proximaDaVez() {
    for (final a in _acoes) {
      if (a.estado == EstadoDaAcao.naFila) return a;
    }
    return null;
  }

  void _trocar(AcaoNaFila nova) {
    _acoes = [for (final a in _acoes) a.id == nova.id ? nova : a];
    _avisar();
  }

  Future<void> _gravar() {
    final usuario = _usuarioId;
    if (usuario == null) return Future<void>.value();
    return _armazenamento.gravar(usuario, AcaoNaFila.codificar(_acoes));
  }

  Future<void> _gravarSemFalhar() async {
    try {
      await _gravar();
    } on Object {
      // O que está na memória segue valendo; se o app for encerrado agora, o
      // arquivo antigo (com a ação ainda "na fila") é que vale: no pior caso a
      // ação é reenviada com o MESMO código, e o servidor a reconhece.
    }
  }

  Future<_Resultado> _executar(AcaoNaFila a) async {
    try {
      await _client.request(
        a.metodo,
        a.caminho,
        body: a.corpo,
        decodeMoney: false,
        headers: {'Idempotency-Key': a.id},
      );
      return const _Resultado(_Desfecho.concluida);
    } on UnauthorizedException {
      return const _Resultado(_Desfecho.sessaoEncerrada);
    } on NetworkException {
      return const _Resultado(_Desfecho.semConexao);
    } on ApiException catch (e) {
      final status = e.statusCode ?? 0;
      if (status == 409 && e.message.startsWith(_aindaEmAndamento)) {
        return const _Resultado(_Desfecho.esperar);
      }
      if (status >= 500) {
        if (a.tentativas + 1 >= tentativasComErroDoServidor) {
          return const _Resultado(
            _Desfecho.recusada,
            'O servidor não conseguiu processar esta ação. Tente de novo mais tarde.',
          );
        }
        return const _Resultado(_Desfecho.esperar);
      }
      // O servidor recusou. Se uma tentativa anterior pode ter chegado, a
      // recusa pode ser justamente "já foi feito": confere antes de acusar.
      if (a.incerta) {
        final jaFeita = await _jaEstavaFeita(a);
        if (jaFeita == true) return const _Resultado(_Desfecho.concluida);
        if (jaFeita == null) return const _Resultado(_Desfecho.semConexao);
      }
      return _Resultado(_Desfecho.recusada, e.message);
    } on Object {
      return const _Resultado(
        _Desfecho.recusada,
        'Não foi possível enviar esta ação.',
      );
    }
  }

  /// A operação já tinha sido feita? Confere o estado da coleta no servidor.
  /// `null` quando não deu para saber (sem conexão) ou o tipo não se confere.
  Future<bool?> _jaEstavaFeita(AcaoNaFila a) async {
    final aceitos = switch (a.tipo) {
      TipoDeAcao.confirmarRecebimento => const ['finalizada'],
      TipoDeAcao.iniciarViagem => const ['em_transito', 'finalizada'],
      TipoDeAcao.mensagem => null,
    };
    if (aceitos == null) return false;
    try {
      final r = await _client.get('coletas/${a.coletaId}', decodeMoney: false);
      return r is Map && aceitos.contains(r['status']);
    } on NetworkException {
      return null;
    } on Object {
      return false;
    }
  }

  @override
  void dispose() {
    _descartado = true;
    _relogio?.cancel();
    _relogio = null;
    unawaited(_concluidas.close());
    super.dispose();
  }
}

/// Um código único e difícil de repetir: 32 dígitos hexadecimais de um gerador
/// seguro, no formato de UUID versão 4 (que o servidor aceita: 16 a 64
/// letras, números, hífen e sublinhado).
String _novoId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
  return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-'
      '${h(8)}${h(9)}-${h(10)}${h(11)}${h(12)}${h(13)}${h(14)}${h(15)}';
}
