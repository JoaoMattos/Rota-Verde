import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/app_scope.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';

/// Excluir a minha conta (tela 11.8, Privacidade): exigência da App Store
/// (5.1.1(v)) e da Google Play para todo app que cria conta.
///
/// **Depende do servidor.** A rota `DELETE /users/me` ainda não existe; o app só
/// mostra o formulário quando o `GET /health` anuncia `recursos.exclusaoDeConta`
/// (ver [ConexaoController]). Sem isso a tela diz a verdade: a exclusão é pedida
/// por e-mail, e nenhum botão promete o que o servidor não faz.
///
/// A pessoa digita a senha de novo e marca que entendeu que é definitivo. Com a
/// resposta de sucesso o app sai da conta (o que desliga a posição e descarta a
/// fila) e volta para a entrada.
class ExcluirContaScreen extends StatefulWidget {
  const ExcluirContaScreen({super.key});

  static const contato = AppConfig.emailDeContato;

  @override
  State<ExcluirContaScreen> createState() => _ExcluirContaScreenState();
}

class _ExcluirContaScreenState extends State<ExcluirContaScreen> {
  final _senha = TextEditingController();
  bool _entendi = false;
  bool _enviando = false;
  String? _erroDaSenha;
  String? _erro;

  @override
  void dispose() {
    _senha.dispose();
    super.dispose();
  }

  bool get _pode => !_enviando && _entendi && _senha.text.isNotEmpty;

  Future<void> _copiarContato() async {
    await Clipboard.setData(
      const ClipboardData(text: ExcluirContaScreen.contato),
    );
    if (mounted) showJToast(context, title: 'E-mail copiado');
  }

  Future<void> _excluir() async {
    final servicos = AppScope.of(context);
    setState(() {
      _enviando = true;
      _erroDaSenha = null;
      _erro = null;
    });
    try {
      await servicos.usuarios.excluirConta(_senha.text);
    } on UnauthorizedException {
      // Sessão vencida: o cliente já deslogou e a entrada aparece sozinha.
      return;
    } on NetworkException {
      _falhou(erro: 'Sem conexão com o servidor. Tente de novo.');
      return;
    } on ApiException catch (e) {
      if (e.statusCode == 403) {
        _falhou(erroDaSenha: 'Senha incorreta');
      } else {
        _falhou(erro: e.message);
      }
      return;
    }
    if (!mounted) return;
    // O aviso vai para a camada de cima do app: sobrevive à troca de tela.
    showJToast(
      context,
      title: 'Conta excluída',
      text: 'Você saiu do Rota Verde.',
    );
    Navigator.of(context).popUntil((rota) => rota.isFirst);
    await servicos.auth.logout();
  }

  void _falhou({String? erroDaSenha, String? erro}) {
    if (!mounted) return;
    setState(() {
      _enviando = false;
      _erroDaSenha = erroDaSenha;
      _erro = erro;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final servicos = AppScope.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: servicos.conexao,
          builder: (context, _) {
            final disponivel = servicos.conexao.servidorExcluiConta;
            return ListView(
              padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + 24,
              ),
              children: [
                const JNavBar(back: 'Privacidade'),
                JLargeTitle(
                  'Excluir conta',
                  subtitle: disponivel
                      ? 'Isso não pode ser desfeito.'
                      : 'Peça pelo e-mail.',
                ),
                if (disponivel)
                  ..._formulario(servicos.fila.acoes.length)
                else
                  ..._peloEmail(),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _formulario(int acoesNaFila) {
    return [
      const JGroup(
        margin: EdgeInsets.fromLTRB(16, 4, 16, 14),
        children: [
          JRow(
            title: 'O que é apagado',
            subtitle: 'Seu cadastro e o seu acesso ao Rota Verde.',
          ),
          JRow(
            title: 'O que pode ficar',
            subtitle:
                'Registros de compras, vendas e entregas e documentos fiscais '
                'já emitidos, pelo prazo que a lei exige.',
          ),
        ],
      ),
      if (acoesNaFila > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: JBanner(
            tone: JTone.warn,
            title: 'Ações na fila serão descartadas',
            text: acoesNaFila == 1
                ? 'Há 1 ação que ainda não foi enviada ao servidor.'
                : 'Há $acoesNaFila ações que ainda não foram enviadas ao '
                      'servidor.',
          ),
        ),
      JFieldGroup(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        children: [
          JTextField(
            label: 'Sua senha',
            controller: _senha,
            obscure: true,
            enabled: !_enviando,
            error: _erroDaSenha,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() => _erroDaSenha = null),
          ),
        ],
      ),
      JGroup(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        children: [
          JRow(
            leading: JCheck(
              checked: _entendi,
              onChanged: _enviando ? null : (v) => setState(() => _entendi = v),
            ),
            title: 'Entendo que a exclusão é definitiva',
            onTap: _enviando
                ? null
                : () => setState(() => _entendi = !_entendi),
          ),
        ],
      ),
      if (_erro != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: JBanner(tone: JTone.bad, text: _erro!),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: JButton(
          'Excluir minha conta',
          kind: JButtonKind.danger,
          loading: _enviando,
          onPressed: _pode ? () => unawaited(_excluir()) : null,
        ),
      ),
    ];
  }

  List<Widget> _peloEmail() {
    final p = context.j;
    return [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 14),
        child: JBanner(
          tone: JTone.info,
          icon: Icons.mail_outline_rounded,
          title: 'Por enquanto, pelo e-mail',
          text:
              'A exclusão de dentro do aplicativo ainda não está disponível. '
              'Escreva para o endereço abaixo, usando o e-mail do seu '
              'cadastro, pedindo a exclusão da conta.',
        ),
      ),
      JGroup(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        children: [
          JRow(
            title: 'Pedir a exclusão',
            subtitle: ExcluirContaScreen.contato,
            trailing: Icon(Icons.content_copy_rounded, size: 20, color: p.tint),
            onTap: () => unawaited(_copiarContato()),
          ),
        ],
      ),
    ];
  }
}
