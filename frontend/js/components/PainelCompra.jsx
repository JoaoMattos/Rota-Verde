// ===================================================================
// CARD FLUTUANTE DE COMPRA
// Centralizado na tela (modal sobre o mapa)
// Visual igual ao QAS: fonte grande, espaçamento limpo, link de perfil
// Ao clicar ação → expande para o lado com animação
// ===================================================================

// As fotos INTEIRAS do resíduo, no painel da oferta.
//
// A capa do mapa e das listas é só a miniatura (uns 30 KB, desde 02/12/2026).
// Aqui é onde o comprador confere o material, então cada foto vem inteira,
// pela rota da foto (`urlDaFotoDoResiduo`, com cache de uma semana no
// navegador), e só quando o painel abre: `loading="lazy"` não baixa a que
// está fora da faixa visível. Enquanto a primeira carrega, a miniatura fica
// por baixo dela. Foto que falhar some da faixa em vez de mostrar o quadrado
// de imagem quebrada; clicar abre a foto em tamanho real numa aba nova.
const FotosInteirasDaOferta = ({ coleta }) => {
    const [falharam, setFalharam] = useState({});
    const enderecos = coleta.fotos_residuo || [];
    const visiveis = enderecos.filter(e => !falharam[e]);
    if (visiveis.length === 0) return null;
    return (
        <div className="px-4 pt-3">
            <div className="flex gap-2 overflow-x-auto pb-1" role="list" aria-label="Fotos do resíduo">
                {visiveis.map((endereco) => {
                    const posicao = enderecos.indexOf(endereco);
                    const capa = posicao === 0 && coleta.foto_residuo;
                    return (
                        <a key={endereco} href={endereco} target="_blank" rel="noopener noreferrer" role="listitem"
                            className="shrink-0 block rounded-xl overflow-hidden border border-j-sep bg-j-fill"
                            style={{
                                width: visiveis.length === 1 ? '100%' : '11rem',
                                height: '8.5rem',
                                backgroundImage: capa ? `url("${capa}")` : undefined,
                                backgroundSize: 'cover',
                                backgroundPosition: 'center'
                            }}>
                            <img src={endereco} alt={`Foto ${posicao + 1} de ${enderecos.length} do resíduo`} loading="lazy"
                                onError={() => setFalharam(f => ({ ...f, [endereco]: true }))}
                                className="w-full h-full object-cover" />
                        </a>
                    );
                })}
            </div>
        </div>
    );
};

const CardFlutuanteCompra =({ coleta, user, fluxoEtapa, isExpanded, onExpandir, onFechar, onUpdate }) => {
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

    // Dia e hora da janela são gravados como o vendedor digitou, sem fuso, e
    // chegam do servidor como se fossem UTC. Lidos em UTC, como o app lê
    // (janela.dart) e como A Minha Rota mostra; no fuso do navegador a janela
    // das 08:00 aparecia às 05:00, e a do dia 30 no dia 29.
    const formatDate = (d) => new Date(d).toLocaleDateString('pt-BR', { weekday: 'short', day: '2-digit', month: 'short', timeZone: 'UTC' });
    const formatTime = (t) => new Date(t).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit', timeZone: 'UTC' });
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
    // Quem faz o transporte nas janelas do anúncio (regra de 30/11/2026). Vazio
    // em servidor antigo: aí vale a lista de modalidades, como antes.
    const modosDoCard = parseLista(coleta.modos_transporte).filter(m => INFO_DO_MODO[m]);
    const temFrete = coleta.preco_frete !== null && coleta.preco_frete !== undefined && coleta.preco_frete !== '';

    // O total do comprador na modalidade, como o servidor calculou (prévia).
    const previa = (tipo) => (coleta.previa_fechamento && tipo ? coleta.previa_fechamento[tipo] : null) || null;

    // O que dizer de cada modo a quem compra, na lista de horários.
    const ROTULO_DO_MODO_PARA_COMPRADOR = {
        terceiro: '🚚 Transportadora',
        comprador: '🚗 Você decide: busca ou transportadora',
        vendedor: '📦 O vendedor entrega'
    };

    // O comprador precisa saber do frete ANTES de comprar: ele muda o total e a
    // escolha da modalidade so acontece depois, em Minhas Compras.
    const ROTULO_MODALIDADE = {
        retirada: { icone: '🚗', titulo: 'Você busca (transporte próprio)', detalhe: 'Sem frete.' },
        entrega_gerador: { icone: '📦', titulo: 'O vendedor entrega', detalhe: 'O frete acima entra no total.' },
        terceirizada: { icone: '🚚', titulo: 'Transportadora', detalhe: 'O frete acima entra no total.' }
    };

    return (
        <div className="absolute inset-0 z-[800] flex items-center justify-center" onClick={(e) => { if (e.target === e.currentTarget) onFechar(); }}>
            {/* Overlay */}
            <div className="absolute inset-0 bg-j-dim pointer-events-none" style={{ opacity: 0.4 }}></div>

            {/* Card */}
            {/* Card da oferta (4.1/4.2 do app): folha de vidro, raio 24. */}
            <div className={`relative rounded-[24px] overflow-hidden transition-all duration-300 ease-in-out text-j-fg ${isExpanded ? 'w-[720px] max-w-[95vw]' : 'w-[380px] max-w-[95vw]'}`} style={{ maxHeight: 'calc(100vh - 100px)', background: 'var(--j-glass-2)', backdropFilter: 'blur(34px) saturate(180%)', WebkitBackdropFilter: 'blur(34px) saturate(180%)', border: '1px solid var(--j-glass-line)', boxShadow: '0 24px 60px -20px rgba(0,0,0,.45)' }}>

                {/* Notificações */}
                {notificacoes.length > 0 && (
                    <div className="bg-j-fill px-4 py-2 border-b">
                        {notificacoes.map(n => (
                            <div key={n.id} className={`text-xs px-3 py-1 rounded mb-1 ${n.type === 'success' ? 'bg-j-tint-bg text-j-tint ' : 'bg-j-bad-bg text-j-bad '}`}>{n.msg}</div>
                        ))}
                    </div>
                )}

                <div className={`flex ${isExpanded ? 'flex-row' : 'flex-col'} overflow-hidden`} style={{maxHeight: 'calc(100vh - 120px)'}}>
                    {/* LADO ESQUERDO — Info (estilo QAS) */}
                    <div className={`${isExpanded ? 'w-[350px] border-r' : 'w-full'} overflow-y-auto`}>
                        {/* Foto placeholder */}
                        <div className="px-4 pt-4 flex items-center gap-3">
                            <JThumb material={(coleta.materiais || [])[0]} foto={coleta.foto_residuo} />
                            <div className="min-w-0">
                                <p className="j-label text-j-fg2">Oferta</p>
                                <p className="j-title-md" style={{ overflowWrap: 'anywhere' }}>{coleta.materiais ? coleta.materiais.join(', ') : 'Resíduo'}</p>
                            </div>
                        </div>

                        <FotosInteirasDaOferta coleta={coleta} />

                        <div className="p-4">
                            {/* Nome + link perfil + fechar */}
                            <div className="flex justify-between items-start mb-1">
                                <h3 className="profile-link inline-flex items-center gap-1.5 j-title-lg text-j-tint cursor-pointer hover:bg-j-tint-bg rounded-xl px-1 py-0.5 -ml-1 transition-all" onClick={handleViewProfile}>
                                    <span>{coleta.empresa || coleta.company_name}</span>
                                    <JIcon nome="open_in_new" style={{ fontSize: '1rem', opacity: 0.7 }} />
                                </h3>
                                <JCircleButton icone="close" rotulo="Fechar" onClick={onFechar} className="ml-2" />
                            </div>

                            <p className="j-body-md text-j-fg2 mb-4 border-b pb-4">Contato: {coleta.cliente || coleta.empresa}</p>

                            {/* Campos no estilo QAS */}
                            <div className="space-y-3">
                                <div>
                                    <p className="j-label text-j-fg2">Materiais</p>
                                    <p className="text-sm text-j-fg mt-0.5">{coleta.materiais ? coleta.materiais.join(', ') : 'N/D'}</p>
                                </div>
                                <div>
                                    <p className="j-label text-j-fg2">Quantidade Aproximada</p>
                                    <p className="text-sm text-j-fg mt-0.5">{coleta.quantidade || 'N/D'}</p>
                                </div>
                                <div>
                                    <p className="j-label text-j-fg2">Endereço</p>
                                    <p className="text-sm text-j-fg mt-0.5">{coleta.address || 'N/D'}</p>
                                </div>
                                {/* O valor fica aqui, e nao junto dos botoes: no bloco de
                                    acoes ele sumia assim que o painel expandia para o
                                    agendamento, justo quando o comprador mais precisa ve-lo. */}
                                {coleta.preco_sugerido && (
                                    <div>
                                        <p className="j-label text-j-fg2">
                                            {coleta.preco_final ? 'Valor acordado' : 'Valor anunciado'}
                                        </p>
                                        {/* Preço do lote em destaque (PrecoDoLote do app): nunca encolhe. */}
                                        <p className="j-money-md text-j-fg mt-0.5">
                                            R$ {formatReais(coleta.preco_final || coleta.preco_sugerido)}
                                        </p>
                                        <p className="j-footnote text-j-fg2">preço do lote, não por quilo</p>
                                    </div>
                                )}
                                {temFrete && (
                                    <div>
                                        <p className="j-label text-j-fg2">Frete</p>
                                        <p className="text-base font-bold text-j-fg mt-0.5">
                                            R$ {formatReais(coleta.preco_frete)}
                                        </p>
                                        <p className="text-xs text-j-fg2 mt-0.5">
                                            Calculado no cadastro e confirmado pelo vendedor. Só fica fora do
                                            total quando você busca o material com transporte próprio.
                                        </p>
                                    </div>
                                )}
                                {modosDoCard.length > 0 && (
                                    <div>
                                        <p className="j-label text-j-fg2">Quem faz o transporte</p>
                                        <div className="space-y-1 mt-1">
                                            {modosDoCard.map(m => (
                                                <div key={m} className="text-sm text-j-fg">
                                                    <span className="font-medium">{ROTULO_DO_MODO_PARA_COMPRADOR[m]}</span>
                                                    <span className="block text-xs text-j-fg2">{INFO_DO_MODO[m].compra}</span>
                                                </div>
                                            ))}
                                        </div>
                                        {modosDoCard.length > 1 && (
                                            <p className="text-xs text-j-fg2 mt-1">Depende do horário que você escolher.</p>
                                        )}
                                    </div>
                                )}
                                {modosDoCard.length === 0 && modalidades.length > 0 && (
                                    <div>
                                        <p className="j-label text-j-fg2">Como o material sai</p>
                                        <div className="space-y-1 mt-1">
                                            {modalidades.map(m => {
                                                const r = ROTULO_MODALIDADE[m];
                                                if (!r) return null;
                                                return (
                                                    <div key={m} className="text-sm text-j-fg ">
                                                        <span className="font-medium">{r.icone} {r.titulo}</span>
                                                        <span className="text-xs text-j-fg2 ml-1">{r.detalhe}</span>
                                                    </div>
                                                );
                                            })}
                                        </div>
                                        <p className="text-xs text-j-fg2 mt-1">
                                            Você escolhe entre estas opções depois que o vendedor aceitar a compra.
                                        </p>
                                    </div>
                                )}
                                {coleta.observacoes && (
                                    <div>
                                        <p className="j-label text-j-fg2">Observações</p>
                                        <p className="text-sm text-j-fg mt-0.5">{coleta.observacoes}</p>
                                    </div>
                                )}
                            </div>

                            {/* AÇÕES (quando não expandido e não é minha coleta) */}
                            {!isExpanded && !isMyColeta && disponivelParaCompra && (
                                <div className="mt-5 pt-4 border-t">
                                    {error && <p className="text-xs text-j-bad mb-3 bg-j-bad-bg p-2 rounded">{error}</p>}

                                    {coleta.modelo_preco === 'fixo' && (
                                        <button onClick={handleComprarFixo} disabled={isLoading} className="w-full py-3 bg-j-tint text-j-tint-ink text-base font-semibold rounded-xl hover:opacity-90 disabled:opacity-40 transition-colors">
                                            {isLoading ? 'Processando...' : '🛒 Comprar Coleta'}
                                        </button>
                                    )}

                                    {coleta.modelo_preco === 'fixo_negociavel' && (
                                        <div className="space-y-2">
                                            <button onClick={handleComprarFixo} disabled={isLoading} className="w-full py-3 bg-j-tint text-j-tint-ink text-base font-semibold rounded-xl hover:opacity-90 disabled:opacity-40 transition-colors">
                                                {isLoading ? 'Processando...' : '🛒 Comprar por R$ ' + Number(coleta.preco_sugerido || 0).toFixed(2).replace('.', ',')}
                                            </button>
                                            <button onClick={() => onExpandir('proposta')} className="w-full py-3 bg-j-tint-bg text-j-tint text-base font-semibold rounded-xl hover:opacity-90 transition-colors">
                                                💬 Fazer outra proposta
                                            </button>
                                        </div>
                                    )}

                                    {coleta.modelo_preco === 'negociavel' && (
                                        <button onClick={() => onExpandir('proposta')} className="w-full py-3 bg-j-tint text-j-tint-ink text-base font-semibold rounded-xl hover:opacity-90 transition-colors">
                                            💬 Enviar Proposta
                                        </button>
                                    )}

                                    {!coleta.modelo_preco && (
                                        <button onClick={() => onExpandir('proposta')} className="w-full py-3 bg-j-tint text-j-tint-ink text-base font-semibold rounded-xl hover:opacity-90 transition-colors">
                                            🛒 Comprar Coleta
                                        </button>
                                    )}
                                </div>
                            )}

                            {/* Dono: revisão */}
                            {!isExpanded && isMyColeta && (
                                <div className="mt-5 pt-4 border-t">
                                    <div className="text-center py-3 px-4 bg-j-fill border border-j-sep rounded-xl">
                                        <p className="text-sm text-j-fg2 font-medium"><i className="fas fa-eye mr-1"></i> Sua coleta</p>
                                        <p className="text-xs text-j-fg2 mt-1">Visível para compradores no mapa</p>
                                    </div>
                                </div>
                            )}
                        </div>
                    </div>

                    {/* LADO DIREITO — Fluxo expandido */}
                    {isExpanded && (
                        <div className="flex-1 overflow-y-auto p-5 bg-j-fill ">
                            {error && <p className="text-xs text-j-bad mb-3 bg-j-bad-bg p-2 rounded">{error}</p>}

                            {fluxoEtapa === 'proposta' && (
                                <div className="space-y-4">
                                    <h4 className="font-bold text-j-fg ">Enviar Proposta</h4>
                                    <p className="text-sm text-j-fg2 ">Informe o valor que deseja pagar por esta coleta.</p>
                                    <input type="number" min="0" step="0.01" placeholder="Valor (R$)" value={valorProposta} onChange={e => setValorProposta(e.target.value)} className="w-full px-4 py-3 border rounded-xl text-sm" />
                                    <input type="text" placeholder="Justificativa (opcional)" value={justificativa} onChange={e => setJustificativa(e.target.value)} className="w-full px-4 py-3 border rounded-xl text-sm" />
                                    <button onClick={handleEnviarProposta} disabled={isLoading} className="w-full py-3 bg-j-tint text-j-tint-ink font-semibold rounded-xl hover:opacity-90 disabled:opacity-40">
                                        {isLoading ? 'Enviando...' : 'Enviar Proposta'}
                                    </button>
                                </div>
                            )}

                            {fluxoEtapa === 'aguardando' && (
                                <div className="text-center py-10">
                                    <i className="fas fa-clock text-j-warn text-4xl mb-3"></i>
                                    <h4 className="font-bold text-j-fg text-lg">Aguardando vendedor</h4>
                                    <p className="text-sm text-j-fg2 mt-2">Você será notificado quando o vendedor responder.</p>
                                    <p className="text-xs text-j-fg2 mt-1">
                                        Se ele sugerir outro valor, você aceita, recusa ou responde em
                                        <span className="font-semibold"> Minhas Compras</span>.
                                    </p>
                                </div>
                            )}

                            {fluxoEtapa === 'agendamento' && (
                                <div className="space-y-4">
                                    <h4 className="font-bold text-j-fg ">Escolha data e horário</h4>
                                    {carregandoJanelas ? (
                                        <div className="text-center py-8">
                                            <i className="fas fa-spinner fa-spin text-j-fg2 text-3xl mb-3"></i>
                                            <p className="text-sm text-j-fg2 ">Carregando horários...</p>
                                        </div>
                                    ) : erroJanelas ? (
                                        <div className="text-center py-8">
                                            <i className="fas fa-triangle-exclamation text-j-bad text-3xl mb-3"></i>
                                            <p className="text-sm text-j-bad ">{erroJanelas}</p>
                                            <p className="text-xs text-j-fg2 mt-1">Tente novamente em instantes.</p>
                                        </div>
                                    ) : disponibilidades.length === 0 ? (
                                        <div className="text-center py-8">
                                            <i className="fas fa-calendar-times text-j-fg2 text-3xl mb-3"></i>
                                            <p className="text-sm text-j-fg2 ">Nenhum horário disponível.</p>
                                            <p className="text-xs text-j-fg2 mt-1">O vendedor precisa cadastrar disponibilidades.</p>
                                        </div>
                                    ) : (
                                        <div className="space-y-2 max-h-52 overflow-y-auto">
                                            {disponibilidades.map(slot => {
                                                const tipos = Array.isArray(slot.tiposLogistica) ? slot.tiposLogistica : JSON.parse(slot.tiposLogistica || '["retirada"]');
                                                const modo = modoExatoDoTransporte(tipos);
                                                return (
                                                    <button key={slot.id} onClick={() => { setSelectedSlot(slot); setTipoEscolhido(null); }} className={`w-full p-3 border rounded-xl text-left text-sm ${selectedSlot?.id === slot.id ? 'border-j-tint bg-j-tint-bg ' : 'hover:bg-j-card border-j-sep '}`}>
                                                        <span className="font-medium">{formatDate(slot.dia)} • {formatTime(slot.horaInicio)} - {formatTime(slot.horaFim)}</span>
                                                        <div className="flex gap-1 mt-1">
                                                            {modo
                                                                ? <span className="bg-j-card border px-2 py-0.5 rounded text-xs">{ROTULO_DO_MODO_PARA_COMPRADOR[modo]}</span>
                                                                : tipos.map(t => <span key={t} className="bg-j-card border px-2 py-0.5 rounded text-xs">{t === 'retirada' ? '🚗 Retirada' : t === 'entrega_gerador' ? '📦 Entrega' : '🚚 Transportadora'}</span>)}
                                                        </div>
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
                                    {/* Janela na regra de "Quem faz o transporte?"
                                        (30/11/2026). No modo do comprador a única
                                        pergunta é se ele tem transporte próprio; nos
                                        outros dois não há escolha, só a frase de quem
                                        leva. O total vem da prévia do servidor e muda
                                        na hora com a resposta. */}
                                    {selectedSlot && modoExatoDoTransporte(tiposDoSlot(selectedSlot)) && (() => {
                                        const modo = modoExatoDoTransporte(tiposDoSlot(selectedSlot));
                                        const tipo = modo === 'comprador' ? tipoEscolhido : TIPOS_DO_MODO[modo][0];
                                        const conta = previa(tipo);
                                        return (
                                            <div className="mt-3 space-y-3">
                                                {modo === 'comprador' ? (
                                                    <div>
                                                        <p className="text-xs font-semibold text-j-fg2 mb-1">Você tem transporte próprio?</p>
                                                        <JSegmented
                                                            rotulo="Você tem transporte próprio?"
                                                            valor={tipoEscolhido}
                                                            onChange={setTipoEscolhido}
                                                            opcoes={[
                                                                { valor: 'retirada', rotulo: 'Sim, eu busco' },
                                                                { valor: 'terceirizada', rotulo: 'Não, quero transportadora' }
                                                            ]}
                                                        />
                                                        <p className="text-xs text-j-fg2 mt-1">
                                                            {tipoEscolhido === 'retirada'
                                                                ? 'Você busca no endereço do vendedor. O frete não entra no total.'
                                                                : tipoEscolhido === 'terceirizada'
                                                                    ? 'Depois do pagamento, a solicitação vai para as transportadoras. O frete entra no total.'
                                                                    : 'Responda para ver o total.'}
                                                        </p>
                                                    </div>
                                                ) : (
                                                    <p className="text-sm text-j-fg">{INFO_DO_MODO[modo].compra}</p>
                                                )}
                                                {conta && (
                                                    <div className="bg-j-card rounded-xl p-3">
                                                        <JKeyValues itens={[
                                                            ['Material', reaisJ(conta.valorMaterial)],
                                                            ['Frete', Number(conta.freteCobrado) > 0 ? reaisJ(conta.freteCobrado) : 'sem frete'],
                                                            ['Taxa da plataforma', reaisJ(conta.comissaoComprador)],
                                                            ['Total', <span className="j-total">{reaisJ(conta.totalComprador)}</span>]
                                                        ]} />
                                                    </div>
                                                )}
                                            </div>
                                        );
                                    })()}

                                    {selectedSlot && !modoExatoDoTransporte(tiposDoSlot(selectedSlot)) && tiposDoSlot(selectedSlot).length > 1 && (
                                        <div className="mt-3">
                                            <p className="text-xs font-semibold text-j-fg2 mb-1">Como o material sai?</p>
                                            <div className="space-y-1">
                                                {tiposDoSlot(selectedSlot).map(t => (
                                                    <button
                                                        key={t}
                                                        onClick={() => setTipoEscolhido(t)}
                                                        className={`w-full p-2 border rounded-xl text-left text-sm ${tipoEscolhido === t ? 'border-j-tint bg-j-tint-bg   ' : 'border-j-sep hover:bg-j-card '}`}
                                                    >
                                                        {ROTULO_MODALIDADE[t] ? ROTULO_MODALIDADE[t].icone + ' ' + ROTULO_MODALIDADE[t].titulo : t}
                                                        {ROTULO_MODALIDADE[t] && <span className="block text-xs text-j-fg2 ">{ROTULO_MODALIDADE[t].detalhe}</span>}
                                                    </button>
                                                ))}
                                            </div>
                                        </div>
                                    )}

                                    {selectedSlot && (
                                        <button
                                            onClick={handleAgendar}
                                            disabled={isLoading || (tiposDoSlot(selectedSlot).length > 1 && !tipoEscolhido)}
                                            className="w-full py-3 bg-j-tint text-j-tint-ink font-semibold rounded-xl disabled:opacity-40 mt-3"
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
                                    <i className="fas fa-hourglass-half text-j-warn text-3xl"></i>
                                    <h4 className="font-bold text-j-fg ">Aguardando o vendedor</h4>
                                    <p className="text-sm text-j-fg2 ">
                                        Ele ainda precisa aceitar a compra na data que você escolheu.
                                    </p>
                                    <p className="text-xs text-j-fg2 mt-2">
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
