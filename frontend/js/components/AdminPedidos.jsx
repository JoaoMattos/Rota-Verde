// ===================================================================
// ADMINISTRAÇÃO — Pedidos (cada compra, numerada e rastreável)
//
// O pedido nasce quando o preço fecha (preço fixo aceito ou proposta
// aceita) e anda pelo fluxo do processo de compra até "Concluído" ou
// "Cancelado". O número (PED-000001) é sequencial. Quem decide o status é
// a API, a partir do estado real da coleta, do pagamento e do frete; aqui
// só se mostra — inclusive em que etapa do fluxo o pedido está.
//
// A tela tem duas abas: Pedidos (as compras) e Anúncios (as coletas, com
// ou sem compra; ver AdminAnuncios.jsx).
// ===================================================================

const ADM_FILTRO_VENDAS_VAZIO = { busca: '', status: '', logistica: '', periodo: '90d' };

const ADM_ABAS_PEDIDO = [
    { id: 'geral', rotulo: 'Geral' },
    { id: 'vendedor', rotulo: 'Vendedor' },
    { id: 'comprador', rotulo: 'Comprador' },
    { id: 'transporte', rotulo: 'Transporte' },
    { id: 'entrega', rotulo: 'Entrega' },
    { id: 'pagamento', rotulo: 'Pagamento' },
    { id: 'comissao', rotulo: 'Comissão' },
    { id: 'documentos', rotulo: 'Documentos' },
    { id: 'historico', rotulo: 'Histórico' }
];

const ADM_ICONE_ETAPA = { feita: 'fa-check', atual: 'fa-circle-dot', pendente: 'fa-circle', nao_se_aplica: 'fa-minus', pulada: 'fa-forward' };

// O andamento do pedido, etapa por etapa. Cada etapa diz em palavras a sua
// situação (o ícone e a cor nunca são a única pista).
const AdminFluxoPedido = ({ fluxo }) => (
    <ol className="adm-fluxo" aria-label="Andamento do pedido">
        {fluxo.map(e => {
            const cancelada = e.status === 'cancelado';
            const situacaoTexto = {
                feita: e.em ? admDataHora(e.em) : 'feita',
                atual: cancelada ? (e.em ? admDataHora(e.em) : 'encerrado') : 'etapa atual',
                pendente: 'a fazer',
                nao_se_aplica: 'não se aplica',
                pulada: 'sem registro'
            }[e.situacao];
            return (
                <li key={e.status} className={`${e.situacao} ${cancelada ? 'cancelado' : ''}`} title={e.descricao}
                    aria-current={e.situacao === 'atual' ? 'step' : undefined}>
                    <span className="bola"><i className={`fas ${cancelada ? 'fa-xmark' : ADM_ICONE_ETAPA[e.situacao]}`} aria-hidden="true"></i></span>
                    <b>{e.rotulo}</b>
                    <small>{situacaoTexto}</small>
                </li>
            );
        })}
    </ol>
);

// Vendedor, comprador ou transportadora: pessoa física ou empresa.
const AdminParte = ({ parte, aoAbrirConta, vazio }) => {
    if (!parte) return <div className="adm-vazio">{vazio || 'Sem dados.'}</div>;
    return (
        <div className="adm-kv">
            <div><span>Nome</span><b><AdminPessoa pessoa={parte} aoAbrir={aoAbrirConta} /></b></div>
            <div><span>Tipo</span><b>{parte.tipoPessoa}</b></div>
            <div><span>{parte.documentoTipo}</span><b>{parte.documento || '—'}</b></div>
            {parte.empresa ? <div><span>Razão social</span><b>{parte.empresa.razaoSocial}</b></div> : null}
            {parte.empresa && parte.empresa.nomeFantasia ? <div><span>Nome fantasia</span><b>{parte.empresa.nomeFantasia}</b></div> : null}
            {parte.empresa ? <div><span>Inscrição estadual</span><b>{parte.empresa.inscricaoEstadual || 'não cadastrada'}</b></div> : null}
            {parte.empresa ? <div><span>Tipo de empresa</span><b>{parte.empresa.tipo}</b></div> : null}
            <div><span>E-mail</span><b>{parte.email}</b></div>
            <div><span>Telefone</span><b>{parte.telefone || '—'}</b></div>
            <div><span>Endereço</span><b>{parte.endereco || '—'}{parte.cep ? ` · CEP ${parte.cep}` : ''}</b></div>
            <div><span>Cidade</span><b>{parte.cidade || '—'}</b></div>
            <div><span>Situação da conta</span><b>{parte.ativo ? 'ativa' : <span className="t-r">suspensa</span>}</b></div>
        </div>
    );
};

const AdminEventosDinheiro = ({ eventos, excecao }) => (
    <ul className="adm-tl">
        {eventos.map(e => (
            <li key={e.id} className={excecao(e.para) ? 'r' : ''}>
                <time>{admDataHora(e.criadoEm)}</time><b>{e.de || 'criado'} → {e.para}</b>
                <small>por {e.ator}{e.detalhe ? ' · ' + e.detalhe : ''}</small>
            </li>
        ))}
    </ul>
);

const AdminPedidoVendaDetalhe = ({ id, aoFechar, aoAbrirConta, aoAbrirAnuncio }) => {
    const estado = useAdminDados(() => fakeApi.getAdminPedido(id), 30000, [id]);
    const d = estado.dados;
    const [aba, setAba] = useState('geral');
    const [baixando, setBaixando] = useState(null);
    const [erroBaixar, setErroBaixar] = useState(null);
    const p = d ? d.pedido : null;

    const baixar = async (doc, formato) => {
        setBaixando(`${doc.id}-${formato}`);
        setErroBaixar(null);
        try {
            const { blob, nomeArquivo } = formato === 'pdf'
                ? await fakeApi.baixarPdfDoPedido(id, doc.id)
                : await fakeApi.baixarDocumentoDoPedido(id, doc.id);
            admDescarregarArquivo(blob, nomeArquivo);
        } catch (e) {
            setErroBaixar(e.message || 'Não foi possível baixar o documento.');
        } finally {
            setBaixando(null);
        }
    };

    return (
        <AdminGaveta titulo={p ? `Pedido ${p.numero}` : `Pedido #${id}`}
            subtitulo={d ? `${d.comprador ? d.comprador.nome : '?'} compra de ${d.vendedor ? d.vendedor.nome : '?'} · ${d.geral.materiais.map(m => m.descricao).join(', ') || 'sem material'}` : 'Carregando…'}
            aoFechar={aoFechar}>
            <AdminErro erro={estado.erro} />
            {!d && !estado.erro ? <div className="adm-skel">Carregando o pedido…</div> : null}
            {d ? (
                <React.Fragment>
                    <section className="adm-p">
                        <div className="adm-ph">
                            Situação <span className="adm-spacer"></span><AdminStatusVenda status={p.status} />
                        </div>
                        <p className="adm-pad" style={{ margin: 0 }}>{p.statusDescricao}</p>
                        <AdminFluxoPedido fluxo={d.fluxo} />
                        <div className="adm-kv">
                            <div><span>Número</span><b>{p.numero}</b></div>
                            <div><span>Iniciado</span><b>{admDataHora(p.iniciadoEm)}</b></div>
                            <div><span>Encerrado</span><b>{p.encerradoEm ? admDataHora(p.encerradoEm) : 'em andamento'}</b></div>
                            <div><span>Origem do preço</span><b>{p.origemRotulo}</b></div>
                            <div><span>Anúncio</span><b><button className="adm-link" onClick={() => aoAbrirAnuncio(p.coletaId)}>#{p.coletaId}</button></b></div>
                            {p.motivoEncerramento ? <div><span>Motivo do encerramento</span><b>{p.motivoEncerramento}</b></div> : null}
                        </div>
                    </section>

                    <div className="adm-abas" role="tablist">
                        {ADM_ABAS_PEDIDO.map(a => (
                            <button key={a.id} role="tab" aria-selected={aba === a.id} className={aba === a.id ? 'on' : ''} onClick={() => setAba(a.id)}>{a.rotulo}</button>
                        ))}
                    </div>

                    {aba === 'geral' ? (
                        <React.Fragment>
                            <section className="adm-p">
                                <div className="adm-ph">Dados da compra</div>
                                <div className="adm-kv">
                                    <div><span>Valor do material</span><b>{admReais(d.geral.valorMaterial)}</b></div>
                                    <div><span>Preço anunciado</span><b>{d.geral.precoAnunciado === null ? '—' : admReais(d.geral.precoAnunciado)}</b></div>
                                    <div><span>Valor negociado</span><b>{d.geral.valorNegociado === null ? 'sem negociação' : admReais(d.geral.valorNegociado)}</b></div>
                                    <div><span>Frete</span><b>{d.transporte.valorFrete === null ? '—' : admReais(d.transporte.valorFrete)}</b></div>
                                    <div><span>Total cobrado</span><b>{d.pagamento.cobrancas.length ? admReais(d.pagamento.cobrancas[d.pagamento.cobrancas.length - 1].valorTotal) : 'sem cobrança'}</b></div>
                                    <div><span>Modelo de preço</span><b>{d.geral.modeloPreco}</b></div>
                                    <div><span>Quantidade anunciada</span><b>{d.geral.quantidadeEstimada || '—'}</b></div>
                                    <div><span>Anunciado em</span><b>{admDataHora(d.geral.anunciadoEm)}</b></div>
                                    <div><span>Situação do anúncio</span><b>{(ADM_STATUS_PEDIDO[d.geral.coletaStatus] || {}).rotulo || d.geral.coletaStatus}</b></div>
                                    {d.geral.observacoes ? <div style={{ gridColumn: '1 / -1' }}><span>Observações</span><b>{d.geral.observacoes}</b></div> : null}
                                </div>
                            </section>
                            <section className="adm-p">
                                <div className="adm-ph">Materiais</div>
                                <div className="adm-scroll"><table className="adm-t" style={{ minWidth: 480 }}>
                                    <thead><tr><th>Material</th><th>Categoria</th><th className="n">Estimado</th><th className="n">Real (na entrega)</th></tr></thead>
                                    <tbody>{d.geral.materiais.map((m, i) => (
                                        <tr key={i}><td>{m.descricao}</td><td>{m.categoria}</td>
                                            <td className="n">{m.estimadoKg === null ? '—' : `${admNumero(m.estimadoKg)} kg`}</td>
                                            <td className="n">{m.realKg === null ? '—' : `${admNumero(m.realKg)} kg`}</td></tr>
                                    ))}</tbody>
                                </table></div>
                            </section>
                            {d.geral.negociacoes.length > 0 ? (
                                <section className="adm-p">
                                    <div className="adm-ph">Negociação de preço <small>{d.geral.negociacoes.length}</small></div>
                                    <div className="adm-scroll"><table className="adm-t" style={{ minWidth: 480 }}>
                                        <thead><tr><th>Quando</th><th>Quem propôs</th><th className="n">Valor</th><th>Rodada</th><th>Situação</th></tr></thead>
                                        <tbody>{d.geral.negociacoes.map(n => (
                                            <tr key={n.id}><td className="m">{admDataHora(n.criadoEm)}</td><td>{n.proponente}</td>
                                                <td className="n">{admReais(n.valor)}</td><td>{n.rodada}</td><td><span className="adm-tag x">{n.status}</span></td></tr>
                                        ))}</tbody>
                                    </table></div>
                                </section>
                            ) : null}
                        </React.Fragment>
                    ) : null}

                    {aba === 'vendedor' ? (
                        <section className="adm-p"><div className="adm-ph">Vendedor</div><AdminParte parte={d.vendedor} aoAbrirConta={aoAbrirConta} /></section>
                    ) : null}

                    {aba === 'comprador' ? (
                        <section className="adm-p"><div className="adm-ph">Comprador</div><AdminParte parte={d.comprador} aoAbrirConta={aoAbrirConta} /></section>
                    ) : null}

                    {aba === 'transporte' ? (
                        <React.Fragment>
                            <section className="adm-p">
                                <div className="adm-ph">Transporte</div>
                                <div className="adm-kv">
                                    <div><span>Modalidade</span><b>{d.transporte.modalidadeRotulo}</b></div>
                                    <div><span>Quem transporta</span><b>{d.transporte.responsavel || 'ainda não definido'}</b></div>
                                    <div><span>Valor do frete</span><b>{d.transporte.valorFrete === null ? '—' : admReais(d.transporte.valorFrete)}</b></div>
                                </div>
                            </section>
                            {d.transporte.modalidade === 'terceirizada' ? (
                                <section className="adm-p">
                                    <div className="adm-ph">Transportadora</div>
                                    <AdminParte parte={d.transporte.transportadora} aoAbrirConta={aoAbrirConta} vazio="Nenhuma transportadora aceitou o frete ainda." />
                                </section>
                            ) : null}
                            <section className="adm-p">
                                <div className="adm-ph">Propostas de frete <small>{d.transporte.propostas.length}</small></div>
                                {d.transporte.propostas.length === 0 ? <div className="adm-vazio">Nenhum card de frete: só existe na modalidade Transportadora, depois do pagamento.</div> : (
                                    <div className="adm-scroll"><table className="adm-t" style={{ minWidth: 560 }}>
                                        <thead><tr><th>Aberto</th><th>Modelo</th><th className="n">Valor</th><th>Transportadora</th><th>Prazo</th><th>Situação</th></tr></thead>
                                        <tbody>{d.transporte.propostas.map(f => (
                                            <tr key={f.id}><td className="m">{admDataHora(f.criadoEm)}</td><td>{f.modelo}</td>
                                                <td className="n">{f.valorProposto !== null ? `${admReais(f.valorProposto)} (proposto)` : f.valor !== null ? admReais(f.valor) : '—'}</td>
                                                <td><AdminPessoa pessoa={f.transportadora} aoAbrir={aoAbrirConta} vazio="ninguém ainda" /></td>
                                                <td>{f.prazo || '—'}</td><td><span className="adm-tag x">{f.status}</span></td></tr>
                                        ))}</tbody>
                                    </table></div>
                                )}
                            </section>
                        </React.Fragment>
                    ) : null}

                    {aba === 'entrega' ? (
                        <section className="adm-p">
                            <div className="adm-ph">Entrega</div>
                            <div className="adm-kv">
                                <div><span>Janela reservada</span><b>{d.entrega.janela ? `${d.entrega.janela.dia.split('-').reverse().join('/')} · ${d.entrega.janela.inicio}–${d.entrega.janela.fim}` : 'ainda não reservada'}</b></div>
                                <div><span>Vendedor confirmou o horário</span><b>{d.entrega.janela ? (d.entrega.janela.confirmada ? 'sim' : 'não') : '—'}</b></div>
                                <div><span>Agendada para</span><b>{admDataHora(d.entrega.agendadaPara)}</b></div>
                                <div><span>Origem (retirada)</span><b>{d.entrega.origem || '—'}</b></div>
                                <div><span>Destino</span><b>{d.entrega.destino || '—'}</b></div>
                                <div><span>Em transporte desde</span><b>{d.entrega.emTransporteDesde ? admDataHora(d.entrega.emTransporteDesde) : '—'}</b></div>
                                <div><span>Recebimento confirmado</span><b>{d.entrega.finalizadaEm ? `${admDataHora(d.entrega.finalizadaEm)} por ${d.entrega.confirmadaPor}` : 'ainda não'}</b></div>
                                <div><span>Fotos do recebimento</span><b>{admNumero(d.entrega.fotosDeEntrega)}</b></div>
                                <div><span>Peso real</span><b>{d.entrega.pesoRealKg === null ? '—' : `${admNumero(d.entrega.pesoRealKg)} kg`}</b></div>
                                {d.entrega.avaliacoes.length > 0 ? (
                                    <div style={{ gridColumn: '1 / -1' }}><span>Avaliações</span><b>{d.entrega.avaliacoes.map(a => `${a.nota}/5 de ${a.avaliador ? a.avaliador.nome : '?'}${a.comentario ? ` ("${a.comentario}")` : ''}`).join(' · ')}</b></div>
                                ) : null}
                            </div>
                        </section>
                    ) : null}

                    {aba === 'pagamento' ? (
                        <React.Fragment>
                            {d.pagamento.cobrancas.length === 0 ? <section className="adm-p"><div className="adm-vazio">Nenhuma cobrança aberta: o comprador paga depois que o vendedor aceita a compra.</div></section> : null}
                            {d.pagamento.cobrancas.map(c => (
                                <section key={c.id} className="adm-p">
                                    <div className="adm-ph">
                                        Cobrança #{c.id} <small>{c.meio} · tentativa {c.tentativa}{c.simulado ? ' · simulada' : ''}</small>
                                        <span className="adm-spacer"></span>
                                        <span className={`adm-tag ${ADM_COR_SITUACAO[c.situacao] || 'x'}`}>{c.situacao}</span>
                                    </div>
                                    <div className="adm-kv">
                                        <div><span>Material</span><b>{admReais(c.valorMaterial)}</b></div>
                                        <div><span>Frete</span><b>{c.valorFrete === null ? '—' : admReais(c.valorFrete)}</b></div>
                                        <div><span>Comissão do comprador</span><b>{admReais(c.comissaoComprador)}</b></div>
                                        <div><span>Total cobrado</span><b>{admReais(c.valorTotal)}</b></div>
                                        {c.cartao ? <div><span>Cartão</span><b>{c.cartao}{c.parcelas ? ` · ${c.parcelas}x` : ''}</b></div> : null}
                                        <div><span>Pago em</span><b>{admDataHora(c.pagoEm)}</b></div>
                                        <div><span>Liberado ao vendedor</span><b>{admDataHora(c.liberadoEm)}</b></div>
                                        {c.motivoRecusa ? <div><span>Motivo da recusa</span><b>{c.motivoRecusa}</b></div> : null}
                                    </div>
                                    <AdminEventosDinheiro eventos={c.eventos} excecao={s => ADM_SITUACOES_DE_EXCECAO.indexOf(s) !== -1} />
                                </section>
                            ))}
                        </React.Fragment>
                    ) : null}

                    {aba === 'comissao' ? (
                        <section className="adm-p">
                            <div className="adm-ph">Comissão da plataforma
                                <small>regra: {admPercentual(d.comissao.regra.compra)} da compra + {admPercentual(d.comissao.regra.venda)} da venda + {admPercentual(d.comissao.regra.transporte)} do frete terceirizado</small>
                            </div>
                            {d.comissao.transacao ? (
                                <div className="adm-kv">
                                    <div><span>Valor da compra</span><b>{admReais(d.comissao.transacao.valorCompra)}</b></div>
                                    <div><span>Comissão do comprador</span><b>{admReais(d.comissao.transacao.comissaoComprador)}</b></div>
                                    <div><span>Comissão do vendedor</span><b>{admReais(d.comissao.transacao.comissaoVendedor)}</b></div>
                                    <div><span>Frete terceirizado</span><b>{d.comissao.transacao.valorFrete === null ? '—' : admReais(d.comissao.transacao.valorFrete)}</b></div>
                                    <div><span>Comissão do transporte</span><b>{d.comissao.transacao.comissaoTransporte === null ? '—' : admReais(d.comissao.transacao.comissaoTransporte)}</b></div>
                                    <div><span>Frete bancado pelo vendedor</span><b>{d.comissao.transacao.freteAbsorvidoVendedor === null ? '—' : admReais(d.comissao.transacao.freteAbsorvidoVendedor)}</b></div>
                                    <div><span>Total da plataforma</span><b className="t-g">{admReais(d.comissao.transacao.totalPlataforma)}</b></div>
                                    <div><span>Líquido do vendedor</span><b>{admReais(d.comissao.transacao.liquidoVendedor)}</b></div>
                                    <div><span>Repasse à transportadora</span><b>{d.comissao.transacao.repasseTransportadora === null ? '—' : admReais(d.comissao.transacao.repasseTransportadora)}</b></div>
                                    <div><span>Registrada em</span><b>{admDataHora(d.comissao.transacao.registradaEm)}</b></div>
                                </div>
                            ) : <div className="adm-vazio">A comissão é registrada quando o pagamento entra em custódia.</div>}
                        </section>
                    ) : null}

                    {aba === 'documentos' ? (
                        <React.Fragment>
                            {erroBaixar ? <div className="adm-banner erro" role="alert"><div><b>DOWNLOAD FALHOU</b> {erroBaixar}</div></div> : null}
                            {d.documentos.length === 0 ? <section className="adm-p"><div className="adm-vazio">Nenhum documento: NF-e e MTR são emitidos quando o pagamento entra em custódia.</div></section> : null}
                            {d.documentos.map(doc => (
                                <section key={doc.id} className="adm-p">
                                    <div className="adm-ph">
                                        {doc.tipo === 'nfe' ? 'Nota fiscal (NF-e)' : 'Manifesto de resíduos (MTR)'} <small>#{doc.id} · ambiente {doc.ambiente} · tentativa {doc.tentativa}</small>
                                        <span className="adm-spacer"></span>
                                        <span className={`adm-tag ${doc.situacao === 'emitido' ? 'g' : doc.situacao === 'pendente' ? 'a' : 'r'}`}>{doc.situacao}</span>
                                    </div>
                                    {doc.simulado ? <p className="adm-pad t-a" style={{ margin: 0, fontSize: 12 }}>{doc.aviso}</p> : null}
                                    <div className="adm-kv">
                                        <div><span>Número / série</span><b>{doc.numero ? `${doc.numero} / ${doc.serie || '—'}` : '—'}</b></div>
                                        <div style={{ gridColumn: 'span 2' }}><span>Chave de acesso</span><b className="m">{doc.chaveAcesso || '—'}</b></div>
                                        <div><span>Emitido em</span><b>{admDataHora(doc.emitidoEm)}</b></div>
                                        <div><span>Pendências de cadastro</span><b>{doc.pendencias}</b></div>
                                        {doc.motivoRecusa ? <div><span>Motivo</span><b>{doc.motivoRecusa}</b></div> : null}
                                    </div>
                                    {doc.temConteudo ? (
                                        <div className="adm-acoes-doc">
                                            <button className="adm-btn sm" disabled={baixando !== null} onClick={() => baixar(doc, 'pdf')}>
                                                <i className="fas fa-file-pdf" aria-hidden="true"></i> {baixando === `${doc.id}-pdf` ? 'Gerando…' : (doc.tipo === 'nfe' ? 'Baixar DANFE (PDF)' : 'Baixar MTR (PDF)')}
                                            </button>
                                            <button className="adm-btn sm" disabled={baixando !== null} onClick={() => baixar(doc, 'arquivo')}>
                                                <i className="fas fa-file-code" aria-hidden="true"></i> {baixando === `${doc.id}-arquivo` ? 'Baixando…' : (doc.tipo === 'nfe' ? 'Baixar XML' : 'Baixar JSON')}
                                            </button>
                                        </div>
                                    ) : <p className="adm-pad t-m" style={{ margin: 0 }}>A emissão não produziu arquivo.</p>}
                                    <AdminEventosDinheiro eventos={doc.eventos} excecao={s => s === 'falhou' || s === 'rejeitado'} />
                                </section>
                            ))}
                        </React.Fragment>
                    ) : null}

                    {aba === 'historico' ? (
                        <React.Fragment>
                            <section className="adm-p">
                                <div className="adm-ph">Mudanças de status do pedido</div>
                                <ul className="adm-tl">
                                    {d.historico.map(h => (
                                        <li key={h.id} className={h.para === 'cancelado' ? 'r' : ''}>
                                            <time>{admDataHora(h.em)}</time>
                                            <b>{h.deRotulo ? `${h.deRotulo} → ${h.paraRotulo}` : `Pedido aberto: ${h.paraRotulo}`}</b>
                                            {h.detalhe ? <small>{h.detalhe}</small> : null}
                                        </li>
                                    ))}
                                </ul>
                            </section>
                            <section className="adm-p">
                                <div className="adm-ph">Tudo o que aconteceu na compra <small>negociação, horário, pagamento, frete, documentos, avaliações</small></div>
                                {d.linhaDoTempo.length === 0 ? <div className="adm-vazio">Nenhum evento no período do pedido.</div> : (
                                    <ul className="adm-tl">
                                        {d.linhaDoTempo.slice().reverse().map(e => (
                                            <li key={e.chave} className={e.severidade === 'alerta' ? 'r' : ''}>
                                                <time>{admDataHora(e.em)}</time><b>{e.titulo}</b>
                                                <small>{e.ator ? `por ${e.ator.nome}` : 'pelo sistema'}{e.detalhe ? ` · ${e.detalhe}` : ''}</small>
                                            </li>
                                        ))}
                                    </ul>
                                )}
                            </section>
                            <section className="adm-p">
                                <div className="adm-ph">Chamadas à API deste pedido</div>
                                {!d.requisicoes.disponivel ? (
                                    <div className="adm-banner" style={{ margin: 12 }}><div><b>REGISTRO INDISPONÍVEL.</b> {d.requisicoes.motivo}</div></div>
                                ) : d.requisicoes.itens.length === 0 ? <div className="adm-vazio">Nenhuma chamada registrada no período do pedido.</div> : (
                                    <div className="adm-scroll"><table className="adm-t">
                                        <thead><tr><th>Quando</th><th>Quem</th><th>Chamada</th><th>Situação</th><th className="n">Duração</th><th>Erro</th></tr></thead>
                                        <tbody>{d.requisicoes.itens.map(q => (
                                            <tr key={q.id} className={q.status >= 400 ? 'r' : ''}>
                                                <td className="m">{admDataHora(q.em)}</td>
                                                <td><AdminPessoa pessoa={q.usuario} aoAbrir={aoAbrirConta} vazio="sem login" /></td>
                                                <td className="m">{q.metodo} {q.caminho}</td>
                                                <td><span className={`adm-tag ${admTomDoStatus(q.status)}`}>{q.status}</span></td>
                                                <td className="n">{q.duracaoMs} ms</td>
                                                <td>{q.erro || ''}</td>
                                            </tr>
                                        ))}</tbody>
                                    </table></div>
                                )}
                            </section>
                        </React.Fragment>
                    ) : null}
                </React.Fragment>
            ) : null}
        </AdminGaveta>
    );
};

const AdminListaPedidos = ({ alvo, aoAbrirConta, aoAbrirAnuncio }) => {
    const [rascunho, setRascunho] = useState(ADM_FILTRO_VENDAS_VAZIO);
    const [aplicados, setAplicados] = useState(ADM_FILTRO_VENDAS_VAZIO);
    const [pagina, setPagina] = useState(1);
    const [recarga, setRecarga] = useState(0);
    const [aberto, setAberto] = useState(alvo || null);
    const [exportando, setExportando] = useState(false);
    const [sincronizando, setSincronizando] = useState(false);
    const [aviso, setAviso] = useState(null);
    const TAMANHO = 25;

    useEffect(() => { if (alvo) setAberto(alvo); }, [alvo]);

    const parametros = () => ({
        busca: aplicados.busca.trim(),
        status: aplicados.status,
        logistica: aplicados.logistica,
        desde: admDesdeDoPeriodo(aplicados.periodo)
    });

    const lista = useAdminDados(
        () => fakeApi.getAdminPedidos({ ...parametros(), pagina: pagina, tamanho: TAMANHO }),
        30000,
        [JSON.stringify(aplicados), pagina, recarga]
    );
    const d = lista.dados;

    const mudar = (novo) => { setRascunho(novo); setAplicados(novo); setPagina(1); };
    const aplicar = (e) => { e.preventDefault(); setAplicados(rascunho); setPagina(1); };

    const exportar = async () => {
        setExportando(true);
        setAviso(null);
        try {
            const { blob, nomeArquivo } = await fakeApi.baixarAdminPedidosCsv(parametros());
            admDescarregarArquivo(blob, nomeArquivo);
        } catch (e) {
            setAviso({ erro: true, texto: e.message || 'Não foi possível exportar.' });
        } finally {
            setExportando(false);
        }
    };

    const sincronizar = async () => {
        setSincronizando(true);
        setAviso(null);
        try {
            const r = await fakeApi.sincronizarAdminPedidos();
            setAviso(r.ativo === false
                ? { erro: true, texto: r.ultimoErro || 'O rastreio de pedidos está desligado.' }
                : { erro: false, texto: `Sincronizado: ${r.verificadas} compras verificadas, ${r.criados} pedidos novos, ${r.atualizados} atualizados, ${r.encerrados} encerrados.` });
            setRecarga(n => n + 1);
        } catch (e) {
            setAviso({ erro: true, texto: e.message || 'Não foi possível sincronizar.' });
        } finally {
            setSincronizando(false);
        }
    };

    return (
        <React.Fragment>
            <div className="adm-barra">
                <AdminIndicadorAoVivo estado={lista} intervaloSegundos={30} />
                <span className="adm-spacer"></span>
                <button className="adm-btn" onClick={sincronizar} disabled={sincronizando}
                    title="Confere todas as compras e acerta os pedidos agora. O painel já faz isso sozinho, no máximo uma vez por minuto.">
                    {sincronizando ? 'Sincronizando…' : 'Sincronizar'}
                </button>
                <button className="adm-btn" onClick={() => setRecarga(n => n + 1)}>Atualizar</button>
                <button className="adm-btn pri" onClick={exportar} disabled={exportando}>{exportando ? 'Exportando…' : 'Exportar CSV'}</button>
            </div>
            <AdminErro erro={lista.erro} />
            {aviso ? (
                <div className={`adm-banner ${aviso.erro ? 'erro' : ''}`} role={aviso.erro ? 'alert' : 'status'}>
                    <div>{aviso.erro ? <b>NÃO DEU CERTO.</b> : <b>OK.</b>} {aviso.texto}</div>
                </div>
            ) : null}
            {d && !d.disponivel ? (
                <div className="adm-banner" role="status"><div>
                    <b>RASTREIO DE PEDIDOS AINDA NÃO ATIVO.</b> {d.motivo} Assim que a tabela existir, a API cria os pedidos das compras que já
                    existem (em ordem cronológica) e passa a acompanhar as novas.
                </div></div>
            ) : null}

            <div className="adm-fichas" role="group" aria-label="Filtrar por status do pedido">
                {Object.keys(ADM_STATUS_VENDA).map(s => (
                    <button key={s} className={`adm-ficha ${aplicados.status === s ? 'on' : ''}`} aria-pressed={aplicados.status === s}
                        onClick={() => mudar({ ...rascunho, status: aplicados.status === s ? '' : s })}>
                        <b className={`t-${ADM_STATUS_VENDA[s].cor}`}>{d ? admNumero(d.porStatus[s] || 0) : '—'}</b>{ADM_STATUS_VENDA[s].rotulo}
                    </button>
                ))}
            </div>

            <form className="adm-filtros" onSubmit={aplicar}>
                <input className="adm-in grow" aria-label="Buscar pedidos"
                    placeholder="Nº do pedido (PED-000012 ou 12), nome, e-mail ou CNPJ de quem compra ou vende, material, endereço"
                    value={rascunho.busca} onChange={e => setRascunho({ ...rascunho, busca: e.target.value })} />
                <select className="adm-in" aria-label="Status" value={rascunho.status} onChange={e => setRascunho({ ...rascunho, status: e.target.value })}>
                    <option value="">Todos os status</option>
                    {Object.keys(ADM_STATUS_VENDA).map(s => <option key={s} value={s}>{ADM_STATUS_VENDA[s].rotulo}</option>)}
                </select>
                <select className="adm-in" aria-label="Transporte" value={rascunho.logistica} onChange={e => setRascunho({ ...rascunho, logistica: e.target.value })}>
                    <option value="">Qualquer transporte</option>
                    {Object.keys(ADM_LOGISTICA).map(l => <option key={l} value={l}>{ADM_LOGISTICA[l]}</option>)}
                </select>
                <select className="adm-in" aria-label="Período de início" value={rascunho.periodo} onChange={e => setRascunho({ ...rascunho, periodo: e.target.value })}>
                    {ADM_PERIODOS_FILTRO.map(p => <option key={p.id} value={p.id}>{p.rotulo}</option>)}
                </select>
                <button type="submit" className="adm-btn pri">Filtrar</button>
                <button type="button" className="adm-btn" onClick={() => mudar(ADM_FILTRO_VENDAS_VAZIO)}>Limpar</button>
            </form>

            <section className="adm-p" aria-label="Lista de pedidos">
                <div className="adm-scroll">
                    <table className="adm-t" style={{ minWidth: 960 }}>
                        <thead>
                            <tr><th>Pedido</th><th>Comprador ← vendedor</th><th>Status</th><th>Transporte</th><th className="n">Valor</th><th>Pagamento</th><th>Docs</th><th>Iniciado</th><th>Atualizado</th></tr>
                        </thead>
                        <tbody>
                            {!d ? <tr><td colSpan="9" className="adm-vazio">{lista.erro ? 'Sem dados.' : 'Carregando…'}</td></tr> : null}
                            {d && d.itens.length === 0 ? <tr><td colSpan="9" className="adm-vazio">Nenhum pedido com esses filtros.</td></tr> : null}
                            {d && d.itens.map(p => (
                                <tr key={p.id} className="cl" onClick={() => setAberto(p.id)}>
                                    <td>
                                        <button type="button" className="adm-celbtn" onClick={(e) => { e.stopPropagation(); setAberto(p.id); }}>
                                            <b className="t-g m">{p.numero}</b>
                                        </button>
                                        <small>{p.materiais || 'sem material'}</small>
                                    </td>
                                    <td>{p.comprador ? p.comprador.nome : '—'}<small>← {p.vendedor ? p.vendedor.nome : '—'}</small></td>
                                    <td><AdminStatusVenda status={p.status} />{p.motivoEncerramento && p.status === 'cancelado' ? <small className="t-m">{p.motivoEncerramento}</small> : null}</td>
                                    <td>{p.logistica ? ADM_LOGISTICA[p.logistica] : <span className="t-m">a definir</span>}
                                        {p.transportadora ? <small>{p.transportadora.nome}</small> : null}</td>
                                    <td className="n">{admReais(p.valorMaterial)}{p.frete ? <small>+ frete {admReais(p.frete)}</small> : null}</td>
                                    <td>{p.pagamento ? <span className={`adm-tag ${ADM_COR_SITUACAO[p.pagamento.situacao] || 'x'}`}>{p.pagamento.situacao}</span> : <span className="t-m">—</span>}
                                        {p.pagamento ? <small>{p.pagamento.meio} · {admReais(p.pagamento.valor)}</small> : null}</td>
                                    <td>{p.documentos.length === 0 ? <span className="t-m">—</span> : p.documentos.map((doc, i) => (
                                        <span key={i} className={`adm-tag ${doc.situacao === 'emitido' ? 'g' : doc.situacao === 'pendente' ? 'a' : 'r'}`} style={{ marginRight: 4 }}>
                                            {doc.tipo === 'nfe' ? 'NF-e' : 'MTR'}
                                        </span>
                                    ))}</td>
                                    <td className="m">{admDataHora(p.iniciadoEm)}</td>
                                    <td className="m">{admDataHora(p.atualizadoEm)}</td>
                                </tr>
                            ))}
                        </tbody>
                    </table>
                </div>
                {d && d.disponivel ? <AdminPaginacao pagina={pagina} total={d.total} tamanho={TAMANHO} aoMudar={setPagina} /> : null}
            </section>

            <p className="adm-src">
                Um pedido por compra: nasce quando o preço fecha e termina concluído (recebimento confirmado e pagamento liberado) ou
                cancelado. O status é calculado pela API a partir da coleta, do pagamento e do frete, e cada mudança fica no histórico.
                Compras anteriores ao rastreio aparecem como "reconstituídas".
            </p>

            {aberto ? <AdminPedidoVendaDetalhe id={aberto} aoFechar={() => setAberto(null)} aoAbrirConta={aoAbrirConta} aoAbrirAnuncio={aoAbrirAnuncio} /> : null}
        </React.Fragment>
    );
};

// A tela: abas Pedidos e Anúncios. `alvo` vem de outra tela do painel:
// { tipo: 'pedido' | 'anuncio', id }.
const AdminPedidos = ({ user, alvo, aoAbrirConta }) => {
    const [aba, setAba] = useState(alvo && alvo.tipo === 'anuncio' ? 'anuncios' : 'pedidos');
    const [interno, setInterno] = useState(alvo || null);

    useEffect(() => {
        if (!alvo) return;
        setInterno(alvo);
        setAba(alvo.tipo === 'anuncio' ? 'anuncios' : 'pedidos');
    }, [alvo]);

    const abrirAnuncio = (id) => { setInterno({ tipo: 'anuncio', id: id, n: Date.now() }); setAba('anuncios'); };
    const abrirPedido = (id) => { setInterno({ tipo: 'pedido', id: id, n: Date.now() }); setAba('pedidos'); };
    const alvoDe = (tipo) => (interno && interno.tipo === tipo ? interno.id : null);

    return (
        <main className="adm-main">
            <AdminTopo titulo="Pedidos" user={user} />
            <div className="adm-abas" role="tablist">
                <button role="tab" aria-selected={aba === 'pedidos'} className={aba === 'pedidos' ? 'on' : ''} onClick={() => setAba('pedidos')}>Pedidos</button>
                <button role="tab" aria-selected={aba === 'anuncios'} className={aba === 'anuncios' ? 'on' : ''} onClick={() => setAba('anuncios')}>Anúncios</button>
            </div>
            {aba === 'pedidos'
                ? <AdminListaPedidos key={`p-${interno ? interno.n || interno.id : 0}`} alvo={alvoDe('pedido')} aoAbrirConta={aoAbrirConta} aoAbrirAnuncio={abrirAnuncio} />
                : <AdminAnuncios key={`a-${interno ? interno.n || interno.id : 0}`} alvo={alvoDe('anuncio')} aoAbrirConta={aoAbrirConta} aoAbrirPedidoVenda={abrirPedido} />}
        </main>
    );
};
