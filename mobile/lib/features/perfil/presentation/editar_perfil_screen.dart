import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/cep/cep_service.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../data/perfil.dart';
import 'editar_perfil_controller.dart';

/// Editar perfil (tela 11.2): nome, CEP, endereço e número, como na web, mais
/// o "sobre" que os outros leem. E-mail e documento aparecem, mas não se
/// editam (ver [EditarPerfilController]). Salvar volta ao perfil com a conta
/// nova.
class EditarPerfilScreen extends StatefulWidget {
  const EditarPerfilScreen({super.key, required this.usuario});

  final User usuario;

  @override
  State<EditarPerfilScreen> createState() => _EditarPerfilScreenState();
}

class _EditarPerfilScreenState extends State<EditarPerfilScreen> {
  EditarPerfilController? _c;
  late final TextEditingController _nome = TextEditingController(
    text: widget.usuario.nomeCompleto,
  );
  late final TextEditingController _cep = TextEditingController(
    text: CepService.formatar(widget.usuario.cep ?? ''),
  );
  late final TextEditingController _endereco = TextEditingController(
    text: widget.usuario.endereco ?? '',
  );
  late final TextEditingController _numero = TextEditingController(
    text: widget.usuario.numero ?? '',
  );
  late final TextEditingController _sobre = TextEditingController(
    text: widget.usuario.sobre ?? '',
  );

  // Os dois que só se leem.
  late final TextEditingController _email = TextEditingController(
    text: widget.usuario.email,
  );
  late final TextEditingController _documento = TextEditingController(
    text: PerfilDaConta(widget.usuario).documento ?? '',
  );
  Map<String, String> _erros = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = EditarPerfilController(
      original: widget.usuario,
      api: s.usuarios,
      cep: s.cep,
    );
  }

  @override
  void dispose() {
    _c?.dispose();
    _nome.dispose();
    _cep.dispose();
    _endereco.dispose();
    _numero.dispose();
    _sobre.dispose();
    _email.dispose();
    _documento.dispose();
    super.dispose();
  }

  CamposDoPerfil get _campos => CamposDoPerfil(
    nome: _nome.text,
    cep: _cep.text,
    endereco: _endereco.text,
    numero: _numero.text,
    sobre: _sobre.text,
  );

  Future<void> _buscarCep(String texto) async {
    final r = await _c!.buscarCep(texto);
    if (!mounted || r == null) return;
    // Só troca o endereço quando o CEP é outro: o CEP de sempre não apaga o
    // que a pessoa escreveu.
    final mesmoDeAntes =
        CepService.normalizar(widget.usuario.cep ?? '') == r.cep;
    if (CepService.normalizar(_cep.text) == r.cep && !mesmoDeAntes) {
      _endereco.text = r.endereco;
    }
  }

  Future<void> _salvar() async {
    final c = _c!;
    if (c.salvando) return;
    final erros = c.validar(_campos);
    setState(() => _erros = erros);
    if (erros.isNotEmpty) return;
    final servicos = AppScope.of(context);
    final atualizado = await c.salvar(_campos);
    if (atualizado == null || !mounted) return;
    await servicos.auth.atualizarUsuario(atualizado);
    if (!mounted) return;
    showJToast(context, title: 'Perfil atualizado');
    Navigator.of(context).pop(atualizado);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    final perfil = PerfilDaConta(widget.usuario);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JNavBar(
                title: 'Editar perfil',
                leading: JNavAction(
                  'Cancelar',
                  onTap: c.salvando ? null : () => Navigator.of(context).pop(),
                ),
                actions: [
                  JNavAction(
                    c.salvando ? 'Salvando…' : 'Salvar',
                    bold: true,
                    onTap: c.salvando ? null : () => unawaited(_salvar()),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    14,
                    16,
                    MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  children: [
                    if (c.erro != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: JBanner(
                          tone: JTone.bad,
                          title: 'Não foi possível salvar',
                          text: c.erro!,
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    JFieldGroup(
                      children: [
                        JTextField(
                          label: 'Nome completo',
                          controller: _nome,
                          error: _erros['nome'],
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                        ),
                        JTextField(
                          label: 'E-mail',
                          controller: _email,
                          enabled: false,
                        ),
                        if (perfil.documento != null)
                          JTextField(
                            label: perfil.rotuloDoDocumento,
                            controller: _documento,
                            enabled: false,
                          ),
                      ],
                    ),
                    const JSectionFooter(
                      'E-mail e documento não se alteram por aqui: o e-mail '
                      'é o seu acesso e o documento está nas notas fiscais '
                      'já emitidas.',
                    ),
                    const SizedBox(height: 14),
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
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9-]'),
                            ),
                          ],
                          onChanged: (v) => unawaited(_buscarCep(v)),
                          suffix: c.buscandoCep
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : c.cepAchado == true
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: p.tint,
                                  size: 20,
                                )
                              : null,
                        ),
                        JTextField(
                          label: 'Endereço',
                          controller: _endereco,
                          error: _erros['endereco'],
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          hint: c.cepAchado == false
                              ? 'CEP não localizado: confira o endereço'
                              : null,
                        ),
                        JTextField(
                          label: 'Número',
                          controller: _numero,
                          error: _erros['numero'],
                          textInputAction: TextInputAction.next,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    JFieldGroup(
                      children: [
                        JTextField(
                          label: 'Sobre',
                          controller: _sobre,
                          error: _erros['sobre'],
                          hint: 'Conte um pouco sobre você ou a sua empresa',
                          maxLines: 4,
                          maxLength: EditarPerfilController.limiteDoSobre,
                          textCapitalization: TextCapitalization.sentences,
                        ),
                      ],
                    ),
                    const JSectionFooter(
                      'O "sobre" aparece no seu perfil público, para quem '
                      'negocia com você.',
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
