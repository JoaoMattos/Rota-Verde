import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_scope.dart';
import '../../../core/device/seletor_de_foto.dart';
import '../../../core/fila/acao_na_fila.dart';
import '../../../core/format/coleta.dart';
import '../../../core/format/datas.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../bloqueio/presentation/bloquear_sheet.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../../denuncia/data/denuncia.dart';
import '../../denuncia/presentation/denuncia_sheet.dart';
import '../../fila/presentation/fila_screen.dart';
import '../data/conversa.dart';
import '../data/mensagem.dart';
import 'conversa_controller.dart';

/// Abre a conversa de uma coleta em tela cheia (telas 8.2 a 8.6).
///
/// Quem chama sabe o que mostrar no alto enquanto a conversa carrega: [nome] da
/// outra parte, [detalhe] da carga e o [statusColeta]. [papel] escolhe as frases
/// sugeridas para a conversa vazia. Devolve quando a pessoa volta.
Future<void> mostrarConversa(
  BuildContext context, {
  required int coletaId,
  required int usuarioId,
  PapelNaConversa? papel,
  String? nome,
  String? detalhe,
  String? statusColeta,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => ConversaScreen(
      coletaId: coletaId,
      usuarioId: usuarioId,
      papel: papel,
      nome: nome,
      detalhe: detalhe,
      statusColeta: statusColeta,
    ),
  ),
);

/// A conversa de uma coleta: mensagens e linhas do sistema, busca, foto, envio
/// e recibo de leitura.
class ConversaScreen extends StatefulWidget {
  const ConversaScreen({
    super.key,
    required this.coletaId,
    required this.usuarioId,
    this.papel,
    this.nome,
    this.detalhe,
    this.statusColeta,
    this.agora,
    this.intervaloMinimo = const Duration(seconds: 5),
    this.intervaloMaximo = const Duration(seconds: 30),
  });

  final int coletaId;
  final int usuarioId;
  final PapelNaConversa? papel;
  final String? nome;
  final String? detalhe;
  final String? statusColeta;

  /// O relógio, para "Hoje" e "Ontem" nas datas; os testes fixam um.
  final DateTime Function()? agora;
  final Duration intervaloMinimo;
  final Duration intervaloMaximo;

  @override
  State<ConversaScreen> createState() => _ConversaScreenState();
}

class _ConversaScreenState extends State<ConversaScreen>
    with WidgetsBindingObserver {
  ConversaController? _c;
  final _texto = TextEditingController();
  final _busca = TextEditingController();
  bool _buscaAberta = false;

  DateTime get _agora => (widget.agora ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final servicos = AppScope.of(context);
    _c = ConversaController(
      coletaId: widget.coletaId,
      usuarioId: widget.usuarioId,
      api: servicos.mensagens,
      fila: servicos.fila,
      podeEnfileirar: () => servicos.conexao.podeEnfileirarMensagem,
      rotuloDaFila: widget.nome ?? '',
      intervaloMinimo: widget.intervaloMinimo,
      intervaloMaximo: widget.intervaloMaximo,
    );
    unawaited(_c!.abrir());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _c?.pausar();
      case AppLifecycleState.resumed:
        _c?.retomar();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    _texto.dispose();
    _busca.dispose();
    super.dispose();
  }

  void _alternarBusca() {
    setState(() {
      _buscaAberta = !_buscaAberta;
      if (!_buscaAberta) {
        _busca.clear();
        _c!.buscar('');
      }
    });
  }

  Future<void> _enviar() async {
    final c = _c!;
    final texto = _texto.text;
    final ok = await c.enviar(texto);
    if (ok && mounted) setState(_texto.clear);
  }

  Future<void> _anexar() async {
    final origem = await showModalBottomSheet<OrigemDaFoto>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: context.j.dim,
      builder: (_) => const _OpcoesDeAnexo(),
    );
    if (origem == null || !mounted) return;
    final servicos = AppScope.of(context);
    try {
      final foto = await servicos.seletorDeFoto.escolher(origem);
      if (foto != null) _c!.anexar(foto);
    } on FotoIndisponivel catch (e) {
      _c!.falhouAoEscolher(e.mensagem, permissaoNegada: e.permissaoNegada);
    }
  }

  void _abrirImagem(AnexoDaMensagem anexo) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _VisualizadorDeImagem(anexo: anexo),
      ),
    );
  }

  /// Denuncia uma mensagem de outra parte (toque longo no balão).
  Future<void> _denunciarMensagem(Mensagem m) async {
    final de = m.remetenteNome;
    final enviou = await mostrarDenuncia(
      context,
      tipo: TipoDeDenuncia.mensagem,
      referencia:
          'Coleta #${widget.coletaId} · mensagem #${m.id}'
          '${de == null || de.isEmpty ? '' : ' · de $de'}',
      trecho: m.texto ?? (m.temAnexo ? '[imagem]' : null),
    );
    if (enviou && mounted) {
      showJToast(
        context,
        title: 'Denúncia pronta',
        text: 'Confira e envie no seu aplicativo de e-mail.',
      );
    }
  }

  /// O botão de cima: denunciar a conversa e, quando o servidor tem as rotas de
  /// bloqueio, bloquear a outra parte. Sem o bloqueio, vai direto à denúncia.
  Future<void> _opcoesDaConversa() async {
    final partes = [
      for (final r in _c!.recibos)
        if (r.usuarioId != widget.usuarioId) r,
    ];
    if (!AppScope.of(context).conexao.servidorBloqueia || partes.isEmpty) {
      await _denunciarConversa();
      return;
    }
    final escolha = await showModalBottomSheet<Object>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: context.j.dim,
      builder: (_) => _OpcoesDaConversa(partes: partes),
    );
    if (!mounted) return;
    switch (escolha) {
      case final ReciboDeLeitura parte:
        final bloqueou = await mostrarBloqueio(
          context,
          usuarioId: parte.usuarioId,
          nome: parte.nome.isEmpty ? 'esta pessoa' : parte.nome,
          coletaId: widget.coletaId,
        );
        // A conversa deixa de ser dela: volta para a lista.
        if (bloqueou && mounted) Navigator.of(context).pop();
      case _DenunciarConversa():
        await _denunciarConversa();
      case _:
        break;
    }
  }

  /// Denuncia a conversa inteira.
  Future<void> _denunciarConversa() async {
    final enviou = await mostrarDenuncia(
      context,
      tipo: TipoDeDenuncia.conversa,
      referencia:
          'Coleta #${widget.coletaId}'
          '${widget.nome == null ? '' : ' · conversa com ${widget.nome}'}',
    );
    if (enviou && mounted) {
      showJToast(
        context,
        title: 'Denúncia pronta',
        text: 'Confira e envie no seu aplicativo de e-mail.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Só a seta: o nome da outra parte é longo e o texto de voltar o
              // encobriria.
              JNavBar(
                back: '',
                title: widget.nome ?? 'Coleta #${widget.coletaId}',
                actions: [
                  JPressable(
                    onTap: () => unawaited(_opcoesDaConversa()),
                    semanticLabel: 'Denunciar a conversa',
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(Icons.flag_outlined, size: 24, color: p.fg2),
                    ),
                  ),
                  JPressable(
                    onTap: _alternarBusca,
                    semanticLabel: _buscaAberta
                        ? 'Fechar a busca'
                        : 'Buscar na conversa',
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        _buscaAberta
                            ? Icons.close_rounded
                            : Icons.search_rounded,
                        size: 24,
                        color: p.tint,
                      ),
                    ),
                  ),
                ],
              ),
              _Fixada(
                coletaId: widget.coletaId,
                detalhe: widget.detalhe,
                statusColeta: widget.statusColeta,
              ),
              if (_buscaAberta)
                _CampoDeBusca(
                  controller: _busca,
                  resultados: c.visiveis.length,
                  buscando: c.buscando,
                  aoMudar: c.buscar,
                ),
              if (c.truncado)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: JBanner(
                    tone: JTone.warn,
                    text:
                        'Mostrando só as mensagens mais recentes desta conversa.',
                  ),
                ),
              Expanded(child: _corpo(c)),
              _Composer(
                controller: c,
                texto: _texto,
                aoAnexar: () => unawaited(_anexar()),
                aoEnviar: () => unawaited(_enviar()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _corpo(ConversaController c) {
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return const JLoading(label: 'Carregando a conversa…');
      case EstadoDaLista.erro:
        return ListView(
          children: [
            JEmpty(
              icon: Icons.cloud_off_rounded,
              title: 'Não foi possível abrir a conversa',
              text: c.erro ?? 'Tente novamente.',
              action: 'Tentar de novo',
              onAction: () => unawaited(c.abrir()),
            ),
          ],
        );
      case EstadoDaLista.pronto:
        break;
    }
    if (c.vazia && c.naFila.isEmpty) {
      return _ConversaVazia(
        papel: widget.papel,
        aoEscolher: (frase) => setState(() {
          _texto.text = frase;
          _texto.selection = TextSelection.collapsed(offset: frase.length);
        }),
      );
    }
    final visiveis = c.visiveis;
    // As mensagens na fila só aparecem sem busca: ainda não estão no servidor.
    final naFila = c.buscando ? const <AcaoNaFila>[] : c.naFila;
    if (visiveis.isEmpty && naFila.isEmpty) {
      return const JEmpty(
        icon: Icons.search_off_rounded,
        title: 'Nenhuma mensagem encontrada',
        text: 'Tente outra palavra.',
      );
    }
    final itens = [
      ..._itens(visiveis, _agora),
      for (final a in naFila) _NaFila(a),
    ].reversed.toList();
    // A conversa começa pelo fim, onde está o que acabou de ser dito: a lista é
    // invertida, e a mensagem nova aparece embaixo sem ninguém rolar.
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      itemCount: itens.length,
      itemBuilder: (context, i) {
        final item = itens[i];
        return switch (item) {
          _Dia(:final rotulo) => _SeparadorDeDia(rotulo),
          _NaFila(:final acao) => _BalaoNaFila(acao: acao),
          _Msg(:final mensagem) =>
            mensagem.doSistema
                ? _CartaoDoSistema(mensagem: mensagem, termo: c.termo)
                : _Balao(
                    mensagem: mensagem,
                    minha: mensagem.ehMinha(widget.usuarioId),
                    termo: c.termo,
                    mostrarNome: c.recibos.length > 1,
                    status: mensagem.ehMinha(widget.usuarioId)
                        ? statusDeLeitura(mensagem, c.recibos)
                        : null,
                    anexo: mensagem.temAnexo ? c.anexoDe(mensagem.id) : null,
                    aoAbrir: _abrirImagem,
                    aoRecarregar: () => c.recarregarAnexo(mensagem.id),
                    aoDenunciar: mensagem.ehMinha(widget.usuarioId)
                        ? null
                        : () => unawaited(_denunciarMensagem(mensagem)),
                  ),
        };
      },
    );
  }
}

// ===================== itens da lista =====================

sealed class _Item {}

class _Dia extends _Item {
  _Dia(this.rotulo);
  final String rotulo;
}

class _Msg extends _Item {
  _Msg(this.mensagem);
  final Mensagem mensagem;
}

/// Uma mensagem que ainda não chegou ao servidor (está na fila).
class _NaFila extends _Item {
  _NaFila(this.acao);
  final AcaoNaFila acao;
}

/// O balão de uma mensagem na fila: do lado de quem escreveu, mas **marcado**
/// como ainda não enviada, para ninguém achar que a outra parte já a recebeu.
class _BalaoNaFila extends StatelessWidget {
  const _BalaoNaFila({required this.acao});

  final AcaoNaFila acao;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final corpo = acao.corpo;
    final texto = corpo is Map && corpo['texto'] is String
        ? corpo['texto'] as String
        : null;
    final comImagem = corpo is Map && corpo['anexo'] != null;
    final falhou = acao.estado == EstadoDaAcao.falhou;
    final legenda = switch (acao.estado) {
      EstadoDaAcao.naFila => 'Na fila · enviada quando a conexão voltar',
      EstadoDaAcao.enviando => 'Enviando…',
      EstadoDaAcao.falhou => 'Não enviada: ${acao.motivo ?? 'recusada'}',
    };
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          child: JPressable(
            onTap: falhou
                ? () => unawaited(
                    Navigator.of(context).push<void>(
                      MaterialPageRoute(builder: (_) => const FilaScreen()),
                    ),
                  )
                : null,
            child: Opacity(
              opacity: 0.72,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                decoration: BoxDecoration(
                  color: p.tintBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: falhou ? p.bad : p.tint.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (comImagem)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.image_rounded, size: 18, color: p.fg2),
                          const SizedBox(width: 6),
                          Text(
                            'Imagem',
                            style: AppTypography.bodyMedium.copyWith(
                              color: p.fg2,
                            ),
                          ),
                        ],
                      ),
                    if (texto != null)
                      Text(
                        texto,
                        style: AppTypography.bodyMedium.copyWith(color: p.fg),
                      ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          falhou
                              ? Icons.error_rounded
                              : Icons.cloud_upload_rounded,
                          size: 14,
                          color: falhou ? p.bad : p.fg2,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            legenda,
                            style: AppTypography.bodySmall.copyWith(
                              color: falhou ? p.bad : p.fg2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// As mensagens em ordem, com um separador a cada troca de dia.
List<_Item> _itens(List<Mensagem> mensagens, DateTime agora) {
  final itens = <_Item>[];
  DateTime? ultimoDia;
  for (final m in mensagens) {
    final dia = soData(m.criadoEm);
    if (ultimoDia == null || dia != ultimoDia) {
      itens.add(_Dia(_rotuloDoDia(dia, agora)));
      ultimoDia = dia;
    }
    itens.add(_Msg(m));
  }
  return itens;
}

String _rotuloDoDia(DateTime dia, DateTime agora) {
  final dias = soData(agora).difference(dia).inDays;
  return switch (dias) {
    0 => 'Hoje',
    1 => 'Ontem',
    _ => diaCurto(dia),
  };
}

class _SeparadorDeDia extends StatelessWidget {
  const _SeparadorDeDia(this.rotulo);

  final String rotulo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Center(
      child: Text(
        rotulo.toUpperCase(),
        style: AppTypography.labelSmall.copyWith(color: context.j.fg2),
      ),
    ),
  );
}

// ===================== mensagens =====================

/// O texto com o trecho buscado em destaque.
Widget _textoComDestaque(
  String texto,
  String termo, {
  required TextStyle estilo,
  required Color fundoDoDestaque,
}) {
  if (termo.isEmpty) return Text(texto, style: estilo);
  final achados = RegExp(
    RegExp.escape(termo),
    caseSensitive: false,
  ).allMatches(texto).toList();
  if (achados.isEmpty) return Text(texto, style: estilo);
  final partes = <TextSpan>[];
  var fim = 0;
  for (final a in achados) {
    if (a.start > fim) {
      partes.add(TextSpan(text: texto.substring(fim, a.start)));
    }
    partes.add(
      TextSpan(
        text: texto.substring(a.start, a.end),
        style: TextStyle(backgroundColor: fundoDoDestaque),
      ),
    );
    fim = a.end;
  }
  if (fim < texto.length) partes.add(TextSpan(text: texto.substring(fim)));
  return Text.rich(TextSpan(children: partes), style: estilo);
}

class _Balao extends StatelessWidget {
  const _Balao({
    required this.mensagem,
    required this.minha,
    required this.termo,
    required this.mostrarNome,
    required this.status,
    required this.anexo,
    required this.aoAbrir,
    required this.aoRecarregar,
    this.aoDenunciar,
  });

  final Mensagem mensagem;
  final bool minha;
  final String termo;
  final bool mostrarNome;
  final ({StatusDeLeitura estado, String? detalhe})? status;
  final EstadoDoAnexo? anexo;
  final void Function(AnexoDaMensagem) aoAbrir;
  final VoidCallback aoRecarregar;

  /// Toque longo no balão de outra parte: denunciar a mensagem. `null` nas
  /// minhas (ninguém denuncia a própria mensagem).
  final VoidCallback? aoDenunciar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final corDoTexto = minha ? p.tintInk : p.fg;
    final corSecundaria = minha ? p.tintInk.withValues(alpha: 0.75) : p.fg2;
    final m = mensagem;
    final nome = m.remetenteNome;
    return Align(
      alignment: minha ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: aoDenunciar,
        child: Container(
          margin: const EdgeInsets.only(bottom: 4),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: minha ? p.tint : p.bubbleReceived,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(19),
              topRight: const Radius.circular(19),
              bottomLeft: Radius.circular(minha ? 19 : 6),
              bottomRight: Radius.circular(minha ? 6 : 19),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!minha && mostrarNome && nome != null && nome.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    nome,
                    style: AppTypography.pill.copyWith(color: p.tint),
                  ),
                ),
              if (m.temAnexo)
                Padding(
                  padding: EdgeInsets.only(bottom: m.texto == null ? 0 : 6),
                  child: _ImagemDaMensagem(
                    estado: anexo,
                    aoAbrir: aoAbrir,
                    aoRecarregar: aoRecarregar,
                    cor: corDoTexto,
                  ),
                ),
              if (m.texto != null)
                _textoComDestaque(
                  m.texto!,
                  termo,
                  estilo: AppTypography.bodyLarge.copyWith(color: corDoTexto),
                  fundoDoDestaque: const Color(0xFFFFD60A),
                ),
              const SizedBox(height: 2),
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      hora(m.criadoEm.hour, m.criadoEm.minute),
                      style: AppTypography.bodySmall.copyWith(
                        color: corSecundaria,
                        fontSize: 11,
                      ),
                    ),
                    if (status != null) ...[
                      const SizedBox(width: 4),
                      Tooltip(
                        message: status!.detalhe ?? '',
                        child: Semantics(
                          label: status!.estado == StatusDeLeitura.visto
                              ? 'Visto'
                              : 'Enviado',
                          child: Icon(
                            status!.estado == StatusDeLeitura.visto
                                ? Icons.done_all_rounded
                                : Icons.done_rounded,
                            size: 14,
                            color: corSecundaria,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A imagem de uma mensagem: carregando, a foto (toque para ampliar) ou a falha
/// com "Tentar de novo".
class _ImagemDaMensagem extends StatelessWidget {
  const _ImagemDaMensagem({
    required this.estado,
    required this.aoAbrir,
    required this.aoRecarregar,
    required this.cor,
  });

  final EstadoDoAnexo? estado;
  final void Function(AnexoDaMensagem) aoAbrir;
  final VoidCallback aoRecarregar;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    if (e == null || e.situacao == SituacaoDoAnexo.carregando) {
      return Container(
        width: 180,
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          'Carregando imagem…',
          style: AppTypography.bodySmall.copyWith(color: cor),
        ),
      );
    }
    final anexo = e.anexo;
    if (e.situacao == SituacaoDoAnexo.falhou || anexo == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Não foi possível carregar a imagem.',
            style: AppTypography.bodyMedium.copyWith(color: cor),
          ),
          JPressable(
            onTap: aoRecarregar,
            semanticLabel: 'Tentar de novo',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'Tentar de novo',
                style: AppTypography.bodyMedium.copyWith(
                  color: cor,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        ],
      );
    }
    return JPressable(
      onTap: () => aoAbrir(anexo),
      semanticLabel: 'Abrir a imagem',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          anexo.bytes,
          width: 220,
          height: 160,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => SizedBox(
            width: 220,
            height: 60,
            child: Center(
              child: Text(
                'Imagem ilegível.',
                style: AppTypography.bodySmall.copyWith(color: cor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Uma linha escrita pelo sistema (compra aceita, pagamento confirmado…): não é
/// balão de ninguém, é um cartão centralizado com o ícone do evento.
class _CartaoDoSistema extends StatelessWidget {
  const _CartaoDoSistema({required this.mensagem, required this.termo});

  final Mensagem mensagem;
  final String termo;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final m = mensagem;
    final cores = coresDoTom(p, JTone.neutral);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.88,
          ),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              JTile(
                icon: iconeDoEvento(m.evento),
                size: 34,
                background: cores.fundo,
                foreground: p.tint,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rotuloDoEvento(m.evento),
                      style: AppTypography.footnote.copyWith(
                        color: p.fg,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                    if (m.texto != null)
                      _textoComDestaque(
                        m.texto!,
                        termo,
                        estilo: AppTypography.bodySmall.copyWith(color: p.fg2),
                        fundoDoDestaque: const Color(0xFFFFD60A),
                      ),
                    Text(
                      hora(m.criadoEm.hour, m.criadoEm.minute),
                      style: AppTypography.bodySmall.copyWith(
                        color: p.fg3,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===================== partes da tela =====================

/// O estado atual da operação, fixado no alto: qual coleta e em que ponto está.
class _Fixada extends StatelessWidget {
  const _Fixada({
    required this.coletaId,
    required this.detalhe,
    required this.statusColeta,
  });

  final int coletaId;
  final String? detalhe;
  final String? statusColeta;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final texto = [
      'Coleta #$coletaId',
      if (detalhe != null && detalhe!.isNotEmpty) detalhe!,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.push_pin_rounded, size: 16, color: p.fg3),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyMedium.copyWith(color: p.fg),
            ),
          ),
          if (statusColeta != null && statusColeta!.isNotEmpty) ...[
            const SizedBox(width: 8),
            JPill(rotuloDaColeta(statusColeta), tone: JTone.info),
          ],
        ],
      ),
    );
  }
}

class _CampoDeBusca extends StatelessWidget {
  const _CampoDeBusca({
    required this.controller,
    required this.resultados,
    required this.buscando,
    required this.aoMudar,
  });

  final TextEditingController controller;
  final int resultados;
  final bool buscando;
  final ValueChanged<String> aoMudar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: p.fill,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 20, color: p.fg3),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: controller,
                autofocus: true,
                onChanged: aoMudar,
                cursorColor: p.tint,
                style: AppTypography.bodyLarge.copyWith(color: p.fg),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: 'Buscar nesta conversa',
                  hintStyle: AppTypography.bodyLarge.copyWith(color: p.fg3),
                ),
              ),
            ),
            if (buscando)
              Text(
                resultados == 1 ? '1 resultado' : '$resultados resultados',
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
          ],
        ),
      ),
    );
  }
}

/// A conversa que ainda não tem mensagem: diz que dá para começar e sugere uma
/// primeira frase (que só vai para o campo; a pessoa a envia se quiser).
class _ConversaVazia extends StatelessWidget {
  const _ConversaVazia({required this.papel, required this.aoEscolher});

  final PapelNaConversa? papel;
  final ValueChanged<String> aoEscolher;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final sugestoes = papel?.sugestoes ?? const <String>[];
    return ListView(
      children: [
        const JEmpty(
          icon: Icons.forum_rounded,
          title: 'Envie uma mensagem para iniciar o chat',
          text:
              'A conversa fica ligada a esta coleta, com os avisos da compra.',
        ),
        if (sugestoes.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Text(
              'COMEÇAR COM',
              textAlign: TextAlign.center,
              style: AppTypography.labelSmall.copyWith(color: p.fg2),
            ),
          ),
          // Cartões de largura inteira, e não chips: a frase é longa e quebra
          // em linhas, o que um chip de uma linha só não faz.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in sugestoes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: JPressable(
                      onTap: () => aoEscolher(s),
                      semanticLabel: s,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 18,
                              color: p.tint,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                s,
                                style: AppTypography.bodyMedium.copyWith(
                                  color: p.fg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A barra de baixo: o clipe, o campo e o botão de enviar, com a prévia da
/// foto anexada e o motivo das falhas por cima.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.texto,
    required this.aoAnexar,
    required this.aoEnviar,
  });

  final ConversaController controller;
  final TextEditingController texto;
  final VoidCallback aoAnexar;
  final VoidCallback aoEnviar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    final anexo = c.anexoPendente;
    return ListenableBuilder(
      listenable: texto,
      builder: (context, _) {
        final pode =
            (texto.text.trim().isNotEmpty || anexo != null) && !c.enviando;
        return Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          decoration: BoxDecoration(
            color: p.glass2,
            border: Border(top: BorderSide(color: p.sep)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (anexo != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          anexo.bytes,
                          width: 56,
                          height: 56,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const SizedBox(width: 56, height: 56),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Foto pronta para enviar',
                          style: AppTypography.bodyMedium.copyWith(
                            color: p.fg2,
                          ),
                        ),
                      ),
                      JButton(
                        'Remover',
                        kind: JButtonKind.alt,
                        size: JButtonSize.small,
                        block: false,
                        onPressed: c.removerAnexo,
                      ),
                    ],
                  ),
                ),
              if (c.erroDoAnexo != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: JBanner(
                    tone: JTone.bad,
                    text: c.erroDoAnexo!,
                    action: c.anexoPrecisaDosAjustes
                        ? 'Abrir os ajustes'
                        : null,
                    onAction: c.anexoPrecisaDosAjustes
                        ? () => unawaited(
                            AppScope.of(context).ajustes.abrirOsDoApp(),
                          )
                        : null,
                  ),
                ),
              if (c.erroDeEnvio != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: JBanner(tone: JTone.bad, text: c.erroDeEnvio!),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  JCircleButton(
                    icon: Icons.attach_file_rounded,
                    tooltip: 'Anexar imagem',
                    size: 38,
                    foreground: p.fg2,
                    onTap: c.enviando ? null : aoAnexar,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 38),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(19),
                        border: Border.all(color: p.sep),
                      ),
                      child: TextField(
                        controller: texto,
                        minLines: 1,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(5000),
                        ],
                        onChanged: (_) => c.limparErroDeEnvio(),
                        cursorColor: p.tint,
                        style: AppTypography.bodyLarge.copyWith(color: p.fg),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isCollapsed: true,
                          hintText: 'Escreva sua mensagem…',
                          hintStyle: AppTypography.bodyLarge.copyWith(
                            color: p.fg3,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Opacity(
                    opacity: pode || c.enviando ? 1 : 0.4,
                    child: JCircleButton(
                      icon: c.enviando
                          ? Icons.hourglass_top_rounded
                          : Icons.arrow_upward_rounded,
                      tooltip: c.enviando ? 'Enviando' : 'Enviar',
                      size: 38,
                      background: p.tint,
                      foreground: p.tintInk,
                      onTap: pode ? aoEnviar : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A folha que pergunta de onde vem a foto.
class _OpcoesDeAnexo extends StatelessWidget {
  const _OpcoesDeAnexo();

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    Widget opcao(IconData icone, String titulo, OrigemDaFoto origem) =>
        JPressable(
          onTap: () => Navigator.of(context).pop(origem),
          semanticLabel: titulo,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                JTile(
                  icon: icone,
                  size: 40,
                  background: p.tintBg,
                  foreground: p.tint,
                ),
                const SizedBox(width: 14),
                Text(
                  titulo,
                  style: AppTypography.titleMedium.copyWith(color: p.fg),
                ),
              ],
            ),
          ),
        );
    return JSheetSurface(
      child: Padding(
        padding: EdgeInsets.only(
          top: 8,
          bottom: MediaQuery.paddingOf(context).bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Anexar imagem',
              style: AppTypography.displayMedium.copyWith(color: p.fg),
            ),
            const SizedBox(height: 4),
            opcao(
              Icons.photo_camera_rounded,
              'Tirar foto',
              OrigemDaFoto.camera,
            ),
            opcao(
              Icons.photo_library_rounded,
              'Escolher da galeria',
              OrigemDaFoto.galeria,
            ),
            const SizedBox(height: 4),
            JButton(
              'Cancelar',
              kind: JButtonKind.alt,
              size: JButtonSize.capsule,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

/// A escolha "denunciar a conversa" da folha de [_OpcoesDaConversa]; bloquear
/// devolve a própria parte.
class _DenunciarConversa {
  const _DenunciarConversa();
}

/// A folha do botão de cima da conversa: denunciar a conversa ou bloquear uma
/// das outras partes. Só abre com o bloqueio no servidor.
class _OpcoesDaConversa extends StatelessWidget {
  const _OpcoesDaConversa({required this.partes});

  final List<ReciboDeLeitura> partes;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    Widget opcao(IconData icone, String titulo, Object escolha, JTone tom) {
      final cores = coresDoTom(p, tom);
      return JPressable(
        onTap: () => Navigator.of(context).pop(escolha),
        semanticLabel: titulo,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              JTile(
                icon: icone,
                size: 40,
                background: cores.fundo,
                foreground: cores.texto,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  titulo,
                  style: AppTypography.titleMedium.copyWith(color: p.fg),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return JSheetSurface(
      child: Padding(
        padding: EdgeInsets.only(
          top: 8,
          bottom: MediaQuery.paddingOf(context).bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Denunciar ou bloquear',
              style: AppTypography.displayMedium.copyWith(color: p.fg),
            ),
            const SizedBox(height: 4),
            opcao(
              Icons.flag_outlined,
              'Denunciar a conversa',
              const _DenunciarConversa(),
              JTone.warn,
            ),
            for (final parte in partes)
              opcao(
                Icons.block_rounded,
                'Bloquear ${parte.nome.isEmpty ? 'esta pessoa' : parte.nome}',
                parte,
                JTone.bad,
              ),
            const SizedBox(height: 4),
            JButton(
              'Cancelar',
              kind: JButtonKind.alt,
              size: JButtonSize.capsule,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

/// A foto em tela cheia (tela 8.5), com zoom, fechar e compartilhar (a folha do
/// sistema também serve para salvá-la).
class _VisualizadorDeImagem extends StatelessWidget {
  const _VisualizadorDeImagem({required this.anexo});

  final AnexoDaMensagem anexo;

  Future<void> _compartilhar(BuildContext context) async {
    try {
      await AppScope.of(context).compartilhador.arquivo(
        bytes: anexo.bytes,
        nome: anexo.nome,
        mime: anexo.tipo,
      );
    } on Object {
      if (!context.mounted) return;
      showJToast(
        context,
        title: 'Não foi possível compartilhar',
        text: 'Tente de novo.',
        tone: JTone.bad,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: Image.memory(
                    anexo.bytes,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Text(
                      'Imagem ilegível.',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 12,
              child: JCircleButton(
                icon: Icons.close_rounded,
                tooltip: 'Fechar',
                background: const Color(0x66FFFFFF),
                foreground: Colors.white,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
            Positioned(
              top: 8,
              right: 12,
              child: JCircleButton(
                icon: Icons.ios_share_rounded,
                tooltip: 'Compartilhar',
                background: const Color(0x66FFFFFF),
                foreground: Colors.white,
                onTap: () => unawaited(_compartilhar(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
