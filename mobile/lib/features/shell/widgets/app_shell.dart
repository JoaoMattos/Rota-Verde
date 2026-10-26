import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/conexao/conexao_controller.dart';
import '../../../core/device/gerente_de_posicao.dart';
import '../../../core/fila/fila_de_acoes.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/theme/tema_da_conta.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../../admin/presentation/contas_screen.dart';
import '../../admin/presentation/dinheiro_screen.dart';
import '../../admin/presentation/pedidos_screen.dart';
import '../../admin/presentation/torre_screen.dart';
import '../../compra/presentation/minhas_compras_screen.dart';
import '../../fila/presentation/fila_screen.dart';
import '../../mapa/presentation/mapa_screen.dart';
import '../../mensagens/presentation/mensagens_screen.dart';
import '../../navigation/controllers/navigation_controller.dart';
import '../../notificacoes/data/aviso.dart';
import '../../notificacoes/presentation/assunto_do_aviso.dart';
import '../../notificacoes/presentation/avisos_controller.dart';
import '../../notificacoes/presentation/estilo_do_aviso.dart';
import '../../notificacoes/presentation/notificacoes_screen.dart';
import '../../transporte/presentation/fretes_screen.dart';
import '../../transporte/presentation/rota_screen.dart';
import '../../vender/presentation/vender_screen.dart';
import '../models/modos.dart';
import '../screens/em_breve_screen.dart';
import '../screens/mais_screen.dart';
import 'navegacao_do_shell.dart';

/// Altura que a barra de abas flutuante ocupa sobre o conteúdo (62 de barra e
/// a folga de baixo).
const double kEspacoDaBarraDeAbas = 86;

/// Monta a tela de uma aba. O padrão mostra "em construção" para o que ainda
/// não foi feito; cada módulo entrega a sua e troca a linha correspondente em
/// [telaPadraoDaAba].
typedef AbaBuilder =
    Widget Function(BuildContext context, AbaId aba, User usuario);

/// O layout único do aplicativo autenticado: a tela da aba ativa (todas vivas
/// num `IndexedStack`, para cada uma guardar o seu estado) e, por cima, a barra
/// de abas flutuante em vidro, com as abas do modo ativo.
///
/// Vários modos (empresa e transportadora) só existem para quem tem os dois
/// papéis; a escolha fica guardada por usuário, e uma escolha antiga que a conta
/// não tem mais é ignorada: o servidor é quem manda nos papéis.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.user,
    required this.roles,
    this.abaBuilder = telaPadraoDaAba,
  });

  final User user;
  final List<UserRole> roles;
  final AbaBuilder abaBuilder;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  late final NavigationController _nav = NavigationController();
  List<Modo> _modos = const [];
  Modo? _modo;
  String? _erro;

  /// Selos de pendências que as abas publicam (o de Comprar, por exemplo).
  final Map<AbaId, int> _selos = {};

  /// A central de notificações da pessoa: consulta o servidor com o aplicativo à
  /// frente, mostra o banner de aviso novo e o número da aba Mais.
  AvisosController? _avisos;

  /// A posição compartilhada numa viagem vale para esta conta nesta casca: se a
  /// casca vai embora, ou a conta troca, o envio para (sair pelo botão já o
  /// desligou antes de o token acabar).
  GerenteDePosicao? _posicao;

  /// A conexão com o servidor e a fila de ações desta conta: a casca abre a
  /// fila ao entrar, a fecha ao sair de cena e mostra o aviso "sem conexão".
  ConexaoController? _conexao;
  FilaDeAcoes? _fila;

  void _definirSelo(AbaId aba, int quantidade) {
    if ((_selos[aba] ?? 0) == quantidade || !mounted) return;
    setState(() => _selos[aba] = quantidade);
  }

  String get _chave => 'navegacao.modo_ativo.${widget.user.id}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resolver();
    unawaited(_restaurar());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final servicos = AppScope.of(context);
    _posicao = servicos.gerenteDePosicao;
    _conexao = servicos.conexao;
    _fila = servicos.fila;
    if (_avisos == null) {
      _avisos = _criarAvisos();
      _reconciliarTema();
      unawaited(_conexao!.iniciar());
      unawaited(_fila!.abrir(widget.user.id));
    }
  }

  /// Acerta o tema deste aparelho com o da conta (o servidor vence; ver
  /// [TemaDaConta]). Roda uma vez por conta que entra e nunca lança.
  void _reconciliarTema() {
    final s = AppScope.of(context);
    unawaited(
      TemaDaConta(
        theme: s.theme,
        api: s.preferencias,
        usuarioId: widget.user.id,
      ).reconciliar(),
    );
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.id != widget.user.id ||
        !listEquals(oldWidget.roles, widget.roles)) {
      if (oldWidget.user.id != widget.user.id) {
        _modo = null;
        _selos.clear();
        // Os avisos eram de outra pessoa, e a posição que ela compartilhava
        // também.
        unawaited(_posicao?.pararTudo() ?? Future<void>.value());
        // A fila também era dela: `abrir` fecha a anterior e lê a desta conta.
        unawaited(_fila?.abrir(widget.user.id) ?? Future<void>.value());
        _avisos?.dispose();
        _avisos = _criarAvisos();
        _reconciliarTema();
      }
      _resolver();
      _nav.reset();
      if (oldWidget.user.id != widget.user.id) unawaited(_restaurar());
    }
  }

  AvisosController _criarAvisos() {
    final c = AvisosController(
      api: AppScope.of(context).notificacoes,
      aoChegar: _avisoNovo,
    );
    c.addListener(() => _definirSelo(AbaId.mais, c.naoLidas));
    final estado = WidgetsBinding.instance.lifecycleState;
    if (estado == null || estado == AppLifecycleState.resumed) c.retomar();
    return c;
  }

  /// Só com o aplicativo à frente o app consulta os avisos; ao voltar, lê na
  /// hora (e um aviso que chegou nesse meio-tempo vira banner).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _avisos?.retomar();
      // Voltou ao app: confere o servidor e envia o que esperava.
      unawaited(_conexao?.sondar() ?? Future<void>.value());
      unawaited(_fila?.enviarAgora() ?? Future<void>.value());
    } else {
      _avisos?.pausar();
    }
  }

  /// Troca para a aba [id] se ela existe no modo ativo.
  bool _irParaAba(AbaId id) {
    final modo = _modo;
    if (modo == null || !mounted) return false;
    final i = abasDoModo(modo, widget.roles).indexWhere((a) => a.id == id);
    if (i < 0) return false;
    _nav.selectTab(i);
    return true;
  }

  /// O banner de aviso novo (tela 10.3): desce por alguns segundos e leva ao
  /// assunto com um toque. Vários de uma vez viram um banner só, que abre a
  /// central.
  void _avisoNovo(List<Aviso> novos) {
    if (!mounted || novos.isEmpty) return;
    final ultimo = novos.last;
    final varios = novos.length > 1;
    showJToast(
      context,
      title: varios
          ? '${novos.length} notificações novas'
          : (ultimo.titulo.isEmpty ? 'Nova notificação' : ultimo.titulo),
      text: varios ? ultimo.titulo : ultimo.mensagem,
      tone: JTone.info,
      icon: estiloDaCategoria(context.j, ultimo.categoria).icone,
      onTap: () {
        if (varios) {
          unawaited(
            Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => NotificacoesScreen(
                  usuario: widget.user,
                  controller: _avisos,
                  irParaAba: _irParaAba,
                ),
              ),
            ),
          );
        } else {
          unawaited(
            abrirAssuntoDoAviso(
              context,
              ultimo,
              usuario: widget.user,
              irParaAba: _irParaAba,
            ),
          );
        }
      },
    );
  }

  void _resolver() {
    _erro = null;
    _modos = modosDaConta(widget.roles);
    if (widget.roles.isEmpty || _modos.isEmpty) {
      _erro = widget.roles.isEmpty
          ? UnknownRoleException('ausente').message
          : 'Esta conta não tem um papel que o aplicativo reconheça.';
      return;
    }
    if (!_modos.contains(_modo)) _modo = _modos.first;
  }

  Future<void> _restaurar() async {
    final usuario = widget.user.id;
    try {
      final prefs = await SharedPreferences.getInstance();
      final salvo = prefs.getString(_chave);
      if (!mounted || usuario != widget.user.id || salvo == null) return;
      final modo = _modos.where((m) => m.name == salvo).firstOrNull;
      if (modo == null || modo == _modo) return;
      setState(() {
        _modo = modo;
        _nav.reset();
      });
    } on Exception {
      // Preferência é conforto, não requisito: sem ela vale o modo padrão.
    }
  }

  Future<void> _salvar(Modo modo) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_chave, modo.name);
    } on Exception {
      // Idem: a troca continua valendo nesta sessão.
    }
  }

  void _trocar(Modo modo) {
    if (!_modos.contains(modo) || modo == _modo) return;
    setState(() {
      _modo = modo;
      _nav.reset();
    });
    unawaited(_salvar(modo));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_posicao?.pararTudo() ?? Future<void>.value());
    // A casca vai embora (sessão expirada ou saída): a fila para de tentar,
    // mas o que esperava fica guardado para quem voltar com a mesma conta.
    _fila?.fechar();
    _conexao?.parar();
    _avisos?.dispose();
    _nav.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_erro != null) {
      return _ErroDePapel(
        mensagem: _erro!,
        onSair: () => AppScope.of(context).auth.logout(),
      );
    }
    final modo = _modo!;
    final abas = abasDoModo(modo, widget.roles);
    final p = context.j;

    return ListenableBuilder(
      listenable: _nav,
      builder: (context, _) {
        final indice = _nav.currentIndex.clamp(0, abas.length - 1);
        return PopScope(
          canPop: !_nav.canGoBack,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _nav.goBack();
          },
          child: Scaffold(
            backgroundColor: p.bg,
            // O aviso "sem conexão" ocupa o alto da tela e empurra o conteúdo
            // para baixo (tela 12.1); com ele, o recuo da barra de status já
            // foi consumido, e as abas não o somam de novo.
            body: Column(
              children: [
                AvisoSemConexao(conexao: _conexao!, fila: _fila!),
                Expanded(
                  child: ListenableBuilder(
                    listenable: _conexao!,
                    builder: (context, filho) => MediaQuery.removePadding(
                      context: context,
                      removeTop: _conexao!.semConexao,
                      child: filho!,
                    ),
                    child: Stack(
                      children: [
                        // A barra de abas flutua sobre o conteúdo; cada aba
                        // recebe o espaço dela como margem de baixo, para a
                        // lista rolar até o fim sem ficar escondida.
                        Builder(
                          builder: (context) {
                            final mq = MediaQuery.of(context);
                            return MediaQuery(
                              data: mq.copyWith(
                                padding: mq.padding.copyWith(
                                  bottom:
                                      mq.padding.bottom + kEspacoDaBarraDeAbas,
                                ),
                              ),
                              child: AvisosDoShell(
                                controller: _avisos!,
                                child: NavegacaoDoShell(
                                  abaAtiva: abas[indice].id,
                                  irPara: (id) {
                                    final i = abas.indexWhere(
                                      (a) => a.id == id,
                                    );
                                    if (i >= 0) _nav.selectTab(i);
                                  },
                                  temAba: (id) => abas.any((a) => a.id == id),
                                  definirSelo: _definirSelo,
                                  child: IndexedStack(
                                    key: ValueKey((widget.user.id, modo)),
                                    index: indice,
                                    children: [
                                      for (final aba in abas)
                                        aba.id == AbaId.mais
                                            ? MaisScreen(
                                                user: widget.user,
                                                modo: modo,
                                                modos: _modos,
                                                onTrocarModo: _trocar,
                                              )
                                            : widget.abaBuilder(
                                                context,
                                                aba.id,
                                                widget.user,
                                              ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: JTabBar(
                            items: [
                              for (final aba in abas)
                                JTabItem(
                                  label: aba.label,
                                  icon: aba.icon,
                                  selectedIcon: aba.selectedIcon,
                                  badge: _selos[aba.id] ?? 0,
                                ),
                            ],
                            index: indice,
                            onChanged: _nav.selectTab,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// O aviso do alto da tela quando o servidor não responde (tela 12.1). Some
/// sozinho quando a conexão volta. Diz o que acontece com as ações: algumas
/// ficam na fila, e quantas já esperam.
class AvisoSemConexao extends StatelessWidget {
  const AvisoSemConexao({super.key, required this.conexao, required this.fila});

  final ConexaoController conexao;
  final FilaDeAcoes fila;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([conexao, fila]),
    builder: (context, _) {
      if (!conexao.semConexao) return const SizedBox.shrink();
      final n = fila.acoes.length;
      return SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: JBanner(
            tone: JTone.warn,
            icon: Icons.cloud_off_rounded,
            title: 'Sem conexão',
            text:
                'Não foi possível falar com o servidor. Algumas ações ficam '
                'na fila e são enviadas quando a conexão voltar.',
            action: n == 0 ? null : 'Ver a fila ($n)',
            onAction: n == 0
                ? null
                : () => unawaited(
                    Navigator.of(context).push<void>(
                      MaterialPageRoute(builder: (_) => const FilaScreen()),
                    ),
                  ),
          ),
        ),
      );
    },
  );
}

/// A tela de cada aba enquanto o módulo dela não foi construído.
Widget telaPadraoDaAba(BuildContext context, AbaId aba, User usuario) {
  if (aba == AbaId.mapa) return MapaScreen(usuario: usuario);
  if (aba == AbaId.comprar) return MinhasComprasScreen(usuario: usuario);
  if (aba == AbaId.vender) return VenderScreen(usuario: usuario);
  if (aba == AbaId.fretes) return FretesScreen(usuario: usuario);
  if (aba == AbaId.rota) return RotaScreen(usuario: usuario);
  if (aba == AbaId.mensagens) return MensagensScreen(usuario: usuario);
  if (aba == AbaId.torre) return const TorreScreen();
  if (aba == AbaId.pedidos) return const PedidosScreen();
  if (aba == AbaId.contas) return const ContasScreen();
  if (aba == AbaId.dinheiro) return const DinheiroScreen();
  final (titulo, icone, tarefa) = switch (aba) {
    AbaId.mapa => ('Mapa', Icons.map_rounded, '#64'),
    AbaId.comprar => ('Comprar', Icons.shopping_bag_rounded, '#66'),
    AbaId.vender => ('Vender', Icons.sell_rounded, '#65'),
    AbaId.fretes => ('Fretes', Icons.local_shipping_rounded, '#69'),
    AbaId.rota => ('Rota', Icons.route_rounded, '#69'),
    AbaId.mensagens => ('Mensagens', Icons.forum_rounded, '#70'),
    AbaId.torre ||
    AbaId.pedidos ||
    AbaId.contas ||
    AbaId.dinheiro ||
    AbaId.mais => ('Mais', Icons.more_horiz_rounded, ''),
  };
  return EmBreveScreen(titulo: titulo, icone: icone, tarefa: tarefa);
}

/// Tela cheia para uma conta cujo papel o aplicativo não reconhece. Deve ser
/// visível, não uma tela em branco.
class _ErroDePapel extends StatelessWidget {
  const _ErroDePapel({required this.mensagem, required this.onSair});

  final String mensagem;
  final Future<void> Function() onSair;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline_rounded, size: 48, color: p.bad),
                const SizedBox(height: 16),
                Text(
                  mensagem,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 24),
                JButton(
                  'Sair',
                  onPressed: () => unawaited(onSair()),
                  block: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
