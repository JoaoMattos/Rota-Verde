// RELATÓRIOS
const Relatorios = ({ coletas }) => {

    // Função para extrair o valor em KG da string 'quantidade'
    const parseQuantidadeKg = (quantidadeStr) => {
        if (typeof quantidadeStr !== 'string' || !quantidadeStr.toLowerCase().includes('kg')) {
            // Ignora se não for string ou não for 'kg' (ex: "10 Tambores")
            return 0;
        }

        // Tenta encontrar o primeiro número (inteiro ou decimal) na string
        const matches = quantidadeStr.match(/(\d+(\.\d+)?)/);

        if (matches && matches[1]) {
            return parseFloat(matches[1]);
        }

        return 0;
    };

    // Calcula o total de KG apenas das coletas "Recolhidas"
    const totalRecolhidoKg = coletas
        .filter(c => c.status.toLowerCase() === 'recolhida')
        .reduce((total, coleta) => {
            return total + parseQuantidadeKg(coleta.quantidade);
        }, 0);

    return (
        <div>
            <h2 className="text-3xl font-bold mb-6 text-j-fg ">Relatórios</h2>
            <div className="grid grid-cols-1 md:grid-cols-3 gap-6 mb-6">
                <Card>
                    <h3 className="font-bold text-j-fg2 ">Total Recolhido (Mês)</h3>
                    <p className="text-3xl font-bold text-j-tint mt-2">{totalRecolhidoKg.toFixed(1)} kg</p>
                </Card>
                <Card>
                    <h3 className="font-bold text-j-fg2 ">Recolhas Realizadas</h3>
                    <p className="text-3xl font-bold text-j-blue mt-2">{coletas.filter(c => c.status.toLowerCase() === 'recolhida').length}</p>
                </Card>
                <Card>
                    <h3 className="font-bold text-j-fg2 ">Recolhas Pendentes</h3>
                    <p className="text-3xl font-bold text-j-warn mt-2">{coletas.filter(c => c.status.toLowerCase() === 'pendente').length}</p>
                </Card>
            </div>
            <Card>
                <h3 className="text-xl font-bold mb-4 text-j-fg ">Histórico de Todas as Recolhas</h3>
                <div className="overflow-x-auto">
                    <table className="w-full text-left min-w-[600px]">
                        <thead>
                            <tr className="bg-j-fill text-j-fg ">
                                <th className="p-3">Cliente / Empresa</th>
                                <th className="p-3">Estado</th>
                                <th className="p-3">Data Agendada</th>
                                <th className="p-3">Quantidade</th>
                            </tr>
                        </thead>
                        <tbody className="text-j-fg ">
                            {coletas.map(c => (
                                <tr key={c.collection_id} className="border-b hover:bg-j-fill ">
                                    <td className="p-3">{c.empresa || c.company_name}</td>
                                    <td className="p-3"><StatusBadge status={c.status} /></td>
                                    <td className="p-3">{c.scheduled_date ? new Date(c.scheduled_date).toLocaleDateString() : 'N/A'}</td>
                                    <td className="p-3">{c.quantidade || 'N/D'}</td>
                                </tr>
                            ))}
                        </tbody>
                    </table>
                </div>
            </Card>
        </div>
    );
};
