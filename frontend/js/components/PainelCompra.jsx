// ===================================================================
// CARD FLUTUANTE DE COMPRA — Flutua sobre o mapa e expande para o lado
// ===================================================================
const CardFlutuanteCompra = ({ coleta, user, fluxoEtapa, isExpanded, onExpandir, onFechar, onUpdate }) => {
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

    const isMyColeta = coleta.user_id === user.id;
    const isComprador = coleta.comprador_id === user.id;

    const addNotif = (msg, type) => {
        setNotificacoes(prev => [{ id: Date.now(), msg, type }, ...prev].slice(0, 3));
    };

    // ==================== AÇÕES ====================

    const handleComprarFixo = async () => {
        setIsLoading(true); setError('');
        try {
            await fakeApi.aceitarPrecoFixo(coleta.collection_id);
            addNotif('Compra aceita! Escolha a data.', 'success');
            const disp = await fakeApi.getDisponibilidades(coleta.collection_id);
            setDisponibilidades(disp.data || []);
            onExpandir('agendamento');
        } catch (err) { setError(err.message); addNotif(err.message, 'error'); }
        finally { setIsLoading(false); }
    };

    const handleEnviarProposta = async () => {
        if (!valorProposta || parseFloat(valorProposta) <= 0) { setError('Informe um valor'); return; }
        setIsLoading(true); setError('');
        try {
            await fakeApi.enviarProposta(coleta.collection_id, parseFloat(valorProposta), justificativa);
            addNotif('Proposta enviada!', 'success');
            onExpandir('aguardando');
        } catch (err) { setError(err.message); addNotif(err.message, 'error'); }
        finally { setIsLoading(false); }
    };

    const handleAgendar = async () => {
        if (!selectedSlot) return;
        setIsLoading(true); setError('');
        try {
            const result = await fakeApi.agendarColeta(coleta.collection_id, selectedSlot.id);
            addNotif('Agendado!', 'success');
            const tipos = result.agendamento?.tiposLogistica || ['retirada'];
            if (tipos.length === 1) {
                await fakeApi.definirLogistica(coleta.collection_id, tipos[0]);
                onExpandir('aguardando-entrega');
            } else {
                onExpandir('entrega');
            }
        } catch (err) { setError(err.message); addNotif(err.message, 'error'); }
        finally { setIsLoading(false); }
    };

    const handleDefinirEntrega = async () => {
        if (!selectedTipo) return;
        setIsLoading(true); setError('');
        try {
            let mpt = undefined, vf = undefined;
            if (selectedTipo === 'terceirizada') {
                mpt = modeloPrecoTransporte;
                if (modeloPrecoTransporte === 'fixo') {
                    if (!valorFreteFixo) { setError('Informe o valor'); setIsLoading(false); return; }
                    vf = parseFloat(valorFreteFixo);
                }
            }
            await fakeApi.definirLogistica(coleta.collection_id, selectedTipo, mpt, vf);
            addNotif('Entrega definida!', 'success');
            onExpandir('aguardando-entrega');
        } catch (err) { setError(err.message); addNotif(err.message, 'error'); }
        finally { setIsLoading(false); }
    };

    const handleFinalizar = async () => {
        setIsLoading(true); setError('');
        try {
            await fakeApi.finalizarEntrega(coleta.collection_id);
            addNotif('Compra finalizada!', 'success');
            onExpandir('concluida');
        } catch (err) { setError(err.message); addNotif(err.message, 'error'); }
        finally { setIsLoading(false); }
    };

    const formatDate = (d) => new Date(d).toLocaleDateString('pt-BR', { weekday: 'short', day: '2-digit', month: 'short' });
    const formatTime = (t) => new Date(t).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });

    return (
        <div className={`absolute top-4 left-4 z-[800] bg-white rounded-xl shadow-2xl border border-gray-200 overflow-hidden transition-all duration-300 ${isExpanded ? 'w-[680px] max-w-[90vw]' : 'w-[320px]'}`} style={{maxHeight: 'calc(100% - 32px)'}}>
            {/* Notificações no topo */}
            {notificacoes.length > 0 && (
                <div className="bg-gray-50 px-3 py-1.5 border-b">
                    {notificacoes.map(n => (
                        <div key={n.id} className={`text-xs px-2 py-0.5 rounded mb-0.5 ${n.type === 'success' ? 'bg-green-100 text-green-700' : 'bg-red-100 text-red-700'}`}>{n.msg}</div>
                    ))}
                </div>
            )}

            <div className={`flex ${isExpanded ? 'flex-row' : 'flex-col'} overflow-hidden`} style={{maxHeight: 'calc(100vh - 80px)'}}>
                {/* LADO ESQUERDO — Info do card (sempre visível) */}
                <div className={`${isExpanded ? 'w-[300px] border-r' : 'w-full'} overflow-y-auto p-4`}>
                    <div className="flex justify-between items-start mb-3">
                        <h3 className="font-bold text-green-700 text-sm">{coleta.empresa || coleta.company_name}</h3>
                        <button onClick={onFechar} className="text-gray-400 hover:text-gray-600 text-lg leading-none">&times;</button>
                    </div>
                    <div className="space-y-2 text-xs text-gray-600">
                        <p><span className="font-semibold text-gray-500 uppercase">Materiais</span><br/>{coleta.materiais ? coleta.materiais.join(', ') : 'N/D'}</p>
                        <p><span className="font-semibold text-gray-500 uppercase">Quantidade</span><br/>{coleta.quantidade || 'N/D'}</p>
                        <p><span className="font-semibold text-gray-500 uppercase">Endereço</span><br/>{coleta.address || 'N/D'}</p>
                        {coleta.observacoes && <p><span className="font-semibold text-gray-500 uppercase">Obs</span><br/>{coleta.observacoes}</p>}
                    </div>

                    {/* Ações de compra (quando não expandido) */}
                    {!isExpanded && !isMyColeta && (
                        <div className="mt-4 pt-3 border-t">
                            {error && <p className="text-xs text-red-600 mb-2">{error}</p>}
                            {(coleta.modelo_preco === 'fixo' || coleta.modelo_preco === 'fixo_negociavel') && (
                                <p className="text-xl font-bold text-green-700 mb-2">R$ {Number(coleta.preco_sugerido || 0).toFixed(2).replace('.', ',')}</p>
                            )}
                            {coleta.modelo_preco === 'fixo' && (
                                <button onClick={handleComprarFixo} disabled={isLoading} className="w-full py-2 bg-green-600 text-white text-sm font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                                    {isLoading ? '...' : '🛒 Comprar'}
                                </button>
                            )}
                            {coleta.modelo_preco === 'fixo_negociavel' && (
                                <div className="space-y-2">
                                    <button onClick={handleComprarFixo} disabled={isLoading} className="w-full py-2 bg-green-600 text-white text-sm font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">🛒 Comprar</button>
                                    <button onClick={() => onExpandir('proposta')} className="w-full py-2 border border-blue-500 text-blue-600 text-sm font-semibold rounded-lg hover:bg-blue-50">Fazer proposta</button>
                                </div>
                            )}
                            {coleta.modelo_preco === 'negociavel' && (
                                <button onClick={() => onExpandir('proposta')} className="w-full py-2 bg-blue-600 text-white text-sm font-semibold rounded-lg hover:bg-blue-700">Enviar Proposta</button>
                            )}
                        </div>
                    )}
                </div>

                {/* LADO DIREITO — Fluxo expandido */}
                {isExpanded && (
                    <div className="flex-1 overflow-y-auto p-4 bg-gray-50">
                        {error && <p className="text-xs text-red-600 mb-2 bg-red-50 p-2 rounded">{error}</p>}

                        {/* PROPOSTA */}
                        {fluxoEtapa === 'proposta' && (
                            <div className="space-y-3">
                                <h4 className="font-bold text-gray-800 text-sm">Enviar Proposta</h4>
                                <input type="number" min="0" step="0.01" placeholder="Valor (R$)" value={valorProposta} onChange={e => setValorProposta(e.target.value)} className="w-full px-3 py-2 border rounded-lg text-sm" />
                                <input type="text" placeholder="Justificativa (opcional)" value={justificativa} onChange={e => setJustificativa(e.target.value)} className="w-full px-3 py-2 border rounded-lg text-sm" />
                                <button onClick={handleEnviarProposta} disabled={isLoading} className="w-full py-2.5 bg-blue-600 text-white font-semibold rounded-lg text-sm hover:bg-blue-700 disabled:bg-gray-400">
                                    {isLoading ? 'Enviando...' : 'Enviar Proposta'}
                                </button>
                            </div>
                        )}

                        {/* AGUARDANDO */}
                        {fluxoEtapa === 'aguardando' && (
                            <div className="text-center py-8">
                                <i className="fas fa-clock text-yellow-500 text-3xl mb-3"></i>
                                <h4 className="font-bold text-gray-800">Aguardando vendedor</h4>
                                <p className="text-xs text-gray-500 mt-1">Você será notificado quando responder.</p>
                            </div>
                        )}

                        {/* AGENDAMENTO */}
                        {fluxoEtapa === 'agendamento' && (
                            <div className="space-y-3">
                                <h4 className="font-bold text-gray-800 text-sm">Escolha data e horário</h4>
                                {disponibilidades.length === 0 ? (
                                    <p className="text-xs text-gray-500 text-center py-4">Nenhum horário disponível.</p>
                                ) : (
                                    <div className="space-y-2 max-h-48 overflow-y-auto">
                                        {disponibilidades.map(slot => {
                                            const tipos = Array.isArray(slot.tiposLogistica) ? slot.tiposLogistica : JSON.parse(slot.tiposLogistica || '["retirada"]');
                                            return (
                                                <button key={slot.id} onClick={() => setSelectedSlot(slot)} className={`w-full p-2 border rounded-lg text-left text-xs ${selectedSlot?.id === slot.id ? 'border-green-500 bg-green-50' : 'hover:bg-white'}`}>
                                                    <span className="font-medium">{formatDate(slot.dia)} • {formatTime(slot.horaInicio)}-{formatTime(slot.horaFim)}</span>
                                                    <div className="flex gap-1 mt-1">{tipos.map(t => <span key={t} className="bg-white px-1.5 py-0.5 rounded text-[10px]">{t === 'retirada' ? '🚗' : t === 'entrega_gerador' ? '📦' : '🚚'}</span>)}</div>
                                                </button>
                                            );
                                        })}
                                    </div>
                                )}
                                {selectedSlot && <button onClick={handleAgendar} disabled={isLoading} className="w-full py-2.5 bg-green-600 text-white font-semibold rounded-lg text-sm disabled:bg-gray-400">{isLoading ? '...' : 'Confirmar'}</button>}
                            </div>
                        )}

                        {/* ENTREGA */}
                        {fluxoEtapa === 'entrega' && (
                            <div className="space-y-3">
                                <h4 className="font-bold text-gray-800 text-sm">Tipo de entrega</h4>
                                {[{id:'retirada',icon:'🚗',label:'Retirada'},{id:'entrega_gerador',icon:'📦',label:'Vendedor entrega'},{id:'terceirizada',icon:'🚚',label:'Transportadora'}].map(t => (
                                    <button key={t.id} onClick={() => setSelectedTipo(t.id)} className={`w-full p-2.5 border rounded-lg text-left text-sm ${selectedTipo === t.id ? 'border-green-500 bg-green-50' : 'hover:bg-white'}`}>
                                        {t.icon} {t.label}
                                    </button>
                                ))}
                                {selectedTipo === 'terceirizada' && (
                                    <div className="space-y-2 pl-2 border-l-2 border-green-200">
                                        <label className="flex items-center gap-2 text-xs"><input type="radio" name="mft" checked={modeloPrecoTransporte==='fixo'} onChange={()=>setModeloPrecoTransporte('fixo')} /> Preço fixo</label>
                                        <label className="flex items-center gap-2 text-xs"><input type="radio" name="mft" checked={modeloPrecoTransporte==='negociavel'} onChange={()=>setModeloPrecoTransporte('negociavel')} /> Aceitar propostas</label>
                                        {modeloPrecoTransporte === 'fixo' && <input type="number" placeholder="Valor frete" value={valorFreteFixo} onChange={e=>setValorFreteFixo(e.target.value)} className="w-full px-2 py-1.5 border rounded text-xs" />}
                                    </div>
                                )}
                                {selectedTipo && <button onClick={handleDefinirEntrega} disabled={isLoading} className="w-full py-2.5 bg-green-600 text-white font-semibold rounded-lg text-sm disabled:bg-gray-400">{isLoading ? '...' : 'Confirmar'}</button>}
                            </div>
                        )}

                        {/* AGUARDANDO ENTREGA */}
                        {fluxoEtapa === 'aguardando-entrega' && (
                            <div className="text-center py-6 space-y-3">
                                <i className="fas fa-truck text-blue-500 text-2xl"></i>
                                <h4 className="font-bold text-gray-800 text-sm">Aguardando entrega</h4>
                                <p className="text-xs text-gray-500">Material a caminho ou pronto para retirada.</p>
                                <button onClick={handleFinalizar} disabled={isLoading} className="w-full py-2.5 bg-green-600 text-white font-semibold rounded-lg text-sm disabled:bg-gray-400">{isLoading ? '...' : '✅ Confirmar Recebimento'}</button>
                            </div>
                        )}

                        {/* CONCLUÍDA */}
                        {fluxoEtapa === 'concluida' && (
                            <div className="text-center py-6">
                                <i className="fas fa-check-circle text-green-500 text-3xl mb-2"></i>
                                <h4 className="font-bold text-gray-800">Compra Concluída!</h4>
                                <p className="text-xs text-gray-500 mt-1">Operação finalizada.</p>
                            </div>
                        )}
                    </div>
                )}
            </div>
        </div>
    );
};
