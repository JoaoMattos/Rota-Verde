// ===================================================================
// ADMINISTRAÇÃO — Logs
//
// Três visões do que acontece no Rota Verde:
//   - Processos: a linha do tempo de negócio de TODOS os usuários (cadastro,
//     oferta, negociação, compra, pagamento, frete, entrega, documentos,
//     avaliação, administração), montada das tabelas de cada processo;
//   - Chamadas à API: o que chegou ao servidor, com quem chamou, quanto
//     demorou e o erro devolvido (tabela log_requisicao);
//   - Erros no navegador: o que deu errado do lado de quem usa e nunca
//     chegou ao servidor — tela que quebrou, serviço de CEP fora, chamada que
//     não saiu (tabela log_navegador, alimentada por js/registro-navegador.js).
// ===================================================================

const ADM_PROCESSOS = {
    cadastro: { rotulo: 'Cadastro', cor: 'b' },
    oferta: { rotulo: 'Oferta', cor: 'g' },
    negociacao: { rotulo: 'Negociação', cor: 'a' },
    agendamento: { rotulo: 'Agendamento', cor: 'b' },
    compra: { rotulo: 'Compra', cor: 'v' },
    pagamento: { rotulo: 'Pagamento', cor: 'g' },
    transporte: { rotulo: 'Transporte', cor: 'c' },
    entrega: { rotulo: 'Entrega', cor: 'v' },
    documentos: { rotulo: 'Documentos', cor: 'x' },
    avaliacao: { rotulo: 'Avaliação', cor: 'a' },
    administracao: { rotulo: 'Administração', cor: 'r' }
};

const ADM_ENTIDADES_API = {
    coleta: 'Pedido',
    negociacao: 'Proposta de preço',
    pagamento: 'Pagamento',
    documento: 'Documento',
    mensagem: 'Mensagem',
    proposta_transporte: 'Frete',
    usuario: 'Conta'
};

const ADM_STATUS_API = [
    { id: '', rotulo: 'Qualquer situação' },
    { id: 'erro', rotulo: 'Só erros (4xx e 5xx)' },
    { id: '2xx', rotulo: '2xx · deu certo' },
    { id: '4xx', rotulo: '4xx · recusada' },
    { id: '5xx', rotulo: '5xx · falha do servidor' },
    { id: '401', rotulo: '401 · sem login' },
    { id: '403', rotulo: '403 · sem permissão' },
    { id: '404', rotulo: '404 · não encontrado' },
    { id: '500', rotulo: '500 · erro interno' }
];

// O registro guarda 90 dias; "desde o início" não faz sentido aqui.
const ADM_PERIODOS_API = ADM_PERIODOS_FILTRO.filter(p => p.horas !== null);

const AdminHistogramaApi = ({ resumo }) => {
    if (!resumo) return <div className="adm-vazio">Carregando…</div>;
    const total = resumo.porHora;
    const erros = resumo.errosPorHora;
    const maximo = Math.max.apply(null, total.concat([1]));
    const ALTURA = 68;
    return (
        <svg viewBox="0 0 980 106" width="100%" style={{ padding: '8px 12px 4px' }} role="img"
            aria-label="Chamadas registradas por hora nas últimas 24 horas; em vermelho, as que deram erro">
            <line x1="10" y1="80" x2="970" y2="80" style={{ stroke: 'var(--j-sep)' }} />
            {total.map((n, i) => {
                const h = (n / maximo) * ALTURA;
                const hErro = Math.min(h, (erros[i] / maximo) * ALTURA);
                const x = 20 + i * 40;
                return (
                    <g key={i}>
                        <rect x={x} y={80 - h} width="28" height={h} style={{ fill: 'var(--j-blue)' }} opacity={i === total.length - 1 ? 0.55 : 1} />
                        {hErro > 0 ? <rect x={x} y={80 - hErro} width="28" height={Math.max(hErro, 3)} style={{ fill: 'var(--j-bad)' }} /> : null}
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

const ADM_FILTRO_API_VAZIO = { periodo: '24h', metodo: '', status: '', rota: '', usuarioId: '', entidade: '', entidadeId: '' };

const AdminLogsApi = ({ inicial, aoAbrirPedido, aoAbrirConta }) => {
    const base = { ...ADM_FILTRO_API_VAZIO, ...(inicial || {}) };
    const [rascunho, setRascunho] = useState(base);
    const [aplicados, setAplicados] = useState(base);
    const [pagina, setPagina] = useState(1);
    const [recarga, setRecarga] = useState(0);
    const [aberta, setAberta] = useState(null);
    const [exportando, setExportando] = useState(false);
    const [erroExportar, setErroExportar] = useState(null);
    const TAMANHO = 50;

    const parametros = () => ({
        desde: admDesdeDoPeriodo(aplicados.periodo),
        metodo: aplicados.metodo,
        status: aplicados.status,
        rota: aplicados.rota.trim(),
        usuarioId: aplicados.usuarioId,
        entidade: aplicados.entidade,
        entidadeId: aplicados.entidadeId
    });

    const resumo = useAdminDados(() => fakeApi.getAdminLogsApiResumo(), 60000, [recarga]);
    const lista = useAdminDados(() => fakeApi.getAdminLogsApi({ ...parametros(), pagina: pagina, tamanho: TAMANHO }), 30000,
        [JSON.stringify(aplicados), pagina, recarga]);
    const r = resumo.dados;
    const d = lista.dados;
    const reg = (d && d.registro) || (r && r.registro);
    const indisponivel = (d && !d.disponivel) || (r && !r.disponivel);

    const aplicar = (e) => { e.preventDefault(); setAplicados(rascunho); setPagina(1); };
    const limpar = () => { setRascunho(ADM_FILTRO_API_VAZIO); setAplicados(ADM_FILTRO_API_VAZIO); setPagina(1); };

    const exportar = async () => {
        setExportando(true);
        setErroExportar(null);
        try {
            const { blob, nomeArquivo } = await fakeApi.baixarAdminLogsApiCsv(parametros());
            admDescarregarArquivo(blob, nomeArquivo);
        } catch (e) {
            setErroExportar(e.message || 'Não foi possível exportar.');
        } finally {
            setExportando(false);
        }
    };

    return (
        <React.Fragment>
            <AdminErro erro={lista.erro || resumo.erro} />
            {erroExportar ? <div className="adm-banner erro" role="alert"><div><b>EXPORTAÇÃO FALHOU</b> {erroExportar}</div></div> : null}
            {indisponivel ? (
                <div className="adm-banner" role="status"><div>
                    <b>REGISTRO DE CHAMADAS AINDA NÃO ATIVO.</b> A tabela <code>log_requisicao</code> não existe no banco.
                    Rode <code>backend/db/migration-log-requisicao.sql</code> no phpMyAdmin (banco joao1748_rotaverde_dev); a API volta a gravar sozinha em até 10 minutos.
                </div></div>
            ) : null}
            {reg && !indisponivel && !reg.ativo ? (
                <div className="adm-banner erro" role="alert"><div><b>REGISTRO PAUSADO.</b> {reg.ultimoErro || 'A última gravação falhou; nova tentativa em instantes.'}</div></div>
            ) : null}

            <section className="adm-hist">
                <div className="adm-p">
                    <div className="adm-ph">Chamadas registradas por hora <small>últimas 24 h · em vermelho, erros</small></div>
                    <AdminHistogramaApi resumo={r} />
                </div>
                <div className="adm-p adm-hs">
                    <div><b>{r ? admNumero(r.totais.registradas) : '—'}</b><span>registradas em 24 h</span></div>
                    <div><b className={r && r.totais.erros4xx > 0 ? 't-a' : ''}>{r ? admNumero(r.totais.erros4xx) : '—'}</b><span>recusadas (4xx)</span></div>
                    <div><b className={r && r.totais.erros5xx > 0 ? 't-r' : ''}>{r ? admNumero(r.totais.erros5xx) : '—'}</b><span>falhas do servidor (5xx)</span></div>
                </div>
            </section>

            <section className="adm-two">
                <div className="adm-p">
                    <div className="adm-ph">Rotas com mais erros <small>24 h</small></div>
                    {!r || r.rotasComMaisErros.length === 0 ? <div className="adm-vazio">{r ? 'Nenhum erro nas últimas 24 horas.' : 'Carregando…'}</div> : (
                        <div className="adm-pad">
                            {r.rotasComMaisErros.map(x => (
                                <div key={x.rota} className="adm-regra">
                                    <button className="adm-link" style={{ fontFamily: 'ui-monospace, monospace', fontSize: 12 }}
                                        onClick={() => {
                                            // "POST /api/coletas/:id/status" → método POST, caminho começando por /api/coletas, só erros.
                                            const partes = x.rota.split(' ');
                                            const n = { ...ADM_FILTRO_API_VAZIO, metodo: partes[0], rota: (partes[1] || '').split('/:')[0], status: 'erro' };
                                            setRascunho(n); setAplicados(n); setPagina(1);
                                        }}>
                                        {x.rota}
                                    </button>
                                    <b className="t-r">{admNumero(x.erros)}</b>
                                </div>
                            ))}
                        </div>
                    )}
                </div>
                <div className="adm-p">
                    <div className="adm-ph">O que é registrado</div>
                    <div className="adm-pad">
                        <div className="adm-regra"><span>Política</span><b className="texto">{reg ? reg.politica : '—'}</b></div>
                        <div className="adm-regra"><span>Guardado por</span><b>{reg ? `${reg.retencaoDias} dias` : '—'}</b></div>
                        <div className="adm-regra"><span>Gravadas desde a última partida da API</span><b>{reg ? admNumero(reg.gravadasDesdeInicio) : '—'}</b></div>
                        <div className="adm-regra"><span>Falhas de gravação</span><b className={reg && reg.falhasDesdeInicio > 0 ? 't-a' : ''}>{reg ? admNumero(reg.falhasDesdeInicio) : '—'}</b></div>
                        <div className="adm-regra"><span>Última gravação</span><b>{reg && reg.ultimaGravacao ? admDataHora(reg.ultimaGravacao) : '—'}</b></div>
                    </div>
                </div>
            </section>

            <form className="adm-filtros" onSubmit={aplicar}>
                <select className="adm-in" aria-label="Período" value={rascunho.periodo} onChange={e => setRascunho({ ...rascunho, periodo: e.target.value })}>
                    {ADM_PERIODOS_API.map(p => <option key={p.id} value={p.id}>{p.rotulo}</option>)}
                </select>
                <select className="adm-in" aria-label="Método" value={rascunho.metodo} onChange={e => setRascunho({ ...rascunho, metodo: e.target.value })}>
                    <option value="">Qualquer método</option>
                    {['GET', 'POST', 'PUT', 'PATCH', 'DELETE'].map(m => <option key={m} value={m}>{m}</option>)}
                </select>
                <select className="adm-in" aria-label="Situação" value={rascunho.status} onChange={e => setRascunho({ ...rascunho, status: e.target.value })}>
                    {ADM_STATUS_API.map(s => <option key={s.id} value={s.id}>{s.rotulo}</option>)}
                </select>
                <input className="adm-in grow" aria-label="Trecho do caminho" placeholder="Trecho do caminho: /api/pagamentos, /confirmar…"
                    value={rascunho.rota} onChange={e => setRascunho({ ...rascunho, rota: e.target.value })} />
                <select className="adm-in" aria-label="Sobre o quê" value={rascunho.entidade} onChange={e => setRascunho({ ...rascunho, entidade: e.target.value })}>
                    <option value="">Sobre qualquer coisa</option>
                    {Object.keys(ADM_ENTIDADES_API).map(k => <option key={k} value={k}>{ADM_ENTIDADES_API[k]}</option>)}
                </select>
                <input className="adm-in" style={{ width: 110, minWidth: 0 }} inputMode="numeric" aria-label="Número do item" placeholder="Nº do item"
                    value={rascunho.entidadeId} onChange={e => setRascunho({ ...rascunho, entidadeId: e.target.value.replace(/\D/g, '') })} />
                <input className="adm-in" style={{ width: 110, minWidth: 0 }} inputMode="numeric" aria-label="Número da conta" placeholder="Nº da conta"
                    value={rascunho.usuarioId} onChange={e => setRascunho({ ...rascunho, usuarioId: e.target.value.replace(/\D/g, '') })} />
                <button type="submit" className="adm-btn pri">Filtrar</button>
                <button type="button" className="adm-btn" onClick={limpar}>Limpar</button>
                <button type="button" className="adm-btn" onClick={() => setRecarga(n => n + 1)}>Atualizar</button>
                <button type="button" className="adm-btn" onClick={exportar} disabled={exportando}>{exportando ? 'Exportando…' : 'Exportar CSV'}</button>
            </form>

            <section className="adm-p" aria-label="Chamadas à API">
                <div className="adm-scroll">
                    <table className="adm-t" style={{ minWidth: 920 }}>
                        <thead><tr><th>Quando</th><th>Chamada</th><th>Situação</th><th className="n">Duração</th><th>Quem</th><th>Sobre</th><th>Erro</th></tr></thead>
                        <tbody>
                            {!d ? <tr><td colSpan="7" className="adm-vazio">{lista.erro ? 'Sem dados.' : 'Carregando…'}</td></tr> : null}
                            {d && d.disponivel && d.itens.length === 0 ? <tr><td colSpan="7" className="adm-vazio">Nenhuma chamada registrada com esses filtros.</td></tr> : null}
                            {d && d.itens.map(q => (
                                <React.Fragment key={q.id}>
                                    <tr className={`cl ${q.status >= 400 ? 'r' : ''} ${aberta === q.id ? 'sel' : ''}`} onClick={() => setAberta(aberta === q.id ? null : q.id)}>
                                        <td className="m">{admDataHora(q.em)}</td>
                                        <td className="m">
                                            <button type="button" className="adm-celbtn" aria-expanded={aberta === q.id}
                                                onClick={(e) => { e.stopPropagation(); setAberta(aberta === q.id ? null : q.id); }}>
                                                <b>{q.metodo}</b> {q.caminho}
                                            </button>
                                        </td>
                                        <td><span className={`adm-tag ${admTomDoStatus(q.status)}`}>{q.status}</span></td>
                                        <td className="n"><span className={q.duracaoMs >= 2000 ? 't-a' : ''}>{admNumero(q.duracaoMs)} ms</span></td>
                                        <td onClick={e => e.stopPropagation()}><AdminPessoa pessoa={q.usuario} aoAbrir={aoAbrirConta} vazio="sem login" /></td>
                                        <td onClick={e => e.stopPropagation()}>
                                            {q.entidade === 'coleta' && q.entidadeId ? <button className="adm-link" onClick={() => aoAbrirPedido(q.entidadeId)}>Pedido #{q.entidadeId}</button>
                                                : q.entidade === 'usuario' && q.entidadeId ? <button className="adm-link" onClick={() => aoAbrirConta(q.entidadeId)}>Conta #{q.entidadeId}</button>
                                                : q.entidade ? `${ADM_ENTIDADES_API[q.entidade] || q.entidade}${q.entidadeId ? ' #' + q.entidadeId : ''}` : <span className="t-m">—</span>}
                                        </td>
                                        <td>{q.erro ? <span className="t-r">{q.erro.length > 80 ? q.erro.slice(0, 80) + '…' : q.erro}</span> : ''}</td>
                                    </tr>
                                    {aberta === q.id ? (
                                        <tr className="sel"><td colSpan="7">
                                            <div className="adm-kv" style={{ padding: '4px 0' }}>
                                                <div><span>Rota (modelo)</span><b className="m">{q.rota}</b></div>
                                                <div><span>IP de origem</span><b>{q.ip || '—'}</b></div>
                                                <div><span>Navegador</span><b>{q.navegador || '—'}</b></div>
                                                <div><span>Registro</span><b>#{q.id}</b></div>
                                                {q.erro ? <div style={{ gridColumn: '1 / -1' }}><span>Erro devolvido</span><b>{q.erro}</b></div> : null}
                                            </div>
                                        </td></tr>
                                    ) : null}
                                </React.Fragment>
                            ))}
                        </tbody>
                    </table>
                </div>
                {d && d.disponivel ? <AdminPaginacao pagina={pagina} total={d.total} tamanho={TAMANHO} aoMudar={setPagina} /> : null}
            </section>
            <p className="adm-src">
                Fonte: log_requisicao, gravada pela própria API a cada chamada. A mesma consulta repetida pela mesma pessoa entra uma vez a cada 5 minutos — é o
                polling automático das telas —, e as consultas do próprio painel não entram. Corpo da requisição, senha e token nunca são gravados.
                O que dá errado dentro do navegador e não chega à API fica na aba Erros no navegador.
            </p>
        </React.Fragment>
    );
};

const ADM_FILTRO_PROC_VAZIO = { processos: [], periodo: '7d', coletaId: '', usuarioId: '' };

const AdminLogsProcessos = ({ inicial, aoAbrirPedido, aoAbrirConta }) => {
    const base = { ...ADM_FILTRO_PROC_VAZIO, ...(inicial || {}) };
    const [rascunho, setRascunho] = useState(base);
    const [aplicados, setAplicados] = useState(base);
    const [recarga, setRecarga] = useState(0);
    const [extra, setExtra] = useState({ itens: [], proximoAte: undefined, carregando: false, erro: null });
    const LIMITE = 100;

    const parametros = () => ({
        processos: aplicados.processos.join(','),
        // "Desde o início" precisa ir explícito: sem `desde`, a API usa 30 dias.
        desde: admDesdeDoPeriodo(aplicados.periodo) || new Date(0).toISOString(),
        coletaId: aplicados.coletaId,
        usuarioId: aplicados.usuarioId,
        limite: LIMITE
    });

    const chave = JSON.stringify(aplicados) + ':' + recarga;
    const estado = useAdminDados(() => fakeApi.getAdminProcessos(parametros()), 30000, [chave]);
    useEffect(() => { setExtra({ itens: [], proximoAte: undefined, carregando: false, erro: null }); }, [chave]);

    const primeira = estado.dados;
    const vistos = {};
    const itens = (primeira ? primeira.itens : []).concat(extra.itens).filter(e => {
        if (vistos[e.chave]) return false;
        vistos[e.chave] = true;
        return true;
    });
    const proximoAte = extra.proximoAte !== undefined ? extra.proximoAte : primeira ? primeira.proximoAte : null;

    const carregarMais = async () => {
        setExtra(x => ({ ...x, carregando: true, erro: null }));
        try {
            const r = await fakeApi.getAdminProcessos({ ...parametros(), ate: proximoAte });
            setExtra(x => ({ itens: x.itens.concat(r.itens), proximoAte: r.proximoAte, carregando: false, erro: null }));
        } catch (e) {
            setExtra(x => ({ ...x, carregando: false, erro: e.message || 'Falha ao carregar.' }));
        }
    };

    const alternarProcesso = (p) => {
        const lista = rascunho.processos.indexOf(p) === -1 ? rascunho.processos.concat([p]) : rascunho.processos.filter(x => x !== p);
        const novo = { ...rascunho, processos: lista };
        setRascunho(novo);
        setAplicados(novo);
    };

    const contagem = {};
    itens.forEach(e => { contagem[e.processo] = (contagem[e.processo] || 0) + 1; });

    return (
        <React.Fragment>
            <AdminErro erro={estado.erro || extra.erro} />
            <div className="adm-chips" style={{ marginLeft: 0 }} role="group" aria-label="Processos">
                {Object.keys(ADM_PROCESSOS).map(p => (
                    <button key={p} className={`adm-chip ${aplicados.processos.indexOf(p) !== -1 ? 'on' : ''}`} aria-pressed={aplicados.processos.indexOf(p) !== -1}
                        onClick={() => alternarProcesso(p)}>
                        {ADM_PROCESSOS[p].rotulo}{contagem[p] ? ` · ${contagem[p]}` : ''}
                    </button>
                ))}
            </div>
            <form className="adm-filtros" onSubmit={(e) => { e.preventDefault(); setAplicados(rascunho); }}>
                <select className="adm-in" aria-label="Período" value={rascunho.periodo} onChange={e => setRascunho({ ...rascunho, periodo: e.target.value })}>
                    {ADM_PERIODOS_FILTRO.map(p => <option key={p.id} value={p.id}>{p.rotulo}</option>)}
                </select>
                <input className="adm-in" style={{ width: 130, minWidth: 0 }} inputMode="numeric" aria-label="Número do pedido" placeholder="Nº do pedido"
                    value={rascunho.coletaId} onChange={e => setRascunho({ ...rascunho, coletaId: e.target.value.replace(/\D/g, '') })} />
                <input className="adm-in" style={{ width: 130, minWidth: 0 }} inputMode="numeric" aria-label="Número da conta" placeholder="Nº da conta"
                    value={rascunho.usuarioId} onChange={e => setRascunho({ ...rascunho, usuarioId: e.target.value.replace(/\D/g, '') })} />
                <button type="submit" className="adm-btn pri">Filtrar</button>
                <button type="button" className="adm-btn" onClick={() => { setRascunho(ADM_FILTRO_PROC_VAZIO); setAplicados(ADM_FILTRO_PROC_VAZIO); }}>Limpar</button>
                <button type="button" className="adm-btn" onClick={() => setRecarga(n => n + 1)}>Atualizar</button>
            </form>

            <section className="adm-p" aria-label="Linha do tempo dos processos">
                <div className="adm-ph">
                    Linha do tempo <small>{itens.length} eventos · do mais recente para o mais antigo{aplicados.processos.length === 0 ? ' · todos os processos' : ''}</small>
                </div>
                {!primeira ? <div className="adm-vazio">{estado.erro ? 'Sem dados.' : 'Carregando…'}</div> : null}
                {primeira && itens.length === 0 ? <div className="adm-vazio">Nenhum evento com esses filtros.</div> : null}
                {itens.length > 0 ? (
                    <ul className="adm-tl">
                        {itens.map(e => {
                            const p = ADM_PROCESSOS[e.processo] || { rotulo: e.processo, cor: 'x' };
                            return (
                                <li key={e.chave} className={e.severidade === 'alerta' ? 'r' : ''}>
                                    <time>{admDataHora(e.em)}</time>
                                    <span className={`adm-tag ${p.cor}`} style={{ marginRight: 6 }}>{p.rotulo}</span>
                                    <b>{e.titulo}</b>
                                    <small>
                                        {e.ator ? <React.Fragment>por <button className="adm-link" onClick={() => aoAbrirConta(e.ator.id)}>{e.ator.nome}</button></React.Fragment> : 'pelo sistema'}
                                        {e.coletaId ? <React.Fragment> · <button className="adm-link" onClick={() => aoAbrirPedido(e.coletaId)}>pedido #{e.coletaId}</button></React.Fragment> : null}
                                        {e.detalhe ? ` · ${e.detalhe}` : ''}
                                    </small>
                                </li>
                            );
                        })}
                    </ul>
                ) : null}
                {proximoAte ? (
                    <div className="adm-mais">
                        <button className="adm-btn" onClick={carregarMais} disabled={extra.carregando}>{extra.carregando ? 'Carregando…' : 'Carregar mais antigos'}</button>
                    </div>
                ) : null}
            </section>
            <p className="adm-src">
                Fontes: usuario, coleta, negociacao, disponibilidade, mensagens do sistema, pagamento_evento, proposta_transporte, documento_evento,
                avaliacao e log_auditoria. Vale também para o que aconteceu antes do registro de chamadas existir.
            </p>
        </React.Fragment>
    );
};

// Cores das fichas: vermelho quebra a tela, âmbar atrapalha, azul/cinza informa.
const ADM_TIPOS_NAVEGADOR = {
    tela: { rotulo: 'Tela quebrou', cor: 'r' },
    erro_js: { rotulo: 'Erro de JavaScript', cor: 'r' },
    carregamento: { rotulo: 'Componente não carregou', cor: 'r' },
    promessa: { rotulo: 'Promessa sem tratamento', cor: 'a' },
    rede: { rotulo: 'Chamada que não chegou', cor: 'a' },
    servico_externo: { rotulo: 'Serviço externo', cor: 'b' },
    recurso: { rotulo: 'Arquivo não carregou', cor: 'x' }
};

const ADM_FILTRO_NAV_VAZIO = { periodo: '24h', tipo: '', texto: '', tela: '', usuarioId: '' };

const AdminLogsNavegador = ({ inicial, aoAbrirConta }) => {
    const base = { ...ADM_FILTRO_NAV_VAZIO, ...(inicial || {}) };
    const [rascunho, setRascunho] = useState(base);
    const [aplicados, setAplicados] = useState(base);
    const [pagina, setPagina] = useState(1);
    const [recarga, setRecarga] = useState(0);
    const [aberta, setAberta] = useState(null);
    const [exportando, setExportando] = useState(false);
    const [erroExportar, setErroExportar] = useState(null);
    const TAMANHO = 50;

    const parametros = () => ({
        desde: admDesdeDoPeriodo(aplicados.periodo),
        tipo: aplicados.tipo,
        texto: aplicados.texto.trim(),
        tela: aplicados.tela.trim(),
        usuarioId: aplicados.usuarioId
    });

    const lista = useAdminDados(() => fakeApi.getAdminLogsNavegador({ ...parametros(), pagina: pagina, tamanho: TAMANHO }), 30000,
        [JSON.stringify(aplicados), pagina, recarga]);
    const d = lista.dados;
    const reg = d && d.registro;
    const indisponivel = d && !d.disponivel;
    const porTipo = (d && d.porTipo) || {};
    const periodo = ADM_PERIODOS_API.find(p => p.id === aplicados.periodo);

    const aplicar = (e) => { e.preventDefault(); setAplicados(rascunho); setPagina(1); };
    const limpar = () => { setRascunho(ADM_FILTRO_NAV_VAZIO); setAplicados(ADM_FILTRO_NAV_VAZIO); setPagina(1); };
    const escolherTipo = (t) => {
        const n = { ...aplicados, tipo: aplicados.tipo === t ? '' : t };
        setRascunho(n); setAplicados(n); setPagina(1);
    };

    const exportar = async () => {
        setExportando(true);
        setErroExportar(null);
        try {
            const { blob, nomeArquivo } = await fakeApi.baixarAdminLogsNavegadorCsv(parametros());
            admDescarregarArquivo(blob, nomeArquivo);
        } catch (e) {
            setErroExportar(e.message || 'Não foi possível exportar.');
        } finally {
            setExportando(false);
        }
    };

    return (
        <React.Fragment>
            <AdminErro erro={lista.erro} />
            {erroExportar ? <div className="adm-banner erro" role="alert"><div><b>EXPORTAÇÃO FALHOU</b> {erroExportar}</div></div> : null}
            {indisponivel ? (
                <div className="adm-banner" role="status"><div>
                    <b>REGISTRO DO NAVEGADOR AINDA NÃO ATIVO.</b> A tabela <code>log_navegador</code> não existe no banco.
                    Rode <code>backend/db/migration-log-navegador.sql</code> no phpMyAdmin (banco joao1748_rotaverde_dev); a API volta a gravar sozinha em até 10 minutos.
                </div></div>
            ) : null}
            {reg && !indisponivel && !reg.ativo ? (
                <div className="adm-banner erro" role="alert"><div><b>REGISTRO PAUSADO.</b> {reg.ultimoErro || 'A última gravação falhou; nova tentativa em instantes.'}</div></div>
            ) : null}

            <section className="adm-two">
                <div className="adm-p">
                    <div className="adm-ph">O que deu errado <small>{periodo ? periodo.rotulo.toLowerCase() : ''} · clique num tipo para filtrar</small></div>
                    <div className="adm-pad">
                        {Object.keys(ADM_TIPOS_NAVEGADOR).map(t => {
                            const c = porTipo[t];
                            const info = ADM_TIPOS_NAVEGADOR[t];
                            return (
                                <div key={t} className="adm-regra">
                                    <button type="button" className={`adm-chip ${aplicados.tipo === t ? 'on' : ''}`} aria-pressed={aplicados.tipo === t}
                                        onClick={() => escolherTipo(t)}>
                                        {info.rotulo}
                                    </button>
                                    <b className={c && c.registros > 0 ? (info.cor === 'r' ? 't-r' : 't-a') : 't-m'}>
                                        {c ? admNumero(c.registros) : '0'}
                                        {c && c.ocorrencias > c.registros ? <small className="t-m"> · {admNumero(c.ocorrencias)} vezes</small> : null}
                                    </b>
                                </div>
                            );
                        })}
                    </div>
                </div>
                <div className="adm-p">
                    <div className="adm-ph">O que é registrado</div>
                    <div className="adm-pad">
                        <div className="adm-regra"><span>Política</span><b className="texto">{reg ? reg.politica : '—'}</b></div>
                        <div className="adm-regra"><span>Guardado por</span><b>{reg ? `${reg.retencaoDias} dias` : '—'}</b></div>
                        <div className="adm-regra"><span>Gravados desde a última partida da API</span><b>{reg ? admNumero(reg.gravadosDesdeInicio) : '—'}</b></div>
                        <div className="adm-regra"><span>Descartados (cota por minuto ou envio inválido)</span><b className={reg && reg.descartadosDesdeInicio > 0 ? 't-a' : ''}>{reg ? admNumero(reg.descartadosDesdeInicio) : '—'}</b></div>
                        <div className="adm-regra"><span>Falhas de gravação</span><b className={reg && reg.falhasDesdeInicio > 0 ? 't-a' : ''}>{reg ? admNumero(reg.falhasDesdeInicio) : '—'}</b></div>
                        <div className="adm-regra"><span>Última gravação</span><b>{reg && reg.ultimaGravacao ? admDataHora(reg.ultimaGravacao) : '—'}</b></div>
                    </div>
                </div>
            </section>

            <form className="adm-filtros" onSubmit={aplicar}>
                <select className="adm-in" aria-label="Período" value={rascunho.periodo} onChange={e => setRascunho({ ...rascunho, periodo: e.target.value })}>
                    {ADM_PERIODOS_API.map(p => <option key={p.id} value={p.id}>{p.rotulo}</option>)}
                </select>
                <select className="adm-in" aria-label="Tipo" value={rascunho.tipo} onChange={e => setRascunho({ ...rascunho, tipo: e.target.value })}>
                    <option value="">Qualquer tipo</option>
                    {Object.keys(ADM_TIPOS_NAVEGADOR).map(t => <option key={t} value={t}>{ADM_TIPOS_NAVEGADOR[t].rotulo}</option>)}
                </select>
                <input className="adm-in grow" aria-label="Trecho da mensagem ou do endereço" placeholder="Trecho da mensagem ou do endereço: toFixed, awesomeapi…"
                    value={rascunho.texto} onChange={e => setRascunho({ ...rascunho, texto: e.target.value })} />
                <input className="adm-in" style={{ width: 150, minWidth: 0 }} aria-label="Tela" placeholder="Tela: cadastrar…"
                    value={rascunho.tela} onChange={e => setRascunho({ ...rascunho, tela: e.target.value })} />
                <input className="adm-in" style={{ width: 110, minWidth: 0 }} inputMode="numeric" aria-label="Número da conta" placeholder="Nº da conta"
                    value={rascunho.usuarioId} onChange={e => setRascunho({ ...rascunho, usuarioId: e.target.value.replace(/\D/g, '') })} />
                <button type="submit" className="adm-btn pri">Filtrar</button>
                <button type="button" className="adm-btn" onClick={limpar}>Limpar</button>
                <button type="button" className="adm-btn" onClick={() => setRecarga(n => n + 1)}>Atualizar</button>
                <button type="button" className="adm-btn" onClick={exportar} disabled={exportando}>{exportando ? 'Exportando…' : 'Exportar CSV'}</button>
            </form>

            <section className="adm-p" aria-label="Erros no navegador">
                <div className="adm-scroll">
                    <table className="adm-t" style={{ minWidth: 920 }}>
                        <thead><tr><th>Quando</th><th>Tipo</th><th>O que aconteceu</th><th>Tela</th><th className="n">Vezes</th><th>Quem</th></tr></thead>
                        <tbody>
                            {!d ? <tr><td colSpan="6" className="adm-vazio">{lista.erro ? 'Sem dados.' : 'Carregando…'}</td></tr> : null}
                            {d && d.disponivel && d.itens.length === 0 ? <tr><td colSpan="6" className="adm-vazio">Nenhum erro no navegador com esses filtros.</td></tr> : null}
                            {d && d.itens.map(q => {
                                const info = ADM_TIPOS_NAVEGADOR[q.tipo] || { rotulo: q.tipo, cor: 'x' };
                                return (
                                    <React.Fragment key={q.id}>
                                        <tr className={`cl ${info.cor === 'r' ? 'r' : ''} ${aberta === q.id ? 'sel' : ''}`} onClick={() => setAberta(aberta === q.id ? null : q.id)}>
                                            <td className="m">{admDataHora(q.em)}</td>
                                            <td><span className={`adm-tag ${info.cor}`}>{info.rotulo}</span></td>
                                            <td>
                                                <button type="button" className="adm-celbtn" aria-expanded={aberta === q.id}
                                                    onClick={(e) => { e.stopPropagation(); setAberta(aberta === q.id ? null : q.id); }}>
                                                    {q.mensagem.length > 110 ? q.mensagem.slice(0, 110) + '…' : q.mensagem}
                                                </button>
                                                {q.url ? <small className="t-m m" style={{ display: 'block', overflowWrap: 'anywhere' }}>{q.metodo ? q.metodo + ' ' : ''}{q.url}</small> : null}
                                            </td>
                                            <td className="m">{q.tela || <span className="t-m">—</span>}</td>
                                            <td className="n">{admNumero(q.ocorrencias)}</td>
                                            <td onClick={e => e.stopPropagation()}><AdminPessoa pessoa={q.usuario} aoAbrir={aoAbrirConta} vazio="sem login" /></td>
                                        </tr>
                                        {aberta === q.id ? (
                                            <tr className="sel"><td colSpan="6">
                                                <div className="adm-kv" style={{ padding: '4px 0' }}>
                                                    <div style={{ gridColumn: '1 / -1' }}><span>Mensagem</span><b>{q.mensagem}</b></div>
                                                    {q.url ? <div style={{ gridColumn: '1 / -1' }}><span>Endereço</span><b className="m">{q.metodo ? q.metodo + ' ' : ''}{q.url}{q.status ? ` → ${q.status}` : ''}</b></div> : null}
                                                    <div><span>Página</span><b className="m">{q.pagina || '—'}</b></div>
                                                    <div><span>Versão do front</span><b className="m">{q.versao || '—'}</b></div>
                                                    <div><span>No relógio do aparelho</span><b>{admDataHora(q.em)}</b></div>
                                                    <div><span>Recebido pelo servidor</span><b>{admDataHora(q.recebidoEm)}</b></div>
                                                    <div><span>IP de origem</span><b>{q.ip || '—'}</b></div>
                                                    <div><span>Registro</span><b>#{q.id}</b></div>
                                                    <div style={{ gridColumn: '1 / -1' }}><span>Navegador</span><b>{q.navegador || '—'}</b></div>
                                                </div>
                                                {q.detalhe ? <pre className="adm-pre">{q.detalhe}</pre> : null}
                                            </td></tr>
                                        ) : null}
                                    </React.Fragment>
                                );
                            })}
                        </tbody>
                    </table>
                </div>
                {d && d.disponivel ? <AdminPaginacao pagina={pagina} total={d.total} tamanho={TAMANHO} aoMudar={setPagina} /> : null}
            </section>
            <p className="adm-src">
                Fonte: log_navegador, alimentada pelo navegador de quem usa o Rota Verde (js/registro-navegador.js): telas que quebram, erros de JavaScript, chamadas
                que não chegam à API, serviços de fora (CEP, mapa) que respondem erro e arquivos que não carregam. Endereços vão sem query string; senha e token nunca.
                Os erros que a própria API devolve estão em Chamadas à API.
            </p>
        </React.Fragment>
    );
};

const AdminLogs = ({ user, alvo, aoAbrirPedido, aoAbrirConta }) => {
    const [aba, setAba] = useState((alvo && alvo.aba) || 'processos');
    useEffect(() => { if (alvo && alvo.aba) setAba(alvo.aba); }, [alvo]);
    // A chave força a aba a remontar com o filtro novo quando outra tela manda
    // abrir os logs de alguém (ex.: "Ver todas na tela Logs" numa conta).
    const chave = alvo ? JSON.stringify(alvo) : 'livre';

    return (
        <main className="adm-main">
            <AdminTopo titulo="Logs" user={user} />
            <div className="adm-abas" role="tablist">
                <button role="tab" aria-selected={aba === 'processos'} className={aba === 'processos' ? 'on' : ''} onClick={() => setAba('processos')}>Processos</button>
                <button role="tab" aria-selected={aba === 'api'} className={aba === 'api' ? 'on' : ''} onClick={() => setAba('api')}>Chamadas à API</button>
                <button role="tab" aria-selected={aba === 'navegador'} className={aba === 'navegador' ? 'on' : ''} onClick={() => setAba('navegador')}>Erros no navegador</button>
            </div>
            {aba === 'api'
                ? <AdminLogsApi key={chave} inicial={alvo && alvo.aba === 'api' ? alvo.filtros : null} aoAbrirPedido={aoAbrirPedido} aoAbrirConta={aoAbrirConta} />
                : aba === 'navegador'
                    ? <AdminLogsNavegador key={chave} inicial={alvo && alvo.aba === 'navegador' ? alvo.filtros : null} aoAbrirConta={aoAbrirConta} />
                    : <AdminLogsProcessos key={chave} inicial={alvo && alvo.aba === 'processos' ? alvo.filtros : null} aoAbrirPedido={aoAbrirPedido} aoAbrirConta={aoAbrirConta} />}
        </main>
    );
};
