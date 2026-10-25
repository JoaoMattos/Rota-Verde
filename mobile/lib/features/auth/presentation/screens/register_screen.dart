import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/api/api_exceptions.dart';
import '../../../../core/api/models/user.dart';
import '../../../../core/cep/cep_service.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/fields.dart';
import '../../../../core/ui/nav.dart';
import '../controllers/auth_controller.dart';
import '../validators.dart';
import '../widgets/auth_widgets.dart';
import 'termos_screen.dart';

/// Criar conta, em dois passos (telas 1.5 e 1.6).
///
/// Passo 1: pessoa física (CPF) ou empresa (CNPJ), nome, e-mail e **papéis**
/// (a API aceita vários perfis; o desenho de protótipo não tinha este campo e
/// o cadastro da web só cria geradores, então aqui a pessoa escolhe). Passo 2:
/// CEP que preenche o endereço, número, senha com os quatro requisitos ao vivo
/// e o aceite dos termos.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.controller, this.cepService});

  final AuthController controller;
  final CepService? cepService;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  late final CepService _cepService = widget.cepService ?? CepService();

  int _passo = 0;
  bool _empresa = false;
  final Set<UserRole> _papeis = {};

  final _nome = TextEditingController();
  final _razao = TextEditingController();
  final _documento = TextEditingController();
  final _email = TextEditingController();
  final _cep = TextEditingController();
  final _endereco = TextEditingController();
  final _numero = TextEditingController();
  final _senha = TextEditingController();
  final _confirmacao = TextEditingController();

  final Map<String, String?> _erros = {};
  bool _aceitou = false;
  bool _ocupado = false;
  bool? _cepAchado;
  bool _buscandoCep = false;
  String? _mensagem;

  static const _opcoes = <(UserRole, String, String)>[
    (UserRole.gerador, 'Gerador', 'Anuncia resíduos'),
    (UserRole.comprador, 'Comprador', 'Compra resíduos'),
    (UserRole.transportadora, 'Transportadora', 'Faz fretes'),
    (UserRole.cooperativa, 'Cooperativa', 'Compra e transporta'),
  ];

  @override
  void dispose() {
    for (final c in [
      _nome,
      _razao,
      _documento,
      _email,
      _cep,
      _endereco,
      _numero,
      _senha,
      _confirmacao,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _validarPasso1() {
    final erros = <String, String?>{
      'nome': AuthValidators.requiredField(_nome.text),
      if (_empresa) 'razao': AuthValidators.requiredField(_razao.text),
      'documento': AuthValidators.requiredField(_documento.text),
      'email': AuthValidators.email(_email.text),
      'papeis': _papeis.isEmpty ? 'Selecione um papel.' : null,
    };
    setState(() {
      _erros
        ..clear()
        ..addAll(erros);
    });
    return erros.values.every((e) => e == null);
  }

  bool _validarPasso2() {
    final regras = RegrasDeSenha(_senha.text);
    final erros = <String, String?>{
      'cep': CepService.normalizar(_cep.text) == null
          ? 'Informe um CEP com 8 números.'
          : null,
      'endereco': AuthValidators.requiredField(_endereco.text),
      'numero': AuthValidators.requiredField(_numero.text),
      'senha': regras.valida ? null : regras.faltando,
      'confirmacao': _confirmacao.text == _senha.text
          ? null
          : 'As senhas não coincidem.',
      'aceite': _aceitou ? null : 'Aceite os termos para criar a conta.',
    };
    setState(() {
      _erros
        ..clear()
        ..addAll(erros);
    });
    return erros.values.every((e) => e == null);
  }

  Future<void> _buscarCep(String texto) async {
    if (CepService.normalizar(texto) == null) {
      if (_cepAchado != null) setState(() => _cepAchado = null);
      return;
    }
    setState(() => _buscandoCep = true);
    final resultado = await _cepService.buscar(texto);
    if (!mounted) return;
    setState(() {
      _buscandoCep = false;
      _cepAchado = resultado != null;
      if (resultado != null && _endereco.text.trim().isEmpty) {
        _endereco.text = resultado.endereco;
      }
    });
  }

  Future<void> _criar() async {
    if (_ocupado || !_validarPasso2()) return;
    setState(() {
      _ocupado = true;
      _mensagem = null;
    });
    try {
      await widget.controller.register(
        name: _nome.text.trim(),
        email: _email.text.trim(),
        password: _senha.text,
        roles: _papeis.toList(),
        address: _endereco.text.trim(),
        postalCode: _cep.text.trim(),
        number: _numero.text.trim(),
        userType: _empresa ? 'Empresa' : 'Pessoa Fisica',
        cpf: _empresa ? null : _documento.text.trim(),
        cnpj: _empresa ? _documento.text.trim() : null,
        razaoSocial: _empresa ? _razao.text.trim() : null,
      );
      final estado = widget.controller.state;
      if (!mounted) return;
      if (estado.status == AuthStatus.authenticated) {
        Navigator.of(context).popUntil((rota) => rota.isFirst);
      } else {
        setState(() {
          _mensagem = estado.message ?? 'Não foi possível criar a conta.';
        });
      }
    } on ApiException catch (erro) {
      if (mounted) setState(() => _mensagem = erro.message);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _voltar() {
    if (_passo == 0) {
      Navigator.of(context).maybePop();
    } else {
      setState(() {
        _passo = 0;
        _erros.clear();
        _mensagem = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return PopScope(
      canPop: _passo == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _voltar();
      },
      child: Scaffold(
        backgroundColor: p.bg,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              JNavBar(
                back: _passo == 0 ? 'Entrar' : 'Dados',
                onBack: _voltar,
                actions: [
                  Text(
                    'Passo ${_passo + 1} de 2',
                    style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                  ),
                ],
              ),
              _Progresso(passo: _passo),
              if (_passo == 0) _passo1(p) else _passo2(p),
            ],
          ),
        ),
      ),
    );
  }

  Widget _passo1(JPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const JLargeTitle(
        'Crie sua conta',
        subtitle: 'Preencha seus dados para começar.',
        padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JSegmented(
              labels: const ['Pessoa física', 'Empresa'],
              index: _empresa ? 1 : 0,
              onChanged: (i) => setState(() {
                _empresa = i == 1;
                _documento.clear();
              }),
            ),
            const SizedBox(height: 14),
            JFieldGroup(
              children: [
                JTextField(
                  label: 'Nome completo',
                  controller: _nome,
                  error: _erros['nome'],
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                ),
                if (_empresa)
                  JTextField(
                    label: 'Razão social ou nome da empresa',
                    controller: _razao,
                    error: _erros['razao'],
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                  ),
                JTextField(
                  label: _empresa ? 'CNPJ' : 'CPF',
                  controller: _documento,
                  error: _erros['documento'],
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  maxLength: _empresa ? 18 : 14,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9./-]')),
                  ],
                ),
                JTextField(
                  label: 'E-mail',
                  controller: _email,
                  error: _erros['email'],
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.email],
                ),
              ],
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 8),
              child: Text(
                'Como você vai usar o Rota Verde?',
                style: AppTypography.titleMedium.copyWith(color: p.fg),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (papel, rotulo, _) in _opcoes)
                  JChip(
                    rotulo,
                    selected: _papeis.contains(papel),
                    icon: _papeis.contains(papel)
                        ? Icons.check_rounded
                        : null,
                    onTap: () => setState(() {
                      _papeis.contains(papel)
                          ? _papeis.remove(papel)
                          : _papeis.add(papel);
                    }),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
              child: Text(
                _erros['papeis'] ??
                    'Pode marcar mais de um: gerador anuncia, comprador '
                        'compra, transportadora faz fretes e cooperativa '
                        'compra e transporta.',
                style: AppTypography.bodySmall.copyWith(
                  color: _erros['papeis'] != null ? p.bad : p.fg2,
                ),
              ),
            ),
            const SizedBox(height: 14),
            JButton(
              'Continuar',
              size: JButtonSize.capsule,
              onPressed: () {
                if (_validarPasso1()) setState(() => _passo = 1);
              },
            ),
          ],
        ),
      ),
    ],
  );

  Widget _passo2(JPalette p) {
    final regras = RegrasDeSenha(_senha.text);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          JFieldGroup(
            children: [
              JTextField(
                label: 'CEP',
                controller: _cep,
                error: _erros['cep'],
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                maxLength: 9,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9-]')),
                ],
                onChanged: (v) => unawaited(_buscarCep(v)),
                suffix: _buscandoCep
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : _cepAchado == true
                    ? Icon(Icons.check_circle_rounded, color: p.tint, size: 20)
                    : null,
              ),
              JTextField(
                label: 'Endereço',
                controller: _endereco,
                error: _erros['endereco'],
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                hint: _cepAchado == false
                    ? 'CEP não localizado: escreva o endereço'
                    : null,
              ),
              JTextField(
                label: 'Número',
                controller: _numero,
                error: _erros['numero'],
                textInputAction: TextInputAction.next,
              ),
              SenhaField(
                label: 'Senha',
                controller: _senha,
                error: _erros['senha'],
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
              ),
              SenhaField(
                label: 'Confirmar senha',
                controller: _confirmacao,
                error: _erros['confirmacao'],
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.done,
              ),
            ],
          ),
          RequisitosDeSenha(_senha.text),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                JCheck(
                  checked: _aceitou,
                  onChanged: (v) => setState(() => _aceitou = v),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    children: [
                      Text(
                        'Li e aceito os ',
                        style: AppTypography.bodyMedium.copyWith(color: p.fg),
                      ),
                      JLink('Termos de Uso', onTap: _abrirTermos),
                      Text(
                        ' e a ',
                        style: AppTypography.bodyMedium.copyWith(color: p.fg),
                      ),
                      JLink('Política de Privacidade', onTap: _abrirTermos),
                      Text(
                        '.',
                        style: AppTypography.bodyMedium.copyWith(color: p.fg),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_erros['aceite'] != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(38, 4, 4, 0),
              child: Text(
                _erros['aceite']!,
                style: AppTypography.bodySmall.copyWith(color: p.bad),
              ),
            ),
          if (_mensagem != null) ...[
            const SizedBox(height: 14),
            Semantics(
              liveRegion: true,
              child: JBanner(
                tone: JTone.bad,
                text: _mensagem!,
                icon: Icons.error_rounded,
              ),
            ),
          ],
          const SizedBox(height: 14),
          JButton(
            'Criar conta',
            size: JButtonSize.capsule,
            loading: _ocupado,
            onPressed: _criar,
          ),
          if (!regras.valida && _senha.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                regras.faltando!,
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
            ),
        ],
      ),
    );
  }

  void _abrirTermos() => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TermosScreen()),
    ),
  );
}

class _Progresso extends StatelessWidget {
  const _Progresso({required this.passo});

  final int passo;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (var i = 0; i < 2; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: i <= passo ? p.tint : p.fill,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
