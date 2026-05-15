// ============================
// COMPONENTE DE CHAT
// ============================

const ChatView = ({ coletas, currentUser, onNavigate, initialCollectionId }) => {
    const [selectedCollectionId, setSelectedCollectionId] = useState(initialCollectionId || null);
    const [messages, setMessages] = useState([]);
    const [newMessageText, setNewMessageText] = useState('');
    const [isLoadingMessages, setIsLoadingMessages] = useState(false);
    const messagesEndRef = useRef(null);

    // Se o initialCollectionId mudar por fora (novo clique de Aprovar), reseta o selecionado
    useEffect(() => {
        if (initialCollectionId) {
            setSelectedCollectionId(initialCollectionId);
        }
    }, [initialCollectionId]);

    const validColetas = (() => {
        // Coletas onde o usuário participa (como gerador, comprador, ou cooperativa)
        let result = [];

        if (currentUser.role === 'Pessoa Fisica') {
            // Coletas do próprio usuário (como gerador) que estão em andamento
            result = coletas.filter(c =>
                (c.user_id === currentUser.id || c.comprador_id === currentUser.id) &&
                (c.status === 'Agendada' || c.status === 'Recolhida' || c.status === 'Em Trânsito')
            );
        } else {
            result = coletas.filter(c =>
                (c.status === 'Agendada' || c.status === 'Recolhida' || c.status === 'Em Trânsito') &&
                (c.company_id === currentUser.company_id || c.company_id === null || c.comprador_id === currentUser.id)
            );
        }

        return result;
    })();

    useEffect(() => {
        if (selectedCollectionId) {
            setIsLoadingMessages(true);
            fakeApi.getMessages(selectedCollectionId)
                .then(setMessages)
                .finally(() => setIsLoadingMessages(false));
        } else {
            setMessages([]);
        }
    }, [selectedCollectionId]);

    useEffect(() => {
        messagesEndRef.current?.scrollIntoView({ behavior: 'smooth' });
    }, [messages]);

    const handleSendMessage = (e) => {
        e.preventDefault();
        if (!newMessageText.trim() || !selectedCollectionId) return;

        fakeApi.sendMessage(selectedCollectionId, currentUser.role, newMessageText)
            .then(newMsg => {
                setMessages([...messages, newMsg]);
                setNewMessageText('');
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
                    <h3 className="font-bold text-gray-700">Conversas Ativas</h3>
                </div>
                <div className="flex-1 overflow-y-auto">
                    {validColetas.length === 0 ? (
                        <p className="p-4 text-center text-gray-500 text-sm">Nenhuma conversa disponível. Aguarde uma coleta ser aprovada.</p>
                    ) : (
                        validColetas.map(c => (
                            <div
                                key={c.collection_id}
                                onClick={() => setSelectedCollectionId(c.collection_id)}
                                className={`p-4 border-b cursor-pointer hover:bg-gray-100 ${selectedCollectionId === c.collection_id ? 'bg-green-50 border-l-4 border-l-green-500' : ''}`}
                            >
                                <div className="font-semibold text-gray-800 flex items-center gap-2">
                                    {currentUser.role === 'Pessoa Fisica' ? c.empresa || c.company_name : c.cliente}
                                    {c.comprador_id === currentUser.id && (
                                        <span className="bg-blue-100 text-blue-700 px-1.5 py-0.5 rounded text-[10px] font-bold">COMPRADOR</span>
                                    )}
                                    {c.comprador_id && c.comprador_id !== currentUser.id && c.user_id === currentUser.id && (
                                        <span className="bg-purple-100 text-purple-700 px-1.5 py-0.5 rounded text-[10px] font-bold">VENDA</span>
                                    )}
                                </div>
                                <div className="text-xs text-gray-500 flex justify-between mt-1">
                                    <span>Coleta #{c.collection_id}</span>
                                    <StatusBadge status={c.status} />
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
                            {(() => {
                                const activeCol = validColetas.find(c => c.collection_id === selectedCollectionId);
                                const chatName = activeCol ? (currentUser.role === 'Pessoa Fisica' ? (activeCol.empresa || activeCol.company_name) : activeCol.cliente) : '';
                                return (
                                    <div className="flex items-center">
                                        <div className="w-10 h-10 rounded-full bg-gray-300 flex items-center justify-center mr-3">
                                            <i className="fas fa-user text-white"></i>
                                        </div>
                                        <div>
                                            <h3 className="font-bold text-gray-800 text-lg leading-tight">
                                                {chatName}
                                            </h3>
                                            <p className="text-xs text-gray-500">Coleta #{selectedCollectionId}</p>
                                        </div>
                                    </div>
                                );
                            })()}
                        </div>
                        <div className="flex-1 p-4 overflow-y-auto bg-gray-100 flex flex-col space-y-3">
                            {isLoadingMessages ? (
                                <p className="text-center text-gray-500">Carregando...</p>
                            ) : messages.length === 0 ? (
                                <p className="text-center text-gray-500 text-sm">Envie uma mensagem para iniciar o chat.</p>
                            ) : (
                                messages.map(m => {
                                    const isMe = m.sender_role === currentUser.role;
                                    return (
                                        <div key={m.id} className={`flex ${isMe ? 'justify-end' : 'justify-start'}`}>
                                            <div className={`max-w-[70%] p-3 rounded-lg shadow-sm ${isMe ? 'bg-green-600 text-white rounded-br-none' : 'bg-white text-gray-800 rounded-bl-none'}`}>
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
