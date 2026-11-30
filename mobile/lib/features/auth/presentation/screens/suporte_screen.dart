import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/fields.dart';
import '../../../../core/ui/nav.dart';
import '../../../../core/ui/tiles.dart';

/// Suporte com o agente de IA (tela 1.3).
///
/// Na web o agente é um espaço reservado com **uma resposta fixa**; o
/// aplicativo reproduz isso e diz isso na tela, em vez de fingir uma conversa.
class SuporteScreen extends StatefulWidget {
  const SuporteScreen({super.key});

  static const saudacao =
      'Olá! Sou o agente de IA da Rota Verde. Como posso acelerar o impacto '
      'positivo da sua empresa ou cooperativa hoje?';
  static const resposta =
      'Ótima pergunta! Sou uma IA em fase de integração. Meu modelo logo terá '
      'as conexões necessárias para orientar todo o seu processo na Rota '
      'Verde. Por hora, você pode verificar nossos planos ou mandar um e-mail '
      'para a equipe técnica!';

  @override
  State<SuporteScreen> createState() => _SuporteScreenState();
}

class _SuporteScreenState extends State<SuporteScreen> {
  final _campo = TextEditingController();
  final _rolagem = ScrollController();
  final List<({String texto, bool minha})> _mensagens = [
    (texto: SuporteScreen.saudacao, minha: false),
  ];

  @override
  void dispose() {
    _campo.dispose();
    _rolagem.dispose();
    super.dispose();
  }

  void _enviar() {
    final texto = _campo.text.trim();
    if (texto.isEmpty) return;
    setState(() {
      _mensagens.add((texto: texto, minha: true));
      _campo.clear();
    });
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 500), () {
        if (!mounted) return;
        setState(
          () => _mensagens.add((texto: SuporteScreen.resposta, minha: false)),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Column(
          children: [
            const JNavBar(
              back: 'Voltar',
              title: 'Agente Rota Verde',
              actions: [SizedBox(width: 64)],
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: JBanner(
                tone: JTone.info,
                title: 'Em fase de integração',
                text:
                    'O agente ainda não consulta os seus dados. Respostas de exemplo.',
              ),
            ),
            Expanded(
              child: ListView(
                controller: _rolagem,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                children: [
                  for (final m in _mensagens)
                    Align(
                      alignment: m.minha
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: m.minha ? p.tint : p.bubbleReceived,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(19),
                            topRight: const Radius.circular(19),
                            bottomLeft: Radius.circular(m.minha ? 19 : 6),
                            bottomRight: Radius.circular(m.minha ? 6 : 19),
                          ),
                        ),
                        child: Text(
                          m.texto,
                          style: AppTypography.bodyLarge.copyWith(
                            color: m.minha ? p.tintInk : p.fg,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  const Wrap(
                    spacing: 8,
                    children: [
                      JChip('Ver planos', icon: Icons.sell_outlined),
                      JChip(
                        'contato@rotaverde.com',
                        icon: Icons.mail_outline_rounded,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              decoration: BoxDecoration(
                color: p.glass2,
                border: Border(top: BorderSide(color: p.sep)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 38,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(19),
                        border: Border.all(color: p.sep),
                      ),
                      child: TextField(
                        controller: _campo,
                        onSubmitted: (_) => _enviar(),
                        textInputAction: TextInputAction.send,
                        style: AppTypography.bodyLarge.copyWith(color: p.fg),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isCollapsed: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                          hintText: 'Digite sua mensagem aqui…',
                          hintStyle: AppTypography.bodyLarge.copyWith(
                            color: p.fg3,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  JCircleButton(
                    icon: Icons.arrow_upward_rounded,
                    tooltip: 'Enviar',
                    background: p.tint,
                    foreground: p.tintInk,
                    onTap: _enviar,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
