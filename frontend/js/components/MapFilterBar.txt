// BARRA DE FILTROS DO MAPA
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

    // Fechar ao clicar fora
    useEffect(() => {
        const handleClickOutside = (e) => {
            if (isFilterOpen && filterRef.current && !filterRef.current.contains(e.target)) {
                setIsFilterOpen(false);
            }
        };
        document.addEventListener('mousedown', handleClickOutside);
        return () => document.removeEventListener('mousedown', handleClickOutside);
    }, [isFilterOpen]);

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

    return (
        <div className="relative" ref={filterRef}>
            <button
                onClick={() => setIsFilterOpen(!isFilterOpen)}
                className="flex items-center gap-2 px-4 py-2 bg-gray-50 border border-gray-200 rounded-lg hover:border-green-400 hover:bg-green-50 transition-all duration-200"
            >
                <i className="fas fa-filter text-green-600 text-sm"></i>
                <span className="font-medium text-gray-700 text-sm">Filtros</span>
                {activeFilterCount > 0 && (
                    <span className="bg-green-600 text-white text-xs font-bold w-5 h-5 rounded-full flex items-center justify-center">{activeFilterCount}</span>
                )}
                <i className={`fas fa-chevron-down text-gray-400 text-xs transition-transform duration-200 ml-1 ${isFilterOpen ? 'rotate-180' : ''}`}></i>
            </button>

            {isFilterOpen && (
                <div className="absolute top-full left-0 mt-2 w-[420px] bg-white border border-gray-200 rounded-xl shadow-xl p-5 space-y-4 z-[1000]">
                    <div className="flex justify-between items-center">
                        <h3 className="font-bold text-gray-700 text-sm uppercase tracking-wider"><i className="fas fa-sliders-h mr-2 text-green-600"></i>Filtrar coletas</h3>
                        {activeFilterCount > 0 && (
                            <button onClick={clearFilters} className="text-xs text-red-500 hover:text-red-700 font-medium flex items-center gap-1">
                                <i className="fas fa-times-circle"></i> Limpar
                            </button>
                        )}
                    </div>

                    <div>
                        <label className="block text-sm font-medium text-gray-600 mb-1.5">Região / Bairro</label>
                        <select value={filterRegiao} onChange={e => setFilterRegiao(e.target.value)}
                            className="w-full px-3 py-2 border border-gray-200 rounded-lg text-sm focus:ring-2 focus:ring-green-500 focus:border-green-500 outline-none">
                            <option value="">Todas as regiões</option>
                            {regioes.map(r => <option key={r} value={r}>{r}</option>)}
                        </select>
                    </div>

                    <div>
                        <label className="block text-sm font-medium text-gray-600 mb-1.5">Tipos de Materiais</label>
                        <div className="flex flex-wrap gap-2">
                            {allMateriais.map(mat => (
                                <button key={mat} onClick={() => handleMaterialToggle(mat)}
                                    className={`px-3 py-1.5 rounded-full text-xs font-medium border transition-all duration-150 ${
                                        filterMateriais.has(mat) ? 'bg-green-600 text-white border-green-600 shadow-sm' : 'bg-white text-gray-600 border-gray-200 hover:border-green-400 hover:text-green-700'
                                    }`}>
                                    {filterMateriais.has(mat) && <i className="fas fa-check mr-1 text-[10px]"></i>}{mat}
                                </button>
                            ))}
                        </div>
                    </div>

                    <div>
                        <label className="block text-sm font-medium text-gray-600 mb-1.5">Quantidade Aproximada (kg)</label>
                        <div className="flex items-center gap-3">
                            <input type="number" placeholder="Mín" value={filterQtdMin} onChange={e => setFilterQtdMin(e.target.value)}
                                className="w-full px-3 py-2 border border-gray-200 rounded-lg text-sm focus:ring-2 focus:ring-green-500 focus:border-green-500 outline-none" min="0" />
                            <span className="text-gray-400 text-sm">até</span>
                            <input type="number" placeholder="Máx" value={filterQtdMax} onChange={e => setFilterQtdMax(e.target.value)}
                                className="w-full px-3 py-2 border border-gray-200 rounded-lg text-sm focus:ring-2 focus:ring-green-500 focus:border-green-500 outline-none" min="0" />
                        </div>
                    </div>

                    <div className="pt-2 border-t border-gray-100 text-xs text-gray-500">
                        <i className="fas fa-map-marker-alt mr-1 text-green-500"></i>
                        {resultCount} coleta(s) encontrada(s)
                    </div>
                </div>
            )}
        </div>
    );
};
