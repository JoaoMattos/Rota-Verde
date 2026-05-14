// ===================================================================
// COMPONENTE PRINCIPAL (APP)
// ===================================================================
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
    const [mapFilters, setMapFilters] = useState(null);

    // Estado para fluxo de compra
    const [compraModal, setCompraModal] = useState({ open: false, coletaId: null, action: null });

    // ================== FUNÇÃO DE LOGOUT ==================
    const handleLogout = (showNotification = true) => {
        localStorage.removeItem('authToken');
        localStorage.removeItem('authUser');
        localStorage.removeItem('sessionExpiry');

        setAuth({ token: null, user: null });
        setColetas([]);
        setNotifications([]);
        setAppView('landing');
        if (showNotification) {
            window.showToast && window.showToast({ type: 'warning', title: 'Sessão expirada', message: 'Por favor, faça login novamente.' });
        }
    };

    // ================== FUNÇÃO DE LOGIN ==================
    const handleLoginSuccess = (token, user) => {
        const expiryTime = new Date().getTime() + (0.10 * 60 * 60 * 1000);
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
                    .then(setNotifications)
                    .catch(err => console.error("Erro ao buscar notificações:", err.message));
            }
        }
    }, [auth.token]);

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

    const handleApproveCollection = (collectionId) => {
        const coleta = coletas.find(c => c.collection_id === collectionId);
        if (!coleta) return;

        const updatedColetas = coletas.map(c => {
            if (c.collection_id === collectionId) {
                return {
                    ...c,
                    status: 'Agendada',
                    scheduled_date: new Date().toISOString().split('T')[0],
                    assigned_to: auth.user.full_name,
                    company_id: auth.user.company_id,
                    empresa: auth.user.full_name,
                    company_name: auth.user.full_name
                };
            }
            return c;
        });
        setColetas(updatedColetas);

        const newNotification = {
            id: Date.now(),
            type: 'route_completed',
            message: `Coleta "${coleta.empresa}" agendada por você.`,
            time: 'Agora mesmo',
            unread: true
        };
        setNotifications(prev => [newNotification, ...prev]);

        fakeApi.sendMessage(collectionId, 'Empresa', 'Olá! Sua coleta foi aprovada e já está na nossa rota. Estamos a caminho.')
            .then(() => {
                setActiveChatId(collectionId);
                setCurrentView('chat');
            });
    };

    const handleCompleteCollection = (collectionId) => {
        const coleta = coletas.find(c => c.collection_id === collectionId);
        if (!coleta) return;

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

    const minhasColetas = coletas.filter(c => c.user_id === auth.user.id);

    // ================== HANDLER DE COMPRA (do mapa) ==================
    const handleComprarColeta = async (collectionId, action) => {
        if (action === 'aceitar') {
            try {
                await fakeApi.aceitarPrecoFixo(collectionId);
                window.showToast && window.showToast({ type: 'success', title: 'Compra aceita!', message: 'Agora escolha a data de agendamento.' });
                // Recarregar coletas
                const updatedColetas = await fakeApi.getColetas();
                setColetas(updatedColetas);
            } catch (err) {
                window.showToast && window.showToast({ type: 'error', title: 'Erro', message: err.message });
            }
        } else if (action === 'proposta') {
            const valor = prompt('Qual valor você propõe? (R$)');
            if (!valor || isNaN(parseFloat(valor))) return;
            const justificativa = prompt('Justificativa (opcional):') || '';
            try {
                await fakeApi.enviarProposta(collectionId, parseFloat(valor), justificativa);
                window.showToast && window.showToast({ type: 'success', title: 'Proposta enviada!', message: 'Aguarde a resposta do vendedor.' });
                const updatedColetas = await fakeApi.getColetas();
                setColetas(updatedColetas);
            } catch (err) {
                window.showToast && window.showToast({ type: 'error', title: 'Erro', message: err.message });
            }
        }
    };

    // ================== HANDLER FINALIZAR ENTREGA ==================
    const handleFinalizarEntrega = async (collectionId) => {
        if (!confirm('Confirma que o material foi recebido?')) return;
        try {
            await fakeApi.finalizarEntrega(collectionId);
            window.showToast && window.showToast({ type: 'success', title: 'Entrega finalizada!', message: 'Compra concluída com sucesso.' });
            const updatedColetas = await fakeApi.getColetas();
            setColetas(updatedColetas);
        } catch (err) {
            window.showToast && window.showToast({ type: 'error', title: 'Erro', message: err.message });
        }
    };

    const renderView = () => {
        if (isLoading) return <div className="flex items-center justify-center p-8">Carregando dados...</div>;

        switch (currentView) {
            case 'cadastrar': return <CadastrarResiduo user={auth.user} onColetaCriada={handleColetaCriada} />;
            case 'minhas-coletas': return <MinhasColetasUsuario coletas={minhasColetas} />;
            case 'gestao': return <GestaoDeRotas coletas={coletas} onApproveCollection={handleApproveCollection} onViewProfile={setProfileUserId} onComprarColeta={handleComprarColeta} filters={mapFilters} />;
            case 'minha-rota': return <MinhaRota coletas={coletas} onCompleteCollection={handleCompleteCollection} />;
            case 'minhas-compras': return <MinhasCompras coletas={coletas} user={auth.user} onNavigateChat={(id) => { setActiveChatId(id); setCurrentView('chat'); }} onFinalizarEntrega={handleFinalizarEntrega} />;
            case 'relatorios': return <Relatorios coletas={coletas} />;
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
                {renderView()}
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
        </>
    );
};
