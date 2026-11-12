// ===================================================================
// ADMINISTRAÇÃO — Torre de controle
//
// Contadores, mapa e eventos em tempo (quase) real. "Quase" porque é polling
// de 10 s, o mesmo substituto de tempo real que o resto do app usa até a
// issue #13 existir.
// ===================================================================

const ADM_STATUS_MAPA = {
    disponivel:  { rotulo: 'Disponível',  cor: 'var(--j-tint)' },
    negociando:  { rotulo: 'Negociando',  cor: 'var(--j-warn)' },
    agendada:    { rotulo: 'Agendada',    cor: 'var(--j-blue)' },
    em_transito: { rotulo: 'Em trânsito', cor: 'var(--j-vidro)' }
};

const ADM_TIPO_EVENTO = {
    PAGAMENTO:   'g',
    DOCUMENTO:   'c',
    NOVA_COLETA: 'b',
    CANCELADA:   'v',
    CADASTRO:    'b',
    LOGIN_FALHO: 'r'
};

const AdminTorre = ({ user }) => {
    const estado = useAdminDados(() => fakeApi.getAdminTorre(), 10000, []);
    const dados = estado.dados;

    const [filtro, setFiltro] = useState('todos');
    const [soAlertas, setSoAlertas] = useState(false);

    const elementoRef = useRef(null);
    const mapaRef = useRef(null);
    const camadaRef = useRef(null);
    const ajustouRef = useRef(false);

    // O mapa nasce UMA vez. Recriá-lo a cada consulta (a cada 10 s) faria o
    // zoom e a posição que o administrador escolheu voltarem ao início.
    useEffect(() => {
        if (!elementoRef.current || mapaRef.current || typeof L === 'undefined') return;

        const mapa = L.map(elementoRef.current).setView([-19.9167, -43.9345], 10);
        L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
            attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>',
            maxZoom: 18
        }).addTo(mapa);

        camadaRef.current = L.layerGroup().addTo(mapa);
        mapaRef.current = mapa;

        // O Leaflet mede o contêiner UMA vez, ao criar o mapa. Se o layout
        // flex ainda não terminou de se assentar nesse instante, ele fica com
        // um tamanho menor que o painel (faixa de tiles faltando). Reavaliar
        // logo depois custa nada e elimina a janela.
        const reavaliar = setTimeout(() => { if (mapaRef.current) mapa.invalidateSize(); }, 250);

        return () => {
            clearTimeout(reavaliar);
            mapa.remove();
            mapaRef.current = null;
            camadaRef.current = null;
            ajustouRef.current = false;
        };
    }, []);

    // Redesenha só os pontos, na camada. Coordenada ausente ou inválida é
    // ignorada: uma coleta cadastrada sem geocodificação não pode derrubar o
    // painel inteiro (o backfill de coordenadas ainda está pendente).
    useEffect(() => {
        const camada = camadaRef.current;
        const mapa = mapaRef.current;
        if (!camada || !mapa || !dados) return;

        camada.clearLayers();
        const pontos = (dados.mapa || []).filter(p =>
            (filtro === 'todos' || p.status === filtro) &&
            typeof p.lat === 'number' && typeof p.lng === 'number' &&
            isFinite(p.lat) && isFinite(p.lng)
        );

        // O Leaflet escreve a cor como atributo do SVG, que não entende
        // var(): lê o valor do token no tema de agora. Trocar o tema muda as
        // cores na próxima atualização do mapa (a cada 10 s).
        const estilo = getComputedStyle(document.querySelector('.adm-app') || document.documentElement);
        const resolver = (cor) => {
            const m = /^var\((--[\w-]+)\)$/.exec(cor || '');
            return m ? (estilo.getPropertyValue(m[1]).trim() || cor) : cor;
        };
        pontos.forEach(p => {
            const info = ADM_STATUS_MAPA[p.status] || { rotulo: p.status, cor: 'var(--j-fg-2)' };
            L.circleMarker([p.lat, p.lng], {
                radius: p.status === 'em_transito' ? 7 : 5,
                color: resolver('var(--j-card)'),
                weight: 1,
                fillColor: resolver(info.cor),
                fillOpacity: 0.9
            }).bindTooltip(`Coleta #${p.id} · ${info.rotulo}`).addTo(camada);
        });

        // Enquadra os pontos só na PRIMEIRA vez que existem.
        if (!ajustouRef.current && pontos.length > 0) {
            mapa.fitBounds(L.latLngBounds(pontos.map(p => [p.lat, p.lng])), { padding: [30, 30], maxZoom: 13 });
            ajustouRef.current = true;
        }
    }, [dados, filtro]);

    const c = dados ? dados.contadores : null;
    const eventos = dados ? dados.eventos.filter(e => !soAlertas || e.severidade === 'alerta') : [];
    const totalAlertas = dados ? dados.eventos.filter(e => e.severidade === 'alerta').length : 0;
    const soma = (lista) => (lista || []).reduce((s, n) => s + n, 0);

    return (
        <main className="adm-main">
            <AdminTopo titulo="Torre de controle" user={user} estado={estado} intervaloSegundos={10} />
            <AdminErro erro={estado.erro} />

            <section className="adm-cnt" aria-label="Contadores ao vivo">
                <AdminContador tom="hot" rotulo="Pedidos ativos" valor={c ? admNumero(c.pedidosAtivos) : '—'} detalhe="disponível + negociando + agendada" />
                <AdminContador rotulo="Em trânsito agora" valor={c ? admNumero(c.emTransito) : '—'} />
                <AdminContador rotulo="Usuários online" valor={c ? admNumero(c.usuariosOnline) : '—'} detalhe="ativos nos últimos 5 min" />
                <AdminContador rotulo="Requisições / min" valor={c ? String(c.requisicoesPorMinuto).replace('.', ',') : '—'} detalhe="média dos últimos 5 min" />
                <AdminContador
                    tom={c && c.taxaErros5xx > 0.02 ? 'warn' : ''}
                    rotulo="Erros 5xx (1 h)"
                    valor={c ? admPercentual(c.taxaErros5xx) : '—'}
                    detalhe={c ? `${admNumero(c.erros5xx)} de ${admNumero(c.requisicoesNaHora)} chamadas` : ''}
                />
                <AdminContador rotulo="Latência p95" valor={c && c.p95Ms !== null ? `${c.p95Ms} ms` : '—'} detalhe="zera a cada deploy" />
            </section>

            <section className="adm-grid">
                <div className="adm-p">
                    <div className="adm-ph">
                        Mapa operacional <small>coletas vivas</small>
                        <div className="adm-chips" role="group" aria-label="Filtro do mapa">
                            <button className={`adm-chip ${filtro === 'todos' ? 'on' : ''}`} onClick={() => setFiltro('todos')}>Todos</button>
                            {Object.keys(ADM_STATUS_MAPA).map(chave => (
                                <button key={chave} className={`adm-chip ${filtro === chave ? 'on' : ''}`} onClick={() => setFiltro(chave)}>
                                    {ADM_STATUS_MAPA[chave].rotulo}
                                </button>
                            ))}
                        </div>
                    </div>
                    <div className="adm-map">
                        <div ref={elementoRef} className="adm-map-el" role="img" aria-label="Mapa com as coletas vivas por status"></div>
                        {dados && (dados.mapa || []).length === 0 ? (
                            <div className="adm-vazio-mapa">Nenhuma coleta viva com coordenada no momento.</div>
                        ) : null}
                        <div className="adm-leg">
                            {Object.keys(ADM_STATUS_MAPA).map(chave => (
                                <span key={chave}>
                                    <i style={{ background: ADM_STATUS_MAPA[chave].cor }}></i>
                                    {ADM_STATUS_MAPA[chave].rotulo} {dados ? admNumero(dados.porStatus[chave]) : ''}
                                </span>
                            ))}
                        </div>
                    </div>
                </div>

                <div className="adm-p adm-feed">
                    <div className="adm-ph">
                        Eventos <small>mais recentes primeiro</small>
                        <div className="adm-chips">
                            <button className={`adm-chip ${!soAlertas ? 'on' : ''}`} onClick={() => setSoAlertas(false)}>Tudo</button>
                            <button className={`adm-chip ${soAlertas ? 'on' : ''}`} onClick={() => setSoAlertas(true)}>Alertas · {totalAlertas}</button>
                        </div>
                    </div>
                    <div className="adm-feed-lista">
                        {!dados ? <div className="adm-vazio">{estado.erro ? 'Sem dados.' : 'Carregando…'}</div> : null}
                        {dados && eventos.length === 0 ? <div className="adm-vazio">Nenhum evento{soAlertas ? ' de alerta' : ''} recente.</div> : null}
                        {eventos.map((e, i) => (
                            <div key={`${e.em}-${e.tipo}-${i}`} className={`adm-ev ${e.severidade === 'alerta' ? 'r' : ''}`}>
                                <time>{admHora(e.em)}</time>
                                <em className={`t-${ADM_TIPO_EVENTO[e.tipo] || 'm'}`}>{e.tipo}</em>
                                <div>{e.texto}</div>
                            </div>
                        ))}
                    </div>
                </div>
            </section>

            <section className="adm-sp" aria-label="Séries recentes">
                <div className="adm-p adm-s">
                    <span>Requisições na última hora</span>
                    <b>{dados ? admNumero(soma(dados.series.requisicoesPorMinuto)) : '—'}</b>
                    <AdminSparkline valores={dados && dados.series.requisicoesPorMinuto} cor="var(--j-tint)" rotulo="Requisições por minuto na última hora" />
                </div>
                <div className="adm-p adm-s">
                    <span>Novos pedidos nas últimas 12 h</span>
                    <b>{dados ? admNumero(soma(dados.series.novosPedidosPorHora)) : '—'}</b>
                    <AdminSparkline valores={dados && dados.series.novosPedidosPorHora} cor="var(--j-blue)" rotulo="Novos pedidos por hora" />
                </div>
                <div className="adm-p adm-s">
                    <span>Pagamentos em custódia nas últimas 12 h</span>
                    <b>{dados ? admNumero(soma(dados.series.pagamentosPorHora)) : '—'}</b>
                    <AdminSparkline valores={dados && dados.series.pagamentosPorHora} cor="var(--adm-violeta)" rotulo="Pagamentos que entraram em custódia por hora" />
                </div>
                <div className="adm-p adm-s">
                    <span>Erros 5xx na última hora</span>
                    <b>{dados ? admNumero(soma(dados.series.erros5xxPorMinuto)) : '—'}</b>
                    <AdminSparkline valores={dados && dados.series.erros5xxPorMinuto} cor="var(--j-bad)" rotulo="Erros 5xx por minuto" />
                </div>
            </section>

            <p className="adm-src">
                Fontes: coleta, pagamento_evento, documento_evento, usuario, log_auditoria e as medidas em memória da API
                (por instância; zeram a cada deploy ou quando a Render hiberna o serviço).
            </p>
        </main>
    );
};
