// ===================================================================
// CARD FLUTUANTE DE COMPRA
// Centralizado na tela (modal sobre o mapa)
// Visual igual ao QAS: fonte grande, espaçamento limpo, link de perfil
// Ao clicar ação → expande para o lado com animação
// ===================================================================
const CardFlutuanteCompra = ({ coleta, user, fluxoEtapa, isExpanded, onExpandir, onFechar, onUpdate }) => {
    const [notificacoes, setNotificacoes] = useState([]);
    const [isLoading, setIsLoading] = useState(false);
    const [error, setError] = useState('');
    const [showProfile, setShowProfile] = useState(false);

    // Proposta
    const [valorProposta, setValorProposta] = useState('');
    const [justificativa, setJustificativa] = useState('');

    // Agendamento
    const [disponibilidades, setDisponibilidades] = useState([]);
    const [carregandoJanelas, setCarregandoJanelas] = useState(false);
    const [erroJanelas, setErroJanelas] = useState('');
    const [selectedSlot, setSelectedSlot] = useState(null);

    // Entrega
    const [selectedTipo, setSelectedTipo] = useState(null);
    const [modeloPrecoTransporte, setModeloPrecoTransporte] = useState('fixo');
    const [valorFreteFixo, setValorFreteFixo] = useState('');

    // Carrega as janelas sempre que a etapa de agendamento estiver ativa.
    //
    // Antes isso só acontecia dentro do clique de compra. Bastava recarregar a
    // página, ou reabrir uma coleta já em negociação, para a lista vir vazia e a
    // tela afirmar que o vendedor não cadastrou horários — mesmo havendo.
    useEffect(() => {
        if (fluxoEtapa !== 'agendamento' || !coleta.collection_id) return;
        let cancelado = false;
        setCarregandoJanelas(true);
        setErroJanelas('');
        fakeApi.getDisponibilidades(coleta.collection_id)
            .then(resp => { if (!cancelado) setDisponibilidades(resp.data || []); })
            .catch(err => {
                if (cancelado) return;
                // Falha de rede não pode se disfarçar de "vendedor não cadastrou".
                setErroJanelas(err.message || 'Não foi possível carregar os horários.');
                setDisponibilidades([]);
            })
            .finally(() => { if (!cancelado) setCarregandoJanelas(false); });
        return () => { cancelado = true; };
    }, [fluxoEtapa, coleta.collection_id]);

    const isMyColeta = coleta.user_id === user.id;
    // O que fecha a coleta e ter comprador definido, nao o status.
    //
    // Exigir status 'Pendente' tirava as acoes de todo mundo assim que UMA
    // proposta chegava, porque a primeira proposta ja move a coleta para
    // 'negociando'. Mas propostas em aberto nao fecham negocio: varios
    // compradores devem poder concorrer, e o vendedor escolhe entre eles pelo
    // motivo que quiser, inclusive a localizacao.
    const disponivelParaCompra =
        !coleta.comprador_id && !['Recolhida', 'Cancelada'].includes(coleta.status);

    const addNotif = (msg, type) => {
        setNotificacoes(prev => [{ id: Date.now(), msg, type }, ...prev].slice(0, 3));
    };

    // ==================== AÇÕES ====================

    const handleComprarFixo = async () => {
        // Sem esta confirmacao o clique fechava negocio na hora, e nao havia
        // como voltar atras: reabrir o card mostrava tudo desabilitado, o que
        // parecia defeito quando era a compra ja efetivada.
        const valor = Number(coleta.preco_sugerido || 0)
            .toFixed(2).replace('.', ',');
        const ok = window.confirm(
            `Comprar por R$ ${valor}?

` +
            'O valor anunciado é aceito na hora e a coleta fica reservada para você.',
        );
        if (!ok) return;

        setIsLoading(true); setError('');
        try {
            await fakeApi.aceitarPrecoFixo(coleta.collection_id);
            addNotif('Compra confirmada pelo preço anunciado. Escolha a data da coleta.', 'success');
            if (onUpdate) onUpdate();
            onExpandir('agendamento');
        } catch (err) {
            setError(err.message || 'Erro ao comprar');
            addNotif(err.message || 'Erro', 'error');
        } finally { setIsLoading(false); }
    };

    const handleEnviarProposta = async () => {
        if (!valorProposta || parseFloat(valorProposta) <= 0) { setError('Informe um valor válido'); return; }
        setIsLoading(true); setError('');
        try {
            await fakeApi.enviarProposta(coleta.collection_id, parseFloat(valorProposta), justificativa);
            addNotif('Proposta enviada. Aguarde a resposta do vendedor.', 'success');
            if (onUpdate) onUpdate();
            onExpandir('aguardando');
        } catch (err) {
            setError(err.message || 'Erro');
            addNotif(err.message || 'Erro', 'error');
        } finally { setIsLoading(false); }
    };

    const handleAgendar = async () => {
        if (!selectedSlot) return;
        setIsLoading(true); setError('');
        try {
            const result = await fakeApi.agendarColeta(coleta.collection_id, selectedSlot.id);
            addNotif('Coleta agendada. O vendedor foi notificado.', 'success');
            if (onUpdate) onUpdate();
            const tipos = result.agendamento?.tiposLogistica || ['retirada'];
            if (tipos.length === 1) {
                await fakeApi.definirLogistica(coleta.collection_id, tipos[0]);
                onExpandir('aguardando-entrega');
            } else { onExpandir('entrega'); }
        } catch (err) {
            setError(err.message || 'Erro');
            addNotif(err.message || 'Erro', 'error');
        } finally { setIsLoading(false); }
    };

    const handleDefinirEntrega = async () => {
        if (!selectedTipo) return;
        setIsLoading(true); setError('');
        try {
            let mpt = undefined, vf = undefined;
            if (selectedTipo === 'terceirizada') {
                mpt = modeloPrecoTransporte;
                if (modeloPrecoTransporte === 'fixo') {
                    if (!valorFreteFixo) { setError('Informe o valor do frete'); setIsLoading(false); return; }
                    vf = parseFloat(valorFreteFixo);
                }
            }
            await fakeApi.definirLogistica(coleta.collection_id, selectedTipo, mpt, vf);
            addNotif('Modalidade de entrega definida.', 'success');
            onExpandir('aguardando-entrega');
        } catch (err) {
            setError(err.message || 'Erro');
            addNotif(err.message || 'Erro', 'error');
        } finally { setIsLoading(false); }
    };

    const handleFinalizar = async () => {
        setIsLoading(true); setError('');
        try {
            await fakeApi.finalizarEntrega(coleta.collection_id);
            addNotif('Recebimento confirmado. Operação concluída.', 'success');
            if (onUpdate) onUpdate();
            onExpandir('concluida');
        } catch (err) {
            setError(err.message || 'Erro');
            addNotif(err.message || 'Erro', 'error');
        } finally { setIsLoading(false); }
    };

    const handleViewProfile = () => {
        // Disparar evento global para abrir perfil (usado pelo App.jsx via setProfileUserId)
        if (window.__setProfileUserId) {
            window.__setProfileUserId(coleta.user_id);
        }
    };

    const formatDate = (d) => new Date(d).toLocaleDateString('pt-BR', { weekday: 'short', day: '2-digit', month: 'short' });
    const formatTime = (t) => new Date(t).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });

    return (
        <div className="absolute inset-0 z-[800] flex items-center justify-center" onClick={(e) => { if (e.target === e.currentTarget) onFechar(); }}>
            {/* Overlay */}
            <div className="absolute inset-0 bg-black bg-opacity-20 pointer-events-none"></div>

            {/* Card */}
            <div className={`relative bg-white rounded-xl shadow-2xl border border-gray-200 overflow-hidden transition-all duration-300 ease-in-out ${isExpanded ? 'w-[720px] max-w-[95vw]' : 'w-[380px]'}`} style={{maxHeight: 'calc(100vh - 100px)'}}>

                {/* Notificações */}
                {notificacoes.length > 0 && (
                    <div className="bg-gray-50 px-4 py-2 border-b">
                        {notificacoes.map(n => (
                            <div key={n.id} className={`text-xs px-3 py-1 rounded mb-1 ${n.type === 'success' ? 'bg-green-100 text-green-700' : 'bg-red-100 text-red-700'}`}>{n.msg}</div>
                        ))}
                    </div>
                )}

                <div className={`flex ${isExpanded ? 'flex-row' : 'flex-col'} overflow-hidden`} style={{maxHeight: 'calc(100vh - 120px)'}}>
                    {/* LADO ESQUERDO — Info (estilo QAS) */}
                    <div className={`${isExpanded ? 'w-[350px] border-r' : 'w-full'} overflow-y-auto`}>
                        {/* Foto placeholder */}
                        <div className="w-full h-28 bg-gradient-to-r from-green-50 to-green-100 flex items-center justify-center">
                            <i className="fas fa-recycle text-green-400 text-3xl"></i>
                            <span className="ml-2 text-sm text-green-600">Foto do local de coleta</span>
                        </div>

                        <div className="p-4">
                            {/* Nome + link perfil + fechar */}
                            <div className="flex justify-between items-start mb-1">
                                <h3 className="profile-link inline-flex items-center gap-1.5 text-lg font-bold text-green-700 cursor-pointer hover:bg-green-50 rounded-md px-1 py-0.5 -ml-1 transition-all" onClick={handleViewProfile}>
                                    <span>{coleta.empresa || coleta.company_name}</span>
                                    <i className="fas fa-arrow-up-right-from-square text-xs opacity-60"></i>
                                </h3>
                                <button onClick={onFechar} className="text-gray-400 hover:text-gray-600 text-xl leading-none ml-2">&times;</button>
                            </div>

                            <p className="text-sm text-gray-600 mb-4 border-b pb-4">Contato: {coleta.cliente || coleta.empresa}</p>

                            {/* Campos no estilo QAS */}
                            <div className="space-y-3">
                                <div>
                                    <p className="text-xs font-bold text-gray-500 uppercase tracking-wide">Materiais</p>
                                    <p className="text-sm text-gray-800 mt-0.5">{coleta.materiais ? coleta.materiais.join(', ') : 'N/D'}</p>
                                </div>
                                <div>
                                    <p className="text-xs font-bold text-gray-500 uppercase tracking-wide">Quantidade Aproximada</p>
                                    <p className="text-sm text-gray-800 mt-0.5">{coleta.quantidade || 'N/D'}</p>
                                </div>
                                <div>
                                    <p className="text-xs font-bold text-gray-500 uppercase tracking-wide">Endereço</p>
                                    <p className="text-sm text-gray-800 mt-0.5">{coleta.address || 'N/D'}</p>
                                </div>
                                {/* O valor fica aqui, e nao junto dos botoes: no bloco de
                                    acoes ele sumia assim que o painel expandia para o
                                    agendamento, justo quando o comprador mais precisa ve-lo. */}
                                {coleta.preco_sugerido && (
                                    <div>
                                        <p className="text-xs font-bold text-gray-500 uppercase tracking-wide">
                                            {coleta.preco_final ? 'Valor acordado' : 'Valor anunciado'}
                                        </p>
                                        <p className="text-xl font-bold text-green-700 mt-0.5">
                                            R$ {Number(coleta.preco_final || coleta.preco_sugerido).toFixed(2).replace('.', ',')}
                                        </p>
                                    </div>
                                )}
                                {coleta.observacoes && (
                                    <div>
                                        <p className="text-xs font-bold text-gray-500 uppercase tracking-wide">Observações</p>
                                        <p className="text-sm text-gray-800 mt-0.5">{coleta.observacoes}</p>
                                    </div>
                                )}
                            </div>

                            {/* AÇÕES (quando não expandido e não é minha coleta) */}
                            {!isExpanded && !isMyColeta && disponivelParaCompra && (
                                <div className="mt-5 pt-4 border-t">
                                    {error && <p className="text-xs text-red-600 mb-3 bg-red-50 p-2 rounded">{error}</p>}

                                    {coleta.modelo_preco === 'fixo' && (
                                        <button onClick={handleComprarFixo} disabled={isLoading} className="w-full py-3 bg-green-600 text-white text-base font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400 transition-colors">
                                            {isLoading ? 'Processando...' : '🛒 Comprar Coleta'}
                                        </button>
                                    )}

                                    {coleta.modelo_preco === 'fixo_negociavel' && (
                                        <div className="space-y-2">
                                            <button onClick={handleComprarFixo} disabled={isLoading} className="w-full py-3 bg-green-600 text-white text-base font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400 transition-colors">
                                                {isLoading ? 'Processando...' : '🛒 Comprar por R$ ' + Number(coleta.preco_sugerido || 0).toFixed(2).replace('.', ',')}
                                            </button>
                                            <button onClick={() => onExpandir('proposta')} className="w-full py-3 border border-blue-500 text-blue-600 text-base font-semibold rounded-lg hover:bg-blue-50 transition-colors">
                                                💬 Fazer outra proposta
                                            </button>
                                        </div>
                                    )}

                                    {coleta.modelo_preco === 'negociavel' && (
                                        <button onClick={() => onExpandir('proposta')} className="w-full py-3 bg-blue-600 text-white text-base font-semibold rounded-lg hover:bg-blue-700 transition-colors">
                                            💬 Enviar Proposta
                                        </button>
                                    )}

                                    {!coleta.modelo_preco && (
                                        <button onClick={() => onExpandir('proposta')} className="w-full py-3 bg-green-600 text-white text-base font-semibold rounded-lg hover:bg-green-700 transition-colors">
                                            🛒 Comprar Coleta
                                        </button>
                                    )}
                                </div>
                            )}

                            {/* Dono: revisão */}
                            {!isExpanded && isMyColeta && (
                                <div className="mt-5 pt-4 border-t">
                                    <div className="text-center py-3 px-4 bg-gray-50 border border-gray-200 rounded-lg">
                                        <p className="text-sm text-gray-600 font-medium"><i className="fas fa-eye mr-1"></i> Sua coleta</p>
                                        <p className="text-xs text-gray-400 mt-1">Visível para compradores no mapa</p>
                                    </div>
                                </div>
                            )}
                        </div>
                    </div>

                    {/* LADO DIREITO — Fluxo expandido */}
                    {isExpanded && (
                        <div className="flex-1 overflow-y-auto p-5 bg-gray-50">
                            {error && <p className="text-xs text-red-600 mb-3 bg-red-50 p-2 rounded">{error}</p>}

                            {fluxoEtapa === 'proposta' && (
                                <div className="space-y-4">
                                    <h4 className="font-bold text-gray-800">Enviar Proposta</h4>
                                    <p className="text-sm text-gray-500">Informe o valor que deseja pagar por esta coleta.</p>
                                    <input type="number" min="0" step="0.01" placeholder="Valor (R$)" value={valorProposta} onChange={e => setValorProposta(e.target.value)} className="w-full px-4 py-3 border rounded-lg text-sm" />
                                    <input type="text" placeholder="Justificativa (opcional)" value={justificativa} onChange={e => setJustificativa(e.target.value)} className="w-full px-4 py-3 border rounded-lg text-sm" />
                                    <button onClick={handleEnviarProposta} disabled={isLoading} className="w-full py-3 bg-blue-600 text-white font-semibold rounded-lg hover:bg-blue-700 disabled:bg-gray-400">
                                        {isLoading ? 'Enviando...' : 'Enviar Proposta'}
                                    </button>
                                </div>
                            )}

                            {fluxoEtapa === 'aguardando' && (
                                <div className="text-center py-10">
                                    <i className="fas fa-clock text-yellow-500 text-4xl mb-3"></i>
                                    <h4 className="font-bold text-gray-800 text-lg">Aguardando vendedor</h4>
                                    <p className="text-sm text-gray-500 mt-2">Você será notificado quando o vendedor responder.</p>
                                </div>
                            )}

                            {fluxoEtapa === 'agendamento' && (
                                <div className="space-y-4">
                                    <h4 className="font-bold text-gray-800">Escolha data e horário</h4>
                                    {carregandoJanelas ? (
                                        <div className="text-center py-8">
                                            <i className="fas fa-spinner fa-spin text-gray-300 text-3xl mb-3"></i>
                                            <p className="text-sm text-gray-500">Carregando horários...</p>
                                        </div>
                                    ) : erroJanelas ? (
                                        <div className="text-center py-8">
                                            <i className="fas fa-triangle-exclamation text-red-300 text-3xl mb-3"></i>
                                            <p className="text-sm text-red-600">{erroJanelas}</p>
                                            <p className="text-xs text-gray-400 mt-1">Tente novamente em instantes.</p>
                                        </div>
                                    ) : disponibilidades.length === 0 ? (
                                        <div className="text-center py-8">
                                            <i className="fas fa-calendar-times text-gray-300 text-3xl mb-3"></i>
                                            <p className="text-sm text-gray-500">Nenhum horário disponível.</p>
                                            <p className="text-xs text-gray-400 mt-1">O vendedor precisa cadastrar disponibilidades.</p>
                                        </div>
                                    ) : (
                                        <div className="space-y-2 max-h-52 overflow-y-auto">
                                            {disponibilidades.map(slot => {
                                                const tipos = Array.isArray(slot.tiposLogistica) ? slot.tiposLogistica : JSON.parse(slot.tiposLogistica || '["retirada"]');
                                                return (
                                                    <button key={slot.id} onClick={() => setSelectedSlot(slot)} className={`w-full p-3 border rounded-lg text-left text-sm ${selectedSlot?.id === slot.id ? 'border-green-500 bg-green-50' : 'hover:bg-white border-gray-200'}`}>
                                                        <span className="font-medium">{formatDate(slot.dia)} • {formatTime(slot.horaInicio)} - {formatTime(slot.horaFim)}</span>
                                                        <div className="flex gap-1 mt-1">{tipos.map(t => <span key={t} className="bg-white border px-2 py-0.5 rounded text-xs">{t === 'retirada' ? '🚗 Retirada' : t === 'entrega_gerador' ? '📦 Entrega' : '🚚 Transportadora'}</span>)}</div>
                                                    </button>
                                                );
                                            })}
                                        </div>
                                    )}
                                    {selectedSlot && <button onClick={handleAgendar} disabled={isLoading} className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg disabled:bg-gray-400">{isLoading ? 'Agendando...' : 'Confirmar Agendamento'}</button>}
                                </div>
                            )}

                            {fluxoEtapa === 'entrega' && (
                                <div className="space-y-4">
                                    <h4 className="font-bold text-gray-800">Tipo de entrega</h4>
                                    {[{id:'retirada',icon:'🚗',label:'Eu retiro',desc:'Você vai até o local buscar'},{id:'entrega_gerador',icon:'📦',label:'Vendedor entrega',desc:'O vendedor traz até você'},{id:'terceirizada',icon:'🚚',label:'Transportadora',desc:'Contratar transporte'}].map(t => (
                                        <button key={t.id} onClick={() => setSelectedTipo(t.id)} className={`w-full p-4 border rounded-lg text-left ${selectedTipo === t.id ? 'border-green-500 bg-green-50' : 'hover:bg-white border-gray-200'}`}>
                                            <span className="font-medium text-sm">{t.icon} {t.label}</span>
                                            <p className="text-xs text-gray-500 mt-0.5">{t.desc}</p>
                                        </button>
                                    ))}
                                    {selectedTipo === 'terceirizada' && (
                                        <div className="space-y-2 pl-4 border-l-2 border-green-200">
                                            <label className="flex items-center gap-2 text-sm cursor-pointer"><input type="radio" name="mft" checked={modeloPrecoTransporte==='fixo'} onChange={()=>setModeloPrecoTransporte('fixo')} /> Preço fixo</label>
                                            <label className="flex items-center gap-2 text-sm cursor-pointer"><input type="radio" name="mft" checked={modeloPrecoTransporte==='negociavel'} onChange={()=>setModeloPrecoTransporte('negociavel')} /> Aceitar propostas</label>
                                            {modeloPrecoTransporte === 'fixo' && <input type="number" placeholder="Valor frete (R$)" value={valorFreteFixo} onChange={e=>setValorFreteFixo(e.target.value)} className="w-full px-4 py-3 border rounded-lg text-sm" />}
                                        </div>
                                    )}
                                    {selectedTipo && <button onClick={handleDefinirEntrega} disabled={isLoading} className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg disabled:bg-gray-400">{isLoading ? '...' : 'Confirmar'}</button>}
                                </div>
                            )}

                            {/* A confirmacao de recebimento NAO mora aqui.
                                Ela pertence a "Minhas Compras", na aba Em
                                Transito, onde o comprador anexa a evidencia.
                                No card do mapa ela aparecia antes de a entrega
                                sequer comecar. */}
                            {fluxoEtapa === 'aguardando-entrega' && (
                                <div className="text-center py-8 space-y-4">
                                    <i className="fas fa-truck text-blue-500 text-3xl"></i>
                                    <h4 className="font-bold text-gray-800">Aguardando entrega</h4>
                                    <p className="text-sm text-gray-500">Material a caminho ou pronto para retirada.</p>
                                    <p className="text-xs text-gray-500 mt-2">
                                        Quando receber o material, confirme em <strong>Minhas Compras</strong>,
                                        na aba Em Trânsito, anexando a foto do que chegou.
                                    </p>
                                </div>
                            )}

                            {fluxoEtapa === 'concluida' && (
                                <div className="text-center py-8">
                                    <i className="fas fa-check-circle text-green-500 text-4xl mb-3"></i>
                                    <h4 className="font-bold text-gray-800 text-lg">Compra Concluída!</h4>
                                    <p className="text-sm text-gray-500 mt-2">Operação finalizada com sucesso.</p>
                                </div>
                            )}
                        </div>
                    )}
                </div>
            </div>
        </div>
    );
};
