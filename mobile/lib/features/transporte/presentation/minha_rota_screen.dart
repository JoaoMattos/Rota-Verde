import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/nav.dart';
import 'rota_do_dia_controller.dart';
import 'rota_do_dia_view.dart';

/// A minha rota (RF40) para quem não é transportadora, aberta por Mais: as
/// paradas do dia de quem compra e busca com transporte próprio (a retirada na
/// origem) e de quem vende e entrega (a entrega no destino). Só informa: não
/// há frete a iniciar, e o resto da compra ou da venda continua nas abas
/// Comprar e Vender.
///
/// A transportadora tem a mesma rota na aba Rota, ligada aos fretes.
class MinhaRotaScreen extends StatefulWidget {
  const MinhaRotaScreen({super.key, this.agora});

  /// O relógio, para "hoje"; os testes fixam um.
  final DateTime Function()? agora;

  @override
  State<MinhaRotaScreen> createState() => _MinhaRotaScreenState();
}

class _MinhaRotaScreenState extends State<MinhaRotaScreen> {
  RotaDoDiaController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = RotaDoDiaController(
      rota: AppScope.of(context).rota,
      agora: widget.agora,
    );
    unawaited(_c!.carregar());
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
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
            const JNavBar(back: 'Mais'),
            const JLargeTitle('A minha rota'),
            Expanded(
              child: RefreshIndicator(
                color: p.tint,
                backgroundColor: p.card,
                onRefresh: () => c.carregar(silencioso: true),
                child: ListenableBuilder(
                  listenable: c,
                  builder: (context, _) => ParadasDoDia(controller: c),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
