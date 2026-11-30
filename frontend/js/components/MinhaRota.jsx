// ===================================================================
// A MINHA ROTA (RF40) — a rota do dia, com as paradas em sequência
//
// TCC, Quadro 3: "Coletas agendadas para o dia, em sequência, com o
// contato de cada empresa". Antes esta tela listava TODAS as coletas
// agendadas da plataforma, sem dono, sem dia e sem ordem.
//
// Agora quem monta a rota é o servidor (GET /rota/minha?dia=): só as
// paradas de quem está logado — a transportadora nas coletas cujo frete
// aceitou (retirada e entrega), o comprador que busca com transporte
// próprio, o vendedor que entrega —, já ordenadas pela hora da janela e,
// no mesmo horário, pela mais perto da anterior. A tela não reordena nada.
// ===================================================================

// Hoje em America/Sao_Paulo, como o servidor conta (en-CA dá AAAA-MM-DD).
const hojeEmSaoPaulo = () => {
    try {
        return new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Sao_Paulo', year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date());
    } catch (e) {
        return new Date().toISOString().slice(0, 10);
    }
};

// Soma dias a "AAAA-MM-DD" sem passar por fuso nenhum.
const somarDias = (dia, quantos) => {
    const d = new Date(dia + 'T00:00:00Z');
    d.setUTCDate(d.getUTCDate() + quantos);
    return d.toISOString().slice(0, 10);
};

const diaPorExtenso = (dia) => {
    const d = new Date(dia + 'T12:00:00Z');
    const texto = d.toLocaleDateString('pt-BR', { weekday: 'long', day: '2-digit', month: 'long', timeZone: 'UTC' });
    return texto;
};

const TEXTO_DA_PARADA = {
    transportadora: { retirada: 'Buscar o material', entrega: 'Entregar ao comprador' },
    comprador: { retirada: 'Você busca o material', entrega: 'Entrega' },
    vendedor: { retirada: 'Retirada', entrega: 'Você entrega ao comprador' }
};

// Mapa pequeno com os pinos numerados na ordem da rota e a linha entre eles.
// Só aparece quando alguma parada tem coordenada.
const MapaDaRota = ({ paradas }) => {
    const caixaRef = useRef(null);
    const mapaRef = useRef(null);

    useEffect(() => {
        if (!caixaRef.current || typeof L === 'undefined') return undefined;
        if (!mapaRef.current) {
            mapaRef.current = L.map(caixaRef.current, { zoomControl: true, scrollWheelZoom: false });
            L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
                attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors',
                maxZoom: 19
            }).addTo(mapaRef.current);
        }
        const mapa = mapaRef.current;
        mapa.eachLayer(camada => { if (camada instanceof L.Marker || camada instanceof L.Polyline) mapa.removeLayer(camada); });

        const pontos = [];
        paradas.forEach(p => {
            if (typeof p.latitude !== 'number' || typeof p.longitude !== 'number') return;
            pontos.push([p.latitude, p.longitude]);
            L.marker([p.latitude, p.longitude], {
                icon: L.divIcon({
                    className: 'j-pin-icone',
                    html: `<div class="j-pin">${p.ordem}</div>`,
                    iconSize: [38, 38],
                    iconAnchor: [19, 19]
                }),
                title: `${p.ordem}. ${p.endereco || ''}`,
                keyboard: true
            }).addTo(mapa);
        });
        if (pontos.length > 1) {
            L.polyline(pontos, { color: '#0E7A44', weight: 3, opacity: 0.8, dashArray: '6 6' }).addTo(mapa);
        }
        if (pontos.length > 0) mapa.fitBounds(pontos, { padding: [32, 32], maxZoom: 15 });
        setTimeout(() => mapa.invalidateSize(), 0);
        return undefined;
    }, [paradas]);

    useEffect(() => () => { if (mapaRef.current) { mapaRef.current.remove(); mapaRef.current = null; } }, []);

    return <div ref={caixaRef} className="rounded-2xl overflow-hidden mb-4" style={{ height: '260px', width: '100%' }} aria-label="Mapa da rota do dia, com as paradas numeradas" role="img" />;
};

const MinhaRota = ({ onNavigateChat }) => {
    const [dia, setDia] = useState(hojeEmSaoPaulo());
    const [estado, setEstado] = useState({ carregando: true, erro: '', rota: null });
    const [versao, setVersao] = useState(0);

    useEffect(() => {
        let cancelado = false;
        if (!fakeApi || typeof fakeApi.getMinhaRota !== 'function') {
            setEstado({ carregando: false, erro: 'A rota do dia não está disponível nesta versão.', rota: null });
            return undefined;
        }
        setEstado(e => ({ ...e, carregando: true, erro: '' }));
        fakeApi.getMinhaRota(dia)
            .then(rota => { if (!cancelado) setEstado({ carregando: false, erro: '', rota }); })
            .catch(err => { if (!cancelado) setEstado({ carregando: false, erro: err.message || 'Não foi possível carregar a rota.', rota: null }); });
        return () => { cancelado = true; };
    }, [dia, versao]);

    const hoje = hojeEmSaoPaulo();
    const paradas = (estado.rota && estado.rota.paradas) || [];
    const temMapa = paradas.some(p => typeof p.latitude === 'number' && typeof p.longitude === 'number');

    return (
        <div>
            <JLargeTitle titulo="A Minha Rota" subtitulo="As paradas do dia, em sequência, com o contato de cada empresa." />

            {/* Seletor de dia: hoje por padrão. */}
            <div className="flex items-center gap-2 flex-wrap mb-4">
                <JButton tipo="alt" tamanho="sm" icone="chevron_left" onClick={() => setDia(somarDias(dia, -1))} aria-label="Dia anterior">Anterior</JButton>
                <label className="inline-flex items-center">
                    <span className="sr-only">Dia da rota</span>
                    <input type="date" value={dia} onChange={e => e.target.value && setDia(e.target.value)}
                        className="px-3 py-1.5 border border-j-sep rounded-xl text-sm bg-j-card text-j-fg" />
                </label>
                <JButton tipo="alt" tamanho="sm" icone="chevron_right" onClick={() => setDia(somarDias(dia, 1))} aria-label="Próximo dia">Próximo</JButton>
                {dia !== hoje && <JButton tipo="tonal" tamanho="sm" icone="today" onClick={() => setDia(hoje)}>Hoje</JButton>}
                <JButton tipo="plain" tamanho="sm" icone="refresh" onClick={() => setVersao(v => v + 1)}>Atualizar</JButton>
            </div>

            <p className="j-title-md text-j-fg mb-1">
                {dia === hoje ? 'Hoje, ' + diaPorExtenso(dia) : diaPorExtenso(dia).charAt(0).toUpperCase() + diaPorExtenso(dia).slice(1)}
            </p>
            {!estado.carregando && !estado.erro && (
                <p className="j-body-sm text-j-fg2 mb-4">
                    {paradas.length === 0 ? 'Nenhuma parada.' : `${paradas.length} ${paradas.length === 1 ? 'parada' : 'paradas'}`}
                </p>
            )}

            {estado.carregando && <JLoading rotulo="Montando a rota do dia…" />}

            {!estado.carregando && estado.erro && (
                <JBanner tom="bad" titulo="Não foi possível carregar a rota" acao="Tentar de novo" onAcao={() => setVersao(v => v + 1)}>
                    {estado.erro}
                </JBanner>
            )}

            {!estado.carregando && !estado.erro && paradas.length === 0 && (
                <Card>
                    <JEmpty icone="route" titulo="Nenhuma parada neste dia">
                        Aqui entram as coletas agendadas em que você roda: como transportadora, as de
                        frete que você aceitou; como comprador, as que você busca com transporte próprio;
                        como vendedor, as que você mesmo entrega. Escolha outro dia acima.
                    </JEmpty>
                </Card>
            )}

            {!estado.carregando && !estado.erro && paradas.length > 0 && (
                <div>
                    {temMapa && <MapaDaRota paradas={paradas} />}

                    <ol className="space-y-3">
                        {paradas.map(p => {
                            const contato = p.contato || {};
                            const texto = (TEXTO_DA_PARADA[p.papel] || {})[p.tipo] || (p.tipo === 'retirada' ? 'Retirada' : 'Entrega');
                            const telefone = contato.telefone ? String(contato.telefone) : null;
                            return (
                                <li key={p.chave}>
                                    <Card className="flex gap-4">
                                        <span className="j-tile j-tom-tint shrink-0" aria-label={'Parada ' + p.ordem}>
                                            <span className="j-title-md">{p.ordem}</span>
                                        </span>
                                        <div className="flex-1 min-w-0">
                                            <div className="flex items-start justify-between gap-2 flex-wrap">
                                                <div>
                                                    <p className="j-title-md text-j-fg">
                                                        {p.janela && p.janela.horaInicio
                                                            ? p.janela.horaInicio + (p.janela.horaFim ? '–' + p.janela.horaFim : '')
                                                            : 'Horário a combinar'}
                                                        <span className="text-j-fg2 font-normal"> · {texto}</span>
                                                    </p>
                                                    <p className="j-body-md text-j-fg2" style={{ overflowWrap: 'anywhere' }}>
                                                        {p.endereco || 'Endereço não informado'}
                                                    </p>
                                                </div>
                                                <JPill tom={p.status === 'em_transito' ? 'info' : 'warn'}>
                                                    {p.status === 'em_transito' ? 'A caminho' : 'Agendada'}
                                                </JPill>
                                            </div>

                                            <p className="j-body-sm text-j-fg mt-1">
                                                {(p.materiais || []).join(', ') || 'Resíduo'}
                                                {p.quantidadeEstimada ? ' · ' + p.quantidadeEstimada : ''}
                                                {typeof p.distanciaDaAnteriorKm === 'number'
                                                    ? ' · a ' + p.distanciaDaAnteriorKm.toLocaleString('pt-BR') + ' km da parada anterior (linha reta)'
                                                    : ''}
                                            </p>

                                            {/* Contato da outra empresa da coleta: só chega aqui
                                                para quem participa dela. */}
                                            <div className="mt-3 pt-3 border-t">
                                                <p className="j-label text-j-fg2">{contato.papel === 'comprador' ? 'Comprador' : 'Vendedor'}</p>
                                                <p className="j-body-md text-j-fg">
                                                    {contato.empresa || contato.nome || 'Não informado'}
                                                    {contato.empresa && contato.nome ? <span className="text-j-fg2"> · {contato.nome}</span> : null}
                                                </p>
                                                <div className="flex gap-2 flex-wrap mt-2">
                                                    {telefone && (
                                                        <a href={'tel:' + telefone.replace(/[^\d+]/g, '')} className="j-btn j-btn--tonal j-btn--sm">
                                                            <JIcon nome="call" /><span className="j-btn__txt">{telefone}</span>
                                                        </a>
                                                    )}
                                                    {contato.email && (
                                                        <a href={'mailto:' + contato.email} className="j-btn j-btn--alt j-btn--sm">
                                                            <JIcon nome="mail" /><span className="j-btn__txt">{contato.email}</span>
                                                        </a>
                                                    )}
                                                    {onNavigateChat && (
                                                        <JButton tipo="plain" tamanho="sm" icone="forum" onClick={() => onNavigateChat(p.coletaId)}>Conversa</JButton>
                                                    )}
                                                </div>
                                            </div>
                                        </div>
                                    </Card>
                                </li>
                            );
                        })}
                    </ol>

                    <p className="j-footnote text-j-fg2 mt-4">
                        A ordem segue a hora combinada de cada coleta e, no mesmo horário, a parada mais
                        perto da anterior em linha reta. Não é cálculo de trajeto: confira o caminho no seu
                        aplicativo de mapas.
                    </p>
                </div>
            )}
        </div>
    );
};
