import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../auth/presentation/widgets/auth_widgets.dart' show JLink;
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/pessoa_bloqueada.dart';
import 'bloqueios_controller.dart';

/// Pessoas bloqueadas, em Configurações › Privacidade: quem a conta bloqueou e
/// o botão de desbloquear. Só aparece quando o servidor anuncia o recurso
/// (`recursos.bloqueio`).
class BloqueadosScreen extends StatefulWidget {
  const BloqueadosScreen({super.key});

  @override
  State<BloqueadosScreen> createState() => _BloqueadosScreenState();
}

class _BloqueadosScreenState extends State<BloqueadosScreen> {
  BloqueiosController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = BloqueiosController(AppScope.of(context).bloqueios);
    unawaited(_c!.carregar());
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _desbloquear(PessoaBloqueada pessoa) async {
    final c = _c!;
    final deu = await c.desbloquear(pessoa.usuarioId);
    if (!mounted) return;
    if (deu) {
      showJToast(
        context,
        title: 'Pessoa desbloqueada',
        text: '${pessoa.nome} volta a poder te escrever.',
      );
    } else {
      showJToast(
        context,
        title: 'Não foi possível desbloquear',
        text: c.erroDeAcao,
        tone: JTone.bad,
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
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const JNavBar(back: 'Privacidade'),
            Expanded(
              child: ListenableBuilder(
                listenable: c,
                builder: (context, _) => ListView(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  children: _filhos(context, c),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _filhos(BuildContext context, BloqueiosController c) {
    const titulo = JLargeTitle(
      'Pessoas bloqueadas',
      subtitle: 'Quem você bloqueou não consegue te escrever.',
    );
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return [titulo, const JLoading(label: 'Carregando…')];
      case EstadoDaLista.erro:
        return [
          titulo,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: JBanner(
              tone: JTone.bad,
              title: 'Não foi possível carregar',
              text: c.erro ?? 'Tente novamente.',
              action: 'Tentar de novo',
              onAction: () => unawaited(c.carregar()),
            ),
          ),
        ];
      case EstadoDaLista.pronto:
        break;
    }
    if (c.pessoas.isEmpty) {
      return [
        titulo,
        const JEmpty(
          icon: Icons.block_rounded,
          title: 'Nenhuma pessoa bloqueada',
          text:
              'Para bloquear alguém, abra a conversa com essa pessoa e use o '
              'botão de denunciar e bloquear.',
        ),
      ];
    }
    return [
      titulo,
      JGroup(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        children: [
          for (final pessoa in c.pessoas)
            JRow(
              title: pessoa.nome,
              subtitle: pessoa.bloqueadaEm == null
                  ? null
                  : 'Bloqueada em ${_data(pessoa.bloqueadaEm!)}',
              trailing: c.desbloqueando(pessoa.usuarioId)
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : JLink(
                      'Desbloquear',
                      onTap: () => unawaited(_desbloquear(pessoa)),
                    ),
            ),
        ],
      ),
    ];
  }

  static String _data(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';
}
