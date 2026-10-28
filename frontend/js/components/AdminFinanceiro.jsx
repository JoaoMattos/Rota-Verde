// ===================================================================
// ADMINISTRAÇÃO — Financeiro ("Dinheiro")
//
// Só leitura. Mostra o que `transacao` e `pagamento` já gravaram; nenhuma conta
// de comissão é refeita aqui (a regra mora em calculo-financeiro.ts).
// ===================================================================

const ADM_PERIODOS_FINANCEIRO = [
    { id: '24h', rotulo: '24 h' },
    { id: '7d', rotulo: '7 d' },
    { id: '30d', rotulo: '30 d' },
    { id: '12m', rotulo: '12 m' }
];

const ADM_COR_SITUACAO = {
    aguardando: 'a', em_custodia: 'b', liberado: 'g', recusado: 'r',
    expirado: 'a', estornado: 'v', cancelado: 'x'
};

// Situações que o administrador quer ver destacadas: dinheiro que não seguiu o
// caminho feliz.
const ADM_SITUACOES_DE_EXCECAO = ['recusado', 'expirado', 'estornado', 'cancelado'];

const admRotuloFaixa = (periodo, iso) => {
    const d = new Date(iso);
    if (periodo === '24h') return `${String(d.getHours()).padStart(2, '0')}h`;
    if (periodo === '12m') return d.toLocaleDateString('pt-BR', { month: '2-digit', year: '2-digit' });
    return d.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' });
};

const AdminGraficoReceita = ({ serie, periodo }) => {
    if (!serie || serie.length === 0) return <div className="adm-vazio">Sem dados.</div>;

    const maximo = Math.max.apply(null, serie.map(f => f.total).concat([1]));
    const ALTURA = 190;
    const LARGURA_UTIL = 480;
    const espaco = LARGURA_UTIL / serie.length;
    const largura = Math.min(70, espaco * 0.62);

    return (
        <svg viewBox="0 -8 520 250" width="100%" role="img"
            aria-label={`Receita da plataforma por faixa do período, empilhada por origem da comissão. Total: ${admReais(serie.reduce((s, f) => s + f.total, 0))}`}>
            <line x1="20" y1="210" x2="500" y2="210" style={{ stroke: 'var(--j-sep)' }} />
            {serie.map((f, i) => {
                const x = 20 + i * espaco + (espaco - largura) / 2;
                const hC = (f.comprador / maximo) * ALTURA;
                const hV = (f.vendedor / maximo) * ALTURA;
                const hT = (f.transporte / maximo) * ALTURA;
                const topo = 210 - hC - hV - hT;
                return (
                    <g key={f.inicio}>
                        <rect x={x} y={210 - hC} width={largura} height={hC} style={{ fill: 'var(--j-tint)' }} />
                        <rect x={x} y={210 - hC - hV} width={largura} height={hV} style={{ fill: 'var(--adm-verde-2)' }} />
                        <rect x={x} y={topo} width={largura} height={hT} style={{ fill: 'var(--j-warn)' }} />
                        {f.total > 0 ? (
                            <text x={x + largura / 2} y={Math.max(topo - 5, 6)} textAnchor="middle" fontSize="11"
                                fontWeight="600" style={{ fill: 'var(--j-fg)' }} fontFamily="ui-monospace, monospace">
                                {admNumero(Math.round(f.total))}
                            </text>
                        ) : null}
                        <text x={x + largura / 2} y="228" textAnchor="middle" fontSize="10.5" style={{ fill: 'var(--j-fg-2)' }} fontFamily="ui-monospace, monospace">
                            {admRotuloFaixa(periodo, f.inicio)}
                        </text>
                    </g>
                );
            })}
        </svg>
    );
};

const AdminFinanceiro = ({ user }) => {
    const [periodo, setPeriodo] = useState('30d');
    const [soExcecoes, setSoExcecoes] = useState(false);
    const estado = useAdminDados(() => fakeApi.getAdminFinanceiro(periodo), 30000, [periodo]);
    const d = estado.dados;
    const ind = d ? d.indicadores : null;

    const variacao = (v) => (v === null || v === undefined ? 'sem período anterior para comparar' : `${v >= 0 ? '▲' : '▼'} ${Math.abs(v).toFixed(1).replace('.', ',')}% sobre o período anterior`);

    const funil = d ? d.funil : {};
    const maiorFunil = Math.max.apply(null, Object.keys(funil).map(k => funil[k]).concat([1]));
    const meios = d ? d.meios : {};
    const totalMeios = Object.keys(meios).reduce((s, k) => s + meios[k], 0) || 1;

    const eventos = d ? d.livroRazao.filter(e => !soExcecoes || ADM_SITUACOES_DE_EXCECAO.indexOf(e.para) !== -1) : [];
    // Sem evento algum, a hipótese segura é "simulado": é o único provedor que
    // existe. Só some o aviso se TODOS os eventos disserem o contrário.
    const simulado = !d || d.livroRazao.length === 0 || d.livroRazao.some(e => e.simulado);

    return (
        <main className="adm-main">
            <AdminTopo titulo="Financeiro" user={user} estado={estado} intervaloSegundos={30}>
                <div className="adm-seg" role="group" aria-label="Período">
                    {ADM_PERIODOS_FINANCEIRO.map(p => (
                        <button key={p.id} className={periodo === p.id ? 'on' : ''} onClick={() => setPeriodo(p.id)}>{p.rotulo}</button>
                    ))}
                </div>
            </AdminTopo>
            <AdminErro erro={estado.erro} />

            {simulado ? (
                <div className="adm-banner" role="note">
                    <div><b>PAGAMENTOS SIMULADOS.</b> O provedor é um adaptador interno: nenhum valor abaixo move dinheiro real.
                        Com um provedor real, o livro-razão passa a conciliar com o extrato dele.</div>
                </div>
            ) : null}

            <section className="adm-cnt" aria-label="Indicadores financeiros">
                <AdminContador tom="hot" rotulo="Receita da plataforma" valor={ind ? admReaisInteiro(ind.receita.valor) : '—'}
                    detalhe={ind ? `${variacao(ind.receita.variacao)}${ind.taxa !== null ? ' · ' + String(ind.taxa).replace('.', ',') + '% do volume' : ''}` : ''} />
                <AdminContador rotulo="Volume negociado" valor={ind ? admReaisInteiro(ind.volume.valor) : '—'} detalhe={ind ? variacao(ind.volume.variacao) : ''} />
                <AdminContador rotulo="Em custódia agora" valor={ind ? admReaisInteiro(ind.emCustodia.valor) : '—'} detalhe={ind ? `${admNumero(ind.emCustodia.quantidade)} pagamentos` : ''} />
                <AdminContador rotulo="Liberado a vendedores" valor={ind ? admReaisInteiro(ind.liberado.valor) : '—'} detalhe={ind ? `${admNumero(ind.liberado.quantidade)} pagamentos` : ''} />
                <AdminContador tom={ind && ind.estornado.quantidade > 0 ? 'bad' : ''} rotulo="Estornado" valor={ind ? admReaisInteiro(ind.estornado.valor) : '—'} detalhe={ind ? `${admNumero(ind.estornado.quantidade)} estornos` : ''} />
                <AdminContador tom={ind && ind.pixAExpirar.quantidade > 0 ? 'warn' : ''} rotulo="Pix a expirar (1 h)" valor={ind ? admNumero(ind.pixAExpirar.quantidade) : '—'} detalhe={ind ? `${admReaisInteiro(ind.pixAExpirar.valor)} aguardando` : ''} />
            </section>

            <section className="adm-row3">
                <div className="adm-p">
                    <div className="adm-ph">Receita por faixa <small>origem da comissão</small></div>
                    <div className="adm-pad">
                        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 14, fontSize: 12, color: 'var(--j-fg)', marginBottom: 4 }}>
                            <span><i style={{ display: 'inline-block', width: 10, height: 10, borderRadius: 2, background: 'var(--j-tint)', marginRight: 6 }}></i>Comprador 1%</span>
                            <span><i style={{ display: 'inline-block', width: 10, height: 10, borderRadius: 2, background: 'var(--adm-verde-2)', marginRight: 6 }}></i>Vendedor 1%</span>
                            <span><i style={{ display: 'inline-block', width: 10, height: 10, borderRadius: 2, background: 'var(--j-warn)', marginRight: 6 }}></i>Transporte 1% do frete</span>
                        </div>
                        <AdminGraficoReceita serie={d && d.serie} periodo={periodo} />
                    </div>
                </div>

                <div className="adm-p">
                    <div className="adm-ph">Funil do pagamento <small>criados no período</small></div>
                    <div className="adm-pad">
                        <AdminBarra rotulo="Aguardando" valor={admNumero(funil.aguardando)} largura={((funil.aguardando || 0) / maiorFunil) * 100} cor="var(--j-warn)" />
                        <AdminBarra rotulo="Em custódia" valor={admNumero(funil.em_custodia)} largura={((funil.em_custodia || 0) / maiorFunil) * 100} cor="var(--j-blue)" />
                        <AdminBarra rotulo="Liberado" valor={admNumero(funil.liberado)} largura={((funil.liberado || 0) / maiorFunil) * 100} cor="var(--j-tint)" />
                        <AdminBarra sub rotulo="Expirado" valor={admNumero(funil.expirado)} largura={((funil.expirado || 0) / maiorFunil) * 100} cor="var(--j-warn)" />
                        <AdminBarra sub rotulo="Recusado" valor={admNumero(funil.recusado)} largura={((funil.recusado || 0) / maiorFunil) * 100} cor="var(--j-bad)" />
                        <AdminBarra sub rotulo="Estornado" valor={admNumero(funil.estornado)} largura={((funil.estornado || 0) / maiorFunil) * 100} cor="var(--adm-violeta)" />
                        <AdminBarra sub rotulo="Cancelado" valor={admNumero(funil.cancelado)} largura={((funil.cancelado || 0) / maiorFunil) * 100} cor="var(--j-fg-2)" />
                    </div>
                </div>

                <div className="adm-stack">
                    <div className="adm-p">
                        <div className="adm-ph">Meio de pagamento</div>
                        <div className="adm-pad">
                            <AdminBarra rotulo="Pix" valor={`${Math.round(((meios.pix || 0) / totalMeios) * 100)}%`} largura={((meios.pix || 0) / totalMeios) * 100} cor="var(--j-tint)" />
                            <AdminBarra rotulo="Crédito" valor={`${Math.round(((meios.credito || 0) / totalMeios) * 100)}%`} largura={((meios.credito || 0) / totalMeios) * 100} cor="var(--j-blue)" />
                            <AdminBarra rotulo="Débito" valor={`${Math.round(((meios.debito || 0) / totalMeios) * 100)}%`} largura={((meios.debito || 0) / totalMeios) * 100} cor="var(--adm-violeta)" />
                        </div>
                    </div>
                    <div className="adm-p">
                        <div className="adm-ph">Quem paga a receita <small>{ind ? admReais(ind.receita.valor) : ''}</small></div>
                        <div className="adm-pad">
                            <div className="adm-ln"><span>Comissão do comprador</span><b>{d ? admReais(d.origemReceita.comprador) : '—'}</b></div>
                            <div className="adm-ln"><span>Comissão do vendedor</span><b>{d ? admReais(d.origemReceita.vendedor) : '—'}</b></div>
                            <div className="adm-ln"><span>Comissão do transporte</span><b>{d ? admReais(d.origemReceita.transporte) : '—'}</b></div>
                        </div>
                    </div>
                </div>
            </section>

            <section className="adm-p" aria-label="Livro-razão">
                <div className="adm-ph">
                    Livro-razão <small>movimentações de pagamento, mais recentes primeiro</small>
                    <span className="adm-spacer"></span>
                    <button className={`adm-chip ${soExcecoes ? 'on' : ''}`} onClick={() => setSoExcecoes(!soExcecoes)}>Só exceções</button>
                </div>
                <div className="adm-scroll">
                    <table className="adm-t" style={{ minWidth: 760 }}>
                        <thead>
                            <tr><th>Quando</th><th>Pedido</th><th>Transição</th><th>Ator</th><th className="n">Valor do pagamento (R$)</th><th>Detalhe</th></tr>
                        </thead>
                        <tbody>
                            {!d ? <tr><td colSpan="6" className="adm-vazio">{estado.erro ? 'Sem dados.' : 'Carregando…'}</td></tr> : null}
                            {d && eventos.length === 0 ? <tr><td colSpan="6" className="adm-vazio">Nenhuma movimentação{soExcecoes ? ' de exceção' : ''} registrada.</td></tr> : null}
                            {eventos.map(e => (
                                <tr key={e.id} className={ADM_SITUACOES_DE_EXCECAO.indexOf(e.para) !== -1 ? 'r' : ''}>
                                    <td className="m">{admDataHora(e.em)}</td>
                                    <td className="m">{e.coletaId ? `#${e.coletaId}` : '—'}</td>
                                    <td>
                                        <span className={`adm-tag ${e.de ? (ADM_COR_SITUACAO[e.de] || 'x') : 'x'}`}>{e.de || '—'}</span>
                                        <span className="adm-seta">→</span>
                                        <span className={`adm-tag ${ADM_COR_SITUACAO[e.para] || 'x'}`}>{e.para}</span>
                                    </td>
                                    <td>{e.ator}</td>
                                    <td className="n">{e.valor ? admFormatoReais.format(e.valor).replace('R$', '').trim() : '—'}</td>
                                    <td>{e.detalhe || ''}</td>
                                </tr>
                            ))}
                        </tbody>
                    </table>
                </div>
            </section>

            <p className="adm-src">
                Fontes: transacao (comissões registradas no fechamento), pagamento e pagamento_evento. Custódia e Pix a expirar
                são o estoque de agora e não mudam com o período. Linhas em vermelho: recusa, expiração, estorno ou cancelamento.
            </p>
        </main>
    );
};
