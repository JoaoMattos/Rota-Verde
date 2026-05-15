// ===================================================================
// MINHAS COMPRAS — Histórico e acompanhamento de compras do usuário
// ===================================================================
const MinhasCompras = ({ coletas, user, onNavigateChat, onFinalizarEntrega }) => {
    const [filtroStatus, setFiltroStatus] = useState('todos');

    const minhasCompras = coletas.filter(c => c.comprador_id === user.id);

    const comprasFiltradas = filtroStatus === 'todos'
        ? minhasCompras
        : minhasCompras.filter(c => {
            const statusMap = {
                'negociando': 'Negociando',
                'agendada': 'Agendada',
                'em_transito': 'Em Trânsito',
                'finalizada': 'Recolhida',
                'cancelada': 'Cancelada'
            };
            return c.status === statusMap[filtroStatus] || c.status.toLowerCase() === filtroStatus;
        });

    const getStatusColor = (status) => {
        const colors = {
            'Pendente': 'bg-yellow-100 text-yellow-800',
            'Negociando': 'bg-yellow-100 text-yellow-800',
            'Agendada': 'bg-blue-100 text-blue-800',
            'Em Trânsito': 'bg-purple-100 text-purple-800',
            'Recolhida': 'bg-green-100 text-green-800',
            'Cancelada': 'bg-red-100 text-red-800'
        };
        return colors[status] || 'bg-gray-100 text-gray-800';
    };

    const getEtapaAtual = (compra) => {
        if (compra.status === 'Pendente' || compra.status === 'Negociando') return { label: 'Negociação', step: 1 };
        if (compra.status === 'Agendada' && !compra.tipo_logistica) return { label: 'Escolher entrega', step: 3 };
        if (compra.status === 'Agendada') return { label: 'Aguardando entrega', step: 4 };
        if (compra.status === 'Em Trânsito') return { label: 'Em trânsito', step: 4 };
        if (compra.status === 'Recolhida') return { label: 'Concluída', step: 6 };
        if (compra.status === 'Cancelada') return { label: 'Cancelada', step: 0 };
        return { label: compra.status, step: 0 };
    };

    const contadores = {
        todos: minhasCompras.length,
        negociando: minhasCompras.filter(c => c.status === 'Pendente' || c.status === 'Negociando').length,
        agendada: minhasCompras.filter(c => c.status === 'Agendada').length,
        em_transito: minhasCompras.filter(c => c.status === 'Em Trânsito').length,
        finalizada: minhasCompras.filter(c => c.status === 'Recolhida').length,
    };

    return (
        <div>
            <h2 className="text-3xl font-bold mb-6">Minhas Compras</h2>

            {/* Filtros */}
            <div className="flex flex-wrap gap-2 mb-6">
                {[
                    { key: 'todos', label: 'Todas' },
                    { key: 'negociando', label: 'Negociando' },
                    { key: 'agendada', label: 'Agendadas' },
                    { key: 'em_transito', label: 'Em Trânsito' },
                    { key: 'finalizada', label: 'Finalizadas' },
                ].map(f => (
                    <button
                        key={f.key}
                        onClick={() => setFiltroStatus(f.key)}
                        className={`px-3 py-1.5 rounded-full text-sm font-medium transition-colors ${
                            filtroStatus === f.key
                                ? 'bg-green-600 text-white'
                                : 'bg-gray-100 text-gray-600 hover:bg-gray-200'
                        }`}
                    >
                        {f.label} {contadores[f.key] > 0 && `(${contadores[f.key]})`}
                    </button>
                ))}
            </div>

            {/* Lista de compras */}
            {comprasFiltradas.length === 0 ? (
                <Card className="text-center text-gray-500 py-8">
                    <i className="fas fa-shopping-bag text-4xl mb-3 text-gray-300"></i>
                    <p>Nenhuma compra encontrada.</p>
                    <p className="text-sm mt-1">Acesse o mapa para comprar resíduos disponíveis.</p>
                </Card>
            ) : (
                <div className="space-y-4">
                    {comprasFiltradas.map(compra => {
                        const etapa = getEtapaAtual(compra);

                        return (
                            <Card key={compra.collection_id}>
                                <div className="flex justify-between items-start">
                                    <div className="flex-1">
                                        <div className="flex items-center gap-2 mb-1">
                                            <h3 className="text-lg font-bold text-gray-800">{compra.empresa}</h3>
                                            <span className={`px-2 py-0.5 rounded-full text-xs font-medium ${getStatusColor(compra.status)}`}>
                                                {compra.status}
                                            </span>
                                        </div>
                                        <p className="text-sm text-gray-500">{compra.address}</p>
                                    </div>
                                    {compra.preco_final && (
                                        <div className="text-right">
                                            <p className="text-lg font-bold text-green-700">
                                                R$ {Number(compra.preco_final).toFixed(2).replace('.', ',')}
                                            </p>
                                        </div>
                                    )}
                                </div>

                                <div className="mt-3 pt-3 border-t">
                                    <div className="grid grid-cols-2 gap-2 text-sm">
                                        <div>
                                            <span className="text-gray-500">Materiais:</span>
                                            <span className="ml-1 text-gray-800">{compra.materiais ? compra.materiais.join(', ') : 'N/D'}</span>
                                        </div>
                                        <div>
                                            <span className="text-gray-500">Quantidade:</span>
                                            <span className="ml-1 text-gray-800">{compra.quantidade || 'N/D'}</span>
                                        </div>
                                        {compra.scheduled_date && (
                                            <div>
                                                <span className="text-gray-500">Agendada:</span>
                                                <span className="ml-1 text-gray-800">{new Date(compra.scheduled_date).toLocaleDateString('pt-BR')}</span>
                                            </div>
                                        )}
                                        {compra.tipo_logistica && (
                                            <div>
                                                <span className="text-gray-500">Entrega:</span>
                                                <span className="ml-1 text-gray-800">
                                                    {compra.tipo_logistica === 'retirada' ? '🚗 Retirada' :
                                                     compra.tipo_logistica === 'entrega_gerador' ? '📦 Vendedor entrega' :
                                                     '🚚 Transportadora'}
                                                </span>
                                            </div>
                                        )}
                                    </div>
                                </div>

                                {/* Etapa atual */}
                                <div className="mt-3 pt-3 border-t">
                                    <div className="flex items-center gap-2 text-sm">
                                        <span className="text-gray-500">Etapa:</span>
                                        <span className="font-medium text-blue-700">{etapa.label}</span>
                                    </div>
                                </div>

                                {/* Ações */}
                                <div className="mt-3 pt-3 border-t flex gap-2">
                                    {(compra.status === 'Agendada' || compra.status === 'Em Trânsito') && (
                                        <button
                                            onClick={() => onFinalizarEntrega && onFinalizarEntrega(compra.collection_id)}
                                            className="px-4 py-2 bg-green-600 text-white text-sm font-semibold rounded-lg hover:bg-green-700"
                                        >
                                            <i className="fas fa-check mr-1"></i> Finalizar Entrega
                                        </button>
                                    )}
                                    {compra.status === 'Recolhida' && (
                                        <button
                                            onClick={() => onNavigateChat && onNavigateChat(compra.collection_id)}
                                            className="px-4 py-2 border border-green-600 text-green-600 text-sm font-semibold rounded-lg hover:bg-green-50"
                                        >
                                            <i className="fas fa-comment mr-1"></i> Mensagem
                                        </button>
                                    )}
                                </div>
                            </Card>
                        );
                    })}
                </div>
            )}
        </div>
    );
};
