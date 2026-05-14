// GESTÃO DE ROTAS (Mapa)
const GestaoDeRotas = ({ coletas, onApproveCollection, onViewProfile, onComprarColeta, filters }) => {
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

    return (
        <div className="h-full -m-4 md:-m-8">
            <MapComponent coletas={coletasParaMapa} onApproveCollection={onApproveCollection} onViewProfile={onViewProfile} onComprarColeta={onComprarColeta} />
        </div>
    );
};
