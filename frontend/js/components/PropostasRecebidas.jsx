// ===================================================================
// PROPOSTAS RECEBIDAS — Tela para o dono da coleta aceitar, recusar ou
// contrapropor (RF23)
// O gerador vê todas as propostas que recebeu nas suas coletas
// Pode aceitar (define comprador), recusar (libera para outros) ou
// contrapropor outro valor: a negociação segue em rodadas, até 5 por
// comprador, e na última só cabe aceitar ou recusar.
// ===================================================================
const PropostasRecebidas = ({ user, onNavigateChat, coletas = [], onAtualizar, atualizadoEm }) => {
    const [iniciando, setIniciando] = useState(null);
    const [respondendo, setRespondendo] = useState(null);

    // Contraproposta (RF23): a proposta que o vendedor está respondendo com
    // outro valor, e quais propostas estão com as rodadas abertas na tela.
    const [contrapondo, setContrapondo] = useState(null);
    const [rodadasAbertas, setRodadasAbertas] = useState({});
    const [maxRodadas, setMaxRodadas] = useState(5);
    const alternarRodadas = (id) => setRodadasAbertas(a => ({ ...a, [id]: !a[id] }));

    // Pagamento de cada venda agendada, por coleta. Não vem dentro da coleta:
    // é consultado à parte, e o vendedor pode vê-lo porque participa da
    // operação. É ele que decide se a entrega pode começar.
    const [pagamentos, setPagamentos] = useState({});
    const [pagamentosCarregados, setPagamentosCarregados] = useState(false);

    // Compras que escolheram data e hora e esperam a decisão do vendedor.
    //
    // Pelo processo, escolher a data não fecha a venda: ele pode olhar o destino
    // e concluir que é longe demais. Sem esta lista, a compra ficava parada sem
    // que o vendedor tivesse onde responder.
    const aguardandoResposta = coletas.filter(c =>
        c.user_id === user.id && c.comprador_id && c.status === 'Negociando' && c.scheduled_date
    );

    const responder = async (coletaId, aceitar) => {
        setRespondendo(coletaId);
        try {
            await fakeApi.responderCompra(coletaId, aceitar);
            window.showToast && window.showToast({
                type: 'success',
                title: aceitar ? 'Compra aceita' : 'Compra recusada',
                message: aceitar
                    ? 'O comprador foi avisado e vai escolher o transporte.'
                    : 'A coleta voltou a ficar disponível para outros compradores.',
            });
            if (onAtualizar) onAtualizar();
        } catch (err) {
            window.showToast && window.showToast({
                type: 'error', title: 'Erro', message: err.message,
            });
        } finally {
            setRespondendo(null);
        }
    };

    // A coleta agendada fica parada até alguém declarar que a entrega começou.
    // O backend já tinha a transição start_transit; nada no front a acionava, e
    // por isso a aba "Em Trânsito" do comprador nunca recebia nada.
    const iniciarEntrega = async (coletaId) => {
        setIniciando(coletaId);
        try {
            await fakeApi.alterarStatusColeta(coletaId, 'start_transit');
            window.showToast && window.showToast({
                type: 'success',
                title: 'Entrega iniciada',
                message: 'O comprador já pode confirmar o recebimento.',
            });
            if (onAtualizar) onAtualizar();
        } catch (err) {
            window.showToast && window.showToast({
                type: 'error', title: 'Erro', message: err.message,
            });
        } finally {
            setIniciando(null);
        }
    };

    // Compra por preco fixo nao gera negociacao: pelo diagrama, o aceite e
    // direto e o vendedor so recebe notificacao. Sem listar essas compras aqui,
    // o contador do menu marcava 1 e a tela aparecia vazia.
    const comprasDiretas = coletas.filter(c =>
        c.user_id === user.id && c.comprador_id && c.status !== 'Pendente'
        // o que aguarda decisão aparece na seção de cima, não aqui
        && !(c.status === 'Negociando' && c.scheduled_date)
    );

    // Só as agendadas: são as únicas em que a entrega pode começar, e portanto
    // as únicas cujo pagamento precisa ser conhecido aqui. Perguntar pelas
    // outras seria bater no servidor à toa.
    const chavePagamentos = comprasDiretas
        .filter(c => c.status === 'Agendada')
        .map(c => c.collection_id)
        .join(',');

    // Reconsulta quando `atualizadoEm` muda: é assim que o pagamento que o
    // comprador acabou de fazer chega a esta tela sem recarregar a página.
    useEffect(() => {
        // A camada de API pode ainda não expor a consulta numa versão antiga do
        // arquivo guardada pelo navegador; sem esta guarda a tela inteira
        // quebraria em vez de só não saber do pagamento.
        if (!chavePagamentos || !fakeApi || typeof fakeApi.getPagamento !== 'function') {
            setPagamentosCarregados(true);
            return;
        }

        let cancelado = false;
        Promise.all(chavePagamentos.split(',').map(id =>
            fakeApi.getPagamento(id)
                // A rota devolve a cobrança solta ou embrulhada, e devolve
                // vazio quando a compra ainda não tem nenhuma.
                .then(resposta => {
                    const registro = resposta && (resposta.pagamento || resposta);
                    return [id, registro && registro.id ? registro : null];
                })
                .catch(() => [id, null])
        )).then(pares => {
            if (cancelado) return;
            const mapa = {};
            pares.forEach(par => { mapa[par[0]] = par[1]; });
            setPagamentos(mapa);
            setPagamentosCarregados(true);
        });

        return () => { cancelado = true; };
    }, [chavePagamentos, atualizadoEm]);

    // Em custódia já é pago: o dinheiro saiu do comprador e está retido.
    // Liberado é o mesmo pagamento depois da confirmação de recebimento.
    const vendaEstaPaga = (coleta) => {
        const pag = pagamentos[coleta.collection_id];
        const situacao = pag && (pag.situacao || pag.status);
        return situacao === 'em_custodia' || situacao === 'liberado';
    };

    const [propostas, setPropostas] = useState([]);
    const [isLoading, setIsLoading] = useState(true);
    const [actionLoading, setActionLoading] = useState(null);
    const [error, setError] = useState('');

    const carregarPropostas = async () => {
        setIsLoading(true);
        try {
            const result = await fakeApi.getPropostasRecebidas();
            setPropostas(result.data || result || []);
            if (result && result.maxRodadas) setMaxRodadas(result.maxRodadas);
        } catch (err) {
            setError(err.message);
        } finally {
            setIsLoading(false);
        }
    };

    useEffect(() => {
        carregarPropostas();
    }, []);

    const handleAceitar = async (negociacaoId) => {
        if (!confirm('Aceitar esta proposta? As demais propostas pendentes serão recusadas automaticamente.')) return;
        setActionLoading(negociacaoId);
        setError('');
        try {
            await fakeApi.aceitarNegociacao(negociacaoId);
            window.showToast && window.showToast({ type: 'success', title: 'Proposta aceita!', message: 'O comprador será notificado para agendar.' });
            await carregarPropostas();
        } catch (err) {
            setError(err.message);
            window.showToast && window.showToast({ type: 'error', title: 'Erro', message: err.message });
        } finally {
            setActionLoading(null);
        }
    };

    const handleRecusar = async (negociacaoId) => {
        if (!confirm('Recusar esta proposta?')) return;
        setActionLoading(negociacaoId);
        setError('');
        try {
            await fakeApi.recusarNegociacao(negociacaoId);
            window.showToast && window.showToast({ type: 'warning', title: 'Proposta recusada', message: 'O comprador poderá enviar uma nova proposta.' });
            await carregarPropostas();
        } catch (err) {
            setError(err.message);
            window.showToast && window.showToast({ type: 'error', title: 'Erro', message: err.message });
        } finally {
            setActionLoading(null);
        }
    };

    // O vendedor responde com outro valor. A rota é a mesma da proposta, com a
    // proposta respondida como pai; o servidor confere rodada, prazo e dono.
    const enviarContraproposta = async (valor, justificativa) => {
        const proposta = contrapondo;
        const coletaId = proposta.coletaId || (proposta.coleta && proposta.coleta.id);
        await fakeApi.contrapropor(coletaId, proposta.id, valor, justificativa);
        setContrapondo(null);
        window.showToast && window.showToast({
            type: 'success',
            title: 'Contraproposta enviada',
            message: 'O comprador pode aceitar, recusar ou responder com outro valor.',
        });
        await carregarPropostas();
        if (onAtualizar) onAtualizar();
    };

    const getStatusColor = (status) => {
        const colors = {
            'pendente': 'bg-j-warn-bg text-j-warn',
            'aceita': 'bg-j-tint-bg text-j-tint',
            'recusada': 'bg-j-bad-bg text-j-bad',
            'expirada': 'bg-j-fill text-j-fg',
            'contra_proposta': 'bg-j-blue-bg text-j-blue'
        };
        return colors[status] || 'bg-j-fill text-j-fg';
    };

    const getStatusLabel = (status) => {
        const labels = {
            'pendente': 'Pendente',
            'aceita': 'Aceita',
            'recusada': 'Recusada',
            'expirada': 'Expirada',
            'contra_proposta': 'Você contrapropôs'
        };
        return labels[status] || status;
    };

    // Como terminou (ou está) a contraproposta que o vendedor fez a uma proposta.
    const textoDaContraproposta = (c) => {
        const valor = reaisJ(c.valorProposto);
        if (c.status === 'pendente') return `Você sugeriu ${valor}. Aguardando o comprador até ${dataHoraCurtaJ(c.expiraEm)}.`;
        if (c.status === 'aceita') return `O comprador aceitou ${valor}.`;
        if (c.status === 'recusada') return `O comprador recusou ${valor}.`;
        if (c.status === 'expirada') return `Sua sugestão de ${valor} expirou sem resposta.`;
        if (c.status === 'contra_proposta') return `Você sugeriu ${valor}, e o comprador respondeu com outro valor.`;
        return `Você sugeriu ${valor}.`;
    };

    // A proposta já passou de uma rodada (ou tem contraproposta): vale o histórico.
    const temRodadas = (p) => p.rodada > 1 || !!p.contraproposta;

    // Função, e não componente: declarado aqui dentro, um componente seria
    // outro a cada render, e o histórico seria desmontado e buscado de novo.
    const blocoDeRodadas = (proposta) => temRodadas(proposta) ? (
        <div className="mt-3 pt-3 border-t">
            <button type="button" onClick={() => alternarRodadas(proposta.id)}
                className="text-sm text-j-blue hover:underline inline-flex items-center gap-1">
                <JIcon nome={rodadasAbertas[proposta.id] ? 'expand_less' : 'history'} style={{ fontSize: '1.1rem' }} />
                {rodadasAbertas[proposta.id] ? 'Esconder as rodadas' : 'Ver as rodadas da negociação'}
            </button>
            {rodadasAbertas[proposta.id] && (
                <div className="mt-2">
                    <RodadasDaNegociacao negociacaoId={proposta.id} eu="vendedor" atualizadoEm={propostas} />
                </div>
            )}
        </div>
    ) : null;

    const formatDate = (dateStr) => {
        if (!dateStr) return '';
        return new Date(dateStr).toLocaleDateString('pt-BR', { day: '2-digit', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' });
    };

    // Separar em pendentes, as que esperam o comprador responder a uma
    // contraproposta, e o histórico.
    const pendentes = propostas.filter(p => p.status === 'pendente');
    const aguardandoComprador = propostas.filter(p =>
        p.status === 'contra_proposta' && p.contraproposta && p.contraproposta.status === 'pendente'
    );
    const historico = propostas.filter(p => p.status !== 'pendente' && aguardandoComprador.indexOf(p) < 0);

    if (isLoading) {
        return (
            <div className="flex items-center justify-center p-8">
                <div className="text-j-fg2 ">Carregando propostas...</div>
            </div>
        );
    }

    return (
        <div>
            <h2 className="text-3xl font-bold mb-2">Propostas Recebidas</h2>
            <p className="text-j-fg2 text-sm mb-6">Gerencie as propostas de compra que você recebeu nas suas coletas.</p>

            {error && <p className="bg-j-bad-bg text-j-bad p-3 rounded-xl mb-4 text-sm">{error}</p>}

            {/* PENDENTES */}
            {pendentes.length > 0 && (
                <div className="mb-8">
                    <h3 className="text-lg font-semibold text-j-warn mb-3 flex items-center gap-2">
                        <i className="fas fa-clock"></i>
                        Aguardando sua resposta ({pendentes.length})
                    </h3>
                    <div className="space-y-4">
                        {pendentes.map(proposta => (
                            <Card key={proposta.id} className="border-l-4 border-l-j-warn">
                                <div className="flex justify-between items-start">
                                    <div className="flex-1">
                                        <div className="flex items-center gap-2 mb-1">
                                            <span className="text-lg font-bold text-j-tint ">
                                                R$ {Number(proposta.valorProposto).toFixed(2).replace('.', ',')}
                                            </span>
                                            <span className={`px-2 py-0.5 rounded-full text-xs font-medium ${getStatusColor(proposta.status)}`}>
                                                {getStatusLabel(proposta.status)}
                                            </span>
                                            {proposta.rodada > 1 && (
                                                <span className="text-xs text-j-fg2 ">Rodada {proposta.rodada}/{maxRodadas}</span>
                                            )}
                                        </div>
                                        <p className="text-sm text-j-fg font-medium">
                                            <i className="fas fa-user mr-1 text-j-fg2 "></i>
                                            {proposta.proponente?.nomeCompleto || 'Comprador'}
                                            {proposta.proponente?.cidade && (
                                                <span className="text-j-fg2 ml-1">— {proposta.proponente.cidade}/{proposta.proponente.estado}</span>
                                            )}
                                        </p>
                                        {proposta.justificativa && (
                                            <p className="text-xs text-j-fg2 mt-1 italic">"{proposta.justificativa}"</p>
                                        )}
                                    </div>
                                    <div className="text-right text-xs text-j-fg2 ">
                                        {formatDate(proposta.criadoEm)}
                                    </div>
                                </div>

                                {/* Info da coleta */}
                                <div className="mt-3 pt-3 border-t text-xs text-j-fg2 ">
                                    <p><strong>Coleta:</strong> {proposta.coleta?.enderecoOrigem || 'N/D'}</p>
                                    {proposta.coleta?.materiais && (
                                        <p><strong>Materiais:</strong> {proposta.coleta.materiais.map(m => m.descricao).join(', ')}</p>
                                    )}
                                    {proposta.coleta?.quantidadeEstimada && (
                                        <p><strong>Quantidade:</strong> {proposta.coleta.quantidadeEstimada}</p>
                                    )}
                                </div>

                                {/* Botões de ação. Contrapropor some na última
                                    rodada: ali só cabe aceitar ou recusar (o
                                    servidor recusaria uma rodada a mais). */}
                                <div className="mt-3 pt-3 border-t flex gap-2 flex-wrap">
                                    <button
                                        onClick={() => handleAceitar(proposta.id)}
                                        disabled={actionLoading === proposta.id}
                                        className="flex-1 px-4 py-2.5 bg-j-tint text-j-tint-ink text-sm font-semibold rounded-xl hover:opacity-90 disabled:opacity-40 transition-colors"
                                    >
                                        {actionLoading === proposta.id ? 'Processando...' : '✓ Aceitar Proposta'}
                                    </button>
                                    {proposta.rodada < maxRodadas && (
                                        <button
                                            onClick={() => setContrapondo(proposta)}
                                            disabled={actionLoading === proposta.id}
                                            className="flex-1 px-4 py-2.5 bg-j-tint-bg text-j-tint text-sm font-semibold rounded-xl hover:opacity-90 disabled:opacity-40 transition-colors"
                                        >
                                            ⇄ Contrapropor
                                        </button>
                                    )}
                                    <button
                                        onClick={() => handleRecusar(proposta.id)}
                                        disabled={actionLoading === proposta.id}
                                        className="flex-1 px-4 py-2.5 border border-j-bad text-j-bad text-sm font-semibold rounded-xl hover:bg-j-bad-bg disabled:opacity-40 transition-colors"
                                    >
                                        {actionLoading === proposta.id ? '...' : '✕ Recusar'}
                                    </button>
                                </div>
                                {proposta.rodada >= maxRodadas && (
                                    <p className="text-xs text-j-fg2 mt-2">Última rodada da negociação: só cabe aceitar ou recusar.</p>
                                )}
                                {blocoDeRodadas(proposta)}
                            </Card>
                        ))}
                    </div>
                </div>
            )}

            {/* CONTRAPROPOSTAS ESPERANDO O COMPRADOR */}
            {aguardandoComprador.length > 0 && (
                <div className="mb-8">
                    <h3 className="text-lg font-semibold text-j-blue mb-3 flex items-center gap-2">
                        <i className="fas fa-arrows-left-right"></i>
                        Aguardando o comprador ({aguardandoComprador.length})
                    </h3>
                    <div className="space-y-4">
                        {aguardandoComprador.map(proposta => (
                            <Card key={proposta.id} className="border-l-4 border-l-j-blue">
                                <div className="flex justify-between items-start gap-3">
                                    <div className="flex-1">
                                        <p className="text-sm text-j-fg font-medium">
                                            <i className="fas fa-user mr-1 text-j-fg2 "></i>
                                            {proposta.proponente?.nomeCompleto || 'Comprador'} propôs {reaisJ(proposta.valorProposto)}
                                        </p>
                                        <p className="text-sm text-j-blue mt-1">{textoDaContraproposta(proposta.contraproposta)}</p>
                                        {proposta.contraproposta.justificativa && (
                                            <p className="text-xs text-j-fg2 mt-1 italic">"{proposta.contraproposta.justificativa}"</p>
                                        )}
                                        <p className="text-xs text-j-fg2 mt-1">
                                            Rodada {proposta.contraproposta.rodada}/{maxRodadas} · {proposta.coleta?.enderecoOrigem || 'Coleta'}
                                        </p>
                                    </div>
                                    <JPill tom="info">Contraproposta</JPill>
                                </div>
                                {blocoDeRodadas(proposta)}
                            </Card>
                        ))}
                    </div>
                </div>
            )}

            {/* HISTÓRICO */}
            {historico.length > 0 && (
                <div>
                    <h3 className="text-lg font-semibold text-j-fg2 mb-3 flex items-center gap-2">
                        <i className="fas fa-history"></i>
                        Histórico ({historico.length})
                    </h3>
                    <div className="space-y-3">
                        {historico.map(proposta => (
                            <Card key={proposta.id} className="opacity-75">
                                <div className="flex justify-between items-center">
                                    <div>
                                        <div className="flex items-center gap-2">
                                            <span className="text-base font-bold text-j-fg ">
                                                R$ {Number(proposta.valorProposto).toFixed(2).replace('.', ',')}
                                            </span>
                                            <span className={`px-2 py-0.5 rounded-full text-xs font-medium ${getStatusColor(proposta.status)}`}>
                                                {getStatusLabel(proposta.status)}
                                            </span>
                                        </div>
                                        <p className="text-sm text-j-fg2 mt-0.5">
                                            {proposta.proponente?.nomeCompleto || 'Comprador'}
                                        </p>
                                        {proposta.contraproposta && (
                                            <p className="text-sm text-j-fg mt-1">{textoDaContraproposta(proposta.contraproposta)}</p>
                                        )}
                                    </div>
                                    <div className="text-xs text-j-fg2 ">
                                        {formatDate(proposta.respondidaEm || proposta.criadoEm)}
                                    </div>
                                </div>
                                {blocoDeRodadas(proposta)}
                            </Card>
                        ))}
                    </div>
                </div>
            )}

            {/* COMPRAS AGUARDANDO A DECISÃO DO VENDEDOR */}
            {aguardandoResposta.length > 0 && (
                <div className="mb-6">
                    <h3 className="text-lg font-semibold mb-1 text-j-fg ">
                        Aguardando sua resposta ({aguardandoResposta.length})
                    </h3>
                    <p className="text-sm text-j-fg2 mb-3">
                        Um comprador escolheu data e hora. Aceite para seguir com a operação,
                        ou recuse — a coleta volta a ficar disponível.
                    </p>
                    {aguardandoResposta.map(c => (
                        <Card key={c.collection_id} className="mb-3 border-l-4 border-l-j-warn">
                            <div className="flex justify-between items-start gap-4 flex-wrap">
                                <div>
                                    <p className="font-semibold text-j-fg ">
                                        {c.materiais ? c.materiais.join(', ') : 'Coleta'} — {c.quantidade || 'N/D'}
                                    </p>
                                    <p className="text-sm text-j-fg2 mt-0.5">{c.address}</p>
                                    {c.scheduled_date && (
                                        <p className="text-sm text-j-fg mt-1">
                                            Data escolhida: <strong>{c.scheduled_date.split('-').reverse().join('/')}</strong>
                                        </p>
                                    )}
                                </div>
                                <div className="text-right shrink-0">
                                    <p className="text-lg font-bold text-j-tint mb-2">
                                        R$ {Number(c.preco_final || c.preco_sugerido || 0).toFixed(2).replace('.', ',')}
                                    </p>
                                    <div className="flex gap-2">
                                        <button onClick={() => responder(c.collection_id, true)}
                                            disabled={respondendo === c.collection_id}
                                            className="px-4 py-2 bg-j-tint text-j-tint-ink text-sm font-semibold rounded-xl disabled:opacity-40">
                                            {respondendo === c.collection_id ? '...' : 'Aceitar'}
                                        </button>
                                        <button onClick={() => responder(c.collection_id, false)}
                                            disabled={respondendo === c.collection_id}
                                            className="px-4 py-2 border border-j-bad text-j-bad text-sm font-semibold rounded-xl disabled:opacity-50">
                                            Recusar
                                        </button>
                                    </div>
                                </div>
                            </div>
                        </Card>
                    ))}
                </div>
            )}

            {/* COMPRAS DIRETAS PELO PRECO ANUNCIADO */}
            {comprasDiretas.length > 0 && (
                <div className="mb-6">
                    <h3 className="text-lg font-semibold mb-3 text-j-fg ">
                        Compradas pelo preço anunciado ({comprasDiretas.length})
                    </h3>
                    <p className="text-sm text-j-fg2 mb-3">
                        Estas coletas foram adquiridas pelo valor que você publicou, sem negociação.
                    </p>
                    {comprasDiretas.map(c => (
                        <Card key={c.collection_id} className="mb-3">
                            <div className="flex justify-between items-start gap-4">
                                <div>
                                    <p className="font-semibold text-j-fg ">
                                        {c.materiais ? c.materiais.join(', ') : 'Coleta'} — {c.quantidade || 'N/D'}
                                    </p>
                                    <p className="text-sm text-j-fg2 mt-0.5">{c.address}</p>
                                    <p className="text-xs text-j-fg2 mt-1">Situação: {c.status}</p>
                                </div>
                                <div className="text-right shrink-0">
                                    <p className="text-lg font-bold text-j-tint ">
                                        R$ {Number(c.preco_final || c.preco_sugerido || 0).toFixed(2).replace('.', ',')}
                                    </p>
                                    {onNavigateChat && (
                                        <button onClick={() => onNavigateChat(c.collection_id)}
                                            className="text-sm text-j-blue hover:underline mt-1 block ml-auto">
                                            Abrir conversa
                                        </button>
                                    )}
                                    {/* O pagamento é portão: enquanto o valor não
                                        está em custódia, a entrega não pode
                                        começar. Oferecer o botão antes disso
                                        prendia a compra — a coleta ia para "Em
                                        Trânsito" e o comprador perdia a única
                                        porta de pagamento que existe, que fica
                                        no status 'Agendada' de Minhas Compras. */}
                                    {c.status === 'Agendada' && (
                                        vendaEstaPaga(c) ? (
                                            <button onClick={() => iniciarEntrega(c.collection_id)}
                                                disabled={iniciando === c.collection_id}
                                                className="mt-2 px-3 py-2 bg-j-tint text-j-tint-ink text-xs font-semibold rounded-xl disabled:opacity-40">
                                                {iniciando === c.collection_id ? 'Iniciando...' : 'Iniciar entrega'}
                                            </button>
                                        ) : (
                                            <p className="mt-2 text-xs text-j-warn text-right max-w-[16rem] ml-auto">
                                                <i className="fas fa-hourglass-half mr-1"></i>
                                                {pagamentosCarregados
                                                    ? 'Aguardando o pagamento do comprador. A entrega libera assim que o valor entrar em custódia.'
                                                    : 'Conferindo o pagamento...'}
                                            </p>
                                        )
                                    )}
                                </div>
                            </div>
                        </Card>
                    ))}
                </div>
            )}

            {contrapondo && (
                <FolhaDeValorJ
                    titulo="Contrapropor"
                    subtitulo={`${contrapondo.proponente?.nomeCompleto || 'O comprador'} propôs ${reaisJ(contrapondo.valorProposto)}. ` +
                        `Esta será a rodada ${contrapondo.rodada + 1} de ${maxRodadas}.`}
                    rotuloBotao="Enviar contraproposta"
                    onEnviar={enviarContraproposta}
                    onFechar={() => setContrapondo(null)}
                />
            )}

            {/* VAZIO */}
            {propostas.length === 0 && comprasDiretas.length === 0 && aguardandoResposta.length === 0 && (
                <Card className="text-center text-j-fg2 py-8">
                    <i className="fas fa-inbox text-4xl mb-3 text-j-fg2"></i>
                    <p>Nenhuma proposta recebida ainda.</p>
                    <p className="text-sm mt-1">Quando compradores enviarem propostas para suas coletas, elas aparecerão aqui.</p>
                </Card>
            )}
        </div>
    );
};
