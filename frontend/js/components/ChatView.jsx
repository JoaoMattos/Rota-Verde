// ============================
// COMPONENTE DE CHAT
// ============================

// A lista de conversas vem com o status cru do banco. Mostrar 'em_transito' na
// tela seria vazar nome de coluna para o usuário.
const ROTULO_STATUS_CONVERSA = {
    disponivel: 'Pendente',
    negociando: 'Negociando',
    agendada: 'Agendada',
    em_transito: 'Em Trânsito',
    finalizada: 'Recolhida',
    cancelada: 'Cancelada'
};

// 'participante' é quem escreveu na conversa e depois perdeu o vínculo com a
// coleta. O servidor não sabe qual papel essa pessoa tinha, e a tela também não
// pode inventar um.
const ROTULO_PAPEL_CONVERSA = {
    gerador: 'VENDA',
    comprador: 'COMPRADOR',
    transportadora: 'TRANSPORTE',
    participante: 'HISTÓRICO'
};

const ESTILO_PAPEL_CONVERSA = {
    gerador: 'bg-purple-100 text-purple-700',
    comprador: 'bg-blue-100 text-blue-700',
    transportadora: 'bg-amber-100 text-amber-700',
    participante: 'bg-gray-100 text-gray-600'
};

const ChatView = ({ currentUser, initialCollectionId }) => {
    const [conversas, setConversas] = useState([]);
    const [isLoadingConversas, setIsLoadingConversas] = useState(true);
    const [erroConversas, setErroConversas] = useState('');
    const [selectedCollectionId, setSelectedCollectionId] = useState(initialCollectionId || null);
    const [messages, setMessages] = useState([]);
    const [newMessageText, setNewMessageText] = useState('');
    const [isLoadingMessages, setIsLoadingMessages] = useState(false);
    const messagesEndRef = useRef(null);

    // A lista sai do servidor, e não das coletas carregadas na tela: a conversa
    // pode existir sem coleta em andamento, e pode até não ter mensagem nenhuma
    // — que é o caso de quem acabou de concluir a compra e pediu para falar com
    // o vendedor.
    const carregarConversas = () => {
        return fakeApi.getConversas()
            .then(resposta => {
                const lista = Array.isArray(resposta) ? resposta : ((resposta && resposta.data) || []);
                setConversas(lista);
                setErroConversas('');
            })
            .catch(err => {
                setErroConversas(err.message || 'Não foi possível carregar as conversas.');
            })
            .finally(() => setIsLoadingConversas(false));
    };

    useEffect(() => {
        carregarConversas();
    }, []);

    // Se o initialCollectionId mudar por fora (novo clique de Aprovar, ou a
    // pergunta da compra concluída), reseta o selecionado
    useEffect(() => {
        if (initialCollectionId) {
            setSelectedCollectionId(initialCollectionId);
        }
    }, [initialCollectionId]);

    useEffect(() => {
        if (!selectedCollectionId) {
            setMessages([]);
            return;
        }

        setIsLoadingMessages(true);
        fakeApi.getMessages(selectedCollectionId)
            .then(setMessages)
            .finally(() => {
                setIsLoadingMessages(false);
                // Quem apaga o selo "Novo" e zera o contador é o próprio GET de
                // mensagens, no servidor. Sem recarregar a lista aqui, o aviso
                // continuaria na tela avisando de algo que já foi lido.
                carregarConversas();
            });
    }, [selectedCollectionId]);

    useEffect(() => {
        messagesEndRef.current?.scrollIntoView({ behavior: 'smooth' });
    }, [messages]);

    const conversaSelecionada = conversas.find(c => c.coletaId === selectedCollectionId) || null;

    const nomeDasOutrasPartes = (conversa) => {
        const partes = (conversa && conversa.outrasPartes) || [];
        if (partes.length === 0) return `Coleta #${conversa ? conversa.coletaId : ''}`;
        return partes.length > 1
            ? `${partes[0].nomeCompleto} +${partes.length - 1}`
            : partes[0].nomeCompleto;
    };

    const avatarDaConversa = (conversa) => {
        const partes = (conversa && conversa.outrasPartes) || [];
        return partes.length > 0 ? partes[0].avatarUrl : null;
    };

    const previaDaConversa = (conversa) => {
        if (!conversa.ultimaMensagem) return 'Nenhuma mensagem ainda';
        const minha = conversa.ultimaMensagem.remetenteId === currentUser.id;
        return `${minha ? 'Você: ' : ''}${conversa.ultimaMensagem.texto}`;
    };

    // Conversa de ontem com hora e sem data confunde; conversa de hoje com data
    // completa ocupa espaço à toa.
    const formatMomentoLista = (isoString) => {
        if (!isoString) return '';
        const d = new Date(isoString);
        if (isNaN(d.getTime())) return '';
        const hoje = new Date();
        const mesmoDia = d.getDate() === hoje.getDate() &&
            d.getMonth() === hoje.getMonth() &&
            d.getFullYear() === hoje.getFullYear();
        return mesmoDia
            ? d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })
            : d.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' });
    };

    // A camada de API entrega a mensagem sem o id de quem escreveu quando o
    // backend não o envia; aí o nome é o único critério que sobra para saber de
    // que lado a bolha fica.
    const mensagemEhMinha = (m) => {
        if (m.sender_id !== undefined && m.sender_id !== null) {
            return m.sender_id === currentUser.id;
        }
        return m.sender_role === currentUser.full_name || m.sender_role === currentUser.role;
    };

    const handleSendMessage = (e) => {
        e.preventDefault();
        if (!newMessageText.trim() || !selectedCollectionId) return;

        fakeApi.sendMessage(selectedCollectionId, currentUser.full_name || currentUser.role, newMessageText)
            .then(newMsg => {
                // Marca o autor na hora: a resposta do envio não traz o
                // remetente, e sem isso a bolha recém-enviada apareceria do lado
                // de quem recebe.
                setMessages(anteriores => [...anteriores, { ...newMsg, sender_id: currentUser.id }]);
                setNewMessageText('');
                // A prévia da lista precisa refletir o que acabou de ser dito.
                carregarConversas();
            });
    };

    const formatTime = (isoString) => {
        try {
            const d = new Date(isoString);
            if (isNaN(d.getTime())) return isoString;
            return d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
        } catch (e) {
            return isoString;
        }
    };

    return (
        <div className="flex flex-col md:flex-row h-full gap-4">
            <Card className="w-full md:w-1/3 flex flex-col h-[70vh] p-0 overflow-hidden">
                <div className="p-4 border-b bg-gray-50 flex items-center">
                    <i className="fas fa-list mr-2 text-gray-500"></i>
                    <h3 className="font-bold text-gray-700">Conversas</h3>
                </div>
                <div className="flex-1 overflow-y-auto">
                    {isLoadingConversas ? (
                        <p className="p-4 text-center text-gray-500 text-sm">Carregando conversas...</p>
                    ) : erroConversas ? (
                        <div className="p-4 text-center text-sm">
                            <p className="text-red-600 mb-2">{erroConversas}</p>
                            <button
                                onClick={() => { setIsLoadingConversas(true); carregarConversas(); }}
                                className="text-green-700 font-semibold hover:underline"
                            >
                                Tentar de novo
                            </button>
                        </div>
                    ) : conversas.length === 0 ? (
                        <p className="p-4 text-center text-gray-500 text-sm">Nenhuma conversa ainda. Elas aparecem aqui quando você compra, vende ou transporta um resíduo.</p>
                    ) : (
                        conversas.map(conversa => (
                            <div
                                key={conversa.coletaId}
                                onClick={() => setSelectedCollectionId(conversa.coletaId)}
                                className={`p-4 border-b cursor-pointer hover:bg-gray-100 ${selectedCollectionId === conversa.coletaId ? 'bg-green-50 border-l-4 border-l-green-500' : ''}`}
                            >
                                <div className="flex items-start justify-between gap-2">
                                    <div className="font-semibold text-gray-800 flex items-center gap-2 min-w-0">
                                        <span className="truncate">{nomeDasOutrasPartes(conversa)}</span>
                                        {conversa.novo && (
                                            <span className="shrink-0 bg-green-600 text-white px-1.5 py-0.5 rounded text-[10px] font-bold">Novo</span>
                                        )}
                                    </div>
                                    <div className="flex items-center gap-2 shrink-0">
                                        <span className="text-[10px] text-gray-400">
                                            {formatMomentoLista(conversa.ultimaMensagem && conversa.ultimaMensagem.criadoEm)}
                                        </span>
                                        {conversa.naoLidas > 0 && (
                                            <span className="bg-red-500 text-white min-w-[20px] h-5 px-1.5 rounded-full text-[10px] font-bold flex items-center justify-center">
                                                {conversa.naoLidas > 99 ? '99+' : conversa.naoLidas}
                                            </span>
                                        )}
                                    </div>
                                </div>

                                <div className="text-xs text-gray-600 mt-1 flex items-center gap-2 min-w-0">
                                    <span className={`shrink-0 px-1.5 py-0.5 rounded text-[10px] font-bold ${ESTILO_PAPEL_CONVERSA[conversa.papel] || ESTILO_PAPEL_CONVERSA.participante}`}>
                                        {ROTULO_PAPEL_CONVERSA[conversa.papel] || conversa.papel}
                                    </span>
                                    <span className="truncate">{conversa.resumoMaterial}</span>
                                </div>

                                <p className={`text-xs mt-1 truncate ${conversa.naoLidas > 0 ? 'text-gray-800 font-medium' : 'text-gray-500'}`}>
                                    {previaDaConversa(conversa)}
                                </p>

                                <div className="text-[10px] text-gray-400 mt-1">
                                    Coleta #{conversa.coletaId} · {ROTULO_STATUS_CONVERSA[conversa.statusColeta] || conversa.statusColeta}
                                </div>
                            </div>
                        ))
                    )}
                </div>
            </Card>

            <Card className="w-full md:w-2/3 flex flex-col h-[70vh] p-0 overflow-hidden relative">
                {!selectedCollectionId ? (
                    <div className="flex-1 flex flex-col items-center justify-center text-gray-400">
                        <i className="fas fa-comments text-5xl mb-4"></i>
                        <p>Selecione uma conversa para começar</p>
                    </div>
                ) : (
                    <>
                        <div className="p-4 border-b flex justify-between items-center bg-gray-50">
                            <div className="flex items-center min-w-0">
                                <div className="w-10 h-10 rounded-full bg-gray-300 flex items-center justify-center mr-3 overflow-hidden shrink-0">
                                    {avatarDaConversa(conversaSelecionada) ? (
                                        <img src={avatarDaConversa(conversaSelecionada)} alt="" className="w-full h-full object-cover" />
                                    ) : (
                                        <i className="fas fa-user text-white"></i>
                                    )}
                                </div>
                                <div className="min-w-0">
                                    <h3 className="font-bold text-gray-800 text-lg leading-tight truncate">
                                        {conversaSelecionada ? nomeDasOutrasPartes(conversaSelecionada) : `Coleta #${selectedCollectionId}`}
                                    </h3>
                                    <p className="text-xs text-gray-500 truncate">
                                        Coleta #{selectedCollectionId}
                                        {conversaSelecionada ? ` · ${conversaSelecionada.resumoMaterial}` : ''}
                                    </p>
                                </div>
                            </div>
                            {conversaSelecionada && conversaSelecionada.statusColeta && (
                                <StatusBadge status={ROTULO_STATUS_CONVERSA[conversaSelecionada.statusColeta] || conversaSelecionada.statusColeta} />
                            )}
                        </div>
                        <div className="flex-1 p-4 overflow-y-auto bg-gray-100 flex flex-col space-y-3">
                            {isLoadingMessages ? (
                                <p className="text-center text-gray-500">Carregando...</p>
                            ) : messages.length === 0 ? (
                                <p className="text-center text-gray-500 text-sm">Envie uma mensagem para iniciar o chat.</p>
                            ) : (
                                messages.map(m => {
                                    const isMe = mensagemEhMinha(m);
                                    return (
                                        <div key={m.id} className={`flex ${isMe ? 'justify-end' : 'justify-start'}`}>
                                            <div className={`max-w-[70%] p-3 rounded-lg shadow-sm ${isMe ? 'bg-green-600 text-white rounded-br-none' : 'bg-white text-gray-800 rounded-bl-none'}`}>
                                                {!isMe && (
                                                    <span className="text-[10px] font-bold text-gray-500 block mb-1">{m.sender_role}</span>
                                                )}
                                                <p className="text-sm break-words">{m.text}</p>
                                                <span className={`text-[10px] block mt-1 text-right ${isMe ? 'text-green-200' : 'text-gray-400'}`}>
                                                    {formatTime(m.timestamp)}
                                                </span>
                                            </div>
                                        </div>
                                    );
                                })
                            )}
                            <div ref={messagesEndRef} />
                        </div>
                        <div className="p-3 bg-white border-t">
                            <form onSubmit={handleSendMessage} className="flex gap-2">
                                <input
                                    type="text"
                                    className="flex-1 px-4 py-2 border rounded-full focus:outline-none focus:border-green-500 bg-gray-50 text-sm"
                                    placeholder="Escreva sua mensagem..."
                                    value={newMessageText}
                                    onChange={(e) => setNewMessageText(e.target.value)}
                                />
                                <button
                                    type="submit"
                                    className="bg-green-600 text-white w-10 h-10 rounded-full flex items-center justify-center hover:bg-green-700 transition"
                                    disabled={!newMessageText.trim()}
                                >
                                    <i className="fas fa-paper-plane"></i>
                                </button>
                            </form>
                        </div>
                    </>
                )}
            </Card>
        </div>
    );
};
