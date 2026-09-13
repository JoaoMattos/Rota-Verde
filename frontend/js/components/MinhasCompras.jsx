// ===================================================================
// MINHAS COMPRAS — Histórico e acompanhamento de compras do usuário
// ===================================================================
const MinhasCompras = ({ coletas, user, onNavigateChat, onFinalizarEntrega, onAtualizar }) => {
    const [filtroStatus, setFiltroStatus] = useState('todos');

    // Confirmação de recebimento: qual compra está sendo confirmada, a imagem
    // escolhida e o estado do envio.
    const [confirmando, setConfirmando] = useState(null);
    const [evidencia, setEvidencia] = useState(null);
    const [enviando, setEnviando] = useState(false);
    const [erroEvidencia, setErroEvidencia] = useState('');

    // Reduz a imagem antes de enviar. A foto vai como data URL dentro do
    // registro da coleta, porque o disco da hospedagem é efêmero e ainda não há
    // provedor de armazenamento. Sem reduzir, foto de celular estoura o limite
    // de 2 MB que o servidor impõe.
    const prepararImagem = (arquivo) => {
        setErroEvidencia('');
        if (!arquivo) return;
        if (!arquivo.type || arquivo.type.indexOf('image/') !== 0) {
            setErroEvidencia('Escolha um arquivo de imagem.');
            return;
        }

        const leitor = new FileReader();
        leitor.onload = () => {
            const img = new Image();
            img.onload = () => {
                const LADO_MAX = 1280;
                const escala = Math.min(1, LADO_MAX / Math.max(img.width, img.height));
                const tela = document.createElement('canvas');
                tela.width = Math.round(img.width * escala);
                tela.height = Math.round(img.height * escala);
                tela.getContext('2d').drawImage(img, 0, 0, tela.width, tela.height);
                setEvidencia(tela.toDataURL('image/jpeg', 0.8));
            };
            img.onerror = () => setErroEvidencia('Nao foi possivel ler a imagem.');
            img.src = leitor.result;
        };
        leitor.onerror = () => setErroEvidencia('Nao foi possivel ler o arquivo.');
        leitor.readAsDataURL(arquivo);
    };

    const confirmarRecebimento = async () => {
        if (!evidencia) {
            setErroEvidencia('Anexe a foto do material recebido.');
            return;
        }
        setEnviando(true);
        setErroEvidencia('');
        try {
            await fakeApi.finalizarEntrega(confirmando, null, null, [evidencia]);
            window.showToast && window.showToast({
                type: 'success',
                title: 'Recebimento confirmado',
                message: 'A compra foi concluida.',
            });
            setConfirmando(null);
            setEvidencia(null);
            if (onAtualizar) onAtualizar();
        } catch (err) {
            setErroEvidencia(err.message || 'Nao foi possivel confirmar.');
        } finally {
            setEnviando(false);
        }
    };

    const minhasCompras = coletas.filter(c => c.comprador_id === user.id);

    const comprasFiltradas = filtroStatus === 'todos'
        ? minhasCompras
        : minhasCompras.filter(c => {
            const statusMap = {
                'negociando': 'Negociando',
                'agendada': 'Agendada',
                'em_transito': 'Em Trânsito',
                'finalizada': 'Recolhida',
                'cancelada': 'Cancelada'
            };
            return c.status === statusMap[filtroStatus] || c.status.toLowerCase() === filtroStatus;
        });

    const getStatusColor = (status) => {
        const colors = {
            'Pendente': 'bg-yellow-100 text-yellow-800',
            'Negociando': 'bg-yellow-100 text-yellow-800',
            'Agendada': 'bg-blue-100 text-blue-800',
            'Em Trânsito': 'bg-purple-100 text-purple-800',
            'Recolhida': 'bg-green-100 text-green-800',
            'Cancelada': 'bg-red-100 text-red-800'
        };
        return colors[status] || 'bg-gray-100 text-gray-800';
    };

    const getEtapaAtual = (compra) => {
        if (compra.status === 'Pendente' || compra.status === 'Negociando') return { label: 'Negociação', step: 1 };
        if (compra.status === 'Agendada' && !compra.tipo_logistica) return { label: 'Escolher entrega', step: 3 };
        if (compra.status === 'Agendada') return { label: 'Aguardando entrega', step: 4 };
        if (compra.status === 'Em Trânsito') return { label: 'Em trânsito', step: 4 };
        if (compra.status === 'Recolhida') return { label: 'Concluída', step: 6 };
        if (compra.status === 'Cancelada') return { label: 'Cancelada', step: 0 };
        return { label: compra.status, step: 0 };
    };

    const contadores = {
        todos: minhasCompras.length,
        negociando: minhasCompras.filter(c => c.status === 'Pendente' || c.status === 'Negociando').length,
        agendada: minhasCompras.filter(c => c.status === 'Agendada').length,
        em_transito: minhasCompras.filter(c => c.status === 'Em Trânsito').length,
        finalizada: minhasCompras.filter(c => c.status === 'Recolhida').length,
    };

    return (
        <div>
            <h2 className="text-3xl font-bold mb-6">Minhas Compras</h2>

            {/* Filtros */}
            <div className="flex flex-wrap gap-2 mb-6">
                {[
                    { key: 'todos', label: 'Todas' },
                    { key: 'negociando', label: 'Negociando' },
                    { key: 'agendada', label: 'Agendadas' },
                    { key: 'em_transito', label: 'Em Trânsito' },
                    { key: 'finalizada', label: 'Finalizadas' },
                ].map(f => (
                    <button
                        key={f.key}
                        onClick={() => setFiltroStatus(f.key)}
                        className={`px-3 py-1.5 rounded-full text-sm font-medium transition-colors ${
                            filtroStatus === f.key
                                ? 'bg-green-600 text-white'
                                : 'bg-gray-100 text-gray-600 hover:bg-gray-200'
                        }`}
                    >
                        {f.label} {contadores[f.key] > 0 && `(${contadores[f.key]})`}
                    </button>
                ))}
            </div>

            {/* Lista de compras */}
            {comprasFiltradas.length === 0 ? (
                <Card className="text-center text-gray-500 py-8">
                    <i className="fas fa-shopping-bag text-4xl mb-3 text-gray-300"></i>
                    <p>Nenhuma compra encontrada.</p>
                    <p className="text-sm mt-1">Acesse o mapa para comprar resíduos disponíveis.</p>
                </Card>
            ) : (
                <div className="space-y-4">
                    {comprasFiltradas.map(compra => {
                        const etapa = getEtapaAtual(compra);

                        return (
                            <Card key={compra.collection_id}>
                                <div className="flex justify-between items-start">
                                    <div className="flex-1">
                                        <div className="flex items-center gap-2 mb-1">
                                            <h3 className="text-lg font-bold text-gray-800">{compra.empresa}</h3>
                                            <span className={`px-2 py-0.5 rounded-full text-xs font-medium ${getStatusColor(compra.status)}`}>
                                                {compra.status}
                                            </span>
                                        </div>
                                        <p className="text-sm text-gray-500">{compra.address}</p>
                                    </div>
                                    {compra.preco_final && (
                                        <div className="text-right">
                                            <p className="text-lg font-bold text-green-700">
                                                R$ {Number(compra.preco_final).toFixed(2).replace('.', ',')}
                                            </p>
                                        </div>
                                    )}
                                </div>

                                <div className="mt-3 pt-3 border-t">
                                    <div className="grid grid-cols-2 gap-2 text-sm">
                                        <div>
                                            <span className="text-gray-500">Materiais:</span>
                                            <span className="ml-1 text-gray-800">{compra.materiais ? compra.materiais.join(', ') : 'N/D'}</span>
                                        </div>
                                        <div>
                                            <span className="text-gray-500">Quantidade:</span>
                                            <span className="ml-1 text-gray-800">{compra.quantidade || 'N/D'}</span>
                                        </div>
                                        {compra.scheduled_date && (
                                            <div>
                                                <span className="text-gray-500">Agendada:</span>
                                                <span className="ml-1 text-gray-800">{new Date(compra.scheduled_date).toLocaleDateString('pt-BR')}</span>
                                            </div>
                                        )}
                                        {compra.tipo_logistica && (
                                            <div>
                                                <span className="text-gray-500">Entrega:</span>
                                                <span className="ml-1 text-gray-800">
                                                    {compra.tipo_logistica === 'retirada' ? '🚗 Retirada' :
                                                     compra.tipo_logistica === 'entrega_gerador' ? '📦 Vendedor entrega' :
                                                     '🚚 Transportadora'}
                                                </span>
                                            </div>
                                        )}
                                    </div>
                                </div>

                                {/* Etapa atual */}
                                <div className="mt-3 pt-3 border-t">
                                    <div className="flex items-center gap-2 text-sm">
                                        <span className="text-gray-500">Etapa:</span>
                                        <span className="font-medium text-blue-700">{etapa.label}</span>
                                    </div>
                                </div>

                                {/* Ações */}
                                <div className="mt-3 pt-3 border-t flex gap-2">
                                    {compra.status === 'Agendada' && (
                                        <p className="text-sm text-gray-500 py-2">
                                            Aguardando o vendedor iniciar a entrega.
                                        </p>
                                    )}
                                    {compra.status === 'Em Trânsito' && confirmando !== compra.collection_id && (
                                        <button
                                            onClick={() => { setConfirmando(compra.collection_id); setEvidencia(null); setErroEvidencia(''); }}
                                            className="px-4 py-2 bg-green-600 text-white text-sm font-semibold rounded-lg hover:bg-green-700"
                                        >
                                            <i className="fas fa-camera mr-1"></i> Confirmar recebimento
                                        </button>
                                    )}
                                    {compra.status === 'Recolhida' && (
                                        <button
                                            onClick={() => onNavigateChat && onNavigateChat(compra.collection_id)}
                                            className="px-4 py-2 border border-green-600 text-green-600 text-sm font-semibold rounded-lg hover:bg-green-50"
                                        >
                                            <i className="fas fa-comment mr-1"></i> Mensagem
                                        </button>
                                    )}
                                </div>

                                {confirmando === compra.collection_id && (
                                    <div className="mt-3 pt-3 border-t space-y-3">
                                        <p className="text-sm text-gray-700">
                                            Anexe uma foto do material recebido. Ela fica registrada como
                                            comprovação da entrega.
                                        </p>
                                        <input type="file" accept="image/*" className="text-sm"
                                            onChange={e => prepararImagem(e.target.files && e.target.files[0])} />

                                        {evidencia && (
                                            <img src={evidencia} alt="Evidência do recebimento"
                                                style={{ maxHeight: '180px' }} className="rounded-lg border" />
                                        )}
                                        {erroEvidencia && (
                                            <p className="text-sm text-red-600">{erroEvidencia}</p>
                                        )}

                                        <div className="flex gap-2">
                                            <button onClick={confirmarRecebimento} disabled={!evidencia || enviando}
                                                className="px-4 py-2 bg-green-600 text-white text-sm font-semibold rounded-lg disabled:bg-gray-300">
                                                {enviando ? 'Enviando...' : 'Confirmar e concluir'}
                                            </button>
                                            <button onClick={() => { setConfirmando(null); setEvidencia(null); setErroEvidencia(''); }}
                                                className="px-4 py-2 border border-gray-300 text-sm rounded-lg">
                                                Cancelar
                                            </button>
                                        </div>
                                    </div>
                                )}
                            </Card>
                        );
                    })}
                </div>
            )}
        </div>
    );
};
