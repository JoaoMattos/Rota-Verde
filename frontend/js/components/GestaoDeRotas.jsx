// ===================================================================
// PAINEL DE OFERTAS DO MAPA (design J, 8.4 da especificação)
//
// No app, o mapa é a casa e as ofertas aparecem numa folha de vidro por
// cima dele. Aqui: no computador, um painel flutuante à esquerda (busca,
// chips de material e a lista); no celular, uma barra de vidro embaixo que
// abre a mesma lista numa folha. A busca e os chips só recortam o que já
// está na tela — a mesma lista que os filtros do cabeçalho produziram.
// ===================================================================
const ROTULO_DO_MATERIAL_J = {
    plastico: 'Plástico', papelao: 'Papelão', papel: 'Papel', vidro: 'Vidro', metal: 'Metal',
    aluminio: 'Metal', oleo: 'Óleo', eletronico: 'Eletrônico', organico: 'Orgânico', outro: 'Outro'
};
const grupoDoMaterialJ = (coleta) => ROTULO_DO_MATERIAL_J[materialJ((coleta.materiais || [])[0]).chave] || 'Outro';

// Preço na linha (PrecoNaLinha do app): o valor do lote e, embaixo, o
// modelo. O preço é do lote, não por quilo.
const precoNaLinhaJ = (coleta) => {
    const valor = coleta.preco_final || coleta.preco_sugerido;
    if (valor) {
        return { texto: formatoReaisJ.format(Number(valor)), legenda: coleta.modelo_preco === 'fixo' ? 'preço do lote' : 'lance inicial' };
    }
    if (coleta.modelo_preco === 'negociavel') return { texto: 'Proposta', legenda: 'aceita proposta' };
    return { texto: 'A combinar', legenda: 'sem preço' };
};

const LinhaDeOferta = ({ coleta, onAbrir }) => {
    const preco = precoNaLinhaJ(coleta);
    const materiais = (coleta.materiais || []).filter(Boolean);
    const emNegociacao = (coleta.status || '').toLowerCase() === 'negociando';
    return (
        <button type="button" className="j-row" onClick={() => onAbrir(coleta)} style={{ alignItems: 'flex-start' }}>
            <JThumb material={materiais[0]} foto={coleta.foto_residuo} pequena />
            <span className="j-row__txt">
                <span className="j-title-md block" style={{ overflowWrap: 'anywhere' }}>{materiais.length ? materiais.join(', ') : `Coleta #${coleta.collection_id}`}</span>
                <span className="j-row__sub block">{coleta.company_name}</span>
                <span className="j-body-sm text-j-fg2 block">{coleta.quantidade || 'Quantidade não informada'}</span>
                {emNegociacao && <JPill tom="warn" className="mt-1">Em negociação</JPill>}
            </span>
            <span className="flex flex-col items-end gap-1 flex-shrink-0">
                <span className="j-callout font-semibold text-j-fg" style={{ whiteSpace: 'nowrap' }}>{preco.texto}</span>
                <JPill>{preco.legenda}</JPill>
            </span>
        </button>
    );
};

const PainelDeOfertasDoMapa = ({ ofertas, busca, onBusca, chip, onChip, chips, onAbrir, totalSemRecorte }) => {
    const [aberto, setAberto] = useState(true);
    const [folha, setFolha] = useState(false);
    const contagem = `${ofertas.length} ${ofertas.length === 1 ? 'oferta' : 'ofertas'}`;

    const campoBusca = (
        <label className="flex items-center gap-2 rounded-[10px] bg-j-fill px-3" style={{ minHeight: '2.25rem' }}>
            <JIcon nome="search" className="text-j-fg2" style={{ fontSize: '1.25rem' }} />
            <input
                type="search"
                value={busca}
                onChange={(e) => onBusca(e.target.value)}
                placeholder="Material, empresa ou bairro"
                aria-label="Buscar ofertas"
                className="flex-1 min-w-0 bg-transparent outline-none text-j-fg j-body-md"
            />
        </label>
    );
    const listaDeChips = (
        <div className="j-chips j-chips--rolagem" role="group" aria-label="Filtrar por material">
            {['Todos', ...chips].map(c => (
                <JChip key={c} ligado={chip === c} onClick={() => onChip(c)}>{c}</JChip>
            ))}
        </div>
    );
    const lista = ofertas.length > 0 ? (
        <JGroup style={{ background: 'var(--j-cell)' }}>
            {ofertas.map(c => <LinhaDeOferta key={c.collection_id} coleta={c} onAbrir={(x) => { setFolha(false); onAbrir(x); }} />)}
        </JGroup>
    ) : (
        <JEmpty icone="travel_explore" titulo={totalSemRecorte > 0 ? 'Nenhuma oferta com esse recorte' : 'Nenhuma oferta no mapa'}>
            {totalSemRecorte > 0 ? 'Limpe a busca ou escolha "Todos" para ver as outras.' : 'Quando uma empresa publicar um resíduo perto de você, ele aparece aqui.'}
        </JEmpty>
    );

    return (
        <>
            {/* Computador e tablet: painel de vidro à esquerda */}
            {aberto ? (
                <section className="hidden md:flex absolute z-[500] top-4 left-4 bottom-4 w-[400px] max-w-[calc(100%-96px)] flex-col j-vidro rounded-[20px] overflow-hidden" aria-label="Ofertas no mapa">
                    <div className="p-4 pb-3 flex flex-col gap-3 flex-shrink-0">
                        <div className="flex items-center gap-2">
                            <div className="flex-1 min-w-0">
                                <h2 className="j-title-lg text-j-fg">Ofertas no mapa</h2>
                                <p className="j-body-sm text-j-fg2">{contagem}</p>
                            </div>
                            <JCircleButton icone="left_panel_close" rotulo="Recolher a lista" onClick={() => setAberto(false)} />
                        </div>
                        {campoBusca}
                        {listaDeChips}
                    </div>
                    <div className="flex-1 overflow-y-auto px-4 pb-4">{lista}</div>
                </section>
            ) : (
                <button type="button" onClick={() => setAberto(true)} className="hidden md:inline-flex absolute z-[500] top-4 left-4 items-center gap-2 j-vidro rounded-full px-4 text-j-fg font-semibold" style={{ minHeight: '2.75rem' }}>
                    <JIcon nome="view_list" />{contagem}
                </button>
            )}

            {/* Celular: barra de vidro embaixo, que abre a lista numa folha */}
            <div className="md:hidden absolute z-[500] left-3 right-3 bottom-3 j-vidro rounded-[20px] p-3 flex flex-col gap-2">
                {campoBusca}
                <JButton tipo="tonal" tamanho="md" icone="view_list" block onClick={() => setFolha(true)}>Ver {contagem}</JButton>
            </div>
            <JSheet aberto={folha} onFechar={() => setFolha(false)} titulo="Ofertas no mapa" subtitulo={contagem}>
                <div className="flex flex-col gap-3 mb-3">{listaDeChips}</div>
                {lista}
            </JSheet>
        </>
    );
};

// ===================================================================
// GESTÃO DE ROTAS (Mapa)
//
// Três camadas, de baixo para cima:
//
//   1. o mapa, com um marcador por empresa (MapComponent)
//   2. clique no marcador → PerfilEmpresaMapa: quem vende e tudo o que ela
//      tem à venda, em lista
//   3. clique num item da lista → CardFlutuanteCompra, POR CIMA da lista,
//      com o fluxo de compra de sempre
//
// Fechar o card volta para a lista; fechar a lista volta para o mapa. Antes
// o marcador abria o card direto, e várias ofertas da mesma empresa ficavam
// empilhadas no mesmo ponto sem como alcançar as de baixo (issue #35).
// ===================================================================
const GestaoDeRotas = ({ coletas, onViewProfile, filters, onColetasAtualizadas }) => {
    const user = JSON.parse(localStorage.getItem('authUser') || '{}');
    const [selectedColeta, setSelectedColeta] = useState(null);
    const [grupoAberto, setGrupoAberto] = useState(null);
    const [fluxoEtapa, setFluxoEtapa] = useState(null);
    const [isExpanded, setIsExpanded] = useState(false);
    // Recorte do painel de ofertas (busca e chip de material).
    const [busca, setBusca] = useState('');
    const [chip, setChip] = useState('Todos');

    const parseKg = (str) => {
        if (!str || typeof str !== 'string') return 0;
        const m = str.match(/(\d+(\.\d+)?)/);
        return m ? parseFloat(m[1]) : 0;
    };

    const coletasParaMapa = coletas.filter(c => {
        const statusLower = c.status.toLowerCase();
        if (statusLower !== 'pendente' && statusLower !== 'negociando') return false;
        if (!filters) return true;

        let visible = true;
        if (filters.filterRegiao) {
            visible = visible && c.address && c.address.toLowerCase().includes(filters.filterRegiao.toLowerCase());
        }
        if (filters.filterMateriais && filters.filterMateriais.size > 0) {
            visible = visible && c.materiais && c.materiais.some(m => filters.filterMateriais.has(m));
        }
        if (filters.filterQtdMin || filters.filterQtdMax) {
            const kg = parseKg(c.quantidade);
            if (filters.filterQtdMin && kg < parseFloat(filters.filterQtdMin)) visible = false;
            if (filters.filterQtdMax && kg > parseFloat(filters.filterQtdMax)) visible = false;
        }
        return visible;
    });

    // Os chips são os quatro materiais com mais ofertas na tela, como no app.
    const contagemPorMaterial = {};
    coletasParaMapa.forEach(c => { const g = grupoDoMaterialJ(c); contagemPorMaterial[g] = (contagemPorMaterial[g] || 0) + 1; });
    const chips = Object.keys(contagemPorMaterial).sort((a, b) => contagemPorMaterial[b] - contagemPorMaterial[a]).slice(0, 4);
    const chipValido = chip === 'Todos' || chips.indexOf(chip) !== -1 ? chip : 'Todos';
    const termo = busca.trim().toLowerCase();
    const coletasNoMapa = coletasParaMapa.filter(c => {
        if (chipValido !== 'Todos' && grupoDoMaterialJ(c) !== chipValido) return false;
        if (!termo) return true;
        const texto = [(c.materiais || []).join(' '), c.company_name, c.address].join(' ').toLowerCase();
        return texto.indexOf(termo) !== -1;
    });

    // A lista do painel e recalculada a cada render a partir do que esta no
    // mapa, e nao congelada no clique: se uma oferta for vendida, expirar ou
    // sair do filtro com o painel aberto, ela some da lista em vez de ficar
    // oferecendo algo que ja nao esta a venda.
    const ofertasDoGrupo = grupoAberto
        ? (agruparColetasPorVendedor(coletasNoMapa).get(grupoAberto) || [])
        : [];

    // Clique no marcador abre o painel da empresa, e nao mais o card direto.
    const handleGrupoClick = React.useCallback((chave) => {
        setGrupoAberto(chave);
        setSelectedColeta(null);
        setFluxoEtapa(null);
        setIsExpanded(false);
    }, []);

    const fecharGrupo = React.useCallback(() => {
        setGrupoAberto(null);
    }, []);

    // Clique num item da lista abre o card de compra por cima dela.
    const handleCardClick = (collectionId) => {
        const coleta = coletas.find(c => c.collection_id === collectionId);
        if (coleta) {
            setSelectedColeta(coleta);
            setFluxoEtapa(null);
            setIsExpanded(false);
        }
    };

    const handleExpandir = (etapa) => {
        setFluxoEtapa(etapa);
        setIsExpanded(true);
    };

    // Fechar o card ANTES da escolha da data cancela a compra.
    //
    // Antes a coleta ficava presa: o comprador seguia gravado, o card sumia do
    // mercado e reabrir mostrava tudo desabilitado, o que parecia defeito. O
    // comportamento de marketplace e devolver a oferta e deixar tentar de novo.
    //
    // Depois da data escolhida, nao. A compra continua em 'Negociando' porque
    // esta esperando o vendedor aceitar, e so o status nao distingue as duas
    // situacoes: sem olhar a data, fechar o card por engano desfazia em
    // silencio uma compra ja enviada ao vendedor. A partir da data a decisao e
    // dele — aceitar ou recusar dentro das 48 h —, e fechar o card e so fechar
    // o card.
    const handleFechar = () => {
        const emCompra = selectedColeta
            && selectedColeta.comprador_id === user.id
            && selectedColeta.status === 'Negociando'
            && !selectedColeta.scheduled_date;

        if (emCompra) {
            fakeApi.desistirCompra(selectedColeta.collection_id)
                .then(() => fakeApi.getColetas())
                .then(lista => { if (onColetasAtualizadas) onColetasAtualizadas(lista); })
                .catch(() => { /* falhando, a expiracao do servidor resolve */ });
        }

        // Fecha so o card: o painel da empresa continua aberto por baixo, e
        // a pessoa volta para a lista de onde saiu.
        setSelectedColeta(null);
        setFluxoEtapa(null);
        setIsExpanded(false);
    };

    // Esc fecha a camada de cima: o card, se estiver aberto; senao, o painel.
    // A referencia a handleFechar e a mais recente a cada render, por isso o
    // efeito se reinscreve quando o card muda.
    useEffect(() => {
        if (!grupoAberto && !selectedColeta) return undefined;
        const aoTeclar = (e) => {
            if (e.key !== 'Escape') return;
            if (selectedColeta) handleFechar();
            else fecharGrupo();
        };
        window.addEventListener('keydown', aoTeclar);
        return () => window.removeEventListener('keydown', aoTeclar);
    });

    // Após ação de compra, atualizar coletas
    // Recarrega a lista sem fechar o card.
    //
    // A lista precisa voltar para o estado do App, senao a compra so aparece em
    // "Minhas Compras" depois de recarregar a pagina inteira. Fechar aqui seria
    // pior: o comprador perde o painel justo quando vai escolher a data.
    const handleUpdate = async () => {
        try {
            const atualizadas = await fakeApi.getColetas();
            if (onColetasAtualizadas) onColetasAtualizadas(atualizadas);

            // O card aberto guarda uma copia propria; sem isto ele continuaria
            // exibindo status e preco anteriores a acao que acabou de ocorrer.
            setSelectedColeta(anterior => {
                if (!anterior) return anterior;
                const fresca = atualizadas.find(c => c.collection_id === anterior.collection_id);
                return fresca || anterior;
            });
        } catch (e) {
            console.error('Falha ao atualizar coletas:', e.message);
        }
    };


    // Da lista do painel direto para o card: abre a empresa por baixo (o
    // marcador acende) e o card por cima, o mesmo caminho do clique no mapa.
    const abrirOfertaDaLista = (coleta) => {
        setGrupoAberto(chaveDoGrupo(coleta));
        setSelectedColeta(coleta);
        setFluxoEtapa(null);
        setIsExpanded(false);
    };

    // A área do mapa desconta o recuo do conteúdo (p-4 / md:p-8) dos dois
    // lados, para o mapa encostar nas bordas e ir até embaixo.
    return (
        <div className="relative -m-4 md:-m-8 h-[calc(100%+2rem)] md:h-[calc(100%+4rem)]">
            <MapComponent coletas={coletasNoMapa} onGrupoClick={handleGrupoClick} grupoSelecionado={grupoAberto} />

            <PainelDeOfertasDoMapa
                ofertas={coletasNoMapa}
                totalSemRecorte={coletasParaMapa.length}
                busca={busca}
                onBusca={setBusca}
                chip={chipValido}
                onChip={setChip}
                chips={chips}
                onAbrir={abrirOfertaDaLista}
            />

            {/* Painel da empresa: perfil e lista de ofertas. O card abre por cima. */}
            {grupoAberto && ofertasDoGrupo.length > 0 && (
                <PerfilEmpresaMapa
                    coletas={ofertasDoGrupo}
                    onSelecionarColeta={handleCardClick}
                    onFechar={fecharGrupo}
                />
            )}

            {/* Card flutuante — aparece centralizado, expande para o lado */}
            {selectedColeta && (
                <CardFlutuanteCompra
                    coleta={selectedColeta}
                    user={user}
                    fluxoEtapa={fluxoEtapa}
                    isExpanded={isExpanded}
                    onExpandir={handleExpandir}
                    onFechar={handleFechar}
                    onUpdate={handleUpdate}
                />
            )}
        </div>
    );
};
