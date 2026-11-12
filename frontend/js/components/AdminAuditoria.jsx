// ===================================================================
// ADMINISTRAÇÃO — Auditoria
//
// A trilha (log_auditoria) com filtro, paginação, comparação antes/depois e
// exportação. Atende o RNF06, que até esta tela não tinha nem gravação.
// ===================================================================

const ADM_ACOES = ['criar', 'atualizar', 'deletar', 'login', 'logout', 'exportar', 'agendar', 'cancelar', 'aprovar', 'recusar'];

const ADM_PERIODOS_AUDITORIA = [
    { id: '24h', rotulo: 'Últimas 24 horas', horas: 24 },
    { id: '7d', rotulo: 'Últimos 7 dias', horas: 24 * 7 },
    { id: '30d', rotulo: 'Últimos 30 dias', horas: 24 * 30 }
];

const ADM_COR_ACAO = {
    criar: 'g', atualizar: 'b', deletar: 'r', login: 'g', logout: 'x',
    exportar: 'a', agendar: 'b', cancelar: 'v', aprovar: 'c', recusar: 'r'
};

const ADM_FILTROS_VAZIOS = {
    acoes: [], entidade: '', ator: '', ip: '', periodo: '24h', apenasAdmin: false, apenasFalhas: false
};

// Os filtros como a API os espera. O `desde` é calculado AQUI, no momento de
// aplicar, e fica congelado no objeto: se fosse recalculado a cada renderização
// a lista mudaria sozinha, e a paginação perderia o fio.
const admParametrosAuditoria = (f) => {
    const periodo = ADM_PERIODOS_AUDITORIA.find(p => p.id === f.periodo) || ADM_PERIODOS_AUDITORIA[0];
    return {
        acoes: f.acoes.join(','),
        entidade: f.entidade.trim(),
        ator: f.ator.trim(),
        ip: f.ip.trim(),
        desde: new Date(Date.now() - periodo.horas * 3600 * 1000).toISOString(),
        apenasAdmin: f.apenasAdmin,
        apenasFalhas: f.apenasFalhas
    };
};

// Uma frase curta do que o evento fez. O detalhe completo está no antes/depois.
const admResumoEvento = (item) => {
    const depois = item.dadosDepois && typeof item.dadosDepois === 'object' ? item.dadosDepois : null;
    const antes = item.dadosAntes && typeof item.dadosAntes === 'object' ? item.dadosAntes : null;

    if (depois && depois.resultado) {
        return depois.resultado === 'falha'
            ? `falha${depois.motivo ? ' · ' + String(depois.motivo).replace(/_/g, ' ') : ''}`
            : String(depois.resultado);
    }
    if (antes && depois) {
        const mudou = Object.keys(depois).find(k => JSON.stringify(antes[k]) !== JSON.stringify(depois[k]));
        if (mudou) return `${mudou}: ${JSON.stringify(antes[mudou])} → ${JSON.stringify(depois[mudou])}`;
    }
    if (depois) return Object.keys(depois).slice(0, 3).join(', ');
    return '—';
};

// Linhas do antes/depois, marcando só o que mudou. Valores entram como TEXTO
// no JSX (o React escapa), o que importa: user-agent e e-mail digitado vêm de
// quem controla o cliente.
const admLinhasDiff = (antes, depois) => {
    const a = antes && typeof antes === 'object' ? antes : null;
    const d = depois && typeof depois === 'object' ? depois : null;
    const chaves = Array.from(new Set([].concat(a ? Object.keys(a) : [], d ? Object.keys(d) : [])));

    const linhasAntes = [];
    const linhasDepois = [];
    chaves.forEach(k => {
        const sa = a && k in a ? JSON.stringify(a[k]) : undefined;
        const sd = d && k in d ? JSON.stringify(d[k]) : undefined;
        const igual = sa === sd;
        if (sa !== undefined) linhasAntes.push({ k: k, v: sa, tipo: igual ? 'mu' : 'rm' });
        if (sd !== undefined) linhasDepois.push({ k: k, v: sd, tipo: igual ? 'mu' : 'ad' });
    });
    return { linhasAntes: linhasAntes, linhasDepois: linhasDepois };
};

const AdminHistogramaAuditoria = ({ resumo }) => {
    if (!resumo) return <div className="adm-vazio">Carregando…</div>;

    const total = resumo.eventosPorHora;
    const falhas = resumo.falhasPorHora;
    const maximo = Math.max.apply(null, total.concat([1]));
    const ALTURA = 68;

    return (
        <svg viewBox="0 0 980 106" width="100%" style={{ padding: '8px 12px 4px' }} role="img"
            aria-label="Eventos de auditoria por hora nas últimas 24 horas; em vermelho, as falhas de segurança">
            <line x1="10" y1="80" x2="970" y2="80" style={{ stroke: 'var(--j-sep)' }} />
            {total.map((n, i) => {
                const h = (n / maximo) * ALTURA;
                const hFalha = Math.min(h, (falhas[i] / maximo) * ALTURA);
                const x = 20 + i * 40;
                return (
                    <g key={i}>
                        <rect x={x} y={80 - h} width="28" height={h} style={{ fill: 'var(--j-tint)' }} opacity={i === total.length - 1 ? 0.55 : 1} />
                        {hFalha > 0 ? <rect x={x} y={80 - h} width="28" height={Math.max(hFalha, 3)} style={{ fill: 'var(--j-bad)' }} /> : null}
                    </g>
                );
            })}
            {resumo.horas.map((iso, i) => (i % 4 === 0 || i === total.length - 1) ? (
                <text key={i} x={34 + i * 40} y="98" style={{ fill: 'var(--j-fg-2)' }} fontSize="11" textAnchor="middle" fontFamily="ui-monospace, monospace">
                    {String(new Date(iso).getHours()).padStart(2, '0')}h
                </text>
            ) : null)}
        </svg>
    );
};

const AdminAuditoria = ({ user }) => {
    const [rascunho, setRascunho] = useState(ADM_FILTROS_VAZIOS);
    const [aplicados, setAplicados] = useState(() => admParametrosAuditoria(ADM_FILTROS_VAZIOS));
    const [pagina, setPagina] = useState(1);
    const [recarga, setRecarga] = useState(0);
    const [selecionado, setSelecionado] = useState(null);
    const [exportando, setExportando] = useState(false);
    const [erroExportar, setErroExportar] = useState(null);

    const TAMANHO = 25;

    const resumo = useAdminDados(() => fakeApi.getAdminAuditoriaResumo(), 60000, []);
    const lista = useAdminDados(
        () => fakeApi.getAdminAuditoria({ ...aplicados, pagina: pagina, tamanho: TAMANHO }),
        0,
        [JSON.stringify(aplicados), pagina, recarga]
    );

    const aplicar = () => {
        setAplicados(admParametrosAuditoria(rascunho));
        setPagina(1);
        setSelecionado(null);
    };

    const limpar = () => {
        setRascunho(ADM_FILTROS_VAZIOS);
        setAplicados(admParametrosAuditoria(ADM_FILTROS_VAZIOS));
        setPagina(1);
        setSelecionado(null);
    };

    const alternarAcao = (acao) => {
        setRascunho(r => ({
            ...r,
            acoes: r.acoes.indexOf(acao) !== -1 ? r.acoes.filter(a => a !== acao) : r.acoes.concat([acao])
        }));
    };

    const exportar = async () => {
        setExportando(true);
        setErroExportar(null);
        try {
            const { blob, nomeArquivo } = await fakeApi.baixarAdminAuditoriaCsv(aplicados);
            admDescarregarArquivo(blob, nomeArquivo);
            // A própria exportação entra na trilha; recarrega para aparecer.
            setRecarga(n => n + 1);
        } catch (e) {
            setErroExportar(e.message || 'Não foi possível exportar.');
        } finally {
            setExportando(false);
        }
    };

    const dados = lista.dados;
    const totalPaginas = dados ? Math.max(1, Math.ceil(dados.total / TAMANHO)) : 1;
    const r = resumo.dados;
    const diff = selecionado ? admLinhasDiff(selecionado.dadosAntes, selecionado.dadosDepois) : null;

    return (
        <main className="adm-main">
            <AdminTopo titulo="Auditoria" user={user} estado={lista}>
                <button className="adm-btn" onClick={() => setRecarga(n => n + 1)}>Atualizar</button>
                <button className="adm-btn pri" onClick={exportar} disabled={exportando}>
                    {exportando ? 'Exportando…' : 'Exportar CSV'}
                </button>
            </AdminTopo>
            <AdminErro erro={lista.erro || resumo.erro} />
            {erroExportar ? <div className="adm-banner erro" role="alert"><div><b>EXPORTAÇÃO FALHOU</b> {erroExportar}</div></div> : null}

            <section className="adm-hist">
                <div className="adm-p">
                    <div className="adm-ph">Eventos por hora <small>últimas 24 h · em vermelho, falhas de segurança</small></div>
                    <AdminHistogramaAuditoria resumo={r} />
                </div>
                <div className="adm-p adm-hs">
                    <div><b>{r ? admNumero(r.totais.eventos) : '—'}</b><span>eventos nas últimas 24 h</span></div>
                    <div><b style={{ color: r && r.totais.falhasDeSeguranca > 0 ? 'var(--j-bad)' : undefined }}>{r ? admNumero(r.totais.falhasDeSeguranca) : '—'}</b><span>falhas de segurança (login)</span></div>
                    <div><b>{r ? admNumero(r.totais.acoesDeAdministrador) : '—'}</b><span>ações de administrador</span></div>
                </div>
            </section>

            <div className="adm-body">
                <aside className="adm-p adm-flt" aria-label="Filtros">
                    <div>
                        <h3><label htmlFor="adm-aud-periodo">Período</label></h3>
                        <select id="adm-aud-periodo" className="adm-in" value={rascunho.periodo}
                            onChange={e => setRascunho({ ...rascunho, periodo: e.target.value })}>
                            {ADM_PERIODOS_AUDITORIA.map(p => <option key={p.id} value={p.id}>{p.rotulo}</option>)}
                        </select>
                    </div>
                    <div>
                        <h3>Ação <small style={{ textTransform: 'none', letterSpacing: 0 }}>(nenhuma = todas)</small></h3>
                        {ADM_ACOES.map(acao => (
                            <label key={acao} className="adm-ck">
                                <input type="checkbox" checked={rascunho.acoes.indexOf(acao) !== -1} onChange={() => alternarAcao(acao)} />
                                {acao}
                                <b>{r ? admNumero(r.porAcao[acao]) : ''}</b>
                            </label>
                        ))}
                    </div>
                    <div>
                        <h3><label htmlFor="adm-aud-entidade">Entidade</label></h3>
                        <input id="adm-aud-entidade" className="adm-in" placeholder="usuario, pagamento…" value={rascunho.entidade}
                            onChange={e => setRascunho({ ...rascunho, entidade: e.target.value })} />
                    </div>
                    <div>
                        <h3><label htmlFor="adm-aud-ator">Ator</label></h3>
                        <input id="adm-aud-ator" className="adm-in" placeholder="nome ou e-mail" value={rascunho.ator}
                            onChange={e => setRascunho({ ...rascunho, ator: e.target.value })} />
                    </div>
                    <div>
                        <h3><label htmlFor="adm-aud-ip">IP</label></h3>
                        <input id="adm-aud-ip" className="adm-in" placeholder="177.1" value={rascunho.ip}
                            onChange={e => setRascunho({ ...rascunho, ip: e.target.value })} />
                    </div>
                    <label className="adm-ck"><input type="checkbox" checked={rascunho.apenasAdmin} onChange={e => setRascunho({ ...rascunho, apenasAdmin: e.target.checked })} />Só ações de administrador</label>
                    <label className="adm-ck"><input type="checkbox" checked={rascunho.apenasFalhas} onChange={e => setRascunho({ ...rascunho, apenasFalhas: e.target.checked })} />Só falhas de segurança</label>
                    <div style={{ display: 'flex', gap: 8 }}>
                        <button className="adm-btn pri" style={{ flex: 1 }} onClick={aplicar}>Aplicar</button>
                        <button className="adm-btn" onClick={limpar}>Limpar</button>
                    </div>
                </aside>

                <div className="adm-log">
                    <section className="adm-p" aria-label="Registro de auditoria">
                        <div className="adm-scroll">
                            <table className="adm-t">
                                <thead>
                                    <tr><th>Quando</th><th>Ator</th><th>Ação</th><th>Entidade</th><th>Resumo</th><th>IP</th></tr>
                                </thead>
                                <tbody>
                                    {!dados ? <tr><td colSpan="6" className="adm-vazio">{lista.erro ? 'Sem dados.' : 'Carregando…'}</td></tr> : null}
                                    {dados && dados.itens.length === 0 ? (
                                        <tr><td colSpan="6" className="adm-vazio">Nenhum evento com esses filtros.</td></tr>
                                    ) : null}
                                    {dados && dados.itens.map(item => (
                                        <tr key={item.id}
                                            className={`cl ${item.falha ? 'r' : ''} ${selecionado && selecionado.id === item.id ? 'sel' : ''}`}
                                            onClick={() => setSelecionado(item)}>
                                            {/* O botão é para quem navega por teclado: linha de tabela com
                                                onClick sozinha não recebe foco. O clique na linha inteira
                                                continua valendo para o mouse. */}
                                            <td className="m"><button type="button" className="adm-celbtn" onClick={() => setSelecionado(item)}>{admDataHora(item.em)}</button></td>
                                            <td>{item.usuario ? item.usuario.nome : 'anônimo'}{item.usuario ? <small>usuário #{item.usuario.id}</small> : null}</td>
                                            <td><span className={`adm-tag ${item.falha ? 'r' : (ADM_COR_ACAO[item.acao] || 'x')}`}>{item.acao}</span></td>
                                            <td className="m">{item.entidade}{item.entidadeId ? ` #${item.entidadeId}` : ''}</td>
                                            <td>{admResumoEvento(item)}</td>
                                            <td className="m">{item.ip || '—'}</td>
                                        </tr>
                                    ))}
                                </tbody>
                            </table>
                        </div>
                        <div className="adm-pg">
                            <span>{dados ? `${admNumero(dados.total)} eventos · página ${pagina} de ${totalPaginas}` : ''}</span>
                            <span className="adm-spacer"></span>
                            <button className="adm-btn sm" disabled={pagina <= 1} onClick={() => setPagina(p => Math.max(1, p - 1))}>Anterior</button>
                            <button className="adm-btn sm" disabled={pagina >= totalPaginas} onClick={() => setPagina(p => p + 1)}>Próxima</button>
                        </div>
                    </section>

                    <section className="adm-p" aria-label="Detalhe do evento selecionado">
                        <div className="adm-ph">Evento selecionado <small>{selecionado ? `${selecionado.acao} · ${selecionado.entidade}${selecionado.entidadeId ? ' #' + selecionado.entidadeId : ''}` : 'clique numa linha'}</small></div>
                        {selecionado ? (
                            <React.Fragment>
                                <div className="adm-meta">
                                    <div><span>Ator </span>{selecionado.usuario ? `${selecionado.usuario.nome} (${selecionado.usuario.email})` : 'anônimo'}</div>
                                    <div><span>IP </span>{selecionado.ip || '—'}</div>
                                    <div><span>Navegador </span>{selecionado.userAgent || '—'}</div>
                                    <div><span>Registro </span>log_auditoria #{selecionado.id}</div>
                                </div>
                                {diff.linhasAntes.length === 0 && diff.linhasDepois.length === 0 ? (
                                    <div className="adm-vazio">Este evento não guardou dados antes/depois.</div>
                                ) : (
                                    <div className="adm-diff">
                                        <div className="bf"><h4>Antes</h4>
                                            {diff.linhasAntes.length === 0 ? <div className="mu">—</div> : diff.linhasAntes.map(l => <div key={l.k} className={l.tipo}>"{l.k}": {l.v}</div>)}
                                        </div>
                                        <div className="af"><h4>Depois</h4>
                                            {diff.linhasDepois.length === 0 ? <div className="mu">—</div> : diff.linhasDepois.map(l => <div key={l.k} className={l.tipo}>"{l.k}": {l.v}</div>)}
                                        </div>
                                    </div>
                                )}
                            </React.Fragment>
                        ) : <div className="adm-vazio">Selecione um evento para ver quem fez, de onde e o que mudou.</div>}
                    </section>
                </div>
            </div>

            <p className="adm-src">
                Fonte: log_auditoria. Hoje a trilha registra os logins (certos e errados) e as exportações feitas aqui;
                as demais ações entram à medida que cada fluxo passar a gravar nela. Senhas e tokens nunca são guardados.
            </p>
        </main>
    );
};
