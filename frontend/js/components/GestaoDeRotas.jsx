// ===================================================================
// GESTÃO DE ROTAS (Mapa)
// Clique no marcador → abre CardFlutuanteCompra centralizado
// Dentro do card: botões de ação → expande para o lado com animação
// ===================================================================
const GestaoDeRotas = ({ coletas, onViewProfile, filters }) => {
    const [selectedColeta, setSelectedColeta] = useState(null);
    const [fluxoEtapa, setFluxoEtapa] = useState(null);
    const [isExpanded, setIsExpanded] = useState(false);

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

    // Clique no marcador abre o card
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

    const handleFechar = () => {
        setSelectedColeta(null);
        setFluxoEtapa(null);
        setIsExpanded(false);
    };

    // Após ação de compra, atualizar coletas
    const handleUpdate = async () => {
        try {
            const updatedColetas = await fakeApi.getColetas();
            // Não temos acesso ao setColetas do App, mas podemos fechar o card
            handleFechar();
            // Forçar re-render recarregando a página de forma leve
            window.location.hash = '#';
        } catch (e) {}
    };

    const user = JSON.parse(localStorage.getItem('authUser') || '{}');

    return (
        <div className="h-full -m-4 md:-m-8 relative">
            <MapComponent coletas={coletasParaMapa} onViewProfile={onViewProfile} onCardClick={handleCardClick} />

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
