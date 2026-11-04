import '../../../core/ui/feedback.dart';
import 'dados.dart';
import 'secao.dart';

/// `GET /admin/ajustes`: a configuração que está valendo, lida da própria
/// fonte. Só leitura, de propósito: nenhuma destas regras mora no banco, e um
/// campo que "editasse" a taxa gravaria um número que o cálculo não lê.
class AjustesVisao {
  AjustesVisao._(this._j);

  final Map<String, dynamic> _j;

  factory AjustesVisao.fromJson(Object? resposta) =>
      AjustesVisao._(mapaDe(resposta));

  static SecaoAdmin _regras(String titulo, Object? regras) => SecaoAdmin(
    titulo,
    campos: [
      for (final r in listaDe(regras))
        campo(r['regra'] as String? ?? '—', r['valor']),
    ],
    vazio: 'Sem regras.',
  );

  SecaoAdmin get comissoes => _regras('Comissões', _j['regrasFinanceiras']);
  SecaoAdmin get prazos => _regras('Prazos', _j['prazos']);
  SecaoAdmin get limites => _regras('Limites', _j['limites']);

  SecaoAdmin get administradores {
    final lista = listaDe(_j['administradores']);
    return SecaoAdmin(
      'Administradores',
      subtitulo: '${lista.length}',
      vazio: 'Nenhum administrador.',
      rodape:
          'Para dar ou tirar acesso de administrador: Contas, a conta, '
          '"Acesso de administrador", com motivo. Sempre fica ao menos um '
          'administrador ativo, e ninguém retira o próprio acesso.',
      itens: [
        for (final a in lista)
          if (inteiroDe(a['id']) != null)
            ItemAdmin(
              textoDe(a['nome']) ?? 'Conta #${a['id']}',
              detalhe: textoDe(a['email']),
              etiqueta: a['ativo'] == false
                  ? const EtiquetaAdmin('suspensa', JTone.bad)
                  : const EtiquetaAdmin('ativa', JTone.ok),
              link: LinkAdmin(DestinoDoLink.conta, inteiroDe(a['id'])!),
            ),
      ],
    );
  }

  SecaoAdmin get seguranca => SecaoAdmin(
    'Segurança',
    vazio: 'Sem itens.',
    itens: [
      for (final s in listaDe(_j['seguranca']))
        ItemAdmin(
          textoDe(s['item']) ?? '—',
          detalhe: textoDe(s['detalhe']),
          etiqueta: s['ok'] == true
              ? const EtiquetaAdmin('ok', JTone.ok)
              : const EtiquetaAdmin('pendente', JTone.warn),
        ),
    ],
  );

  SecaoAdmin get registroDeChamadas {
    final r = mapaDe(_j['registroRequisicoes']);
    final ultimoErro = textoDe(r['ultimoErro']);
    return SecaoAdmin(
      'Registro de chamadas à API',
      etiqueta: r['ativo'] == true
          ? const EtiquetaAdmin('gravando', JTone.ok)
          : const EtiquetaAdmin('pausado', JTone.bad),
      campos: [
        campo('O que entra', r['politica']),
        campo(
          'Guardado por',
          inteiroDe(r['retencaoDias']) == null
              ? null
              : '${r['retencaoDias']} dias',
        ),
        campo(
          'Variáveis',
          'LOG_REQUISICOES_TODAS, LOG_REQUISICOES_RETENCAO_DIAS',
        ),
        if (ultimoErro != null)
          campo('Último erro', ultimoErro, tom: JTone.bad),
      ],
    );
  }

  SecaoAdmin get papeisEditaveis => SecaoAdmin(
    'Papéis que o painel pode dar ou tirar',
    subtitulo: 'o de administrador exige motivo',
    campos: [
      campo(
        'Papéis',
        textosDe(_j['papeisEditaveis']).map(rotuloDoPapel).join(', '),
      ),
    ],
  );

  /// [enderecoDaApi]: o endereço que este aplicativo está usando.
  SecaoAdmin ambiente({String? enderecoDaApi}) {
    final a = mapaDe(_j['ambiente']);
    return SecaoAdmin(
      'Ambiente',
      campos: [
        campo('NODE_ENV da API', a['nodeEnv']),
        campo('Serviço no Render', a['servico']),
        campo('Versão publicada (commit)', a['commit']),
        if (enderecoDaApi != null) campo('Endereço da API', enderecoDaApi),
      ],
    );
  }

  /// Os provedores de pagamento e de documentos fiscais, de rotas públicas
  /// (`/pagamentos/provedor`, `/documentos/provedor`). `null` = ainda não lido.
  static SecaoAdmin provedores({Object? pagamento, Object? documentos}) {
    ItemAdmin item(String titulo, Object? v) {
      final p = mapaDe(v);
      if (p.isEmpty) return ItemAdmin(titulo, detalhe: 'sem leitura');
      final simulado = p['simulado'] == true;
      return ItemAdmin(
        titulo,
        detalhe: textoDe(p['aviso']),
        etiqueta: EtiquetaAdmin(
          textoDe(p['nome']) ?? textoDe(p['provedor']) ?? '—',
          simulado ? JTone.warn : JTone.ok,
        ),
      );
    }

    return SecaoAdmin(
      'Provedores',
      itens: [
        item('Pagamento', pagamento),
        item('Documentos fiscais (NF-e e MTR)', documentos),
      ],
    );
  }
}
