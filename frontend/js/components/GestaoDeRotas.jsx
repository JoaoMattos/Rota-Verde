// GESTÃO DE ROTAS (Mapa)
// Popup do mapa mostra info da coleta (estilo QAS)
// Ao clicar "Comprar Coleta" no popup, abre o CardFlutuanteCompra que expande para o lado
const GestaoDeRotas = ({ coletas, onApproveCollection, onViewProfile, onComprarColeta, filters }) => {
    const [selectedColeta, setSelectedColeta] = useState(null);
    const [fluxoEtapa, setFluxoEtapa] = useState(null);
    const [isExpanded, setIsExpanded] = useState(false);

    const parseKg = (str) => {
        if (!str || typeof str !== 'string') return 0;
        const m = str.match(/(\d+(\.\d+)?)/);
        return m ? parseFloat(m[1]) : 0;
    };

    const coletasParaMapa = coletas.filter(c => {
        if (c.status.toLowerCase() !== 'pendente') return true;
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

    // Chamado quando o usuário clica "Comprar Coleta" no popup do mapa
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

    const user = JSON.parse(localStorage.getItem('authUser') || '{}');

    return (
        <div className="h-full -m-4 md:-m-8 relative">
            <MapComponent coletas={coletasParaMapa} onApproveCollection={onApproveCollection} onViewProfile={onViewProfile} onComprarColeta={onComprarColeta} onCardClick={handleCardClick} />

            {/* Card flutuante que aparece ao clicar "Comprar" e expande para o lado */}
            {selectedColeta && (
                <CardFlutuanteCompra
                    coleta={selectedColeta}
                    user={user}
                    fluxoEtapa={fluxoEtapa}
                    isExpanded={isExpanded}
                    onExpandir={handleExpandir}
                    onFechar={handleFechar}
                    onUpdate={() => fakeApi.getColetas()}
                />
            )}
        </div>
    );
};
