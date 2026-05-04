// MINHA ROTA DE HOJE
const MinhaRota = ({ coletas, onCompleteCollection }) => {
    const rotasAgendadas = coletas.filter(c => c.status.toLowerCase() === 'agendada');
    return (
        <div>
            <h2 className="text-3xl font-bold mb-6">A Minha Rota de Hoje</h2>
            {rotasAgendadas.length > 0 ? (
                <div className="space-y-4">
                    {rotasAgendadas.map((rotaAgendada, index) => (
                        <Card key={rotaAgendada.collection_id}>
                            <div className="flex justify-between items-center">
                                <div>
                                    <h3 className="text-xl font-bold">Recolha #{index + 1}: {rotaAgendada.empresa}</h3>
                                    <p className="text-gray-500">Contacto: {rotaAgendada.cliente}</p>
                                </div>
                                <StatusBadge status={rotaAgendada.status} />
                            </div>
                            <div className="mt-4 pt-4 border-t">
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
            ) : (
                <Card className="text-center text-gray-500">Nenhuma rota agendada para hoje.</Card>
            )}
        </div>
    );
};
