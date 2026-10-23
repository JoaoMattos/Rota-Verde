// LAYOUT PRINCIPAL DO APP (Empresa/Cooperativa)
//
// Moldura de toda tela logada: sem as variantes dark: aqui, o tema escuro
// (issue #31) não aparece em lugar nenhum, mesmo em telas que já o suportam
// por dentro. É por isso que este arquivo ganhou dark: mesmo não sendo,
// sozinho, uma tela de negócio.
const AppLayout = ({ user, onLogout, children, currentView, onNavigate, onOpenEditProfile, notifications, onMarkAsRead, onBackToSite, headerExtra }) => {
    const navItems = [
        { id: 'gestao', icon: 'fa-map-location-dot', label: 'Mapa' },
        { id: 'minha-rota', icon: 'fa-route', label: 'A Minha Rota' },
        { id: 'cadastrar', icon: 'fa-plus', label: 'Cadastrar Resíduo' },
        { id: 'minhas-coletas', icon: 'fa-list-check', label: 'Minhas Coletas' },
        { id: 'propostas-recebidas', icon: 'fa-hand-holding-usd', label: 'Propostas Recebidas' },
        { id: 'minhas-compras', icon: 'fa-shopping-bag', label: 'Minhas Compras' },
        // Porta de entrada da perna terceirizada. Sem ela o comprador pagava o
        // frete e a solicitação de transporte ficava no ar sem nenhuma tela por
        // onde uma transportadora pudesse aceitá-la. Só para quem TEM o papel:
        // o servidor recusa as rotas de /transporte aos demais, e mostrar o
        // item a todos deixava cada clique num erro de perfil.
        { id: 'transportes', icon: 'fa-truck', label: 'Transportes', papel: 'transportadora' },
        { id: 'relatorios', icon: 'fa-chart-pie', label: 'Relatórios' },
        { id: 'chat', icon: 'fa-comments', label: 'Chat' },
    ].filter(item => !item.papel || temPapel(user, item.papel));
    const [isProfileMenuOpen, setIsProfileMenuOpen] = useState(false);
    const [isNotifyMenuOpen, setIsNotifyMenuOpen] = useState(false);
    const [isSidebarOpen, setIsSidebarOpen] = useState(false);

    // Contar notificações não lidas de propostas para badge
    const unreadPropostas = notifications.filter(n => n.unread && (n.type === 'nova_negociacao' || n.type === 'compra_aceita')).length;

    const profileMenuRef = useRef(null);
    const profileTriggerRef = useRef(null);
    const notifyMenuRef = useRef(null);
    const notifyTriggerRef = useRef(null);

    useEffect(() => {
        function handleClickOutside(event) {
            if (isProfileMenuOpen && profileMenuRef.current && !profileMenuRef.current.contains(event.target) && profileTriggerRef.current && !profileTriggerRef.current.contains(event.target)) {
                setIsProfileMenuOpen(false);
            }
        }
        document.addEventListener("mousedown", handleClickOutside);
        return () => { document.removeEventListener("mousedown", handleClickOutside); };
    }, [isProfileMenuOpen]);

    useEffect(() => {
        function handleClickOutside(event) {
            if (isNotifyMenuOpen && notifyMenuRef.current && !notifyMenuRef.current.contains(event.target) && notifyTriggerRef.current && !notifyTriggerRef.current.contains(event.target)) {
                setIsNotifyMenuOpen(false);
            }
        }
        document.addEventListener("mousedown", handleClickOutside);
        return () => { document.removeEventListener("mousedown", handleClickOutside); };
    }, [isNotifyMenuOpen]);

    const hasUnreadNotifications = notifications.some(n => n.unread);
    const getNotificationIcon = (type) => {
        switch (type) {
            case 'nova_negociacao': return 'fa-hand-holding-usd text-blue-500';
            case 'negociacao_aceita': return 'fa-check-circle text-green-500';
            case 'negociacao_recusada': return 'fa-times-circle text-red-500';
            case 'compra_aceita': return 'fa-shopping-cart text-green-500';
            case 'compra_finalizada': return 'fa-check-double text-green-600';
            case 'coleta_agendada': return 'fa-calendar-check text-blue-500';
            case 'coleta_finalizada': return 'fa-check-circle text-green-500';
            case 'coleta_expirada': return 'fa-clock text-orange-500';
            case 'proposta_transporte': return 'fa-truck text-purple-500';
            case 'transporte_aceito': return 'fa-truck text-green-500';
            case 'transporte_recusado': return 'fa-truck text-red-500';
            case 'mensagem_chat': return 'fa-comment text-blue-500';
            case 'new_collection': return 'fa-truck-pickup text-blue-500';
            case 'route_completed': return 'fa-check-circle text-green-500';
            case 'system_alert': return 'fa-exclamation-triangle text-yellow-500';
            default: return 'fa-bell text-gray-500';
        }
    };
    const handleProfileClick = () => { setIsProfileMenuOpen(!isProfileMenuOpen); setIsNotifyMenuOpen(false); };
    const handleNotifyClick = () => { const opening = !isNotifyMenuOpen; setIsNotifyMenuOpen(opening); setIsProfileMenuOpen(false); if (opening && hasUnreadNotifications) { onMarkAsRead(); } };

    const handleNavClick = (viewId) => {
        onNavigate(viewId);
        setIsSidebarOpen(false);
    };

    return (
        <div className="flex h-screen bg-gray-100 dark:bg-gray-900">
            {isSidebarOpen && (
                <div
                    className="fixed inset-0 bg-black bg-opacity-50 z-20 md:hidden"
                    onClick={() => setIsSidebarOpen(false)}
                ></div>
            )}

            <aside
                className={`fixed inset-y-0 left-0 z-30 w-64 bg-white dark:bg-gray-800 shadow-lg flex flex-col transform ${isSidebarOpen ? 'translate-x-0' : '-translate-x-full'
                    } transition-transform duration-300 ease-in-out md:relative md:translate-x-0 md:flex-shrink-0`}
            >
                <div className="text-2xl font-bold text-green-600 dark:text-green-400 p-6 border-b dark:border-gray-700 flex items-center cursor-pointer hover:bg-gray-50 dark:hover:bg-gray-700 transition" onClick={onBackToSite} title="Voltar para a Landing Page"><i className="fas fa-seedling mr-3"></i>Rota Verde</div>
                <nav className="flex-grow p-4 space-y-2">
                    {navItems.map(item => (
                        <a
                            key={item.id}
                            href="#"
                            onClick={(e) => { e.preventDefault(); handleNavClick(item.id); }}
                            className={`nav-link flex items-center p-3 rounded-lg text-gray-700 dark:text-gray-200 hover:bg-gray-100 dark:hover:bg-gray-700 ${currentView === item.id ? 'active' : ''}`}
                        >
                            <i className={`fas ${item.icon} w-6`}></i>{item.label}
                            {item.id === 'propostas-recebidas' && unreadPropostas > 0 && (
                                <span className="ml-auto bg-red-500 text-white text-xs font-bold px-2 py-0.5 rounded-full">{unreadPropostas}</span>
                            )}
                        </a>
                    ))}
                </nav>
                <div className="p-4 border-t dark:border-gray-700 relative">
                    {isProfileMenuOpen && (
                        <div ref={profileMenuRef} className="absolute bottom-full left-4 right-4 mb-2 bg-white dark:bg-gray-800 shadow-xl rounded-lg border border-gray-200 dark:border-gray-700 py-2 z-10">
                            {/* "Editar Perfil" SAIU deste menu em 20/09/2026,
                                por pedido do autor: ele agora mora dentro de
                                Configuracoes, na secao Conta. Dois caminhos
                                para a mesma coisa, num menu de cinco itens,
                                fazem o usuario escolher entre portas iguais. */}
                            {/* Antes era um link morto (href="#" sem onClick). A tela de
                                Configurações (issue #31) entra aqui, no menu do perfil, e
                                não numa entrada solta em navItems: é aqui que "Editar
                                Perfil" já mora, e as duas coisas são da mesma família
                                ("ajustar a própria conta"). */}
                            <a href="#" className="block px-4 py-2 text-sm text-gray-700 dark:text-gray-200 hover:bg-gray-100 dark:hover:bg-gray-700" onClick={(e) => { e.preventDefault(); setIsProfileMenuOpen(false); onNavigate('configuracoes'); }}><i className="fas fa-cog w-6 mr-1"></i>Configurações</a>
                        </div>
                    )}
                    <div ref={profileTriggerRef} className="flex items-center mb-4 cursor-pointer hover:bg-gray-50 dark:hover:bg-gray-700 p-2 rounded-lg" onClick={handleProfileClick}>
                        <div className="w-10 h-10 rounded-full bg-gray-200 dark:bg-gray-600 flex items-center justify-center mr-3"><i className="fas fa-user text-gray-500 dark:text-gray-300"></i></div>
                        <div><p className="font-semibold text-gray-800 dark:text-gray-100">{user.full_name || 'Usuário'}</p><p className="text-sm text-gray-500 dark:text-gray-400">{user.role || 'Não definido'}</p></div>
                    </div>
                    <button onClick={onLogout} className="w-full text-left text-sm text-gray-600 dark:text-gray-300 hover:text-red-500 dark:hover:text-red-400 p-2 rounded-lg hover:bg-red-50 dark:hover:bg-red-900/30"><i className="fas fa-sign-out-alt mr-2"></i>Sair</button>
                </div>
            </aside>

            <main className="flex-1 flex flex-col relative z-0 overflow-y-auto">
                <header className="bg-white dark:bg-gray-800 shadow-sm p-4 flex justify-between items-center sticky top-0 z-[700]">
                    <button
                        className="text-gray-500 dark:text-gray-300 text-xl md:hidden"
                        onClick={() => setIsSidebarOpen(true)}
                    >
                        <i className="fas fa-bars"></i>
                    </button>

                    <div className="flex-1 mx-4">
                        {headerExtra || null}
                    </div>

                    <div className="relative flex-shrink-0">
                        <div ref={notifyTriggerRef} onClick={handleNotifyClick} className="cursor-pointer">
                            <i className="fas fa-bell text-gray-500 dark:text-gray-300 text-xl cursor-pointer hover:text-green-600 dark:hover:text-green-400"></i>
                            {hasUnreadNotifications && (<span className="absolute top-0 right-0 block h-2 w-2 rounded-full bg-red-500 ring-2 ring-white dark:ring-gray-800"></span>)}
                        </div>
                        {isNotifyMenuOpen && (
                            <div ref={notifyMenuRef} className="absolute top-full right-0 mt-2 w-80 bg-white dark:bg-gray-800 shadow-xl rounded-lg border border-gray-200 dark:border-gray-700 z-[600]">
                                <div className="p-3 border-b dark:border-gray-700"><h3 className="font-semibold text-gray-800 dark:text-gray-100">Notificações</h3></div>
                                <div className="max-h-96 overflow-y-auto">
                                    {notifications.length > 0 ? (
                                        notifications.map(n => (
                                            <a key={n.id} href="#" className="flex items-start p-3 hover:bg-gray-100 dark:hover:bg-gray-700 border-b dark:border-gray-700 last:border-b-0" onClick={(e) => {
                                                e.preventDefault();
                                                setIsNotifyMenuOpen(false);
                                                // Navegar para a tela relevante baseado no tipo de notificação
                                                if (n.type === 'nova_negociacao' || n.type === 'compra_aceita') {
                                                    onNavigate('propostas-recebidas');
                                                } else if (n.type === 'negociacao_aceita' || n.type === 'negociacao_recusada' || n.type === 'compra_finalizada') {
                                                    onNavigate('minhas-compras');
                                                } else if (n.type === 'coleta_agendada' || n.type === 'coleta_finalizada') {
                                                    onNavigate('minhas-coletas');
                                                } else if (n.type === 'mensagem_chat') {
                                                    onNavigate('chat');
                                                }
                                            }}>
                                                <div className={`pt-1 ${n.unread ? '' : 'opacity-60'}`}><i className={`fas ${getNotificationIcon(n.type)} w-6`}></i></div>
                                                <div className="ml-3"><p className={`text-sm ${n.unread ? 'text-gray-800 dark:text-gray-100 font-medium' : 'text-gray-600 dark:text-gray-400'}`}>{n.message}</p><p className={`text-xs ${n.unread ? 'text-blue-600 dark:text-blue-400' : 'text-gray-500 dark:text-gray-400'}`}>{n.time}</p></div>
                                            </a>
                                        ))
                                    ) : (<p className="text-sm text-gray-500 dark:text-gray-400 text-center p-4">Nenhuma notificação nova.</p>)}
                                </div>
                                <div className="p-2 bg-gray-50 dark:bg-gray-700 text-center"><a href="#" className="text-sm text-green-600 dark:text-green-400 hover:underline">Ver todas</a></div>
                            </div>
                        )}
                    </div>
                </header>
                <div className="flex-1 p-4 md:p-8 overflow-y-auto relative z-0">{children}</div>
            </main>
        </div>
    );
};
