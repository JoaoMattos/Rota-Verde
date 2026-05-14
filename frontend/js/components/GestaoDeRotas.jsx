// GESTÃO DE ROTAS (Mapa)
const GestaoDeRotas = ({ coletas, onApproveCollection, onViewProfile, onComprarColeta, filters }) => {
    const [painelColeta, setPainelColeta] = useState(null);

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

    const handleCardClick = (collectionId) => {
        const coleta = coletas.find(c => c.collection_id === collectionId);
        if (coleta) setPainelColeta(coleta);
    };

    const user = JSON.parse(localStorage.getItem('authUser') || '{}');

    return (
        <div className="h-full -m-4 md:-m-8 relative">
            <MapComponent coletas={coletasParaMapa} onApproveCollection={onApproveCollection} onViewProfile={onViewProfile} onComprarColeta={onComprarColeta} onCardClick={handleCardClick} />
            <PainelCompra
                isOpen={!!painelColeta}
                coleta={painelColeta}
                user={user}
                onClose={() => setPainelColeta(null)}
                onUpdate={() => {
                    // Recarregar coletas
                    fakeApi.getColetas().then(data => {
                        const updated = coletas.find(c => c.collection_id === painelColeta?.collection_id);
                        if (updated) setPainelColeta(updated);
                    });
                }}
            />
        </div>
    );
};
