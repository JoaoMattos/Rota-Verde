// MINHAS COLETAS (Pessoa Física)
const MinhasColetasUsuario = ({ coletas }) => {
    if (coletas.length === 0) {
        return (
            <Card className="text-center">
                <i className="fas fa-box-open text-4xl text-gray-400 dark:text-gray-400 mb-4"></i>
                <h3 className="text-xl font-bold text-gray-700 dark:text-gray-300">Nenhuma coleta solicitada</h3>
                <p className="text-gray-500 dark:text-gray-400 mt-2">Você ainda não cadastrou nenhum resíduo para coleta.</p>
            </Card>
        );
    }

    return (
        <Card className="max-w-3xl mx-auto">
            <h2 className="text-2xl font-bold mb-6 text-gray-800 dark:text-gray-100">Minhas Solicitações de Coleta</h2>
            <div className="overflow-x-auto">
                <table className="w-full text-left min-w-[600px]">
                    <thead>
                        <tr className="bg-gray-50 dark:bg-gray-900 text-gray-800 dark:text-gray-100">
                            <th className="p-3">Materiais</th>
                            <th className="p-3">Quantidade</th>
                            <th className="p-3">Endereço</th>
                            <th className="p-3">Status</th>
                        </tr>
                    </thead>
                    <tbody className="text-gray-800 dark:text-gray-100">
                        {coletas.map(c => (
                            <tr key={c.collection_id} className="border-b dark:border-gray-700 hover:bg-gray-50 dark:hover:bg-gray-900">
                                <td className="p-3">{c.materiais.join(', ')}</td>
                                <td className="p-3">{c.quantidade || 'N/D'}</td>
                                <td className="p-3">{c.address}</td>
                                <td className="p-3"><StatusBadge status={c.status} /></td>
                            </tr>
                        ))}
                    </tbody>
                </table>
            </div>
        </Card>
    );
};
