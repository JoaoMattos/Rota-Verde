import '../../../core/ui/feedback.dart';
import 'dados.dart';
import 'secao.dart';

/// "OPERANDO", "ATENÇÃO", "COM ERRO" ou "SIMULADO": sempre com palavra, a cor
/// nunca é a única pista.
EtiquetaAdmin etiquetaDoServico(String? estado) => switch (estado) {
  'ok' => const EtiquetaAdmin('OPERANDO', JTone.ok),
  'atencao' => const EtiquetaAdmin('ATENÇÃO', JTone.warn),
  'erro' => const EtiquetaAdmin('COM ERRO', JTone.bad),
  'simulado' => const EtiquetaAdmin('SIMULADO', JTone.info),
  _ => const EtiquetaAdmin('SEM DADO', JTone.warn),
};

/// Quanto do banco é arquivo em base64 (fotos e anexos): o risco conhecido do
/// armazenamento.
class ArmazenamentoDoBanco {
  const ArmazenamentoDoBanco({this.bytesComBase64 = 0, this.bytesTotal = 0});

  final double bytesComBase64;
  final double bytesTotal;

  /// De 0 a 1.
  double get fracao =>
      bytesTotal <= 0 ? 0 : (bytesComBase64 / bytesTotal).clamp(0.0, 1.0);
}

/// `GET /admin/saude`: o que o sistema consegue dizer de si mesmo.
class SaudeVisao {
  SaudeVisao._(this._j);

  final Map<String, dynamic> _j;

  factory SaudeVisao.fromJson(Object? resposta) =>
      SaudeVisao._(mapaDe(resposta));

  Map<String, dynamic> get _api => mapaDe(_j['api']);
  Map<String, dynamic> get _banco => mapaDe(_j['banco']);
  Map<String, dynamic> get _provedores => mapaDe(_j['provedores']);

  DateTime? get geradoEm => dataDe(_j['geradoEm']);

  /// Os quatro cartões de serviço: API, banco, documentos e pagamentos.
  List<SecaoAdmin> get servicos => [_api2, _banco2, _documentos, _pagamentos];

  SecaoAdmin get _api2 {
    final servico = textoDe(_api['servico']);
    final p95 = inteiroDe(_api['p95Ms']);
    return SecaoAdmin(
      'API (NestJS)',
      subtitulo: servico == null ? 'processo em execução' : 'Render · $servico',
      etiqueta: etiquetaDoServico(textoDe(_api['estado'])),
      campos: [
        campo('No ar há', duracaoBr(_api['uptimeSegundos'])),
        campo('Latência p95 (1 h)', p95 == null ? null : '$p95 ms'),
        campo(
          'Erros 5xx (1 h)',
          '${numeroBr(_api['erros5xxNaHora'])} de '
              '${numeroBr(_api['requisicoesNaHora'])}',
          tom: (numeroDe(_api['taxaErros5xx']) ?? 0) > 0.02 ? JTone.bad : null,
        ),
        campo('Commit', _api['commit']),
        campo(
          'Memória',
          inteiroDe(_api['memoriaMb']) == null
              ? null
              : '${_api['memoriaMb']} MB',
        ),
      ],
    );
  }

  SecaoAdmin get _banco2 {
    final estado = textoDe(_banco['estado']);
    final conexoes = mapaDe(_banco['conexoes']);
    final latencia = inteiroDe(_banco['latenciaMs']);
    final maximo = inteiroDe(conexoes['maximo']);
    return SecaoAdmin(
      'Banco MySQL',
      subtitulo: estado == 'erro'
          ? (textoDe(_banco['detalhe']) ?? 'Falha ao consultar o banco.')
          : 'consulta direta pela API',
      etiqueta: etiquetaDoServico(estado),
      campos: [
        campo('Latência', latencia == null ? null : '$latencia ms'),
        campo('Tamanho', bytesBr(_banco['tamanhoBytes'])),
        campo('Tabelas', numeroBr(_banco['tabelas'])),
        campo(
          'Conexões',
          conexoes.isEmpty
              ? 'sem permissão para ler'
              : '${inteiroDe(conexoes['abertas']) ?? 0}'
                    '${maximo == null ? '' : ' de $maximo'}',
        ),
      ],
    );
  }

  SecaoAdmin get _documentos {
    final doc = mapaDe(_j['documentos24h']);
    final provedor = mapaDe(_provedores['documento']);
    final falhas = inteiroDe(doc['falhou']) ?? 0;
    return SecaoAdmin(
      'Documentos fiscais',
      subtitulo: provedor.isEmpty
          ? 'nenhum documento emitido ainda'
          : 'Provedor ${textoDe(provedor['provedor']) ?? '—'} · ambiente '
                '${textoDe(provedor['ambiente']) ?? '—'}',
      etiqueta: provedor.isEmpty
          ? null
          : etiquetaDoServico(textoDe(provedor['estado'])),
      campos: [
        campo('Emitidos (24 h)', numeroBr(doc['emitido'] ?? 0)),
        campo('Pendentes', numeroBr(doc['pendente'] ?? 0)),
        campo('Falhas', numeroBr(falhas), tom: falhas > 0 ? JTone.bad : null),
        campo('Rejeitados', numeroBr(doc['rejeitado'] ?? 0)),
      ],
    );
  }

  SecaoAdmin get _pagamentos {
    final pag = mapaDe(_j['pagamentos24h']);
    final provedor = mapaDe(_provedores['pagamento']);
    final criados = pag.values.fold<int>(0, (s, v) => s + (inteiroDe(v) ?? 0));
    final fora =
        (inteiroDe(pag['expirado']) ?? 0) + (inteiroDe(pag['recusado']) ?? 0);
    return SecaoAdmin(
      'Pagamentos',
      subtitulo: provedor.isEmpty
          ? 'nenhum pagamento registrado ainda'
          : 'Provedor ${textoDe(provedor['provedor']) ?? '—'}',
      etiqueta: provedor.isEmpty
          ? null
          : etiquetaDoServico(textoDe(provedor['estado'])),
      campos: [
        campo('Criados (24 h)', numeroBr(criados)),
        campo('Liberados', numeroBr(pag['liberado'] ?? 0)),
        campo('Em custódia', numeroBr(pag['em_custodia'] ?? 0)),
        campo('Expirados / recusados', numeroBr(fora)),
      ],
    );
  }

  SecaoAdmin get rotasMaisLentas {
    const p95Lento = 500;
    return SecaoAdmin(
      'Rotas mais lentas',
      subtitulo: 'última hora · p95 · só esta instância',
      vazio: 'Sem requisições medidas desde o último deploy.',
      itens: [
        for (final r in listaDe(_j['rotasMaisLentas']))
          ItemAdmin(
            textoDe(r['rota']) ?? '—',
            detalhe:
                '${numeroBr(r['chamadas'])} chamadas · erros 5xx '
                '${percentual(r['taxaErros'])}',
            etiqueta: EtiquetaAdmin(
              '${(numeroDe(r['p95Ms']) ?? 0).round()} ms',
              (numeroDe(r['p95Ms']) ?? 0) > p95Lento
                  ? JTone.warn
                  : JTone.neutral,
            ),
            alerta: (numeroDe(r['taxaErros']) ?? 0) > 0.02,
          ),
      ],
    );
  }

  /// O Node e o aviso de que as medidas são por instância.
  SecaoAdmin get ambiente => SecaoAdmin(
    'Onde a API está rodando',
    campos: [
      campo(
        'Node',
        '${textoDe(_api['versaoNode']) ?? '—'} · '
            '${textoDe(_api['ambiente']) ?? '—'}',
      ),
      campo(
        'Medidas',
        textoDe(mapaDe(_j['observacoes'])['metricasPorInstancia']),
      ),
    ],
  );

  ArmazenamentoDoBanco get armazenamento {
    final a = mapaDe(_j['armazenamento']);
    return ArmazenamentoDoBanco(
      bytesComBase64: numeroDe(a['bytesComBase64']) ?? 0,
      bytesTotal: numeroDe(a['tamanhoTotalBytes']) ?? 0,
    );
  }

  SecaoAdmin get maioresTabelas => SecaoAdmin(
    'Maiores tabelas',
    vazio: 'Sem leitura de tabelas.',
    itens: [
      for (final t in listaDe(_banco['maioresTabelas']))
        ItemAdmin(
          textoDe(t['tabela']) ?? '—',
          detalhe: '${bytesBr(t['bytes'])} · ~${numeroBr(t['linhas'])} linhas',
        ),
    ],
  );
}
