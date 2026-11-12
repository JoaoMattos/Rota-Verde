// ===================================================================
// MODAL DE COMPRA CONCLUÍDA — Resumo da operação finalizada
// ===================================================================
const CompraConcluidaModal = ({ isOpen, onClose, coletaId, transacao, coleta, onEnviarMensagem, onVerCompras }) => {
    const [transacaoData, setTransacaoData] = useState(transacao || null);
    const [isLoading, setIsLoading] = useState(!transacao);

    useEffect(() => {
        if (isOpen && coletaId && !transacao) {
            setIsLoading(true);
            fakeApi.getTransacao(coletaId)
                .then(data => setTransacaoData(data))
                .catch(err => console.error('Erro ao buscar transação:', err.message))
                .finally(() => setIsLoading(false));
        }
    }, [isOpen, coletaId, transacao]);

    if (!isOpen) return null;

    const formatCurrency = (value) => {
        if (value === null || value === undefined) return '-';
        return `R$ ${Number(value).toFixed(2).replace('.', ',')}`;
    };

    const getTipoEntregaLabel = () => {
        if (!coleta) return '-';
        const map = {
            'retirada': '🚗 Retirada pelo comprador',
            'entrega_gerador': '📦 Entrega pelo vendedor',
            'terceirizada': '🚚 Transportadora'
        };
        return map[coleta.tipoLogistica] || coleta.tipoLogistica || '-';
    };

    return (
        <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-50 p-4">
            <div className="bg-white rounded-xl max-w-lg w-full max-h-[85vh] overflow-y-auto">
                <div className="p-6">
                    {/* Header com ícone de sucesso */}
                    <div className="text-center mb-6">
                        <div className="w-16 h-16 bg-green-100 rounded-full flex items-center justify-center mx-auto mb-3">
                            <span className="text-3xl">✅</span>
                        </div>
                        <h3 className="text-xl font-bold text-gray-800">Compra Concluída!</h3>
                        <p className="text-sm text-gray-500 mt-1">A entrega foi confirmada com sucesso.</p>
                    </div>

                    {isLoading ? (
                        <div className="text-center py-4 text-gray-500">Carregando resumo...</div>
                    ) : transacaoData ? (
                        <div className="space-y-4">
                            {/* Resumo da operação */}
                            <div className="bg-gray-50 rounded-lg p-4 space-y-3">
                                <h4 className="font-semibold text-gray-700 text-sm uppercase">Resumo da Operação</h4>

                                <div className="flex justify-between text-sm">
                                    <span className="text-gray-600">Valor da compra</span>
                                    <span className="font-medium">{formatCurrency(transacaoData.valorCompra)}</span>
                                </div>

                                <div className="flex justify-between text-sm">
                                    <span className="text-gray-600">Tipo de entrega</span>
                                    <span className="font-medium">{getTipoEntregaLabel()}</span>
                                </div>

                                {transacaoData.valorFrete && (
                                    <div className="flex justify-between text-sm">
                                        <span className="text-gray-600">Valor do frete</span>
                                        <span className="font-medium">{formatCurrency(transacaoData.valorFrete)}</span>
                                    </div>
                                )}

                                <hr className="border-gray-200" />

                                <div className="flex justify-between text-sm">
                                    <span className="text-gray-600">Taxa plataforma (comprador 2%)</span>
                                    <span className="text-orange-600">{formatCurrency(transacaoData.comissaoComprador)}</span>
                                </div>

                                <div className="flex justify-between text-sm">
                                    <span className="text-gray-600">Taxa plataforma (vendedor 2%)</span>
                                    <span className="text-orange-600">{formatCurrency(transacaoData.comissaoVendedor)}</span>
                                </div>

                                {transacaoData.comissaoTransporte && (
                                    <div className="flex justify-between text-sm">
                                        <span className="text-gray-600">Taxa plataforma (transporte 1%)</span>
                                        <span className="text-orange-600">{formatCurrency(transacaoData.comissaoTransporte)}</span>
                                    </div>
                                )}

                                <hr className="border-gray-200" />

                                <div className="flex justify-between font-semibold">
                                    <span className="text-gray-800">Total pago (comprador)</span>
                                    <span className="text-green-700">{formatCurrency(transacaoData.totalComprador)}</span>
                                </div>

                                <div className="flex justify-between font-semibold">
                                    <span className="text-gray-800">Líquido recebido (vendedor)</span>
                                    <span className="text-green-700">{formatCurrency(transacaoData.liquidoVendedor)}</span>
                                </div>
                            </div>

                            {/* Material info */}
                            {coleta && coleta.materiais && coleta.materiais.length > 0 && (
                                <div className="bg-blue-50 rounded-lg p-4">
                                    <h4 className="font-semibold text-gray-700 text-sm uppercase mb-2">Material</h4>
                                    <div className="text-sm text-gray-600">
                                        {coleta.materiais.map((m, i) => (
                                            <span key={i}>
                                                {m.descricao || m.categoria}
                                                {m.quantidadeRealKg && ` (${m.quantidadeRealKg} kg)`}
                                                {i < coleta.materiais.length - 1 && ', '}
                                            </span>
                                        ))}
                                    </div>
                                </div>
                            )}
                        </div>
                    ) : (
                        <div className="text-center py-4 text-gray-500">
                            Não foi possível carregar o resumo da transação.
                        </div>
                    )}

                    {/* Ações */}
                    <div className="mt-6 space-y-3">
                        <button
                            onClick={() => { if (onEnviarMensagem) onEnviarMensagem(coletaId); onClose(); }}
                            className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 transition-colors flex items-center justify-center gap-2"
                        >
                            <span>💬</span> Enviar mensagem ao vendedor
                        </button>

                        <button
                            onClick={() => { if (onVerCompras) onVerCompras(); onClose(); }}
                            className="w-full py-3 border border-gray-300 text-gray-700 font-semibold rounded-lg hover:bg-gray-50 transition-colors"
                        >
                            Ver minhas compras
                        </button>

                        <button
                            onClick={onClose}
                            className="w-full py-2 text-gray-500 text-sm hover:text-gray-700"
                        >
                            Fechar
                        </button>
                    </div>
                </div>
            </div>
        </div>
    );
};
