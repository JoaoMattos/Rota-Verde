// ===================================================================
// ADMINISTRAÇÃO — Saúde do sistema
//
// Só mostra o que o sistema consegue medir de si mesmo. Não há "disponibilidade
// de 30 dias" nem gráfico de CPU: a API não guarda histórico (as medidas são em
// memória e zeram a cada deploy), e desenhar o número sem ter de onde tirá-lo
// seria mentir numa tela cuja função é não mentir.
// ===================================================================

const ADM_ESTADO = {
    ok:      { classe: 'ok', rotulo: 'OPERANDO' },
    atencao: { classe: 'wa', rotulo: 'ATENÇÃO' },
    erro:    { classe: 'er', rotulo: 'COM ERRO' },
    simulado:{ classe: 'si', rotulo: 'SIMULADO' }
};

const AdminEstado = ({ estado }) => {
    const info = ADM_ESTADO[estado] || { classe: 'wa', rotulo: 'SEM DADO' };
    return <span className={`adm-st ${info.classe}`}>{info.rotulo}</span>;
};

// Versão do front publicada, lida da própria tag <script> (o `?v=` que o
// index.html troca a cada publicação).
const admVersaoDoFront = () => {
    const tag = document.querySelector('script[src*="loader.js"]');
    const achado = tag && tag.src && tag.src.match(/[?&]v=([^&]+)/);
    return achado ? achado[1] : '—';
};

const AdminSaude = ({ user }) => {
    const estado = useAdminDados(() => fakeApi.getAdminSaude(), 30000, []);
    const d = estado.dados;

    const doc = d ? d.documentos24h : {};
    const pag = d ? d.pagamentos24h : {};
    const soma = (obj) => Object.keys(obj || {}).reduce((s, k) => s + obj[k], 0);

    const participacaoBase64 = d && d.armazenamento.tamanhoTotalBytes > 0
        ? (d.armazenamento.bytesComBase64 / d.armazenamento.tamanhoTotalBytes) * 100
        : 0;

    return (
        <main className="adm-main">
            <AdminTopo titulo="Saúde do sistema" user={user} estado={estado} intervaloSegundos={30} />
            <AdminErro erro={estado.erro} />

            <div className="adm-banner" role="note">
                <div>
                    <b>OS TRÊS AMBIENTES FALAM COM A MESMA API.</b>{' '}
                    Este site está em <b>{admAmbienteDoSite()}</b> e consulta <code>{API_BASE_URL}</code>. O endereço
                    da API é uma constante em <code>frontend/js/api.js</code>, igual em DEV, QAS e PRD, e o banco é
                    um só (achado de segurança nº 12). Enquanto isso for verdade, homologar em QAS mexe nos dados de DEV.
                </div>
            </div>

            <section className="adm-svc" aria-label="Serviços">
                <div className="adm-p adm-sv">
                    <h3>API (NestJS) {d ? <AdminEstado estado={d.api.estado} /> : null}</h3>
                    <small>{d && d.api.servico ? `Render · ${d.api.servico}` : 'processo em execução'}</small>
                    <dl>
                        <dt>No ar há</dt><dd>{d ? admDuracao(d.api.uptimeSegundos) : '—'}</dd>
                        <dt>Latência p95 (1 h)</dt><dd>{d && d.api.p95Ms !== null ? `${d.api.p95Ms} ms` : '—'}</dd>
                        <dt>Erros 5xx (1 h)</dt><dd>{d ? `${admNumero(d.api.erros5xxNaHora)} de ${admNumero(d.api.requisicoesNaHora)}` : '—'}</dd>
                        <dt>Commit</dt><dd>{d ? (d.api.commit || '—') : '—'}</dd>
                        <dt>Memória</dt><dd>{d ? `${d.api.memoriaMb} MB` : '—'}</dd>
                    </dl>
                </div>

                <div className="adm-p adm-sv">
                    <h3>Banco MySQL {d ? <AdminEstado estado={d.banco.estado} /> : null}</h3>
                    <small>{d && d.banco.estado === 'erro' ? d.banco.detalhe : 'consulta direta pela API'}</small>
                    <dl>
                        <dt>Latência</dt><dd>{d && d.banco.latenciaMs !== null ? `${d.banco.latenciaMs} ms` : '—'}</dd>
                        <dt>Tamanho</dt><dd>{d ? admBytes(d.banco.tamanhoBytes) : '—'}</dd>
                        <dt>Tabelas</dt><dd>{d ? admNumero(d.banco.tabelas) : '—'}</dd>
                        <dt>Conexões</dt><dd>{d && d.banco.conexoes ? `${d.banco.conexoes.abertas}${d.banco.conexoes.maximo ? ' de ' + d.banco.conexoes.maximo : ''}` : 'sem permissão p/ ler'}</dd>
                    </dl>
                </div>

                <div className="adm-p adm-sv">
                    <h3>Documentos fiscais {d && d.provedores.documento ? <AdminEstado estado={d.provedores.documento.estado} /> : null}</h3>
                    <small>{d && d.provedores.documento ? `Provedor ${d.provedores.documento.provedor} · ambiente ${d.provedores.documento.ambiente}` : 'nenhum documento emitido ainda'}</small>
                    <dl>
                        <dt>Emitidos (24 h)</dt><dd>{admNumero(doc.emitido || 0)}</dd>
                        <dt>Pendentes</dt><dd>{admNumero(doc.pendente || 0)}</dd>
                        <dt>Falhas</dt><dd style={{ color: (doc.falhou || 0) > 0 ? 'var(--j-bad)' : undefined }}>{admNumero(doc.falhou || 0)}</dd>
                        <dt>Rejeitados</dt><dd>{admNumero(doc.rejeitado || 0)}</dd>
                    </dl>
                </div>

                <div className="adm-p adm-sv">
                    <h3>Pagamentos {d && d.provedores.pagamento ? <AdminEstado estado={d.provedores.pagamento.estado} /> : null}</h3>
                    <small>{d && d.provedores.pagamento ? `Provedor ${d.provedores.pagamento.provedor}` : 'nenhum pagamento registrado ainda'}</small>
                    <dl>
                        <dt>Criados (24 h)</dt><dd>{admNumero(soma(pag))}</dd>
                        <dt>Liberados</dt><dd>{admNumero(pag.liberado || 0)}</dd>
                        <dt>Em custódia</dt><dd>{admNumero(pag.em_custodia || 0)}</dd>
                        <dt>Expirados / recusados</dt><dd>{admNumero((pag.expirado || 0) + (pag.recusado || 0))}</dd>
                    </dl>
                </div>
            </section>

            <section className="adm-two">
                <div className="adm-p">
                    <div className="adm-ph">Rotas mais lentas <small>última hora · p95 · só esta instância</small></div>
                    <div className="adm-scroll">
                        <table className="adm-t" style={{ minWidth: 520 }}>
                            <thead><tr><th>Rota</th><th className="n">Chamadas</th><th className="n">p95</th><th className="n">Erros 5xx</th></tr></thead>
                            <tbody>
                                {!d ? <tr><td colSpan="4" className="adm-vazio">{estado.erro ? 'Sem dados.' : 'Carregando…'}</td></tr> : null}
                                {d && d.rotasMaisLentas.length === 0 ? (
                                    <tr><td colSpan="4" className="adm-vazio">Sem requisições medidas desde o último deploy.</td></tr>
                                ) : null}
                                {d && d.rotasMaisLentas.map(r => (
                                    <tr key={r.rota}>
                                        <td className="m">{r.rota}</td>
                                        <td className="n">{admNumero(r.chamadas)}</td>
                                        <td className="n" style={{ color: r.p95Ms > 500 ? 'var(--j-warn)' : undefined }}>{Math.round(r.p95Ms)} ms</td>
                                        <td className="n" style={{ color: r.taxaErros > 0.02 ? 'var(--j-bad)' : undefined }}>{admPercentual(r.taxaErros)}</td>
                                    </tr>
                                ))}
                            </tbody>
                        </table>
                    </div>
                </div>

                <div className="adm-p">
                    <div className="adm-ph">Onde isto está rodando</div>
                    <div className="adm-env"><b>Site</b><div><code>{window.location.host || 'arquivo local'} · versão {admVersaoDoFront()}</code></div><span className="adm-st ok">{admAmbienteDoSite()}</span></div>
                    <div className="adm-env"><b>API</b><div><code>{API_BASE_URL}</code></div><span className="adm-st wa">COMPARTILHADA</span></div>
                    <div className="adm-env"><b>Node</b><div><code>{d ? `${d.api.versaoNode} · ${d.api.ambiente}` : '—'}</code></div></div>
                    <div className="adm-env"><b>Medidas</b><div><code>{d ? d.observacoes.metricasPorInstancia : '—'}</code></div></div>
                </div>
            </section>

            <section className="adm-two">
                <div className="adm-p">
                    <div className="adm-ph">Armazenamento <small>risco conhecido</small></div>
                    <div className="adm-pad" style={{ fontSize: 13, lineHeight: 1.55, color: 'var(--j-fg)' }}>
                        Fotos de entrega, fotos dos anúncios e anexos do chat ficam em <b style={{ color: 'var(--j-warn)' }}>base64 dentro do banco</b> (até
                        2 MB cada). O dump, baixado à mão pelo phpMyAdmin, é o primeiro limite a ser atingido.
                        <div className="adm-bar" style={{ height: 10, margin: '12px 0 6px' }}>
                            <i className="w" style={{ width: `${Math.min(100, participacaoBase64)}%` }}></i>
                        </div>
                        <div style={{ display: 'flex', justifyContent: 'space-between', fontFamily: "ui-monospace, monospace", fontSize: 12, color: 'var(--j-fg-2)' }}>
                            <span>{d ? `${admBytes(d.armazenamento.bytesComBase64)} nas tabelas com arquivo` : '—'}</span>
                            <span>{d ? `${admBytes(d.armazenamento.tamanhoTotalBytes)} no total` : ''}</span>
                        </div>
                    </div>
                </div>

                <div className="adm-p">
                    <div className="adm-ph">Maiores tabelas</div>
                    <div className="adm-pad">
                        {!d ? <div className="adm-vazio">Carregando…</div> : null}
                        {d && d.banco.maioresTabelas.length === 0 ? <div className="adm-vazio">Sem leitura de tabelas.</div> : null}
                        {d && d.banco.maioresTabelas.map(t => (
                            <div key={t.tabela} className="adm-ln"><span>{t.tabela}</span><b>{admBytes(t.bytes)} · ~{admNumero(t.linhas)} linhas</b></div>
                        ))}
                    </div>
                </div>
            </section>

            <p className="adm-src">
                Fontes: consultas diretas ao banco (information_schema, SHOW STATUS), tabelas pagamento e documento, e as medidas
                em memória da API. Rotinas de segundo plano não aparecem aqui porque o projeto não tem nenhuma:
                as expirações rodam sob demanda, na hora da consulta.
            </p>
        </main>
    );
};
