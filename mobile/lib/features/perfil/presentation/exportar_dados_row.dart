import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../data/arquivo_de_dados.dart';

/// "Exportar meus dados" (Configurações › Privacidade): pede ao servidor os
/// dados da conta e entrega o arquivo à folha de compartilhamento do sistema,
/// para a pessoa salvar ou enviar. Só aparece quando o servidor anuncia
/// `recursos.exportacaoDeDados`.
///
/// O arquivo tem dados pessoais e sai do app pela escolha da pessoa; a linha
/// avisa para guardá-lo em lugar seguro.
class ExportarMeusDados extends StatefulWidget {
  const ExportarMeusDados({super.key, this.agora = DateTime.now});

  /// O relógio, para o dia no nome do arquivo; os testes fixam um.
  final DateTime Function() agora;

  @override
  State<ExportarMeusDados> createState() => _ExportarMeusDadosState();
}

class _ExportarMeusDadosState extends State<ExportarMeusDados> {
  bool _ocupado = false;

  Future<void> _exportar() async {
    if (_ocupado) return;
    final servicos = AppScope.of(context);
    setState(() => _ocupado = true);
    try {
      final arquivo = ArquivoDeDados.deResposta(
        await servicos.usuarios.exportarMeusDados(),
        widget.agora(),
      );
      await servicos.compartilhador.arquivo(
        bytes: arquivo.bytes,
        nome: arquivo.nome,
        mime: ArquivoDeDados.mime,
        texto: 'Meus dados do Rota Verde',
      );
      if (mounted) {
        showJToast(
          context,
          title: 'Arquivo pronto',
          text: 'Tem dados pessoais: guarde em lugar seguro.',
        );
      }
    } on Object catch (e) {
      if (mounted) {
        showJToast(
          context,
          title: 'Não foi possível exportar',
          text: e is ApiException && e.message.isNotEmpty
              ? e.message
              : 'Tente novamente.',
          tone: JTone.bad,
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return JRow(
      title: 'Exportar meus dados',
      subtitle: 'Um arquivo com os dados da sua conta',
      trailing: _ocupado
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(Icons.ios_share_rounded, size: 20, color: p.tint),
      onTap: _ocupado ? null : () => unawaited(_exportar()),
    );
  }
}
