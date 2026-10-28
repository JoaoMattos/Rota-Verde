// ===================================================================
// ADMINISTRAÇÃO — Anúncios (aba da tela Pedidos)
//
// O anúncio é a coleta: a oferta de resíduo, com ou sem compra. Ele volta ao
// mercado quando uma compra é desfeita, então um anúncio pode ter vários
// pedidos ao longo do tempo (ver AdminPedidos.jsx). A lista mostra TODOS,
// inclusive os excluídos; o detalhe mostra a linha do tempo inteira, as
// chamadas à API e os pedidos que nasceram dele.
// ===================================================================

const ADM_FILTRO_ANUNCIOS_VAZIO = { busca: '', status: '', logistica: '', periodo: '30d' };

const AdminAnuncioDetalhe = ({ id, aoFechar, aoAbrirConta, aoAbrirPedidoVenda }) => {
    const estado = useAdminDados(() => fakeApi.getAdminAnuncio(id), 0, [id]);
    const d = estado.dados;
    const [aba, setAba] = useState('tempo');
    const r = d ? d.resumo : null;

    const abas = [
        { id: 'tempo', rotulo: 'Linha do tempo' },
        { id: 'api', rotulo: 'Chamadas à API' },
        { id: 'dinheiro', rotulo: 'Dinheiro' },
        { id: 'negociacao', rotulo: 'Negociação e frete' },
        { id: 'documentos', rotulo: 'Documentos' }
    ];

    return (
        <AdminGaveta
            titulo={`Anúncio #${id}`}
            subtitulo={r ? `${r.materiais || 'sem material'}${r.pesoKg ? ' · ' + admNumero(r.pesoKg) + ' kg' : ''}` : 'Carregando…'}
            aoFechar={aoFechar}>
            <AdminErro erro={estado.erro} />
            {!d && !estado.erro ? <div className="adm-skel">Carregando o anúncio…</div> : null}
            {d ? (
                <React.Fragment>
                    <section className="adm-p">
                        <div className="adm-ph">Resumo <span className="adm-spacer"></span><AdminStatusPedido status={r.status} />
                            {r.excluida ? <span className="adm-tag r">excluído</span> : null}</div>
                        <div className="adm-kv">
                            <div><span>Vendedor</span><b><AdminPessoa pessoa={r.vendedor} aoAbrir={aoAbrirConta} /></b></div>
                            <div><span>Comprador</span><b><AdminPessoa pessoa={r.comprador} aoAbrir={aoAbrirConta} vazio="ainda sem comprador" /></b></div>
                            <div><span>Transportadora</span><b><AdminPessoa pessoa={r.transportadora} aoAbrir={aoAbrirConta} vazio="—" /></b></div>
                            <div><span>Valor</span><b>{admReais(r.valor)}</b></div>
                            <div><span>Frete</span><b>{r.frete === null ? '—' : admReais(r.frete)}</b></div>
                            <div><span>Logística</span><b>{ADM_LOGISTICA[r.logistica] || '—'}</b></div>
                            <div><span>Modelo de preço</span><b>{r.modeloPreco}</b></div>
                            <div><span>Endereço de origem</span><b>{r.endereco}</b></div>
                            <div><span>Criado</span><b>{admDataHora(r.criadoEm)}</b></div>
                            <div><span>Agendado para</span><b>{admDataHora(r.agendadaPara)}</b></div>
                            <div><span>Finalizado</span><b>{admDataHora(r.finalizadaEm)}</b></div>
                            <div><span>Cancelado</span><b>{r.canceladaEm ? admDataHora(r.canceladaEm) : '—'}</b></div>
                            {d.detalhes.motivoCancelamento ? <div><span>Motivo do cancelamento</span><b>{d.detalhes.motivoCancelamento}</b></div> : null}
                            <div><span>Conversa</span><b>{admNumero(d.conversa.mensagensDasPartes)} mensagens das partes · {admNumero(d.conversa.mensagensDoSistema)} do sistema</b></div>
                            {d.avaliacoes.length > 0 ? (
                                <div><span>Avaliações</span><b>{d.avaliacoes.map(a => `${a.nota}/5 de ${a.avaliador ? a.avaliador.nome : '?'}`).join(' · ')}</b></div>
                            ) : null}
                        </div>
                    </section>

                    <section className="adm-p">
                        <div className="adm-ph">Pedidos deste anúncio <small>{(d.pedidos || []).length}</small></div>
                        {(d.pedidos || []).length === 0 ? (
                            <div className="adm-vazio">Nenhuma compra fechada neste anúncio.</div>
                        ) : (
                            <div className="adm-pad">
                                {d.pedidos.map(p => (
                                    <div key={p.id} className="adm-regra">
                                        <span>
                                            <button className="adm-link" onClick={() => aoAbrirPedidoVenda && aoAbrirPedidoVenda(p.id)}>{p.numero}</button>
                                            <small className="t-m" style={{ display: 'block' }}>
                                                {p.comprador ? p.comprador.nome : '—'} · desde {admDataHora(p.iniciadoEm)}
                                            </small>
                                        </span>
                                        <AdminStatusVenda status={p.status} />
                                    </div>
                                ))}
                            </div>
                        )}
                    </section>

                    <div className="adm-abas" role="tablist">
                        {abas.map(a => (
                            <button key={a.id} role="tab" aria-selected={aba === a.id} className={aba === a.id ? 'on' : ''} onClick={() => setAba(a.id)}>
                                {a.rotulo}
                            </button>
                        ))}
                    </div>

                    {aba === 'tempo' ? (
                        <section className="adm-p">
                            {d.linhaDoTempo.length === 0 ? <div className="adm-vazio">Nenhum evento registrado.</div> : (
                                <ul className="adm-tl">
                                    {d.linhaDoTempo.slice().reverse().map(e => (
                                        <li key={e.chave} className={e.severidade === 'alerta' ? 'r' : ''}>
                                            <time>{admDataHora(e.em)}</time><b>{e.titulo}</b>
                                            <small>
                                                {e.ator ? `por ${e.ator.nome}` : 'pelo sistema'}
                                                {e.detalhe ? ` · ${e.detalhe}` : ''}
                                            </small>
                                        </li>
                                    ))}
                                </ul>
                            )}
                            <p className="adm-src" style={{ padding: '0 16px 12px' }}>
                                Do mais antigo para o mais recente. Montada a partir das tabelas de cada processo (coleta, negociação,
                                reserva de horário, pagamento, frete, documento, avaliação e trilha de auditoria).
                            </p>
                        </section>
                    ) : null}

                    {aba === 'api' ? (
                        <section className="adm-p">
                            {!d.requisicoes.disponivel ? (
                                <div className="adm-banner" style={{ margin: 12 }}><div><b>REGISTRO INDISPONÍVEL.</b> {d.requisicoes.motivo}</div></div>
                            ) : d.requisicoes.itens.length === 0 ? (
                                <div className="adm-vazio">Nenhuma chamada registrada para este pedido. O registro só existe a partir da migração de 22/10/2026.</div>
                            ) : (
                                <div className="adm-scroll">
                                    <table className="adm-t">
                                        <thead><tr><th>Quando</th><th>Quem</th><th>Chamada</th><th>Situação</th><th className="n">Duração</th><th>Erro</th></tr></thead>
                                        <tbody>
                                            {d.requisicoes.itens.map(q => (
                                                <tr key={q.id} className={q.status >= 400 ? 'r' : ''}>
                                                    <td className="m">{admDataHora(q.em)}</td>
                                                    <td><AdminPessoa pessoa={q.usuario} aoAbrir={aoAbrirConta} vazio="sem login" /></td>
                                                    <td className="m">{q.metodo} {q.caminho}</td>
                                                    <td><span className={`adm-tag ${admTomDoStatus(q.status)}`}>{q.status}</span></td>
                                                    <td className="n">{q.duracaoMs} ms</td>
                                                    <td>{q.erro || ''}</td>
                                                </tr>
                                            ))}
                                        </tbody>
                                    </table>
                                </div>
                            )}
                        </section>
                    ) : null}

                    {aba === 'dinheiro' ? (
                        <React.Fragment>
                            <section className="adm-p">
                                <div className="adm-ph">Comissões registradas</div>
                                {d.transacao ? (
                                    <div className="adm-kv">
                                        <div><span>Valor da compra</span><b>{admReais(d.transacao.valorCompra)}</b></div>
                                        <div><span>Comissão do comprador</span><b>{admReais(d.transacao.comissaoComprador)}</b></div>
                                        <div><span>Comissão do vendedor</span><b>{admReais(d.transacao.comissaoVendedor)}</b></div>
                                        <div><span>Frete</span><b>{d.transacao.valorFrete === null ? '—' : admReais(d.transacao.valorFrete)}</b></div>
                                        <div><span>Comissão do transporte</span><b>{d.transacao.comissaoTransporte === null ? '—' : admReais(d.transacao.comissaoTransporte)}</b></div>
                                        <div><span>Total da plataforma</span><b>{admReais(d.transacao.totalPlataforma)}</b></div>
                                    </div>
                                ) : <div className="adm-vazio">Ainda não há transação: ela é registrada quando o pagamento entra em custódia.</div>}
                            </section>
                            {d.pagamentos.length === 0 ? <section className="adm-p"><div className="adm-vazio">Nenhuma cobrança criada.</div></section> : null}
                            {d.pagamentos.map(p => (
                                <section key={p.id} className="adm-p">
                                    <div className="adm-ph">
                                        Cobrança #{p.id} <small>{p.meio} · tentativa {p.tentativa}{p.simulado ? ' · simulada' : ''}</small>
                                        <span className="adm-spacer"></span>
                                        <span className={`adm-tag ${ADM_COR_SITUACAO[p.situacao] || 'x'}`}>{p.situacao}</span>
                                    </div>
                                    <div className="adm-kv">
                                        <div><span>Material</span><b>{admReais(p.valorMaterial)}</b></div>
                                        <div><span>Frete</span><b>{p.valorFrete === null ? '—' : admReais(p.valorFrete)}</b></div>
                                        <div><span>Comissão do comprador</span><b>{admReais(p.comissaoComprador)}</b></div>
                                        <div><span>Total cobrado</span><b>{admReais(p.valorTotal)}</b></div>
                                        <div><span>Pago em</span><b>{admDataHora(p.pagoEm)}</b></div>
                                        <div><span>Liberado em</span><b>{admDataHora(p.liberadoEm)}</b></div>
                                        {p.motivoRecusa ? <div><span>Motivo da recusa</span><b>{p.motivoRecusa}</b></div> : null}
                                    </div>
                                    <ul className="adm-tl">
                                        {p.eventos.map(e => (
                                            <li key={e.id} className={ADM_SITUACOES_DE_EXCECAO.indexOf(e.para) !== -1 ? 'r' : ''}>
                                                <time>{admDataHora(e.criadoEm)}</time><b>{e.de || 'criada'} → {e.para}</b>
                                                <small>por {e.ator}{e.detalhe ? ' · ' + e.detalhe : ''}</small>
                                            </li>
                                        ))}
                                    </ul>
                                </section>
                            ))}
                        </React.Fragment>
                    ) : null}

                    {aba === 'negociacao' ? (
                        <React.Fragment>
                            <section className="adm-p">
                                <div className="adm-ph">Propostas de preço <small>{d.negociacoes.length}</small></div>
                                {d.negociacoes.length === 0 ? <div className="adm-vazio">Nenhuma proposta.</div> : (
                                    <div className="adm-scroll"><table className="adm-t" style={{ minWidth: 520 }}>
                                        <thead><tr><th>Quando</th><th>Quem propôs</th><th className="n">Valor</th><th>Rodada</th><th>Situação</th><th>Respondida</th></tr></thead>
                                        <tbody>{d.negociacoes.map(n => (
                                            <tr key={n.id}>
                                                <td className="m">{admDataHora(n.criadoEm)}</td>
                                                <td><AdminPessoa pessoa={n.proponente} aoAbrir={aoAbrirConta} /></td>
                                                <td className="n">{admReais(n.valor)}</td>
                                                <td>{n.rodada}</td>
                                                <td><span className="adm-tag x">{n.status}</span></td>
                                                <td className="m">{admDataHora(n.respondidaEm)}</td>
                                            </tr>
                                        ))}</tbody>
                                    </table></div>
                                )}
                            </section>
                            <section className="adm-p">
                                <div className="adm-ph">Horários oferecidos</div>
                                {d.horarios.length === 0 ? <div className="adm-vazio">Nenhum horário cadastrado.</div> : (
                                    <div className="adm-scroll"><table className="adm-t" style={{ minWidth: 520 }}>
                                        <thead><tr><th>Dia</th><th>Horário</th><th>Modalidades</th><th>Reserva</th></tr></thead>
                                        <tbody>{d.horarios.map(h => (
                                            <tr key={h.id}>
                                                <td className="m">{h.dia.split('-').reverse().join('/')}</td>
                                                <td className="m">{h.inicio}–{h.fim}</td>
                                                <td>{(Array.isArray(h.modalidades) ? h.modalidades : []).map(m => ADM_LOGISTICA[m] || m).join(', ')}</td>
                                                <td>{h.reservado ? `reservado em ${admDataHora(h.reservadoEm)}` : 'livre'}</td>
                                            </tr>
                                        ))}</tbody>
                                    </table></div>
                                )}
                            </section>
                            <section className="adm-p">
                                <div className="adm-ph">Fretes</div>
                                {d.fretes.length === 0 ? <div className="adm-vazio">Nenhum frete aberto (só existe na modalidade Transportadora).</div> : (
                                    <div className="adm-scroll"><table className="adm-t" style={{ minWidth: 520 }}>
                                        <thead><tr><th>Aberto</th><th>Modelo</th><th className="n">Valor</th><th>Transportadora</th><th>Situação</th></tr></thead>
                                        <tbody>{d.fretes.map(f => (
                                            <tr key={f.id}>
                                                <td className="m">{admDataHora(f.criadoEm)}</td>
                                                <td>{f.modelo === 'negociavel' ? 'Leilão' : 'Preço fixo'}</td>
                                                <td className="n">{f.valorProposto !== null ? admReais(f.valorProposto) + ' (proposto)' : f.valor !== null ? admReais(f.valor) : '—'}</td>
                                                <td><AdminPessoa pessoa={f.transportadora} aoAbrir={aoAbrirConta} vazio="ninguém ainda" /></td>
                                                <td><span className="adm-tag x">{f.status}</span></td>
                                            </tr>
                                        ))}</tbody>
                                    </table></div>
                                )}
                            </section>
                        </React.Fragment>
                    ) : null}

                    {aba === 'documentos' ? (
                        <React.Fragment>
                            {d.documentos.length === 0 ? <section className="adm-p"><div className="adm-vazio">Nenhum documento: eles são emitidos quando o pagamento entra em custódia.</div></section> : null}
                            {d.documentos.map(doc => (
                                <section key={doc.id} className="adm-p">
                                    <div className="adm-ph">
                                        {doc.tipo === 'nfe' ? 'NF-e' : 'MTR'} #{doc.id} <small>ambiente {doc.ambiente}{doc.simulado && doc.ambiente !== 'simulado' ? ' · simulado' : ''} · tentativa {doc.tentativa}</small>
                                        <span className="adm-spacer"></span>
                                        <span className={`adm-tag ${doc.situacao === 'emitido' ? 'g' : doc.situacao === 'pendente' ? 'a' : 'r'}`}>{doc.situacao}</span>
                                    </div>
                                    <div className="adm-kv">
                                        <div><span>Número / série</span><b>{doc.numero ? `${doc.numero} / ${doc.serie || '—'}` : '—'}</b></div>
                                        <div><span>Chave de acesso</span><b>{doc.chaveAcesso || '—'}</b></div>
                                        <div><span>Emitido em</span><b>{admDataHora(doc.emitidoEm)}</b></div>
                                        <div><span>Pendências de cadastro</span><b>{Array.isArray(doc.pendencias) ? doc.pendencias.length : 0}</b></div>
                                        {doc.motivoRecusa ? <div><span>Motivo</span><b>{doc.motivoRecusa}</b></div> : null}
                                    </div>
                                    <ul className="adm-tl">
                                        {doc.eventos.map(e => (
                                            <li key={e.id} className={e.para === 'falhou' || e.para === 'rejeitado' ? 'r' : ''}>
                                                <time>{admDataHora(e.criadoEm)}</time><b>{e.de || 'criado'} → {e.para}</b>
                                                <small>por {e.ator}{e.detalhe ? ' · ' + e.detalhe : ''}</small>
                                            </li>
                                        ))}
                                    </ul>
                                </section>
                            ))}
                        </React.Fragment>
                    ) : null}
                </React.Fragment>
            ) : null}
        </AdminGaveta>
    );
};

const AdminAnuncios = ({ alvo, aoAbrirConta, aoAbrirPedidoVenda }) => {
    const [rascunho, setRascunho] = useState(ADM_FILTRO_ANUNCIOS_VAZIO);
    const [aplicados, setAplicados] = useState(ADM_FILTRO_ANUNCIOS_VAZIO);
    const [pagina, setPagina] = useState(1);
    const [recarga, setRecarga] = useState(0);
    const [aberto, setAberto] = useState(alvo || null);
    const [exportando, setExportando] = useState(false);
    const [erroExportar, setErroExportar] = useState(null);
    const TAMANHO = 25;

    useEffect(() => { if (alvo) setAberto(alvo); }, [alvo]);

    const parametros = () => ({
        busca: aplicados.busca.trim(),
        status: aplicados.status,
        logistica: aplicados.logistica,
        desde: admDesdeDoPeriodo(aplicados.periodo)
    });

    const lista = useAdminDados(
        () => fakeApi.getAdminAnuncios({ ...parametros(), pagina: pagina, tamanho: TAMANHO }),
        30000,
        [JSON.stringify(aplicados), pagina, recarga]
    );
    const d = lista.dados;

    const aplicar = (e) => {
        if (e) e.preventDefault();
        setAplicados(rascunho);
        setPagina(1);
    };

    const filtrarStatus = (status) => {
        const novo = { ...rascunho, status: aplicados.status === status ? '' : status };
        setRascunho(novo);
        setAplicados(novo);
        setPagina(1);
    };

    const exportar = async () => {
        setExportando(true);
        setErroExportar(null);
        try {
            const { blob, nomeArquivo } = await fakeApi.baixarAdminAnunciosCsv(parametros());
            admDescarregarArquivo(blob, nomeArquivo);
        } catch (e) {
            setErroExportar(e.message || 'Não foi possível exportar.');
        } finally {
            setExportando(false);
        }
    };

    return (
        <React.Fragment>
            <div className="adm-barra">
                <AdminIndicadorAoVivo estado={lista} intervaloSegundos={30} />
                <span className="adm-spacer"></span>
                <button className="adm-btn" onClick={() => setRecarga(n => n + 1)}>Atualizar</button>
                <button className="adm-btn" onClick={exportar} disabled={exportando}>{exportando ? 'Exportando…' : 'Exportar CSV'}</button>
            </div>
            <AdminErro erro={lista.erro} />
            {erroExportar ? <div className="adm-banner erro" role="alert"><div><b>EXPORTAÇÃO FALHOU</b> {erroExportar}</div></div> : null}

            <div className="adm-fichas" role="group" aria-label="Filtrar por situação">
                {Object.keys(ADM_STATUS_PEDIDO).map(s => (
                    <button key={s} className={`adm-ficha ${aplicados.status === s ? 'on' : ''}`} onClick={() => filtrarStatus(s)} aria-pressed={aplicados.status === s}>
                        <b>{d ? admNumero(d.porStatus[s]) : '—'}</b>{ADM_STATUS_PEDIDO[s].rotulo}
                    </button>
                ))}
            </div>

            <form className="adm-filtros" onSubmit={aplicar}>
                <input className="adm-in grow" placeholder="Nº do anúncio, nome ou e-mail de quem vende, compra ou transporta, material, endereço"
                    aria-label="Buscar anúncios" value={rascunho.busca} onChange={e => setRascunho({ ...rascunho, busca: e.target.value })} />
                <select className="adm-in" aria-label="Situação" value={rascunho.status} onChange={e => setRascunho({ ...rascunho, status: e.target.value })}>
                    <option value="">Todas as situações</option>
                    {Object.keys(ADM_STATUS_PEDIDO).map(s => <option key={s} value={s}>{ADM_STATUS_PEDIDO[s].rotulo}</option>)}
                </select>
                <select className="adm-in" aria-label="Logística" value={rascunho.logistica} onChange={e => setRascunho({ ...rascunho, logistica: e.target.value })}>
                    <option value="">Qualquer logística</option>
                    {Object.keys(ADM_LOGISTICA).map(l => <option key={l} value={l}>{ADM_LOGISTICA[l]}</option>)}
                </select>
                <select className="adm-in" aria-label="Período de criação" value={rascunho.periodo} onChange={e => setRascunho({ ...rascunho, periodo: e.target.value })}>
                    {ADM_PERIODOS_FILTRO.map(p => <option key={p.id} value={p.id}>{p.rotulo}</option>)}
                </select>
                <button type="submit" className="adm-btn pri">Filtrar</button>
                <button type="button" className="adm-btn" onClick={() => { setRascunho(ADM_FILTRO_ANUNCIOS_VAZIO); setAplicados(ADM_FILTRO_ANUNCIOS_VAZIO); setPagina(1); }}>Limpar</button>
            </form>

            <section className="adm-p" aria-label="Lista de anúncios">
                <div className="adm-scroll">
                    <table className="adm-t" style={{ minWidth: 900 }}>
                        <thead>
                            <tr><th>Anúncio</th><th>Vendedor → comprador</th><th>Situação</th><th className="n">Valor</th><th>Pagamento</th><th>Docs</th><th>Criado</th><th>Atualizado</th></tr>
                        </thead>
                        <tbody>
                            {!d ? <tr><td colSpan="8" className="adm-vazio">{lista.erro ? 'Sem dados.' : 'Carregando…'}</td></tr> : null}
                            {d && d.itens.length === 0 ? <tr><td colSpan="8" className="adm-vazio">Nenhum anúncio com esses filtros.</td></tr> : null}
                            {d && d.itens.map(p => (
                                <tr key={p.id} className="cl" onClick={() => setAberto(p.id)}>
                                    <td>
                                        <button type="button" className="adm-celbtn" onClick={(e) => { e.stopPropagation(); setAberto(p.id); }}>
                                            <b className="t-g">#{p.id}</b>
                                        </button>
                                        <small>{p.materiais || 'sem material'}{p.pesoKg ? ` · ${admNumero(p.pesoKg)} kg` : ''}</small>
                                    </td>
                                    <td>
                                        {p.vendedor ? p.vendedor.nome : '—'}
                                        <small>→ {p.comprador ? p.comprador.nome : 'sem comprador'}{p.transportadora ? ` · frete: ${p.transportadora.nome}` : ''}</small>
                                    </td>
                                    <td><AdminStatusPedido status={p.status} />{p.excluida ? <small className="t-r">excluído</small> : null}</td>
                                    <td className="n">{admReais(p.valor)}{p.frete ? <small>+ frete {admReais(p.frete)}</small> : null}</td>
                                    <td>{p.pagamento ? <span className={`adm-tag ${ADM_COR_SITUACAO[p.pagamento.situacao] || 'x'}`}>{p.pagamento.situacao}</span> : <span className="t-m">—</span>}
                                        {p.pagamento ? <small>{p.pagamento.meio}</small> : null}</td>
                                    <td>{p.documentos.length === 0 ? <span className="t-m">—</span> : p.documentos.map((doc, i) => (
                                        <span key={i} className={`adm-tag ${doc.situacao === 'emitido' ? 'g' : doc.situacao === 'pendente' ? 'a' : 'r'}`} style={{ marginRight: 4 }}>
                                            {doc.tipo === 'nfe' ? 'NF-e' : 'MTR'}
                                        </span>
                                    ))}</td>
                                    <td className="m">{admDataHora(p.criadoEm)}</td>
                                    <td className="m">{admDataHora(p.atualizadoEm)}</td>
                                </tr>
                            ))}
                        </tbody>
                    </table>
                </div>
                {d ? <AdminPaginacao pagina={pagina} total={d.total} tamanho={TAMANHO} aoMudar={setPagina} /> : null}
            </section>

            <p className="adm-src">
                Fontes: coleta e tudo o que pendura nela (material, negociação, horário, frete, transação, pagamento, documento, mensagem, avaliação),
                mais o registro de chamadas à API. Inclui anúncios excluídos. O texto das conversas não aparece: só a contagem.
            </p>

            {aberto ? <AdminAnuncioDetalhe id={aberto} aoFechar={() => setAberto(null)} aoAbrirConta={aoAbrirConta} aoAbrirPedidoVenda={aoAbrirPedidoVenda} /> : null}
        </React.Fragment>
    );
};
