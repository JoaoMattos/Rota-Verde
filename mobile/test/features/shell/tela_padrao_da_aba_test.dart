import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/features/admin/presentation/contas_screen.dart';
import 'package:rota_verde/features/admin/presentation/dinheiro_screen.dart';
import 'package:rota_verde/features/admin/presentation/pedidos_screen.dart';
import 'package:rota_verde/features/admin/presentation/torre_screen.dart';
import 'package:rota_verde/features/compra/presentation/minhas_compras_screen.dart';
import 'package:rota_verde/features/mapa/presentation/mapa_screen.dart';
import 'package:rota_verde/features/mensagens/presentation/mensagens_screen.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/screens/em_breve_screen.dart';
import 'package:rota_verde/features/shell/widgets/app_shell.dart';
import 'package:rota_verde/features/transporte/presentation/fretes_screen.dart';
import 'package:rota_verde/features/transporte/presentation/rota_screen.dart';
import 'package:rota_verde/features/vender/presentation/vender_screen.dart';

/// Cada aba da barra inferior tem a sua tela, e nenhuma ficou como "em breve".
void main() {
  const usuario = User(
    id: 1,
    nomeCompleto: 'Ana Souza',
    email: 'ana@example.test',
    roles: [UserRole.gerador],
  );

  const esperado = <AbaId, Type>{
    AbaId.mapa: MapaScreen,
    AbaId.comprar: MinhasComprasScreen,
    AbaId.vender: VenderScreen,
    AbaId.fretes: FretesScreen,
    AbaId.rota: RotaScreen,
    AbaId.mensagens: MensagensScreen,
    AbaId.torre: TorreScreen,
    AbaId.pedidos: PedidosScreen,
    AbaId.contas: ContasScreen,
    AbaId.dinheiro: DinheiroScreen,
    // Montada pela própria casca; o `switch` só precisa ser completo.
    AbaId.mais: EmBreveScreen,
  };

  testWidgets('toda aba tem a tela do seu módulo', (tester) async {
    late BuildContext contexto;
    await tester.pumpWidget(
      Builder(
        builder: (c) {
          contexto = c;
          return const SizedBox.shrink();
        },
      ),
    );

    for (final aba in AbaId.values) {
      expect(
        telaPadraoDaAba(contexto, aba, usuario).runtimeType,
        esperado[aba],
        reason: '$aba',
      );
    }
    expect(esperado.keys.toSet(), AbaId.values.toSet());
  });
}
