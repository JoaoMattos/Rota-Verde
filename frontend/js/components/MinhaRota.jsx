// MINHA ROTA DE HOJE
const MinhaRota = ({ coletas, onCompleteCollection }) => {
    const rotasAgendadas = coletas.filter(c => c.status.toLowerCase() === 'agendada');

    // Separar: coletas normais (como cooperativa) vs compras (como comprador)
    const user = JSON.parse(localStorage.getItem('authUser') || '{}');
    const minhasCompras = coletas.filter(c =>
        c.comprador_id === user.id &&
        ['Agendada', 'Em Trânsito'].includes(c.status)
    );

    return (
        <div>
            <h2 className="text-3xl font-bold mb-6 text-gray-800 dark:text-gray-100">A Minha Rota de Hoje</h2>

            {/* Compras em andamento */}
            {minhasCompras.length > 0 && (
                <div className="mb-8">
                    <h3 className="text-lg font-semibold text-blue-700 dark:text-blue-400 mb-3 flex items-center gap-2">
                        <span className="bg-blue-100 text-blue-700 dark:bg-blue-900 dark:text-blue-300 px-2 py-1 rounded-full text-xs font-bold">COMPRA</span>
                        Minhas Compras em Andamento
                    </h3>
                    <div className="space-y-4">
                        {minhasCompras.map((compra, index) => (
                            <Card key={`compra-${compra.collection_id}`}>
                                <div className="flex justify-between items-center">
                                    <div>
                                        <h3 className="text-xl font-bold flex items-center gap-2 text-gray-800 dark:text-gray-100">
                                            <span className="bg-blue-100 text-blue-700 dark:bg-blue-900 dark:text-blue-300 px-2 py-0.5 rounded text-xs">Compra</span>
                                            {compra.empresa}
                                        </h3>
                                        <p className="text-gray-500 dark:text-gray-400 text-sm">{compra.address}</p>
                                    </div>
                                    <StatusBadge status={compra.status} />
                                </div>
                                <div className="mt-4 pt-4 border-t dark:border-gray-700">
                                    <p><strong>Materiais:</strong> {compra.materiais ? compra.materiais.join(', ') : 'N/D'}</p>
                                    <p><strong>Quantidade:</strong> {compra.quantidade || 'N/D'}</p>
                                    {compra.scheduled_date && (
                                        <p><strong>Agendada para:</strong> {new Date(compra.scheduled_date).toLocaleDateString('pt-BR')}</p>
                                    )}
                                </div>
                            </Card>
                        ))}
                    </div>
                </div>
            )}

            {/* Rotas normais (coletas como cooperativa) */}
            {rotasAgendadas.length > 0 ? (
                <div className="space-y-4">
                    {rotasAgendadas.map((rotaAgendada, index) => (
                        <Card key={rotaAgendada.collection_id}>
                            <div className="flex justify-between items-center">
                                <div>
                                    <h3 className="text-xl font-bold text-gray-800 dark:text-gray-100">Recolha #{index + 1}: {rotaAgendada.empresa}</h3>
                                    <p className="text-gray-500 dark:text-gray-400">Contacto: {rotaAgendada.cliente}</p>
                                </div>
                                <StatusBadge status={rotaAgendada.status} />
                            </div>
                            <div className="mt-4 pt-4 border-t dark:border-gray-700 text-gray-800 dark:text-gray-100">
                                <p><strong>Materiais:</strong> {rotaAgendada.materiais ? rotaAgendada.materiais.join(', ') : 'N/D'}</p>
                                <p><strong>Quantidade:</strong> {rotaAgendada.quantidade || 'N/D'}</p>
                                <p><strong>Observações:</strong> {rotaAgendada.observacoes}</p>
                                <div className="mt-4 flex space-x-4">
                                    <button className="px-4 py-2 rounded-lg font-semibold flex items-center justify-center bg-blue-600 text-white"><i className="fas fa-camera mr-2"></i>Check-in</button>

                                    <button
                                        onClick={() => onCompleteCollection(rotaAgendada.collection_id)}
                                        className="px-4 py-2 rounded-lg font-semibold flex items-center justify-center bg-green-600 text-white hover:bg-green-700"
                                    >
                                        <i className="fas fa-check mr-2"></i>Finalizar
                                    </button>
                                </div>
                            </div>
                        </Card>
                    ))}
                </div>
            ) : minhasCompras.length === 0 ? (
                <Card className="text-center text-gray-500 dark:text-gray-400">Nenhuma rota agendada para hoje.</Card>
            ) : null}
        </div>
    );
};
