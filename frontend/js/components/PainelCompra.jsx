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
    // A modalidade escolhida junto com o horario. Zera ao trocar de
    // janela, porque a janela nova pode nao oferecer a mesma opcao.
    const [tipoEscolhido, setTipoEscolhido] = useState(null);

    // A escolha do tipo de transporte nao mora mais aqui. Ela so faz sentido
    // depois que o vendedor aceita a compra, e acontece em Minhas Compras,
    // colada no pagamento — e o pagamento depende do frete que ela define.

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

    // Os tipos que a janela escolhida oferece, já normalizados: a coluna é
    // JSON e volta como array ou como string, conforme a idade do registro.
    const tiposDoSlot = (slot) => {
        if (!slot) return [];
        const tipos = parseLista(slot.tiposLogistica);
        // Janela antiga pode ter a coluna nula; retirada e o padrao do schema.
        return tipos.length ? tipos : ['retirada'];
    };

    const handleAgendar = async () => {
        if (!selectedSlot) return;
        setIsLoading(true); setError('');
        try {
            // A modalidade vai JUNTO com a data. Antes a escolha do transporte
            // só acontecia depois do aceite do vendedor, numa segunda tela — e
            // o comprador, que já tinha escolhido aqui, era perguntado de novo.
            const tipos = tiposDoSlot(selectedSlot);
            const escolhido = tipoEscolhido && tipos.indexOf(tipoEscolhido) >= 0
                ? tipoEscolhido
                : (tipos.length === 1 ? tipos[0] : null);
            await fakeApi.agendarColeta(coleta.collection_id, selectedSlot.id, escolhido);
            addNotif('Data enviada. Aguardando o vendedor aceitar a compra.', 'success');
            if (onUpdate) onUpdate();
            // Depois de agendar a bola e sempre do vendedor. Aqui antes se
            // chamava definirLogistica quando havia uma modalidade so, mas o
            // aceite do vendedor deixa a coleta em 'negociando' e
            // definirLogistica exige 'agendada': a acao dava certo e o
            // comprador via uma mensagem de erro no fim dela.
            onExpandir('aguardando-entrega');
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
    const formatReais = (v) => Number(v || 0).toFixed(2).replace('.', ',');

    // As modalidades chegam como lista, mas o backend guarda JSON e em algum
    // ponto da cadeia elas ja vieram como texto. Aceitar os dois evita a tela
    // quebrar por causa do formato.
    const parseLista = (valor) => {
        if (Array.isArray(valor)) return valor;
        if (typeof valor === 'string') { try { return JSON.parse(valor); } catch (e) { return []; } }
        return [];
    };

    const modalidades = parseLista(coleta.modalidades_entrega);
    const temFrete = coleta.preco_frete !== null && coleta.preco_frete !== undefined && coleta.preco_frete !== '';

    // O comprador precisa saber do frete ANTES de comprar: ele muda o total e a
    // escolha da modalidade so acontece depois, em Minhas Compras.
    const ROTULO_MODALIDADE = {
        retirada: { icone: '🚗', titulo: 'Você retira no local', detalhe: 'Sem frete.' },
        entrega_gerador: { icone: '📦', titulo: 'O vendedor entrega', detalhe: 'O frete acima entra no total.' },
        terceirizada: { icone: '🚚', titulo: 'Transportadora', detalhe: 'O frete acima entra no total.' }
    };

    return (
        <div className="absolute inset-0 z-[800] flex items-center justify-center" onClick={(e) => { if (e.target === e.currentTarget) onFechar(); }}>
            {/* Overlay */}
            <div className="absolute inset-0 bg-black bg-opacity-20 pointer-events-none"></div>

            {/* Card */}
            <div className={`relative bg-white dark:bg-gray-800 rounded-xl shadow-2xl border border-gray-200 dark:border-gray-700 overflow-hidden transition-all duration-300 ease-in-out ${isExpanded ? 'w-[720px] max-w-[95vw]' : 'w-[380px]'}`} style={{maxHeight: 'calc(100vh - 100px)'}}>

                {/* Notificações */}
                {notificacoes.length > 0 && (
                    <div className="bg-gray-50 dark:bg-gray-900 px-4 py-2 border-b">
                        {notificacoes.map(n => (
                            <div key={n.id} className={`text-xs px-3 py-1 rounded mb-1 ${n.type === 'success' ? 'bg-green-100 dark:bg-green-900 text-green-700 dark:text-green-300' : 'bg-red-100 dark:bg-red-900 text-red-700 dark:text-red-300'}`}>{n.msg}</div>
                        ))}
                    </div>
                )}

                <div className={`flex ${isExpanded ? 'flex-row' : 'flex-col'} overflow-hidden`} style={{maxHeight: 'calc(100vh - 120px)'}}>
                    {/* LADO ESQUERDO — Info (estilo QAS) */}
                    <div className={`${isExpanded ? 'w-[350px] border-r' : 'w-full'} overflow-y-auto`}>
                        {/* Foto placeholder */}
                        <div className="w-full h-28 bg-gradient-to-r from-green-50 to-green-100 dark:from-green-950 dark:to-green-900 flex items-center justify-center">
                            <i className="fas fa-recycle text-green-400 text-3xl"></i>
                            <span className="ml-2 text-sm text-green-600 dark:text-green-300">Foto do local de coleta</span>
                        </div>

                        <div className="p-4">
                            {/* Nome + link perfil + fechar */}
                            <div className="flex justify-between items-start mb-1">
                                <h3 className="profile-link inline-flex items-center gap-1.5 text-lg font-bold text-green-700 dark:text-green-300 cursor-pointer hover:bg-green-50 rounded-md px-1 py-0.5 -ml-1 transition-all" onClick={handleViewProfile}>
                                    <span>{coleta.empresa || coleta.company_name}</span>
                                    <i className="fas fa-arrow-up-right-from-square text-xs opacity-60"></i>
                                </h3>
                                <button onClick={onFechar} className="text-gray-400 dark:text-gray-500 hover:text-gray-600 text-xl leading-none ml-2">&times;</button>
                            </div>

                            <p className="text-sm text-gray-600 dark:text-gray-300 mb-4 border-b pb-4">Contato: {coleta.cliente || coleta.empresa}</p>

                            {/* Campos no estilo QAS */}
                            <div className="space-y-3">
                                <div>
                                    <p className="text-xs font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wide">Materiais</p>
                                    <p className="text-sm text-gray-800 dark:text-gray-100 mt-0.5">{coleta.materiais ? coleta.materiais.join(', ') : 'N/D'}</p>
                                </div>
                                <div>
                                    <p className="text-xs font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wide">Quantidade Aproximada</p>
                                    <p className="text-sm text-gray-800 dark:text-gray-100 mt-0.5">{coleta.quantidade || 'N/D'}</p>
                                </div>
                                <div>
                                    <p className="text-xs font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wide">Endereço</p>
                                    <p className="text-sm text-gray-800 dark:text-gray-100 mt-0.5">{coleta.address || 'N/D'}</p>
                                </div>
                                {/* O valor fica aqui, e nao junto dos botoes: no bloco de
                                    acoes ele sumia assim que o painel expandia para o
                                    agendamento, justo quando o comprador mais precisa ve-lo. */}
                                {coleta.preco_sugerido && (
                                    <div>
                                        <p className="text-xs font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wide">
                                            {coleta.preco_final ? 'Valor acordado' : 'Valor anunciado'}
                                        </p>
                                        <p className="text-xl font-bold text-green-700 dark:text-green-300 mt-0.5">
                                            R$ {formatReais(coleta.preco_final || coleta.preco_sugerido)}
                                        </p>
                                    </div>
                                )}
                                {temFrete && (
                                    <div>
                                        <p className="text-xs font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wide">Frete</p>
                                        <p className="text-base font-bold text-gray-800 dark:text-gray-100 mt-0.5">
                                            R$ {formatReais(coleta.preco_frete)}
                                        </p>
                                        <p className="text-xs text-gray-500 dark:text-gray-400 mt-0.5">
                                            Valor definido pelo vendedor. Só é cobrado se o material for
                                            entregue ou transportado.
                                        </p>
                                    </div>
                                )}
                                {modalidades.length > 0 && (
                                    <div>
                                        <p className="text-xs font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wide">Como o material sai</p>
                                        <div className="space-y-1 mt-1">
                                            {modalidades.map(m => {
                                                const r = ROTULO_MODALIDADE[m];
                                                if (!r) return null;
                                                return (
                                                    <div key={m} className="text-sm text-gray-800 dark:text-gray-100">
                                                        <span className="font-medium">{r.icone} {r.titulo}</span>
                                                        <span className="text-xs text-gray-500 dark:text-gray-400 ml-1">{r.detalhe}</span>
                                                    </div>
                                                );
                                            })}
                                        </div>
                                        <p className="text-xs text-gray-400 dark:text-gray-500 mt-1">
                                            Você escolhe entre estas opções depois que o vendedor aceitar a compra.
                                        </p>
                                    </div>
                                )}
                                {coleta.observacoes && (
                                    <div>
                                        <p className="text-xs font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wide">Observações</p>
                                        <p className="text-sm text-gray-800 dark:text-gray-100 mt-0.5">{coleta.observacoes}</p>
                                    </div>
                                )}
                            </div>

                            {/* AÇÕES (quando não expandido e não é minha coleta) */}
                            {!isExpanded && !isMyColeta && disponivelParaCompra && (
                                <div className="mt-5 pt-4 border-t">
                                    {error && <p className="text-xs text-red-600 dark:text-red-400 mb-3 bg-red-50 dark:bg-red-950 p-2 rounded">{error}</p>}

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
                                            <button onClick={() => onExpandir('proposta')} className="w-full py-3 border border-blue-500 text-blue-600 dark:text-blue-400 text-base font-semibold rounded-lg hover:bg-blue-50 transition-colors">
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
                                    <div className="text-center py-3 px-4 bg-gray-50 dark:bg-gray-900 border border-gray-200 dark:border-gray-700 rounded-lg">
                                        <p className="text-sm text-gray-600 dark:text-gray-300 font-medium"><i className="fas fa-eye mr-1"></i> Sua coleta</p>
                                        <p className="text-xs text-gray-400 dark:text-gray-500 mt-1">Visível para compradores no mapa</p>
                                    </div>
                                </div>
                            )}
                        </div>
                    </div>

                    {/* LADO DIREITO — Fluxo expandido */}
                    {isExpanded && (
                        <div className="flex-1 overflow-y-auto p-5 bg-gray-50 dark:bg-gray-900">
                            {error && <p className="text-xs text-red-600 dark:text-red-400 mb-3 bg-red-50 dark:bg-red-950 p-2 rounded">{error}</p>}

                            {fluxoEtapa === 'proposta' && (
                                <div className="space-y-4">
                                    <h4 className="font-bold text-gray-800 dark:text-gray-100">Enviar Proposta</h4>
                                    <p className="text-sm text-gray-500 dark:text-gray-400">Informe o valor que deseja pagar por esta coleta.</p>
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
                                    <h4 className="font-bold text-gray-800 dark:text-gray-100 text-lg">Aguardando vendedor</h4>
                                    <p className="text-sm text-gray-500 dark:text-gray-400 mt-2">Você será notificado quando o vendedor responder.</p>
                                </div>
                            )}

                            {fluxoEtapa === 'agendamento' && (
                                <div className="space-y-4">
                                    <h4 className="font-bold text-gray-800 dark:text-gray-100">Escolha data e horário</h4>
                                    {carregandoJanelas ? (
                                        <div className="text-center py-8">
                                            <i className="fas fa-spinner fa-spin text-gray-300 text-3xl mb-3"></i>
                                            <p className="text-sm text-gray-500 dark:text-gray-400">Carregando horários...</p>
                                        </div>
                                    ) : erroJanelas ? (
                                        <div className="text-center py-8">
                                            <i className="fas fa-triangle-exclamation text-red-300 text-3xl mb-3"></i>
                                            <p className="text-sm text-red-600 dark:text-red-400">{erroJanelas}</p>
                                            <p className="text-xs text-gray-400 dark:text-gray-500 mt-1">Tente novamente em instantes.</p>
                                        </div>
                                    ) : disponibilidades.length === 0 ? (
                                        <div className="text-center py-8">
                                            <i className="fas fa-calendar-times text-gray-300 text-3xl mb-3"></i>
                                            <p className="text-sm text-gray-500 dark:text-gray-400">Nenhum horário disponível.</p>
                                            <p className="text-xs text-gray-400 dark:text-gray-500 mt-1">O vendedor precisa cadastrar disponibilidades.</p>
                                        </div>
                                    ) : (
                                        <div className="space-y-2 max-h-52 overflow-y-auto">
                                            {disponibilidades.map(slot => {
                                                const tipos = Array.isArray(slot.tiposLogistica) ? slot.tiposLogistica : JSON.parse(slot.tiposLogistica || '["retirada"]');
                                                return (
                                                    <button key={slot.id} onClick={() => { setSelectedSlot(slot); setTipoEscolhido(null); }} className={`w-full p-3 border rounded-lg text-left text-sm ${selectedSlot?.id === slot.id ? 'border-green-500 bg-green-50 dark:bg-green-950' : 'hover:bg-white dark:hover:bg-gray-700 border-gray-200 dark:border-gray-700'}`}>
                                                        <span className="font-medium">{formatDate(slot.dia)} • {formatTime(slot.horaInicio)} - {formatTime(slot.horaFim)}</span>
                                                        <div className="flex gap-1 mt-1">{tipos.map(t => <span key={t} className="bg-white dark:bg-gray-800 border px-2 py-0.5 rounded text-xs">{t === 'retirada' ? '🚗 Retirada' : t === 'entrega_gerador' ? '📦 Entrega' : '🚚 Transportadora'}</span>)}</div>
                                                    </button>
                                                );
                                            })}
                                        </div>
                                    )}
                                    {/* A modalidade é escolhida AQUI, junto com
                                        o horário, e vai com ele. Quando a janela
                                        oferece uma só, não há pergunta: mostrar
                                        um seletor de opção única é fabricar
                                        trabalho para o usuário. */}
                                    {selectedSlot && tiposDoSlot(selectedSlot).length > 1 && (
                                        <div className="mt-3">
                                            <p className="text-xs font-semibold text-gray-600 dark:text-gray-300 mb-1">Como o material sai?</p>
                                            <div className="space-y-1">
                                                {tiposDoSlot(selectedSlot).map(t => (
                                                    <button
                                                        key={t}
                                                        onClick={() => setTipoEscolhido(t)}
                                                        className={`w-full p-2 border rounded-lg text-left text-sm ${tipoEscolhido === t ? 'border-green-500 bg-green-50 dark:bg-green-950 dark:bg-green-900 dark:border-green-600' : 'border-gray-200 dark:border-gray-700 hover:bg-white dark:hover:bg-gray-700'}`}
                                                    >
                                                        {ROTULO_MODALIDADE[t] ? ROTULO_MODALIDADE[t].icone + ' ' + ROTULO_MODALIDADE[t].titulo : t}
                                                        {ROTULO_MODALIDADE[t] && <span className="block text-xs text-gray-500 dark:text-gray-400">{ROTULO_MODALIDADE[t].detalhe}</span>}
                                                    </button>
                                                ))}
                                            </div>
                                        </div>
                                    )}

                                    {selectedSlot && (
                                        <button
                                            onClick={handleAgendar}
                                            disabled={isLoading || (tiposDoSlot(selectedSlot).length > 1 && !tipoEscolhido)}
                                            className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg disabled:bg-gray-400 mt-3"
                                        >
                                            {isLoading ? 'Agendando...' : 'Confirmar Agendamento'}
                                        </button>
                                    )}
                                </div>
                            )}

                            {/* A escolha do transporte e a confirmacao de
                                recebimento NAO moram aqui. As duas pertencem a
                                "Minhas Compras": o transporte porque so pode ser
                                escolhido depois do aceite do vendedor e define o
                                que o comprador paga; o recebimento porque exige a
                                foto anexada e o pagamento ja em custodia. */}
                            {fluxoEtapa === 'aguardando-entrega' && (
                                <div className="text-center py-8 space-y-4">
                                    <i className="fas fa-hourglass-half text-yellow-500 text-3xl"></i>
                                    <h4 className="font-bold text-gray-800 dark:text-gray-100">Aguardando o vendedor</h4>
                                    <p className="text-sm text-gray-500 dark:text-gray-400">
                                        Ele ainda precisa aceitar a compra na data que você escolheu.
                                    </p>
                                    <p className="text-xs text-gray-500 dark:text-gray-400 mt-2">
                                        Assim que ele aceitar, você escolhe o transporte e faz o
                                        pagamento em <span className="font-semibold">Minhas Compras</span>.
                                        O transporte só começa depois do pagamento.
                                    </p>
                                </div>
                            )}
                        </div>
                    )}
                </div>
            </div>
        </div>
    );
};
