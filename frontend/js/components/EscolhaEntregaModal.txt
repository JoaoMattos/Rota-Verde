// ===================================================================
// MODAL DE ESCOLHA DE ENTREGA — Comprador define tipo de logística
// ===================================================================
const EscolhaEntregaModal = ({ isOpen, onClose, coletaId, tiposDisponiveis, onEntregaDefinida }) => {
    const [selectedTipo, setSelectedTipo] = useState(null);
    const [modeloPrecoTransporte, setModeloPrecoTransporte] = useState('fixo');
    const [valorFreteFixo, setValorFreteFixo] = useState('');
    const [isSubmitting, setIsSubmitting] = useState(false);
    const [error, setError] = useState('');

    const tiposInfo = {
        retirada: {
            icon: '🚗',
            label: 'Retirada',
            desc: 'Eu vou buscar no local do vendedor'
        },
        entrega_gerador: {
            icon: '📦',
            label: 'Entrega pelo vendedor',
            desc: 'O vendedor entrega no meu endereço'
        },
        terceirizada: {
            icon: '🚚',
            label: 'Transportadora',
            desc: 'Contratar empresa de transporte'
        }
    };

    const handleSubmit = async () => {
        if (!selectedTipo) return;
        setIsSubmitting(true);
        setError('');

        try {
            let modeloPT = undefined;
            let valorFT = undefined;

            if (selectedTipo === 'terceirizada') {
                modeloPT = modeloPrecoTransporte;
                if (modeloPrecoTransporte === 'fixo') {
                    if (!valorFreteFixo || parseFloat(valorFreteFixo) <= 0) {
                        setError('Informe um valor de frete válido');
                        setIsSubmitting(false);
                        return;
                    }
                    valorFT = parseFloat(valorFreteFixo);
                }
            }

            const result = await fakeApi.definirLogistica(coletaId, selectedTipo, modeloPT, valorFT);
            if (onEntregaDefinida) onEntregaDefinida(result);
            onClose();
        } catch (err) {
            setError(err.message);
        } finally {
            setIsSubmitting(false);
        }
    };

    if (!isOpen) return null;

    const tipos = (tiposDisponiveis || ['retirada', 'entrega_gerador', 'terceirizada'])
        .filter(t => tiposInfo[t]);

    return (
        <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-50 p-4">
            <div className="bg-white rounded-xl max-w-lg w-full max-h-[85vh] overflow-y-auto">
                <div className="p-6">
                    <div className="flex justify-between items-center mb-4">
                        <h3 className="text-xl font-bold text-gray-800">Como deseja receber?</h3>
                        <button onClick={onClose} className="text-gray-400 hover:text-gray-600 text-2xl">&times;</button>
                    </div>

                    <p className="text-sm text-gray-600 mb-6">
                        Escolha como o material será transportado até você.
                    </p>

                    {error && (
                        <div className="bg-red-100 text-red-700 p-3 rounded-lg mb-4 text-sm">{error}</div>
                    )}

                    {/* Opções de tipo de entrega */}
                    <div className="space-y-3 mb-6">
                        {tipos.map(tipo => {
                            const info = tiposInfo[tipo];
                            const isSelected = selectedTipo === tipo;

                            return (
                                <button
                                    key={tipo}
                                    onClick={() => setSelectedTipo(tipo)}
                                    className={`w-full p-4 border rounded-xl text-left transition-all ${
                                        isSelected
                                            ? 'border-green-500 bg-green-50 ring-2 ring-green-200'
                                            : 'border-gray-200 hover:border-green-300 hover:bg-gray-50'
                                    }`}
                                >
                                    <div className="flex items-center gap-3">
                                        <span className="text-2xl">{info.icon}</span>
                                        <div>
                                            <p className="font-semibold text-gray-800">{info.label}</p>
                                            <p className="text-sm text-gray-500">{info.desc}</p>
                                        </div>
                                    </div>
                                </button>
                            );
                        })}
                    </div>

                    {/* Sub-formulário para transportadora */}
                    {selectedTipo === 'terceirizada' && (
                        <div className="border-t pt-4 space-y-4">
                            <h4 className="font-semibold text-gray-700">Configuração do transporte</h4>

                            <div className="space-y-2">
                                <label className="flex items-center gap-3 p-3 border rounded-lg cursor-pointer hover:bg-gray-50">
                                    <input
                                        type="radio"
                                        name="modeloPreco"
                                        value="fixo"
                                        checked={modeloPrecoTransporte === 'fixo'}
                                        onChange={() => setModeloPrecoTransporte('fixo')}
                                        className="h-4 w-4 text-green-600"
                                    />
                                    <div>
                                        <p className="font-medium text-gray-800">Definir preço fixo</p>
                                        <p className="text-xs text-gray-500">Você define o valor. Transportadoras aceitam ou não.</p>
                                    </div>
                                </label>

                                <label className="flex items-center gap-3 p-3 border rounded-lg cursor-pointer hover:bg-gray-50">
                                    <input
                                        type="radio"
                                        name="modeloPreco"
                                        value="negociavel"
                                        checked={modeloPrecoTransporte === 'negociavel'}
                                        onChange={() => setModeloPrecoTransporte('negociavel')}
                                        className="h-4 w-4 text-green-600"
                                    />
                                    <div>
                                        <p className="font-medium text-gray-800">Aceitar propostas</p>
                                        <p className="text-xs text-gray-500">Transportadoras enviam propostas de preço. Você aceita ou recusa.</p>
                                    </div>
                                </label>
                            </div>

                            {modeloPrecoTransporte === 'fixo' && (
                                <div>
                                    <label className="block text-sm font-medium text-gray-700 mb-1">
                                        Valor do frete (R$)
                                    </label>
                                    <input
                                        type="number"
                                        min="0"
                                        step="0.01"
                                        placeholder="Ex: 50.00"
                                        value={valorFreteFixo}
                                        onChange={e => setValorFreteFixo(e.target.value)}
                                        className="w-full px-4 py-3 border rounded-lg focus:ring-2 focus:ring-green-200 focus:border-green-500"
                                    />
                                </div>
                            )}
                        </div>
                    )}

                    {/* Botão de confirmação */}
                    {selectedTipo && (
                        <div className="mt-6 pt-4 border-t">
                            <button
                                onClick={handleSubmit}
                                disabled={isSubmitting}
                                className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400 transition-colors"
                            >
                                {isSubmitting ? 'Processando...' : 'Confirmar tipo de entrega'}
                            </button>

                            {selectedTipo === 'terceirizada' && (
                                <p className="text-xs text-gray-500 text-center mt-2">
                                    Após confirmar, uma solicitação será criada para transportadoras da região.
                                </p>
                            )}
                        </div>
                    )}
                </div>
            </div>
        </div>
    );
};
