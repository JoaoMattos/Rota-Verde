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
            <h2 className="text-3xl font-bold mb-6 text-j-fg ">A Minha Rota de Hoje</h2>

            {/* Compras em andamento */}
            {minhasCompras.length > 0 && (
                <div className="mb-8">
                    <h3 className="text-lg font-semibold text-j-blue mb-3 flex items-center gap-2">
                        <span className="bg-j-blue-bg text-j-blue px-2 py-1 rounded-full text-xs font-bold">COMPRA</span>
                        Minhas Compras em Andamento
                    </h3>
                    <div className="space-y-4">
                        {minhasCompras.map((compra, index) => (
                            <Card key={`compra-${compra.collection_id}`}>
                                <div className="flex justify-between items-center">
                                    <div>
                                        <h3 className="text-xl font-bold flex items-center gap-2 text-j-fg ">
                                            <span className="bg-j-blue-bg text-j-blue px-2 py-0.5 rounded text-xs">Compra</span>
                                            {compra.empresa}
                                        </h3>
                                        <p className="text-j-fg2 text-sm">{compra.address}</p>
                                    </div>
                                    <StatusBadge status={compra.status} />
                                </div>
                                <div className="mt-4 pt-4 border-t ">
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
                                    <h3 className="text-xl font-bold text-j-fg ">Recolha #{index + 1}: {rotaAgendada.empresa}</h3>
                                    <p className="text-j-fg2 ">Contacto: {rotaAgendada.cliente}</p>
                                </div>
                                <StatusBadge status={rotaAgendada.status} />
                            </div>
                            <div className="mt-4 pt-4 border-t text-j-fg ">
                                <p><strong>Materiais:</strong> {rotaAgendada.materiais ? rotaAgendada.materiais.join(', ') : 'N/D'}</p>
                                <p><strong>Quantidade:</strong> {rotaAgendada.quantidade || 'N/D'}</p>
                                <p><strong>Observações:</strong> {rotaAgendada.observacoes}</p>
                                <div className="mt-4 flex space-x-4">
                                    <button className="px-4 py-2 rounded-xl font-semibold flex items-center justify-center bg-j-tint text-j-tint-ink"><i className="fas fa-camera mr-2"></i>Check-in</button>

                                    <button
                                        onClick={() => onCompleteCollection(rotaAgendada.collection_id)}
                                        className="px-4 py-2 rounded-xl font-semibold flex items-center justify-center bg-j-tint text-j-tint-ink hover:opacity-90"
                                    >
                                        <i className="fas fa-check mr-2"></i>Finalizar
                                    </button>
                                </div>
                            </div>
                        </Card>
                    ))}
                </div>
            ) : minhasCompras.length === 0 ? (
                <Card className="text-center text-j-fg2 ">Nenhuma rota agendada para hoje.</Card>
            ) : null}
        </div>
    );
};
