// ===================================================================
// GESTÃO DE ROTAS (Mapa)
// Clique no marcador → abre CardFlutuanteCompra centralizado
// Dentro do card: botões de ação → expande para o lado com animação
// ===================================================================
const GestaoDeRotas = ({ coletas, onViewProfile, filters, onColetasAtualizadas }) => {
    const user = JSON.parse(localStorage.getItem('authUser') || '{}');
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

        setSelectedColeta(null);
        setFluxoEtapa(null);
        setIsExpanded(false);
    };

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
