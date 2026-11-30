// ===================================================================
// COMPONENTE PRINCIPAL (APP)


// ===================================================================

// Notificações que mudam a compra por fora desta aba: o pagamento que o
// provedor aprovou e o transporte que outra pessoa aceitou. Só elas justificam
// recarregar as coletas no meio do polling; recarregar a cada 10 s varreria o
// banco à toa para o usuário que está apenas lendo a tela.
const NOTIFICACOES_QUE_RECARREGAM_COLETAS = [
    'pagamento_pendente',
    'pagamento_confirmado',
    'pagamento_recusado',
    'pagamento_liberado',
    'pagamento_estornado',
    'proposta_transporte',
    'transporte_aceito',
    'transporte_recusado',
    'coleta_em_transito',
    'coleta_finalizada'
];

const App = () => {
    const [auth, setAuth] = useState({ token: null, user: null });
    const [coletas, setColetas] = useState([]);
    const [notifications, setNotifications] = useState([]);
    const [isLoading, setIsLoading] = useState(true);
    const [isEditModalOpen, setIsEditModalOpen] = useState(false);

    const [appView, setAppView] = useState('landing');
    const [authInitialView, setAuthInitialView] = useState('login');

    const [currentView, setCurrentView] = useState('cadastrar');

    const [activeChatId, setActiveChatId] = useState(null);
    const [profileUserId, setProfileUserId] = useState(null);

    // Expor setProfileUserId globalmente para o CardFlutuanteCompra poder abrir perfil
    window.__setProfileUserId = setProfileUserId;
    const [mapFilters, setMapFilters] = useState(null);

    // Estado para fluxo de compra
    const [compraModal, setCompraModal] = useState({ open: false, coletaId: null, action: null });

    // Etapa 10 do fluxo: o resumo que aparece depois que o comprador confirma o
    // recebimento com a foto. Mora aqui, e não em Minhas Compras, porque dele
    // sai o caminho para o chat, que é troca de tela.
    const [compraConcluida, setCompraConcluida] = useState({ open: false, coletaId: null });

    // Situação do pagamento de cada compra que pode estar esperando
    // transportadora, indexada pelo id da coleta. O pagamento não vem junto da
    // coleta em GET /coletas, então é consultado à parte.
    const [pagamentosEspera, setPagamentosEspera] = useState({});

    // Marca do último polling de notificações. O aviso de espera usa isto para
    // dizer ao comprador a que horas a informação na tela foi conferida.
    const [conferidoEm, setConferidoEm] = useState(() => Date.now());

    // Ids de notificação já vistos por este login. Sem essa memória não dá para
    // distinguir notificação nova de notificação que já estava na lista.
    const idsNotificacoesVistas = useRef(new Set());

    // Marca da última recarga das coletas.
    //
    // O pagamento não vem dentro da coleta: cada tela o consulta à parte. Só
    // que quando o provedor aprova o Pix a coleta volta do servidor igualzinha,
    // e sem esta marca mudando as telas não têm o que observar para reconsultar
    // — quem pagou ficava olhando um card parado. É ela que as telas recebem
    // como `atualizadoEm`.
    const [recarregadoEm, setRecarregadoEm] = useState(() => Date.now());

    // Recarrega a lista do servidor. Várias telas precisam disso depois de uma
    // ação que muda o estado da coleta, e cada uma reimplementava o próprio.
    const recarregarColetas = async () => {
        try {
            setColetas(await fakeApi.getColetas());
        } catch (err) {
            console.error('Falha ao recarregar coletas:', err.message);
        } finally {
            // A marca avança mesmo se a lista falhar: o que as telas precisam
            // saber é que houve um pedido de atualização, e a consulta do
            // pagamento é outra chamada, que pode muito bem dar certo.
            setRecarregadoEm(Date.now());
        }
    };

    const abrirChat = (collectionId) => {
        setActiveChatId(collectionId);
        setCurrentView('chat');
    };

    // ================== FUNÇÃO DE LOGOUT ==================
    const handleLogout = (showNotification = true) => {
        localStorage.removeItem('authToken');
        localStorage.removeItem('authUser');
        localStorage.removeItem('sessionExpiry');

        setAuth({ token: null, user: null });
        setColetas([]);
        setNotifications([]);
        setPagamentosEspera({});
        // Zera a memória de notificações vistas: o próximo login é outra pessoa,
        // e os ids dela não têm relação com os desta sessão.
        idsNotificacoesVistas.current = new Set();
        setAppView('landing');
        if (showNotification) {
            window.showToast && window.showToast({ type: 'warning', title: 'Sessão expirada', message: 'Por favor, faça login novamente.' });
        }
    };

    // ================== FUNÇÃO DE LOGIN ==================
    const handleLoginSuccess = (token, user) => {
        const expiryTime = new Date().getTime() + (2 * 60 * 60 * 1000);
        localStorage.setItem('authToken', token);
        localStorage.setItem('authUser', JSON.stringify(user));
        localStorage.setItem('sessionExpiry', expiryTime);
        setAuth({ token, user });
        setCurrentView('cadastrar');
        setAppView('landing');
    };

    // ================== VERIFICAÇÃO DE EXPIRAÇÃO ==================
    useEffect(() => {
        try {
            const token = localStorage.getItem('authToken');
            const user = localStorage.getItem('authUser');
            const expiry = localStorage.getItem('sessionExpiry');
            const currentTime = new Date().getTime();

            if (token && user && expiry) {
                if (currentTime > parseInt(expiry, 10)) {
                    console.log('Sessão expirada devido ao tempo limite.');
                    handleLogout();
                } else {
                    setAuth({ token, user: JSON.parse(user) });
                }
            } else if (token && user) {
                console.log('Dados de sessão incompletos (falta expiry). Forçando logout.');
                handleLogout(false);
            }
        } catch (e) {
            console.error("Erro ao carregar auth do localStorage", e);
            localStorage.clear();
        }
        setIsLoading(false);
    }, []);

    // ================== Carregamento de dados ==================
    useEffect(() => {
        if (auth.token) {
            setIsLoading(true);
            fakeApi.getColetas()
                .then(setColetas)
                .catch(err => console.error("Erro ao buscar coletas:", err.message))
                .finally(() => setIsLoading(false));

            if (auth.user) {
                fakeApi.getNotifications()
                    .then(lista => {
                        setNotifications(lista);
                        // Marca o que já existia. Sem isto o primeiro polling
                        // trataria a lista inteira como novidade e recarregaria
                        // as coletas sem motivo.
                        lista.forEach(n => idsNotificacoesVistas.current.add(n.id));
                    })
                    .catch(err => console.error("Erro ao buscar notificações:", err.message));
            }
        }
    }, [auth.token]);

    // ================== Reconciliação de tema (issue #31) ==================
    // O tema já é aplicado ao navegador antes de qualquer coisa (tema.js roda
    // no <head>, direto do localStorage). Aqui só reconciliamos essa escolha
    // rápida com a fonte verdadeira, que é a conta: se o servidor tiver uma
    // preferência, ela vence (outro aparelho pode ter trocado por último); se
    // não tiver (conta anterior a esta tela), o valor local sobe para lá — é
    // isso que faz o tema PERSISTIR ENTRE VISITAS de verdade, e não só neste
    // navegador. Usuário sem login (auth.token vazio) fica só com o
    // localStorage, que é o que tema.js já cuida sozinho.
    //
    // Guarda typeof: sem build step, o navegador pode estar com uma versão
    // em cache de api.js anterior a getPreferencias/salvarPreferencias.
    useEffect(() => {
        if (!auth.token) return;
        if (!window.Tema || typeof window.Tema.reconciliar !== 'function') return;
        if (typeof fakeApi.getPreferencias !== 'function') return;

        let cancelado = false;
        fakeApi.getPreferencias()
            .then(prefs => {
                if (cancelado) return;
                const temaDoServidor = prefs && prefs.aparencia && prefs.aparencia.tema;
                const resultado = window.Tema.reconciliar(temaDoServidor);
                if (resultado.precisaSubir && typeof fakeApi.salvarPreferencias === 'function') {
                    fakeApi.salvarPreferencias({ aparencia: { tema: resultado.valor } })
                        .catch(err => console.warn('Não foi possível gravar o tema no servidor:', err.message));
                }
            })
            .catch(err => console.warn('Não foi possível buscar preferências para reconciliar o tema:', err.message));

        return () => { cancelado = true; };
    }, [auth.token]);

    // ================== Polling de notificações (a cada 10s) ==================
    useEffect(() => {
        if (!auth.token || !auth.user) return;
        const interval = setInterval(() => {
            fakeApi.getNotifications()
                .then(lista => {
                    setNotifications(lista);
                    setConferidoEm(Date.now());

                    const vistas = idsNotificacoesVistas.current;
                    const novas = lista.filter(n => !vistas.has(n.id));
                    novas.forEach(n => vistas.add(n.id));

                    // Este é o substituto do tempo real que o projeto não tem:
                    // o pagamento aprovado e a transportadora que aceitou
                    // acontecem longe desta aba, e sem recarregar aqui a tela só
                    // se corrigia quando o usuário navegava para outro lugar.
                    const mexeNaCompra = novas.some(
                        n => NOTIFICACOES_QUE_RECARREGAM_COLETAS.indexOf(n.type) !== -1
                    );
                    if (mexeNaCompra) recarregarColetas();
                })
                .catch(err => console.warn("Polling notificações:", err.message));
        }, 10000);
        return () => clearInterval(interval);
    }, [auth.token, auth.user]);

    /**
     * ATUALIZAÇÃO AUTOMÁTICA das telas de lista.
     *
     * O polling de notificações acima já recarregava as coletas — mas só
     * quando chegava uma notificação DESTE usuário sobre UMA COMPRA DELE.
     * Tudo o que acontece fora disso ficava parado até alguém recarregar a
     * página: card novo publicado por outro vendedor no mapa, proposta que
     * mudou de estado, compra que o vendedor aceitou. O autor descreveu o
     * efeito em 20/09/2026 — "muito arcaico e ruim para o usuário", e é.
     *
     * Vale só nas três telas de lista, e não no app inteiro: recarregar a
     * lista de coletas embaixo de quem está preenchendo o cadastro de resíduo
     * ou lendo o chat é gastar rede para atrapalhar.
     *
     * As três regras são as mesmas do polling do chat, e pelas mesmas razões:
     *   - só com a aba VISÍVEL, porque aba em segundo plano não tem ninguém
     *     olhando e a Render é plano gratuito;
     *   - recarrega NA HORA quando a aba volta a ficar visível, que é
     *     exatamente quando o usuário quer ver o estado atual;
     *   - limpa o timer ao trocar de tela, senão cada navegação deixa um
     *     intervalo vivo e a página passa a disparar várias consultas por
     *     ciclo.
     *
     * 20 s, e não os 5 s do chat: lista de compras não muda a cada segundo, e
     * cada ciclo aqui é uma consulta que devolve todas as coletas.
     */
    useEffect(() => {
        const TELAS_QUE_ATUALIZAM = ['gestao', 'minhas-compras', 'propostas-recebidas'];
        if (!auth.token || !auth.user) return;
        if (TELAS_QUE_ATUALIZAM.indexOf(currentView) === -1) return;

        const INTERVALO_MS = 20000;
        let timer = null;

        const agendar = () => {
            clearTimeout(timer);
            timer = setTimeout(ciclo, INTERVALO_MS);
        };

        const ciclo = () => {
            if (document.visibilityState !== 'visible') {
                agendar();
                return;
            }
            // `recarregarColetas` já engole o próprio erro e avança a marca de
            // atualização: falha de rede aqui não pode virar mensagem na tela
            // a cada 20 segundos.
            recarregarColetas().finally(agendar);
        };

        const aoVoltarAVer = () => {
            if (document.visibilityState !== 'visible') return;
            clearTimeout(timer);
            ciclo();
        };

        agendar();
        document.addEventListener('visibilitychange', aoVoltarAVer);

        return () => {
            clearTimeout(timer);
            document.removeEventListener('visibilitychange', aoVoltarAVer);
        };
    }, [auth.token, auth.user, currentView]);

    // Diz ao registro de erros (js/registro-navegador.js) em que tela a
    // pessoa está, para o erro chegar aos Logs com contexto. O painel de
    // administração informa a própria tela (AdminLayout.jsx).
    useEffect(() => {
        if (appView === 'workspace' && ehAdministrador(auth.user)) return;
        window.rotaVerdeTela = appView === 'workspace' ? currentView : appView;
    }, [appView, currentView, auth.user]);

    // Compras minhas, com transporte terceirizado, que ainda não têm
    // transportadora definida: são as candidatas ao aviso de espera.
    const candidatasEspera = coletas.filter(c =>
        auth.user &&
        c.comprador_id === auth.user.id &&
        c.tipo_logistica === 'terceirizada' &&
        !c.transportadora_id &&
        c.status !== 'Recolhida' &&
        c.status !== 'Cancelada'
    );

    // O aviso só vale para compra já paga: antes do pagamento a solicitação de
    // transporte nem existe, e dizer que estamos procurando transportadora
    // seria mentir para o comprador.
    useEffect(() => {
        const ids = candidatasEspera.map(c => c.collection_id);
        if (!auth.token || ids.length === 0) {
            setPagamentosEspera(anterior =>
                Object.keys(anterior).length === 0 ? anterior : {}
            );
            return;
        }

        let cancelado = false;
        Promise.all(ids.map(id =>
            fakeApi.getPagamento(id)
                .then(p => ({ id: id, situacao: p && p.situacao }))
                // Compra sem pagamento ainda devolve erro, e isso é resposta
                // válida: significa apenas que não há nada em custódia.
                .catch(() => ({ id: id, situacao: null }))
        )).then(resultados => {
            if (cancelado) return;
            const mapa = {};
            resultados.forEach(r => { mapa[r.id] = r.situacao; });
            setPagamentosEspera(mapa);
        });

        return () => { cancelado = true; };
    }, [coletas, auth.token]);

    const comprasEsperandoTransportadora = candidatasEspera.filter(
        c => pagamentosEspera[c.collection_id] === 'em_custodia'
    );

    // ================== FUNÇÕES DE PERFIL E AÇÕES ==================
    const handleOpenEditModal = () => setIsEditModalOpen(true);
    const handleCloseEditModal = () => setIsEditModalOpen(false);

    const handleSaveProfile = async (updatedData) => {
        try {
            const updatedUser = await fakeApi.updateUser(auth.user.id, updatedData);
            setAuth({ ...auth, user: updatedUser });
            localStorage.setItem('authUser', JSON.stringify(updatedUser));
            handleCloseEditModal();
        } catch (error) {
            console.error("Erro ao salvar perfil:", error.message);
            throw error;
        }
    };

    const handleMarkAsRead = async () => {
        try {
            const updatedNotifications = await fakeApi.markNotificationsAsRead();
            setNotifications(updatedNotifications);
        } catch (error) {
            console.error("Erro ao marcar notificações como lidas:", error);
        }
    };

    const handleColetaCriada = (newCollection) => {
        setColetas([...coletas, newCollection]);
        setCurrentView('minhas-coletas');
    };

    const handleCompleteCollection = (collectionId) => {
        const coleta = coletas.find(c => c.collection_id === collectionId);
        if (!coleta) return;

        // Coleta com comprador tem dinheiro em custódia e só se encerra pela
        // confirmação do comprador, com foto. Marcar 'Recolhida' aqui, na
        // memória do navegador, liberaria o repasse na tela sem que o servidor
        // soubesse de nada — e ainda por decisão de quem não pagou.
        if (coleta.comprador_id) {
            window.showToast && window.showToast({
                type: 'warning',
                title: 'Esta coleta tem comprador',
                message: 'Quem encerra é o comprador, em Minhas Compras, anexando a foto do material recebido.'
            });
            return;
        }

        const updatedColetas = coletas.map(c => {
            if (c.collection_id === collectionId) {
                return { ...c, status: 'Recolhida' };
            }
            return c;
        });
        setColetas(updatedColetas);

        const newNotification = {
            id: Date.now(),
            type: 'route_completed',
            message: `Coleta "${coleta.empresa}" foi finalizada.`,
            time: 'Agora mesmo',
            unread: true
        };
        setNotifications(prev => [newNotification, ...prev]);
    };

    if (isLoading && !auth.token) return <div className="flex items-center justify-center min-h-screen">Carregando...</div>;

    if (appView === 'landing') {
        return (
            <LandingPage
                user={auth.user}
                onLoginClick={() => { setAuthInitialView('login'); setAppView('auth'); }}
                onRegisterClick={() => { setAuthInitialView('register'); setAppView('auth'); }}
                onWorkspaceClick={() => setAppView('workspace')}
                onLogout={() => handleLogout(false)}
            />
        );
    }

    if (appView === 'auth') {
        return <AuthPage onLoginSuccess={handleLoginSuccess} initialViewMode={authInitialView} onBackClick={() => setAppView('landing')} />;
    }

    // Administrador ganha o painel de administração no lugar do app de
    // usuário. Fica DEPOIS de todos os hooks (as regras dos hooks exigem a mesma
    // ordem em toda renderização) e antes de qualquer coisa que dependa de
    // coleta, rota ou proposta, que o painel não usa. Quem decide se a pessoa
    // PODE ver os dados é o servidor; isto só escolhe a tela.
    if (ehAdministrador(auth.user)) {
        return (
            <AdminApp
                user={auth.user}
                onLogout={() => handleLogout(false)}
                onBackToSite={() => setAppView('landing')}
            />
        );
    }

    const minhasColetas = coletas.filter(c => c.user_id === auth.user.id);

    // ================== HANDLER DE COMPRA (do mapa) ==================
    // Agora o fluxo de compra é feito inteiramente pelo CardFlutuanteCompra
    // Não precisamos mais de handlers aqui para o mapa

    const coletaDaCompraConcluida = compraConcluida.coletaId
        ? coletas.find(c => c.collection_id === compraConcluida.coletaId) || null
        : null;

    const renderView = () => {
        if (isLoading) return <div className="flex items-center justify-center p-8">Carregando dados...</div>;

        switch (currentView) {
            case 'cadastrar': return <CadastrarResiduo user={auth.user} onColetaCriada={handleColetaCriada} />;
            case 'minhas-coletas': return <MinhasColetasUsuario coletas={minhasColetas} />;
            case 'gestao': return <GestaoDeRotas coletas={coletas} onViewProfile={setProfileUserId} filters={mapFilters} onColetasAtualizadas={setColetas} />;
            // A rota do dia vem do servidor (GET /rota/minha), só com as paradas de
            // quem está logado: a lista de coletas do mapa não entra mais aqui.
            case 'minha-rota': return <MinhaRota onNavigateChat={abrirChat} />;
            case 'minhas-compras': return (
                <MinhasCompras
                    coletas={coletas}
                    user={auth.user}
                    onNavigateChat={abrirChat}
                    onAtualizar={recarregarColetas}
                    // Sem isto a tela consultava o pagamento uma vez só: quem
                    // paga por Pix aprova no banco e volta para um card que
                    // continuaria dizendo "pagamento pendente".
                    atualizadoEm={recarregadoEm}
                    onCompraConcluida={(coletaId) => setCompraConcluida({ open: true, coletaId: coletaId })}
                />
            );
            // O vendedor também depende da marca: é ela que faz o botão de
            // iniciar a entrega aparecer assim que o comprador paga, sem que
            // ele precise recarregar a página.
            case 'propostas-recebidas': return <PropostasRecebidas user={auth.user} coletas={coletas} onNavigateChat={abrirChat} onAtualizar={recarregarColetas} atualizadoEm={recarregadoEm} />;
            case 'transportes': return temPapel(auth.user, 'transportadora')
                ? <TransportesDisponiveis user={auth.user} onAtualizar={recarregarColetas} atualizadoEm={recarregadoEm} />
                : <AvisoSemPerfilTransportadora />;
            case 'relatorios': return <Relatorios coletas={coletas} />;
            case 'configuracoes': return <Configuracoes user={auth.user} onOpenEditProfile={handleOpenEditModal} />;
            case 'chat': return (
                <div className="h-full flex flex-col">
                    <h2 className="text-3xl font-bold mb-6">Chat</h2>
                    <div className="flex-1 min-h-0">
                        <ChatView coletas={coletas} currentUser={auth.user} onNavigate={setCurrentView} initialCollectionId={activeChatId} />
                    </div>
                </div>
            );
            default: return <CadastrarResiduo user={auth.user} onColetaCriada={handleColetaCriada} />;
        }
    };

    return (
        <>
            <AppLayout
                user={auth.user}
                currentView={currentView}
                onNavigate={setCurrentView}
                onLogout={() => handleLogout(false)}
                onOpenEditProfile={handleOpenEditModal}
                notifications={notifications}
                onMarkAsRead={handleMarkAsRead}
                onBackToSite={() => setAppView('landing')}
                headerExtra={currentView === 'gestao' ? <MapFilterBar coletas={coletas} onFilterChange={setMapFilters} /> : null}
            >
                {/* Uma tela que quebra vira um aviso com o menu ainda ao lado,
                    em vez de levar o app inteiro junto. */}
                <LimiteDeErro key={currentView} tela={currentView}>
                    {renderView()}
                </LimiteDeErro>
            </AppLayout>

            <EditProfileModal
                isOpen={isEditModalOpen}
                onClose={handleCloseEditModal}
                onSave={handleSaveProfile}
                currentUser={auth.user}
            />

            {profileUserId && (
                <UserProfileModal userId={profileUserId} onClose={() => setProfileUserId(null)} />
            )}

            {compraConcluida.open && (
                <CompraConcluidaModal
                    isOpen={compraConcluida.open}
                    coletaId={compraConcluida.coletaId}
                    coleta={coletaDaCompraConcluida}
                    onClose={() => setCompraConcluida({ open: false, coletaId: null })}
                    onEnviarMensagem={abrirChat}
                    onVerCompras={() => setCurrentView('minhas-compras')}
                />
            )}

            {/* Fica no App, e não em Minhas Compras, justamente para acompanhar
                o comprador em qualquer tela: a espera por transportadora não tem
                hora para acabar e não pode prender ninguém numa tela só. */}
            <EsperaTransportadora
                compras={comprasEsperandoTransportadora}
                atualizadoEm={conferidoEm}
                onAbrirCompra={() => setCurrentView('minhas-compras')}
                onAtualizarAgora={recarregarColetas}
            />
        </>
    );
};
