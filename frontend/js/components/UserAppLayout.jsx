// LAYOUT DA PESSOA FÍSICA
//
// Mesma razão de AppLayout.jsx para as variantes dark: — é moldura, e sem
// dark: aqui o tema escuro (issue #31) não aparece em nenhuma tela desenhada
// dentro dela.
const UserAppLayout = ({ user, onLogout, children, currentView, onNavigate, onOpenEditProfile, onBackToSite }) => {
    const navItems = [
        { id: 'cadastrar', icon: 'fa-plus', label: 'Cadastrar Resíduo' },
        { id: 'minhas-coletas', icon: 'fa-list-check', label: 'Minhas Coletas' },
        { id: 'chat', icon: 'fa-comments', label: 'Chat' },
    ];
    const [isProfileMenuOpen, setIsProfileMenuOpen] = useState(false);

    const [isSidebarOpen, setIsSidebarOpen] = useState(false);

    const profileMenuRef = useRef(null);
    const profileTriggerRef = useRef(null);

    useEffect(() => {
        function handleClickOutside(event) {
            if (isProfileMenuOpen && profileMenuRef.current && !profileMenuRef.current.contains(event.target) && profileTriggerRef.current && !profileTriggerRef.current.contains(event.target)) {
                setIsProfileMenuOpen(false);
            }
        }
        document.addEventListener("mousedown", handleClickOutside);
        return () => { document.removeEventListener("mousedown", handleClickOutside); };
    }, [isProfileMenuOpen]);

    const handleProfileClick = () => setIsProfileMenuOpen(!isProfileMenuOpen);

    const handleNavClick = (viewId) => {
        onNavigate(viewId);
        setIsSidebarOpen(false);
    };

    // Título do cabeçalho por tela. Era um ternário só com dois casos
    // ('cadastrar' e um "senão" que dizia sempre "Minhas Coletas") — o que já
    // estava errado para 'chat' antes desta issue, e ficaria errado de novo
    // para 'configuracoes' se o padrão se repetisse.
    const titulosPorView = {
        'cadastrar': 'Cadastrar Novo Resíduo',
        'minhas-coletas': 'Minhas Coletas',
        'chat': 'Chat',
        'configuracoes': 'Configurações'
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
                            {/* Mesma entrada que AppLayout.jsx ganhou para a tela de
                                Configurações (issue #31), no mesmo lugar: ao lado de
                                "Editar Perfil", porque as duas são "ajustar a própria
                                conta". Este layout ainda não é montado por App.jsx (só
                                AppLayout é, hoje), mas é dono da própria navegação e não
                                deveria ficar sem a entrada por causa disso. */}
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
                <header className="bg-white dark:bg-gray-800 shadow-sm p-4 flex justify-between items-center sticky top-0 z-10">
                    <button
                        className="text-gray-500 dark:text-gray-300 text-xl md:hidden"
                        onClick={() => setIsSidebarOpen(true)}
                    >
                        <i className="fas fa-bars"></i>
                    </button>

                    <h2 className="text-xl font-bold text-gray-700 dark:text-gray-200">
                        {titulosPorView[currentView] || 'Minhas Coletas'}
                    </h2>

                    <div className="md:hidden w-6"></div>
                </header>
                <div className="flex-1 p-4 md:p-8 overflow-y-auto">{children}</div>
            </main>
        </div>
    );
};
