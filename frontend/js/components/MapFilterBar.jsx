// FILTROS DO MAPA (botão no cabeçalho + folha/diálogo do design J)
const MapFilterBar = ({ coletas, onFilterChange }) => {
    const [isFilterOpen, setIsFilterOpen] = useState(false);
    const [filterRegiao, setFilterRegiao] = useState('');
    const [filterMateriais, setFilterMateriais] = useState(new Set());
    const [filterQtdMin, setFilterQtdMin] = useState('');
    const [filterQtdMax, setFilterQtdMax] = useState('');
    const filterRef = useRef(null);

    const pendentes = coletas.filter(c => c.status.toLowerCase() === 'pendente');

    const regioes = [...new Set(
        pendentes.filter(c => c.address).map(c => {
            const parts = c.address.split(',');
            return parts.length > 1 ? parts[parts.length - 1].trim() : parts[0].trim();
        })
    )].sort();

    const allMateriais = [...new Set(pendentes.flatMap(c => c.materiais || []))].sort();

    const handleMaterialToggle = (mat) => {
        const newSet = new Set(filterMateriais);
        if (newSet.has(mat)) newSet.delete(mat); else newSet.add(mat);
        setFilterMateriais(newSet);
    };

    const parseKg = (str) => {
        if (!str || typeof str !== 'string') return 0;
        const m = str.match(/(\d+(\.\d+)?)/);
        return m ? parseFloat(m[1]) : 0;
    };

    const activeFilterCount = (filterRegiao ? 1 : 0) + (filterMateriais.size > 0 ? 1 : 0) + ((filterQtdMin || filterQtdMax) ? 1 : 0);

    const clearFilters = () => {
        setFilterRegiao('');
        setFilterMateriais(new Set());
        setFilterQtdMin('');
        setFilterQtdMax('');
    };

    // Propagar filtros para o pai
    useEffect(() => {
        onFilterChange({ filterRegiao, filterMateriais, filterQtdMin, filterQtdMax, parseKg });
    }, [filterRegiao, filterMateriais, filterQtdMin, filterQtdMax]);

    // Fechar ao clicar fora, no Esc ou no X é com a própria folha (JSheet):
    // ela é desenhada fora deste elemento (portal no <body>), então o antigo
    // "clique fora do filterRef" fecharia a folha a cada clique dentro dela.

    const resultCount = pendentes.filter(c => {
        let visible = true;
        if (filterRegiao) visible = visible && c.address && c.address.toLowerCase().includes(filterRegiao.toLowerCase());
        if (filterMateriais.size > 0) visible = visible && c.materiais && c.materiais.some(m => filterMateriais.has(m));
        if (filterQtdMin || filterQtdMax) {
            const kg = parseKg(c.quantidade);
            if (filterQtdMin && kg < parseFloat(filterQtdMin)) visible = false;
            if (filterQtdMax && kg > parseFloat(filterQtdMax)) visible = false;
        }
        return visible;
    }).length;

    // Design J: no cabeçalho fica só o botão (chip com a contagem de
    // filtros ligados); o filtro completo abre numa folha no celular e num
    // diálogo no computador, como no app. Os filtros e o que eles fazem não
    // mudaram.
    return (
        <div className="relative flex items-center gap-2" ref={filterRef}>
            <JChip ligado={activeFilterCount > 0} icone="tune" onClick={() => setIsFilterOpen(true)} aria-haspopup="dialog">
                Filtros{activeFilterCount > 0 ? ` · ${activeFilterCount}` : ''}
            </JChip>
            {activeFilterCount > 0 && (
                <button type="button" onClick={clearFilters} className="j-btn j-btn--plain j-btn--sm" style={{ minHeight: '2rem' }}>Limpar</button>
            )}

            <JSheet
                aberto={isFilterOpen}
                onFechar={() => setIsFilterOpen(false)}
                titulo="Filtrar ofertas"
                subtitulo={`${resultCount} ${resultCount === 1 ? 'coleta encontrada' : 'coletas encontradas'}`}
                rodape={<>
                    {activeFilterCount > 0 && <JButton tipo="alt" onClick={clearFilters}>Limpar filtros</JButton>}
                    <JButton onClick={() => setIsFilterOpen(false)}>Ver {resultCount} {resultCount === 1 ? 'coleta' : 'coletas'}</JButton>
                </>}
            >
                <JSectionHeader>Região ou bairro</JSectionHeader>
                <JFieldGroup>
                    <JField como="select" rotulo="Região" value={filterRegiao} onChange={e => setFilterRegiao(e.target.value)}>
                        <option value="">Todas as regiões</option>
                        {regioes.map(r => <option key={r} value={r}>{r}</option>)}
                    </JField>
                </JFieldGroup>

                <JSectionHeader>Materiais</JSectionHeader>
                {allMateriais.length > 0 ? (
                    <div className="j-chips">
                        {allMateriais.map(mat => (
                            <JChip key={mat} ligado={filterMateriais.has(mat)} icone={filterMateriais.has(mat) ? 'check' : undefined} onClick={() => handleMaterialToggle(mat)}>{mat}</JChip>
                        ))}
                    </div>
                ) : (
                    <p className="j-body-sm text-j-fg2 px-4">Nenhum material nas ofertas disponíveis.</p>
                )}

                <JSectionHeader>Quantidade aproximada (kg)</JSectionHeader>
                <div className="grid grid-cols-2 gap-3">
                    <JFieldGroup><JField rotulo="Mínimo" type="number" min="0" inputMode="numeric" placeholder="0" value={filterQtdMin} onChange={e => setFilterQtdMin(e.target.value)} /></JFieldGroup>
                    <JFieldGroup><JField rotulo="Máximo" type="number" min="0" inputMode="numeric" placeholder="Sem limite" value={filterQtdMax} onChange={e => setFilterQtdMax(e.target.value)} /></JFieldGroup>
                </div>
            </JSheet>
        </div>
    );
};
