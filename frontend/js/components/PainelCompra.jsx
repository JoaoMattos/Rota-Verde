// ===================================================================
// PAINEL LATERAL DE COMPRA — Expande à direita do mapa
// Contém todo o fluxo: info, proposta, agendamento, entrega, financeiro
// ===================================================================
const PainelCompra = ({ isOpen, coleta, user, onClose, onUpdate }) => {
    const [etapaAtual, setEtapaAtual] = useState('info');
    const [notificacoes, setNotificacoes] = useState([]);
    const [isLoading, setIsLoading] = useState(false);
    const [error, setError] = useState('');

    // Proposta
    const [valorProposta, setValorProposta] = useState('');
    const [justificativa, setJustificativa] = useState('');

    // Agendamento
    const [disponibilidades, setDisponibilidades] = useState([]);
    const [selectedSlot, setSelectedSlot] = useState(null);

    // Entrega
    const [selectedTipo, setSelectedTipo] = useState(null);
    const [modeloPrecoTransporte, setModeloPrecoTransporte] = useState('fixo');
    const [valorFreteFixo, setValorFreteFixo] = useState('');

    useEffect(() => {
        if (isOpen && coleta) {
            determinarEtapa();
        }
    }, [isOpen, coleta]);

    const determinarEtapa = () => {
        if (!coleta) return;
        const isMyColeta = coleta.user_id === user.id;
        const isComprador = coleta.comprador_id === user.id;

        if (isMyColeta) {
            setEtapaAtual('minha-coleta');
        } else if (!coleta.comprador_id && coleta.status === 'Pendente') {
            setEtapaAtual('info');
        } else if (isComprador && coleta.status === 'Pendente') {
            setEtapaAtual('aguardando-resposta');
        } else if (isComprador && coleta.status === 'Agendada' && !coleta.tipo_logistica) {
            setEtapaAtual('entrega');
        } else if (isComprador && coleta.status === 'Agendada') {
            setEtapaAtual('aguardando-entrega');
        } else if (isComprador && coleta.status === 'Recolhida') {
            setEtapaAtual('concluida');
        } else {
            setEtapaAtual('info');
        }
    };

    const addNotificacao = (msg, type) => {
        setNotificacoes(prev => [{ id: Date.now(), msg, type }, ...prev].slice(0, 5));
    };

    // ==================== AÇÕES ====================

    const handleComprarFixo = async () => {
        setIsLoading(true);
        setError('');
        try {
            await fakeApi.aceitarPrecoFixo(coleta.collection_id);
            addNotificacao('Compra aceita! Escolha a data.', 'success');
            // Carregar disponibilidades
            const disp = await fakeApi.getDisponibilidades(coleta.collection_id);
            setDisponibilidades(disp.data || []);
            setEtapaAtual('agendamento');
            if (onUpdate) onUpdate();
        } catch (err) {
            setError(err.message);
            addNotificacao(err.message, 'error');
        } finally {
            setIsLoading(false);
        }
    };

    const handleEnviarProposta = async () => {
        if (!valorProposta || parseFloat(valorProposta) <= 0) {
            setError('Informe um valor válido');
            return;
        }
        setIsLoading(true);
        setError('');
        try {
            await fakeApi.enviarProposta(coleta.collection_id, parseFloat(valorProposta), justificativa);
            addNotificacao('Proposta enviada! Aguardando vendedor.', 'success');
            setEtapaAtual('aguardando-resposta');
            if (onUpdate) onUpdate();
        } catch (err) {
            setError(err.message);
            addNotificacao(err.message, 'error');
        } finally {
            setIsLoading(false);
        }
    };

    const handleAgendar = async () => {
        if (!selectedSlot) return;
        setIsLoading(true);
        setError('');
        try {
            const result = await fakeApi.agendarColeta(coleta.collection_id, selectedSlot.id);
            addNotificacao('Agendado com sucesso!', 'success');
            const tiposLogistica = result.agendamento?.tiposLogistica || ['retirada'];
            if (tiposLogistica.length === 1) {
                // Tipo único, definir automaticamente
                await fakeApi.definirLogistica(coleta.collection_id, tiposLogistica[0]);
                setEtapaAtual('aguardando-entrega');
            } else {
                setEtapaAtual('entrega');
            }
            if (onUpdate) onUpdate();
        } catch (err) {
            setError(err.message);
            addNotificacao(err.message, 'error');
        } finally {
            setIsLoading(false);
        }
    };

    const handleDefinirEntrega = async () => {
        if (!selectedTipo) return;
        setIsLoading(true);
        setError('');
        try {
            let modeloPT = undefined;
            let valorFT = undefined;
            if (selectedTipo === 'terceirizada') {
                modeloPT = modeloPrecoTransporte;
                if (modeloPrecoTransporte === 'fixo') {
                    if (!valorFreteFixo || parseFloat(valorFreteFixo) <= 0) {
                        setError('Informe o valor do frete');
                        setIsLoading(false);
                        return;
                    }
                    valorFT = parseFloat(valorFreteFixo);
                }
            }
            await fakeApi.definirLogistica(coleta.collection_id, selectedTipo, modeloPT, valorFT);
            addNotificacao('Tipo de entrega definido!', 'success');
            setEtapaAtual('aguardando-entrega');
            if (onUpdate) onUpdate();
        } catch (err) {
            setError(err.message);
            addNotificacao(err.message, 'error');
        } finally {
            setIsLoading(false);
        }
    };

    const handleFinalizar = async () => {
        setIsLoading(true);
        setError('');
        try {
            await fakeApi.finalizarEntrega(coleta.collection_id);
            addNotificacao('Compra finalizada!', 'success');
            setEtapaAtual('concluida');
            if (onUpdate) onUpdate();
        } catch (err) {
            setError(err.message);
            addNotificacao(err.message, 'error');
        } finally {
            setIsLoading(false);
        }
    };

    // ==================== HELPERS ====================

    const formatDate = (dateStr) => {
        const date = new Date(dateStr);
        return date.toLocaleDateString('pt-BR', { weekday: 'short', day: '2-digit', month: 'short' });
    };

    const formatTime = (timeStr) => {
        const date = new Date(timeStr);
        return date.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
    };

    if (!isOpen || !coleta) return null;

    return (
        <div className="fixed top-0 right-0 h-full w-full sm:w-[420px] bg-white shadow-2xl z-[1000] flex flex-col overflow-hidden border-l border-gray-200 animate-slide-in">
            {/* Header */}
            <div className="bg-green-600 text-white px-4 py-3 flex justify-between items-center flex-shrink-0">
                <h3 className="font-bold text-sm truncate">{coleta.empresa || 'Coleta'}</h3>
                <button onClick={onClose} className="text-white hover:text-green-200 text-xl">&times;</button>
            </div>

            {/* Notificações do processo */}
            {notificacoes.length > 0 && (
                <div className="bg-gray-50 border-b px-3 py-2 flex-shrink-0 max-h-24 overflow-y-auto">
                    {notificacoes.map(n => (
                        <div key={n.id} className={`text-xs px-2 py-1 rounded mb-1 ${n.type === 'success' ? 'bg-green-100 text-green-700' : n.type === 'error' ? 'bg-red-100 text-red-700' : 'bg-blue-100 text-blue-700'}`}>
                            {n.msg}
                        </div>
                    ))}
                </div>
            )}

            {/* Conteúdo scrollável */}
            <div className="flex-1 overflow-y-auto p-4">
                {error && <div className="bg-red-100 text-red-700 p-2 rounded text-xs mb-3">{error}</div>}

                {/* INFO — Detalhes do card + ações de compra */}
                {etapaAtual === 'info' && (
                    <div className="space-y-4">
                        <div className="space-y-2 text-sm">
                            <p className="text-gray-500 text-xs uppercase font-bold">Materiais</p>
                            <p className="text-gray-800">{coleta.materiais ? coleta.materiais.join(', ') : 'N/D'}</p>
                            <p className="text-gray-500 text-xs uppercase font-bold mt-3">Quantidade</p>
                            <p className="text-gray-800">{coleta.quantidade || 'N/D'}</p>
                            <p className="text-gray-500 text-xs uppercase font-bold mt-3">Endereço</p>
                            <p className="text-gray-800">{coleta.address || 'N/D'}</p>
                            {coleta.observacoes && (<><p className="text-gray-500 text-xs uppercase font-bold mt-3">Observações</p><p className="text-gray-800">{coleta.observacoes}</p></>)}
                            {coleta.formas_pagamento && (<><p className="text-gray-500 text-xs uppercase font-bold mt-3">Pagamento aceito</p><p className="text-gray-800">{(Array.isArray(coleta.formas_pagamento) ? coleta.formas_pagamento : []).map(f => f.toUpperCase()).join(', ')}</p></>)}
                        </div>

                        {/* Preço e ações */}
                        <div className="border-t pt-4">
                            {coleta.modelo_preco === 'fixo' && (
                                <div>
                                    <p className="text-2xl font-bold text-green-700 mb-3">R$ {Number(coleta.preco_sugerido || 0).toFixed(2).replace('.', ',')}</p>
                                    <button onClick={handleComprarFixo} disabled={isLoading} className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                                        {isLoading ? 'Processando...' : '🛒 Comprar'}
                                    </button>
                                </div>
                            )}
                            {coleta.modelo_preco === 'fixo_negociavel' && (
                                <div className="space-y-3">
                                    <p className="text-2xl font-bold text-green-700">R$ {Number(coleta.preco_sugerido || 0).toFixed(2).replace('.', ',')}</p>
                                    <p className="text-xs text-gray-500">Aceita outras propostas</p>
                                    <button onClick={handleComprarFixo} disabled={isLoading} className="w-full py-2.5 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400 text-sm">
                                        {isLoading ? 'Processando...' : '🛒 Comprar pelo preço'}
                                    </button>
                                    <div className="border-t pt-3">
                                        <p className="text-xs text-gray-500 mb-2">Ou faça uma proposta:</p>
                                        <input type="number" min="0" step="0.01" placeholder="Valor (R$)" value={valorProposta} onChange={e => setValorProposta(e.target.value)} className="w-full px-3 py-2 border rounded-lg text-sm mb-2" />
                                        <input type="text" placeholder="Justificativa (opcional)" value={justificativa} onChange={e => setJustificativa(e.target.value)} className="w-full px-3 py-2 border rounded-lg text-sm mb-2" />
                                        <button onClick={handleEnviarProposta} disabled={isLoading} className="w-full py-2.5 border border-blue-500 text-blue-600 font-semibold rounded-lg hover:bg-blue-50 text-sm">
                                            Enviar Proposta
                                        </button>
                                    </div>
                                </div>
                            )}
                            {coleta.modelo_preco === 'negociavel' && (
                                <div className="space-y-3">
                                    <p className="text-blue-600 font-medium"><i className="fas fa-gavel mr-1"></i> Preço negociável</p>
                                    <input type="number" min="0" step="0.01" placeholder="Sua proposta (R$)" value={valorProposta} onChange={e => setValorProposta(e.target.value)} className="w-full px-3 py-2 border rounded-lg text-sm" />
                                    <input type="text" placeholder="Justificativa (opcional)" value={justificativa} onChange={e => setJustificativa(e.target.value)} className="w-full px-3 py-2 border rounded-lg text-sm" />
                                    <button onClick={handleEnviarProposta} disabled={isLoading} className="w-full py-3 bg-blue-600 text-white font-semibold rounded-lg hover:bg-blue-700 disabled:bg-gray-400">
                                        {isLoading ? 'Enviando...' : 'Enviar Proposta'}
                                    </button>
                                </div>
                            )}
                        </div>
                    </div>
                )}

                {/* AGUARDANDO RESPOSTA */}
                {etapaAtual === 'aguardando-resposta' && (
                    <div className="text-center py-8">
                        <div className="w-16 h-16 bg-yellow-100 rounded-full flex items-center justify-center mx-auto mb-4">
                            <i className="fas fa-clock text-yellow-600 text-2xl"></i>
                        </div>
                        <h4 className="font-bold text-gray-800 mb-2">Proposta enviada</h4>
                        <p className="text-sm text-gray-500">Aguardando resposta do vendedor</p>
                    </div>
                )}

                {/* AGENDAMENTO */}
                {etapaAtual === 'agendamento' && (
                    <div className="space-y-4">
                        <h4 className="font-bold text-gray-800">Escolha a data e horário</h4>
                        {disponibilidades.length === 0 ? (
                            <p className="text-sm text-gray-500 text-center py-4">Nenhum horário disponível ainda.</p>
                        ) : (
                            <div className="space-y-2">
                                {disponibilidades.map(slot => {
                                    const tipos = Array.isArray(slot.tiposLogistica) ? slot.tiposLogistica : JSON.parse(slot.tiposLogistica || '["retirada"]');
                                    const isSelected = selectedSlot?.id === slot.id;
                                    return (
                                        <button key={slot.id} onClick={() => setSelectedSlot(slot)} className={`w-full p-3 border rounded-lg text-left text-sm ${isSelected ? 'border-green-500 bg-green-50' : 'hover:bg-gray-50'}`}>
                                            <div className="flex justify-between items-center">
                                                <span className="font-medium">{formatDate(slot.dia)} • {formatTime(slot.horaInicio)} - {formatTime(slot.horaFim)}</span>
                                            </div>
                                            <div className="flex gap-1 mt-1">
                                                {tipos.map(t => (<span key={t} className="text-xs bg-gray-100 px-2 py-0.5 rounded-full">{t === 'retirada' ? '🚗' : t === 'entrega_gerador' ? '📦' : '🚚'} {t === 'retirada' ? 'Retirada' : t === 'entrega_gerador' ? 'Entrega' : 'Transp.'}</span>))}
                                            </div>
                                        </button>
                                    );
                                })}
                            </div>
                        )}
                        {selectedSlot && (
                            <button onClick={handleAgendar} disabled={isLoading} className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                                {isLoading ? 'Agendando...' : 'Confirmar Agendamento'}
                            </button>
                        )}
                    </div>
                )}

                {/* ESCOLHA DE ENTREGA */}
                {etapaAtual === 'entrega' && (
                    <div className="space-y-4">
                        <h4 className="font-bold text-gray-800">Como deseja receber?</h4>
                        <div className="space-y-2">
                            {[{id: 'retirada', icon: '🚗', label: 'Retirada', desc: 'Eu busco'}, {id: 'entrega_gerador', icon: '📦', label: 'Vendedor entrega', desc: 'Ele traz'}, {id: 'terceirizada', icon: '🚚', label: 'Transportadora', desc: 'Terceiros'}].map(tipo => (
                                <button key={tipo.id} onClick={() => setSelectedTipo(tipo.id)} className={`w-full p-3 border rounded-lg text-left ${selectedTipo === tipo.id ? 'border-green-500 bg-green-50' : 'hover:bg-gray-50'}`}>
                                    <span className="text-lg mr-2">{tipo.icon}</span>
                                    <span className="font-medium text-sm">{tipo.label}</span>
                                    <span className="text-xs text-gray-500 ml-2">{tipo.desc}</span>
                                </button>
                            ))}
                        </div>
                        {selectedTipo === 'terceirizada' && (
                            <div className="border-t pt-3 space-y-2">
                                <label className="flex items-center gap-2 text-sm">
                                    <input type="radio" name="modeloFrete" checked={modeloPrecoTransporte === 'fixo'} onChange={() => setModeloPrecoTransporte('fixo')} /> Preço fixo
                                </label>
                                <label className="flex items-center gap-2 text-sm">
                                    <input type="radio" name="modeloFrete" checked={modeloPrecoTransporte === 'negociavel'} onChange={() => setModeloPrecoTransporte('negociavel')} /> Aceitar propostas
                                </label>
                                {modeloPrecoTransporte === 'fixo' && (
                                    <input type="number" min="0" step="0.01" placeholder="Valor frete (R$)" value={valorFreteFixo} onChange={e => setValorFreteFixo(e.target.value)} className="w-full px-3 py-2 border rounded-lg text-sm" />
                                )}
                            </div>
                        )}
                        {selectedTipo && (
                            <button onClick={handleDefinirEntrega} disabled={isLoading} className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                                {isLoading ? 'Processando...' : 'Confirmar'}
                            </button>
                        )}
                    </div>
                )}

                {/* AGUARDANDO ENTREGA */}
                {etapaAtual === 'aguardando-entrega' && (
                    <div className="space-y-4">
                        <div className="text-center py-4">
                            <div className="w-12 h-12 bg-blue-100 rounded-full flex items-center justify-center mx-auto mb-3">
                                <i className="fas fa-truck text-blue-600 text-xl"></i>
                            </div>
                            <h4 className="font-bold text-gray-800">Aguardando entrega</h4>
                            <p className="text-sm text-gray-500 mt-1">O material está a caminho ou pronto para retirada.</p>
                        </div>
                        <button onClick={handleFinalizar} disabled={isLoading} className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                            {isLoading ? 'Finalizando...' : '✅ Confirmar Recebimento'}
                        </button>
                    </div>
                )}

                {/* CONCLUÍDA */}
                {etapaAtual === 'concluida' && (
                    <div className="text-center py-6">
                        <div className="w-16 h-16 bg-green-100 rounded-full flex items-center justify-center mx-auto mb-4">
                            <i className="fas fa-check-circle text-green-600 text-3xl"></i>
                        </div>
                        <h4 className="font-bold text-gray-800 mb-2">Compra Concluída!</h4>
                        <p className="text-sm text-gray-500">Operação finalizada com sucesso.</p>
                    </div>
                )}

                {/* MINHA COLETA (sou o vendedor) */}
                {etapaAtual === 'minha-coleta' && (
                    <div className="space-y-3 text-sm">
                        <div className="bg-blue-50 p-3 rounded-lg text-center">
                            <p className="text-blue-700 font-medium">Este é seu card de venda</p>
                        </div>
                        <p><strong>Materiais:</strong> {coleta.materiais ? coleta.materiais.join(', ') : 'N/D'}</p>
                        <p><strong>Quantidade:</strong> {coleta.quantidade || 'N/D'}</p>
                        <p><strong>Status:</strong> {coleta.status}</p>
                    </div>
                )}
            </div>
        </div>
    );
};
