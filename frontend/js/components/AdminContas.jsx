// ===================================================================
// ADMINISTRAÇÃO — Contas
//
// Quem usa o sistema, com que papéis e o que fez. Duas ações e só duas:
// suspender/reativar (com motivo) e editar os papéis de operação. O papel
// de administrador NÃO se dá por aqui: continua só pelo script no servidor,
// para que uma sessão de admin roubada não consiga criar outro admin.
// ===================================================================

const ADM_PAPEIS = {
    gerador: 'Vendedor (gerador)',
    comprador: 'Comprador',
    transportadora: 'Transportadora',
    cooperativa: 'Cooperativa',
    empresa: 'Empresa',
    coordenador: 'Coordenador',
    cooperado: 'Cooperado',
    admin: 'Administrador'
};

// Mesma lista de PAPEIS_OPERACAO em admin-contas.service.ts. O servidor
// valida de novo: esta cópia só decide quais caixas aparecem. O papel
// `admin` tem caixa própria, com motivo obrigatório (ver AdminAcoesConta).
const ADM_PAPEIS_EDITAVEIS = ['gerador', 'comprador', 'transportadora', 'cooperativa', 'empresa', 'coordenador', 'cooperado'];

const ADM_FILTRO_CONTAS_VAZIO = { busca: '', papel: '', situacao: 'todas' };

const ADM_PAPEL_NA_COLETA = { vendedor: 'vendeu', comprador: 'comprou', transportadora: 'transportou' };

const AdminPapeis = ({ papeis }) => (
    <span>{(papeis || []).length === 0 ? <span className="t-m">sem papel</span> : papeis.map(p => (
        <span key={p} className={`adm-tag ${p === 'admin' ? 'r' : 'x'}`} style={{ marginRight: 4 }}>{ADM_PAPEIS[p] || p}</span>
    ))}</span>
);

// Ações sobre a conta. Cada uma confirma na própria tela (motivo / caixas
// marcadas) e só então chama a API; a resposta recarrega o detalhe.
const AdminAcoesConta = ({ conta, ehVoce, aoAlterar }) => {
    const [motivo, setMotivo] = useState('');
    const [papeis, setPapeis] = useState(conta.papeis);
    const [motivoAdmin, setMotivoAdmin] = useState('');
    const [enviando, setEnviando] = useState(null);
    const [erro, setErro] = useState(null);
    const [ok, setOk] = useState(null);

    useEffect(() => { setPapeis(conta.papeis); setMotivoAdmin(''); }, [conta.papeis.join(',')]);

    const alternar = (p) => setPapeis(atual => atual.indexOf(p) === -1 ? atual.concat([p]) : atual.filter(x => x !== p));
    const papeisMudaram = papeis.slice().sort().join(',') !== conta.papeis.slice().sort().join(',');
    const eraAdmin = conta.papeis.indexOf('admin') !== -1;
    const seraAdmin = papeis.indexOf('admin') !== -1;
    const mexeNoAdmin = eraAdmin !== seraAdmin;
    const operacao = papeis.filter(p => p !== 'admin');
    const podeSalvar = papeisMudaram && operacao.length > 0 && (!mexeNoAdmin || motivoAdmin.trim().length >= 5) && enviando === null;

    const executar = async (tipo, chamada, mensagemOk) => {
        setEnviando(tipo);
        setErro(null);
        setOk(null);
        try {
            await chamada();
            setOk(mensagemOk);
            setMotivo('');
            aoAlterar();
        } catch (e) {
            setErro(e.message || 'A API recusou a alteração.');
        } finally {
            setEnviando(null);
        }
    };

    const suspender = () => executar('situacao', () => fakeApi.alterarSituacaoConta(conta.id, false, motivo.trim()),
        'Conta suspensa. A pessoa perde o acesso na próxima ação que fizer.');
    const reativar = () => executar('situacao', () => fakeApi.alterarSituacaoConta(conta.id, true),
        'Conta reativada.');
    const salvarPapeis = () => executar('papeis', () => fakeApi.alterarPapeisConta(conta.id, papeis, mexeNoAdmin ? motivoAdmin.trim() : undefined),
        mexeNoAdmin && seraAdmin
            ? 'Acesso de administrador concedido. O painel aparece no próximo login da pessoa.'
            : mexeNoAdmin
                ? 'Acesso de administrador retirado. Vale já na próxima ação da pessoa.'
                : 'Papéis atualizados. O menu muda no próximo login da pessoa.');

    return (
        <section className="adm-p">
            <div className="adm-ph">Ações <small>cada uma fica na trilha de auditoria com o seu nome</small></div>
            {erro ? <div className="adm-banner erro" role="alert" style={{ margin: '12px 16px 0' }}><div><b>NÃO ALTERADO.</b> {erro}</div></div> : null}
            {ok ? <div className="adm-ok" role="status" style={{ padding: '12px 16px 0' }}>{ok}</div> : null}
            <div className="adm-acao">
                {ehVoce ? (
                    <span className="t-m">Esta é a sua conta: suspender a si mesmo não é permitido.</span>
                ) : conta.ativo ? (
                    <React.Fragment>
                        <label htmlFor="adm-motivo-susp"><b>Suspender o acesso</b> <small className="t-m">motivo obrigatório</small></label>
                        <textarea id="adm-motivo-susp" className="adm-in" maxLength={300} value={motivo} onChange={e => setMotivo(e.target.value)}
                            placeholder="Ex.: documentos falsos no cadastro; pedido da própria pessoa; teste encerrado" />
                        <div>
                            <button className="adm-btn perigo" disabled={motivo.trim().length < 5 || enviando !== null} onClick={suspender}>
                                {enviando === 'situacao' ? 'Suspendendo…' : 'Suspender conta'}
                            </button>
                        </div>
                    </React.Fragment>
                ) : (
                    <div>
                        <p style={{ margin: '0 0 8px' }}>Esta conta está <b className="t-r">suspensa</b>: não consegue entrar nem usar a API.</p>
                        <button className="adm-btn pri" disabled={enviando !== null} onClick={reativar}>
                            {enviando === 'situacao' ? 'Reativando…' : 'Reativar conta'}
                        </button>
                    </div>
                )}
            </div>
            <div className="adm-acao" style={{ borderTop: '1px solid var(--j-sep)' }}>
                <b>Papéis de operação</b>
                <div className="adm-papeis">
                    {ADM_PAPEIS_EDITAVEIS.map(p => (
                        <label key={p} className="adm-ck">
                            <input type="checkbox" checked={papeis.indexOf(p) !== -1} onChange={() => alternar(p)} />
                            {ADM_PAPEIS[p]}
                        </label>
                    ))}
                </div>
                <div className={`adm-admin-box ${seraAdmin ? 'on' : ''}`}>
                    <label className="adm-ck">
                        <input type="checkbox" checked={seraAdmin} onChange={() => alternar('admin')}
                            disabled={ehVoce && eraAdmin} />
                        <b>Acesso de administrador</b>
                    </label>
                    <small className="t-m">
                        {ehVoce && eraAdmin
                            ? 'É a sua conta: retirar o seu próprio acesso não é permitido.'
                            : 'Dá acesso a este painel inteiro: pedidos, contas, dinheiro, logs e auditoria. Sempre fica ao menos um administrador ativo.'}
                    </small>
                    {mexeNoAdmin ? (
                        <React.Fragment>
                            <label htmlFor="adm-motivo-admin" style={{ marginTop: 8, display: 'block' }}>
                                <b>{seraAdmin ? 'Por que conceder?' : 'Por que retirar?'}</b> <small className="t-m">motivo obrigatório, vai para a trilha</small>
                            </label>
                            <textarea id="adm-motivo-admin" className="adm-in" maxLength={300} value={motivoAdmin} onChange={e => setMotivoAdmin(e.target.value)}
                                placeholder={seraAdmin ? 'Ex.: Pedro, coautor do TCC, vai acompanhar os testes' : 'Ex.: fim do período de testes'} />
                        </React.Fragment>
                    ) : null}
                </div>
                <div>
                    <button className={`adm-btn ${mexeNoAdmin && !seraAdmin ? 'perigo' : 'pri'}`} disabled={!podeSalvar} onClick={salvarPapeis}>
                        {enviando === 'papeis' ? 'Salvando…' : mexeNoAdmin ? (seraAdmin ? 'Salvar e conceder acesso de administrador' : 'Salvar e retirar acesso de administrador') : 'Salvar papéis'}
                    </button>
                    {operacao.length === 0 ? <small className="t-a" style={{ marginLeft: 10 }}>A conta precisa de ao menos um papel de operação.</small> : null}
                    {mexeNoAdmin && motivoAdmin.trim().length < 5 ? <small className="t-a" style={{ marginLeft: 10 }}>Escreva o motivo (5 caracteres ou mais).</small> : null}
                </div>
            </div>
        </section>
    );
};

const AdminContaDetalhe = ({ id, user, aoFechar, aoAbrirPedido, aoVerChamadas, aoAlterou }) => {
    const [recarga, setRecarga] = useState(0);
    const estado = useAdminDados(() => fakeApi.getAdminConta(id), 0, [id, recarga]);
    const d = estado.dados;
    const [aba, setAba] = useState('pedidos');
    const c = d ? d.conta : null;

    const abas = [
        { id: 'pedidos', rotulo: 'Anúncios e compras' },
        { id: 'logins', rotulo: 'Entradas' },
        { id: 'trilha', rotulo: 'Trilha' },
        { id: 'api', rotulo: 'Chamadas à API' },
        { id: 'lgpd', rotulo: 'Consentimentos' }
    ];

    return (
        <AdminGaveta titulo={c ? c.nome : `Conta #${id}`} subtitulo={c ? `#${c.id} · ${c.email}` : 'Carregando…'} aoFechar={aoFechar}>
            <AdminErro erro={estado.erro} />
            {!d && !estado.erro ? <div className="adm-skel">Carregando a conta…</div> : null}
            {d ? (
                <React.Fragment>
                    <section className="adm-p">
                        <div className="adm-ph">Cadastro <span className="adm-spacer"></span>
                            {c.ativo ? <span className="adm-tag g">ativa</span> : <span className="adm-tag r">suspensa</span>}
                            {c.excluida ? <span className="adm-tag r" style={{ marginLeft: 4 }}>excluída</span> : null}
                        </div>
                        <div className="adm-kv">
                            <div><span>Papéis</span><b><AdminPapeis papeis={c.papeis} /></b></div>
                            <div><span>CPF</span><b>{c.cpf || '—'}</b></div>
                            <div><span>CNPJ</span><b>{c.cnpj || '—'}</b></div>
                            <div><span>Empresa</span><b>{c.empresa ? `${c.empresa.nome} (${c.empresa.tipo})` : '—'}</b></div>
                            <div><span>Telefone</span><b>{c.telefone || '—'}</b></div>
                            <div><span>Cidade</span><b>{c.cidade ? `${c.cidade}${c.estado ? '/' + c.estado : ''}` : '—'}</b></div>
                            <div><span>Endereço</span><b>{c.endereco || '—'}{c.cep ? ` · CEP ${c.cep}` : ''}</b></div>
                            <div><span>Conta criada</span><b>{admDataHora(c.criadoEm)}</b></div>
                            <div><span>Vendas · compras · fretes</span><b>{c.vendas} · {c.compras} · {c.fretes}</b></div>
                            <div><span>Avaliação recebida</span><b>{c.avaliacaoMedia === null ? 'nenhuma' : `${c.avaliacaoMedia} / 5 (${c.avaliacoes})`}</b></div>
                        </div>
                    </section>

                    <AdminAcoesConta conta={c} ehVoce={user && user.id === c.id} aoAlterar={() => { setRecarga(n => n + 1); aoAlterou(); }} />

                    <div className="adm-abas" role="tablist">
                        {abas.map(a => (
                            <button key={a.id} role="tab" aria-selected={aba === a.id} className={aba === a.id ? 'on' : ''} onClick={() => setAba(a.id)}>{a.rotulo}</button>
                        ))}
                    </div>

                    {aba === 'pedidos' ? (
                        <section className="adm-p">
                            {d.pedidos.length === 0 ? <div className="adm-vazio">Nenhum anúncio ou compra com esta conta.</div> : (
                                <div className="adm-scroll"><table className="adm-t" style={{ minWidth: 520 }}>
                                    <thead><tr><th>Anúncio</th><th>Papel</th><th>Situação</th><th className="n">Valor</th><th>Criado</th></tr></thead>
                                    <tbody>{d.pedidos.map(p => (
                                        <tr key={p.id}>
                                            <td><button className="adm-link" onClick={() => aoAbrirPedido(p.id)}>#{p.id}</button><small>{p.materiais || 'sem material'}</small></td>
                                            <td>{ADM_PAPEL_NA_COLETA[p.papel] || p.papel}</td>
                                            <td><AdminStatusPedido status={p.status} /></td>
                                            <td className="n">{admReais(p.valor)}</td>
                                            <td className="m">{admDataHora(p.criadoEm)}</td>
                                        </tr>
                                    ))}</tbody>
                                </table></div>
                            )}
                            <p className="adm-src" style={{ padding: '0 16px 12px' }}>Os 30 mais recentes, por anúncio. Os pedidos numerados de cada um estão no detalhe do anúncio e na tela Pedidos (busque pelo nome).</p>
                        </section>
                    ) : null}

                    {aba === 'logins' ? (
                        <section className="adm-p">
                            {d.logins.length === 0 ? <div className="adm-vazio">Nenhuma tentativa de entrada registrada.</div> : (
                                <div className="adm-scroll"><table className="adm-t" style={{ minWidth: 520 }}>
                                    <thead><tr><th>Quando</th><th>Resultado</th><th>IP</th><th>Navegador</th></tr></thead>
                                    <tbody>{d.logins.map(l => (
                                        <tr key={l.id} className={l.resultado && l.resultado !== 'sucesso' ? 'r' : ''}>
                                            <td className="m">{admDataHora(l.em)}</td>
                                            <td>{l.resultado === 'sucesso' ? <span className="adm-tag g">entrou</span> : <span className="adm-tag r">{l.resultado || 'falhou'}</span>}
                                                {l.motivo ? <small>{l.motivo}</small> : null}</td>
                                            <td className="m">{l.ip || '—'}</td>
                                            <td><small>{l.navegador || '—'}</small></td>
                                        </tr>
                                    ))}</tbody>
                                </table></div>
                            )}
                        </section>
                    ) : null}

                    {aba === 'trilha' ? (
                        <section className="adm-p">
                            {d.trilha.length === 0 ? <div className="adm-vazio">Nada na trilha de auditoria.</div> : (
                                <ul className="adm-tl">
                                    {d.trilha.map(t => (
                                        <li key={t.id} className={t.acao === 'deletar' || t.acao === 'cancelar' ? 'r' : ''}>
                                            <time>{admDataHora(t.em)}</time>
                                            <b>{t.acao} {t.entidade}{t.entidadeId ? ' #' + t.entidadeId : ''}</b>
                                            <small>{t.porEstaConta ? 'feito por esta conta' : 'feito por outra pessoa sobre esta conta'}
                                                {t.dadosDepois && t.dadosDepois.motivo ? ` · motivo: ${t.dadosDepois.motivo}` : ''}</small>
                                        </li>
                                    ))}
                                </ul>
                            )}
                            <p className="adm-src" style={{ padding: '0 16px 12px' }}>As 30 mais recentes, sem as entradas (que estão na aba Entradas). O antes/depois completo está na tela Auditoria.</p>
                        </section>
                    ) : null}

                    {aba === 'api' ? (
                        <section className="adm-p">
                            {!d.requisicoes.disponivel ? (
                                <div className="adm-banner" style={{ margin: 12 }}><div><b>REGISTRO INDISPONÍVEL.</b> A tabela log_requisicao ainda não existe no banco.</div></div>
                            ) : d.requisicoes.itens.length === 0 ? <div className="adm-vazio">Nenhuma chamada registrada desta conta.</div> : (
                                <div className="adm-scroll"><table className="adm-t" style={{ minWidth: 560 }}>
                                    <thead><tr><th>Quando</th><th>Chamada</th><th>Situação</th><th className="n">Duração</th><th>Erro</th></tr></thead>
                                    <tbody>{d.requisicoes.itens.map(q => (
                                        <tr key={q.id} className={q.status >= 400 ? 'r' : ''}>
                                            <td className="m">{admDataHora(q.em)}</td>
                                            <td className="m">{q.metodo} {q.caminho}</td>
                                            <td><span className={`adm-tag ${admTomDoStatus(q.status)}`}>{q.status}</span></td>
                                            <td className="n">{q.duracaoMs} ms</td>
                                            <td>{q.erro || ''}</td>
                                        </tr>
                                    ))}</tbody>
                                </table></div>
                            )}
                            <div className="adm-mais"><button className="adm-btn sm" onClick={() => aoVerChamadas(c.id)}>Ver todas na tela Logs</button></div>
                        </section>
                    ) : null}

                    {aba === 'lgpd' ? (
                        <section className="adm-p">
                            {d.consentimentos.length === 0 ? <div className="adm-vazio">Nenhum consentimento registrado.</div> : (
                                <div className="adm-scroll"><table className="adm-t" style={{ minWidth: 480 }}>
                                    <thead><tr><th>Tipo</th><th>Versão</th><th>Situação</th><th>Aceito em</th><th>Revogado em</th></tr></thead>
                                    <tbody>{d.consentimentos.map((k, i) => (
                                        <tr key={i}>
                                            <td>{k.tipo}</td><td className="m">{k.versao}</td>
                                            <td>{k.revogadoEm ? <span className="adm-tag a">revogado</span> : k.aceito ? <span className="adm-tag g">aceito</span> : <span className="adm-tag r">recusado</span>}</td>
                                            <td className="m">{admDataHora(k.aceitoEm)}</td>
                                            <td className="m">{k.revogadoEm ? admDataHora(k.revogadoEm) : '—'}</td>
                                        </tr>
                                    ))}</tbody>
                                </table></div>
                            )}
                        </section>
                    ) : null}
                </React.Fragment>
            ) : null}
        </AdminGaveta>
    );
};

const AdminContas = ({ user, alvo, aoAbrirPedido, aoVerChamadas }) => {
    const [rascunho, setRascunho] = useState(ADM_FILTRO_CONTAS_VAZIO);
    const [aplicados, setAplicados] = useState(ADM_FILTRO_CONTAS_VAZIO);
    const [pagina, setPagina] = useState(1);
    const [recarga, setRecarga] = useState(0);
    const [aberta, setAberta] = useState(alvo || null);
    const TAMANHO = 25;

    useEffect(() => { if (alvo) setAberta(alvo); }, [alvo]);

    const lista = useAdminDados(
        () => fakeApi.getAdminContas({ busca: aplicados.busca.trim(), papel: aplicados.papel, situacao: aplicados.situacao, pagina: pagina, tamanho: TAMANHO }),
        60000,
        [JSON.stringify(aplicados), pagina, recarga]
    );
    const d = lista.dados;

    const mudar = (novo) => { setRascunho(novo); setAplicados(novo); setPagina(1); };
    const aplicar = (e) => { e.preventDefault(); setAplicados(rascunho); setPagina(1); };

    return (
        <main className="adm-main">
            <AdminTopo titulo="Contas" user={user} estado={lista}>
                <button className="adm-btn" onClick={() => setRecarga(n => n + 1)}>Atualizar</button>
            </AdminTopo>
            <AdminErro erro={lista.erro} />

            <div className="adm-fichas" role="group" aria-label="Filtrar contas">
                <button className={`adm-ficha ${aplicados.situacao === 'todas' && !aplicados.papel ? 'on' : ''}`} onClick={() => mudar({ ...rascunho, situacao: 'todas', papel: '' })}>
                    <b>{d ? admNumero(d.totais.contas) : '—'}</b>Todas
                </button>
                <button className={`adm-ficha ${aplicados.situacao === 'ativas' ? 'on' : ''}`} onClick={() => mudar({ ...rascunho, situacao: 'ativas' })}>
                    <b>{d ? admNumero(d.totais.ativas) : '—'}</b>Ativas
                </button>
                <button className={`adm-ficha ${aplicados.situacao === 'suspensas' ? 'on' : ''}`} onClick={() => mudar({ ...rascunho, situacao: 'suspensas' })}>
                    <b className={d && d.totais.suspensas > 0 ? 't-r' : ''}>{d ? admNumero(d.totais.suspensas) : '—'}</b>Suspensas
                </button>
                {Object.keys(ADM_PAPEIS).map(p => (
                    <button key={p} className={`adm-ficha ${aplicados.papel === p ? 'on' : ''}`} onClick={() => mudar({ ...rascunho, papel: aplicados.papel === p ? '' : p })} aria-pressed={aplicados.papel === p}>
                        <b>{d ? admNumero(d.totais.porPapel[p] || 0) : '—'}</b>{ADM_PAPEIS[p]}
                    </button>
                ))}
            </div>

            <form className="adm-filtros" onSubmit={aplicar}>
                <input className="adm-in grow" aria-label="Buscar contas" placeholder="Nº da conta, nome, e-mail, CNPJ, cidade ou razão social"
                    value={rascunho.busca} onChange={e => setRascunho({ ...rascunho, busca: e.target.value })} />
                <select className="adm-in" aria-label="Papel" value={rascunho.papel} onChange={e => setRascunho({ ...rascunho, papel: e.target.value })}>
                    <option value="">Qualquer papel</option>
                    {Object.keys(ADM_PAPEIS).map(p => <option key={p} value={p}>{ADM_PAPEIS[p]}</option>)}
                </select>
                <select className="adm-in" aria-label="Situação" value={rascunho.situacao} onChange={e => setRascunho({ ...rascunho, situacao: e.target.value })}>
                    <option value="todas">Ativas e suspensas</option>
                    <option value="ativas">Só ativas</option>
                    <option value="suspensas">Só suspensas</option>
                </select>
                <button type="submit" className="adm-btn pri">Filtrar</button>
                <button type="button" className="adm-btn" onClick={() => mudar(ADM_FILTRO_CONTAS_VAZIO)}>Limpar</button>
            </form>

            <section className="adm-p" aria-label="Lista de contas">
                <div className="adm-scroll">
                    <table className="adm-t" style={{ minWidth: 860 }}>
                        <thead><tr><th>Conta</th><th>Papéis</th><th>Situação</th><th>Cidade</th><th className="n">Vendas · compras · fretes</th><th>Último acesso</th><th>Criada</th></tr></thead>
                        <tbody>
                            {!d ? <tr><td colSpan="7" className="adm-vazio">{lista.erro ? 'Sem dados.' : 'Carregando…'}</td></tr> : null}
                            {d && d.itens.length === 0 ? <tr><td colSpan="7" className="adm-vazio">Nenhuma conta com esses filtros.</td></tr> : null}
                            {d && d.itens.map(c => (
                                <tr key={c.id} className={`cl ${c.ativo ? '' : 'r'}`} onClick={() => setAberta(c.id)}>
                                    <td>
                                        <button type="button" className="adm-celbtn" onClick={(e) => { e.stopPropagation(); setAberta(c.id); }}><b>{c.nome}</b></button>
                                        <small>#{c.id} · {c.email}</small>
                                    </td>
                                    <td><AdminPapeis papeis={c.papeis} /></td>
                                    <td>{c.ativo ? <span className="adm-tag g">ativa</span> : <span className="adm-tag r">suspensa</span>}{c.excluida ? <small className="t-r">excluída</small> : null}</td>
                                    <td>{c.cidade ? `${c.cidade}${c.estado ? '/' + c.estado : ''}` : <span className="t-m">—</span>}</td>
                                    <td className="n">{c.vendas} · {c.compras} · {c.fretes}</td>
                                    <td className="m">{c.ultimoAcesso ? admDataHora(c.ultimoAcesso) : <span className="t-m">nunca</span>}</td>
                                    <td className="m">{admDataHora(c.criadoEm)}</td>
                                </tr>
                            ))}
                        </tbody>
                    </table>
                </div>
                {d ? <AdminPaginacao pagina={pagina} total={d.total} tamanho={TAMANHO} aoMudar={setPagina} /> : null}
            </section>

            <p className="adm-src">
                Fontes: usuario, empresa, consentimento_lgpd e log_auditoria (entradas). O CPF aparece mascarado; senha e token nunca saem da API.
            </p>

            {aberta ? (
                <AdminContaDetalhe id={aberta} user={user} aoFechar={() => setAberta(null)} aoAbrirPedido={aoAbrirPedido}
                    aoVerChamadas={aoVerChamadas} aoAlterou={() => setRecarga(n => n + 1)} />
            ) : null}
        </main>
    );
};
