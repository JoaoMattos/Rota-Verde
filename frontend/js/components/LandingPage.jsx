// ============================
// LANDING PAGE
// ============================
const LandingPage = ({ user, onLoginClick, onRegisterClick, onWorkspaceClick, onLogout }) => {
    const [isAiChatOpen, setIsAiChatOpen] = useState(false);
    const [aiMessages, setAiMessages] = useState([
        { text: 'Olá! Sou o agente de IA da Rota Verde. Como posso acelerar o impacto positivo da sua empresa ou cooperativa hoje?', sender: 'ai' }
    ]);
    const [aiInput, setAiInput] = useState('');
    const chatEndRef = useRef(null);

    const handleSendAiMessage = (e) => {
        e.preventDefault();
        if (!aiInput.trim()) return;

        const newMsgs = [...aiMessages, { text: aiInput, sender: 'user' }];
        setAiMessages(newMsgs);
        setAiInput('');

        // Mock AI response for premium aesthetic
        setTimeout(() => {
            setAiMessages([...newMsgs, { text: 'Ótima pergunta! Sou uma IA em fase de integração. Meu modelo logo terá as conexões necessárias para orientar todo o seu processo na Rota Verde. Por hora, você pode verificar nossos planos ou mandar um e-mail para a equipe técnica!', sender: 'ai' }]);
        }, 1200);
    };

    useEffect(() => {
        if(chatEndRef.current) {
            chatEndRef.current.scrollIntoView({ behavior: 'smooth' });
        }
    }, [aiMessages, isAiChatOpen]);

    const scrollToSection = (e, id) => {
        e.preventDefault();
        const el = document.getElementById(id);
        if (el) el.scrollIntoView({ behavior: 'smooth' });
    };

    return (
        <div className="font-sans text-gray-800 dark:text-gray-100 bg-gray-50 dark:bg-gray-900 scroll-smooth relative">
            {/* Backdrop para fechar o chat ao clicar fora */}
            {isAiChatOpen && (
                <div 
                    className="fixed inset-0 bg-black/40 z-[90] backdrop-blur-sm transition-opacity"
                    onClick={() => setIsAiChatOpen(false)}
                ></div>
            )}
            
            {/* Lateral AI Chat Sidebar voador */}
            <div className={`fixed inset-y-0 right-0 z-[100] w-full max-w-[400px] bg-white dark:bg-gray-800 shadow-[rgba(0,0,0,0.3)_0px_0px_40px] transform transition-transform duration-500 ease-[cubic-bezier(0.19,1,0.22,1)] flex flex-col ${isAiChatOpen ? 'translate-x-0' : 'translate-x-full'}`}>
                {/* Header */}
                <div className="bg-gradient-to-r from-gray-900 via-green-900 to-green-700 p-6 text-white flex justify-between items-center shadow-lg relative overflow-hidden">
                    <div className="absolute inset-0 bg-[url('https://www.transparenttextures.com/patterns/cubes.png')] opacity-10"></div>
                    <div className="flex items-center relative z-10">
                        <div className="w-14 h-14 bg-gradient-to-br from-green-400 to-green-600 rounded-full flex items-center justify-center text-white mr-4 shadow-[0_0_20px_rgba(74,222,128,0.4)] border-2 border-green-300/30">
                            <i className="fas fa-robot text-2xl"></i>
                        </div>
                        <div>
                            <h3 className="font-bold text-xl leading-tight tracking-wide">Agente de IA</h3>
                            <p className="text-xs text-green-400 font-semibold tracking-widest uppercase flex items-center mt-1">
                                <span className="w-2 h-2 rounded-full bg-green-400 mr-2 animate-pulse shadow-[0_0_5px_#4ade80]"></span>
                                Online
                            </p>
                        </div>
                    </div>
                    <button onClick={() => setIsAiChatOpen(false)} className="text-white hover:text-green-300 transition-colors relative z-10 bg-white dark:bg-gray-800/5 w-10 h-10 rounded-full flex items-center justify-center hover:bg-white dark:hover:bg-gray-700/10 backdrop-blur-sm border border-white/10">
                        <i className="fas fa-times text-lg"></i>
                    </button>
                </div>
                
                {/* Chat Messages */}
                <div className="flex-1 overflow-y-auto p-6 bg-slate-50 dark:bg-gray-900 flex flex-col space-y-6 relative">
                    <div className="absolute inset-0 bg-[url('https://www.transparenttextures.com/patterns/clean-gray-paper.png')] opacity-50 mix-blend-multiply pointer-events-none"></div>
                    <div className="text-center text-xs text-gray-400 dark:text-gray-500 my-2 font-medium bg-gray-200 dark:bg-gray-700/50 backdrop-blur-sm border border-gray-200 dark:border-gray-700/50 mx-auto px-4 py-1.5 rounded-full z-10">Hoje</div>
                    {aiMessages.map((msg, idx) => (
                        <div key={idx} className={`flex ${msg.sender === 'user' ? 'justify-end' : 'justify-start'} relative z-10`}>
                            {msg.sender === 'ai' && (
                                <div className="w-10 h-10 rounded-full bg-gradient-to-br from-green-500 to-teal-600 flex-shrink-0 flex items-center justify-center text-white text-sm shadow-md mr-3 mt-auto mb-1 border border-green-400/30">
                                    <i className="fas fa-robot"></i>
                                </div>
                            )}
                            <div className={`max-w-[85%] p-4 rounded-2xl shadow-sm leading-relaxed text-[15px] ${msg.sender === 'user' ? 'bg-gradient-to-br from-gray-900 to-gray-800 text-white rounded-br-sm shadow-[0_5px_15px_rgba(0,0,0,0.2)]' : 'bg-white dark:bg-gray-800 text-gray-700 dark:text-gray-300 rounded-bl-sm border border-gray-100 dark:border-gray-700/80 shadow-[0_5px_15px_rgba(0,0,0,0.05)]'}`}>
                                {msg.text}
                            </div>
                        </div>
                    ))}
                    <div ref={chatEndRef}></div>
                </div>
                
                {/* Input Area */}
                <div className="p-5 bg-white dark:bg-gray-800 border-t border-gray-100 dark:border-gray-700 shadow-[0_-10px_30px_rgba(0,0,0,0.03)] relative z-10">
                    <form onSubmit={handleSendAiMessage} className="flex gap-3 relative">
                        <input 
                            type="text" 
                            value={aiInput}
                            onChange={(e) => setAiInput(e.target.value)}
                            placeholder="Digite sua mensagem aqui..." 
                            className="flex-1 px-5 py-3.5 bg-gray-50 dark:bg-gray-900 border border-gray-200 dark:border-gray-700/80 rounded-full focus:outline-none focus:ring-2 focus:ring-green-500 focus:bg-white transition-all text-[15px] placeholder-gray-400 dark:placeholder-gray-500 shadow-inner"
                        />
                        <button type="submit" disabled={!aiInput.trim()} className="w-14 h-14 bg-gradient-to-br from-green-500 to-teal-500 text-white rounded-full flex flex-shrink-0 items-center justify-center hover:from-green-600 hover:to-teal-600 transition-all shadow-[0_4px_10px_rgba(20,184,166,0.3)] disabled:opacity-50 disabled:cursor-not-allowed disabled:shadow-none hover:-translate-y-0.5">
                            <i className="fas fa-paper-plane text-lg transform translate-x-px translate-y-px"></i>
                        </button>
                    </form>
                    <div className="text-center mt-4 text-[11px] text-gray-400 dark:text-gray-500 font-medium tracking-wide flex items-center justify-center">
                        <span className="bg-gradient-to-r from-green-500 to-teal-500 text-transparent bg-clip-text flex items-center">
                            <i className="fas fa-bolt mr-1.5 text-yellow-500"></i> Powered by Rota Verde AI Engine
                        </span>
                    </div>
                </div>
            </div>
            {/* Header */}
            <header className="fixed top-0 left-0 right-0 bg-white dark:bg-gray-800/90 backdrop-blur-md shadow-sm z-50 transition-all duration-300">
                <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
                    <div className="flex justify-between items-center h-20">
                        <div className="flex-shrink-0 flex items-center cursor-pointer" onClick={(e) => scrollToSection(e, 'home')}>
                            <i className="fas fa-seedling text-3xl text-green-600 mr-2"></i>
                            <span className="font-bold text-2xl text-green-800 dark:text-green-300 tracking-tight">Rota Verde</span>
                        </div>
                        
                        <nav className="hidden md:flex space-x-8">
                            <a href="#home" onClick={(e) => scrollToSection(e, 'home')} className="text-gray-600 dark:text-gray-300 hover:text-green-600 font-medium transition-colors">Início</a>
                            <a href="#sobre" onClick={(e) => scrollToSection(e, 'sobre')} className="text-gray-600 dark:text-gray-300 hover:text-green-600 font-medium transition-colors">Sobre</a>
                            <a href="#assinaturas" onClick={(e) => scrollToSection(e, 'assinaturas')} className="text-gray-600 dark:text-gray-300 hover:text-green-600 font-medium transition-colors">Assinaturas</a>
                            <a href="#suporte" onClick={(e) => scrollToSection(e, 'suporte')} className="text-gray-600 dark:text-gray-300 hover:text-green-600 font-medium transition-colors">Suporte</a>
                        </nav>

                        <div className="flex items-center space-x-4">
                            {user ? (
                                <>
                                    <div className="hidden md:block text-sm text-gray-600 dark:text-gray-300 font-medium">Olá, {user.full_name?.split(' ')[0]}</div>
                                    <button onClick={onWorkspaceClick} className="bg-green-600 hover:bg-green-700 text-white px-5 py-2.5 rounded-full font-semibold transition-all shadow-md hover:shadow-lg flex items-center">
                                        <i className="fas fa-layer-group mr-2"></i> Workspace
                                    </button>
                                    <button onClick={onLogout} className="text-gray-500 dark:text-gray-400 hover:text-red-600 transition-colors" title="Sair">
                                        <i className="fas fa-sign-out-alt text-xl"></i>
                                    </button>
                                </>
                            ) : (
                                <>
                                    <button onClick={onLoginClick} className="text-gray-700 dark:text-gray-300 hover:text-green-600 font-semibold px-4 py-2 transition-colors">Entrar</button>
                                    <button onClick={onRegisterClick} className="bg-green-600 hover:bg-green-700 text-white px-6 py-2.5 rounded-full font-semibold transition-all shadow-md hover:shadow-lg">Cadastre-se</button>
                                </>
                            )}
                        </div>
                    </div>
                </div>
            </header>

            {/* Hero Section */}
            <section id="home" className="pt-32 pb-20 lg:pt-48 lg:pb-32 bg-gradient-to-br from-green-50 to-teal-100 dark:from-gray-900 dark:to-gray-800 overflow-hidden relative">
                <div className="absolute top-0 left-0 w-full h-full opacity-10 pointer-events-none" style={{ backgroundImage: 'radial-gradient(circle at 20px 20px, #10b981 2px, transparent 0)', backgroundSize: '40px 40px' }}></div>
                <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 relative z-10 flex flex-col lg:flex-row items-center">
                    <div className="lg:w-1/2 text-center lg:text-left mb-12 lg:mb-0">
                        <h1 className="text-4xl md:text-5xl lg:text-6xl font-extrabold text-gray-900 dark:text-gray-100 leading-tight mb-6">
                            Conectando você a um <span className="text-transparent bg-clip-text bg-gradient-to-r from-green-600 to-teal-500">futuro sustentável</span>
                        </h1>
                        <p className="text-xl text-gray-600 dark:text-gray-300 mb-8 max-w-2xl mx-auto lg:mx-0">
                            O ecossistema inteligente que une quem gera resíduos às cooperativas de reciclagem. Gestão de rotas, acompanhamento em tempo real e impacto ambiental quantificado.
                        </p>
                        <div className="flex flex-col sm:flex-row justify-center lg:justify-start space-y-4 sm:space-y-0 sm:space-x-4">
                            {!user && (
                                <button onClick={onRegisterClick} className="bg-green-600 hover:bg-green-700 text-white px-8 py-4 rounded-full font-bold text-lg transition-all shadow-lg hover:shadow-xl transform hover:-translate-y-1">
                                    Comece Gratuitamente
                                </button>
                            )}
                            <button onClick={(e) => scrollToSection(e, 'sobre')} className="bg-white dark:bg-gray-800 hover:bg-gray-50 dark:hover:bg-gray-700 text-green-700 dark:text-green-300 border border-green-200 dark:border-green-800 px-8 py-4 rounded-full font-bold text-lg transition-all shadow-sm">
                                Saiba Mais
                            </button>
                        </div>
                    </div>
                    <div className="lg:w-1/2 flex justify-center">
                        {/* Simple illustration using icons/css */}
                        <div className="relative w-80 h-80 md:w-96 md:h-96 mt-8 lg:mt-0">
                            <div className="absolute inset-0 bg-green-200 dark:bg-green-900 rounded-full blur-3xl opacity-50 animate-pulse"></div>
                            <div className="relative z-10 w-full h-full bg-white dark:bg-gray-800 rounded-3xl shadow-2xl p-6 flex flex-col justify-between border border-gray-100 dark:border-gray-700 transform rotate-3 hover:rotate-0 transition-transform duration-500">
                                <div className="flex justify-between items-center border-b pb-4">
                                    <div className="flex items-center space-x-2"><div className="w-3 h-3 rounded-full bg-red-400"></div><div className="w-3 h-3 rounded-full bg-yellow-400"></div><div className="w-3 h-3 rounded-full bg-green-400"></div></div>
                                    <div className="text-xs text-gray-400 dark:text-gray-500 font-mono">app.rota-verde.com</div>
                                </div>
                                <div className="flex-1 flex flex-col justify-center space-y-4 py-4">
                                    <div className="h-10 bg-gray-100 dark:bg-gray-800 rounded-lg w-3/4 animate-pulse"></div>
                                    <div className="h-10 bg-green-50 dark:bg-green-950 rounded-lg w-full flex items-center px-4"><i className="fas fa-check-circle text-green-500 mr-2"></i> Coleta Aprovada</div>
                                    <div className="h-32 bg-gray-100 dark:bg-gray-800 rounded-xl relative overflow-hidden text-center flex flex-col justify-center items-center text-gray-400 dark:text-gray-500"><i className="fas fa-map-marked-alt text-4xl mb-2 text-green-300"></i> Localização</div>
                                </div>
                            </div>
                            <div className="absolute -bottom-6 -left-6 z-20 w-32 h-32 bg-teal-500 rounded-2xl shadow-xl flex items-center justify-center text-white transform -rotate-6 hover:-rotate-12 transition-transform duration-300">
                                <div className="text-center"><i className="fas fa-leaf text-4xl mb-2"></i><div className="font-bold">- CO₂</div></div>
                            </div>
                            <div className="absolute -top-6 -right-6 z-0 w-24 h-24 bg-yellow-400 rounded-full shadow-lg opacity-80"></div>
                        </div>
                    </div>
                </div>
            </section>

            {/* Sobre Section */}
            <section id="sobre" className="py-20 bg-white dark:bg-gray-800">
                <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 text-center">
                    <h2 className="text-3xl font-bold text-gray-800 dark:text-gray-100 mb-4">Como funciona a Rota Verde?</h2>
                    <p className="text-lg text-gray-600 dark:text-gray-300 mb-16 max-w-3xl mx-auto">Nossa plataforma simplifica a logística reversa, conectando residências e empresas a cooperativas de reciclagem de forma totalmente digital.</p>
                    
                    <div className="grid grid-cols-1 md:grid-cols-3 gap-10">
                        <div className="p-8 rounded-2xl bg-gray-50 dark:bg-gray-900 hover:bg-green-50 hover:shadow-lg transition-all duration-300 group">
                            <div className="w-16 h-16 mx-auto bg-white dark:bg-gray-800 rounded-full flex items-center justify-center shadow-sm mb-6 group-hover:bg-green-600 group-hover:text-white transition-colors text-green-600"><i className="fas fa-mobile-alt text-2xl"></i></div>
                            <h3 className="text-xl font-bold mb-3 text-gray-800 dark:text-gray-100">1. Solicite a Coleta</h3>
                            <p className="text-gray-600 dark:text-gray-300">Pessoas físicas ou empresas cadastram seus resíduos e solicitam a coleta diretamente na plataforma com poucos cliques.</p>
                        </div>
                        <div className="p-8 rounded-2xl bg-gray-50 dark:bg-gray-900 hover:bg-green-50 hover:shadow-lg transition-all duration-300 group">
                            <div className="w-16 h-16 mx-auto bg-white dark:bg-gray-800 rounded-full flex items-center justify-center shadow-sm mb-6 group-hover:bg-green-600 group-hover:text-white transition-colors text-green-600"><i className="fas fa-route text-2xl"></i></div>
                            <h3 className="text-xl font-bold mb-3 text-gray-800 dark:text-gray-100">2. Rota Inteligente</h3>
                            <p className="text-gray-600 dark:text-gray-300">A cooperativa aprova e organiza as coletas em rotas otimizadas, economizando tempo e combustível na operação diária.</p>
                        </div>
                        <div className="p-8 rounded-2xl bg-gray-50 dark:bg-gray-900 hover:bg-green-50 hover:shadow-lg transition-all duration-300 group">
                            <div className="w-16 h-16 mx-auto bg-white dark:bg-gray-800 rounded-full flex items-center justify-center shadow-sm mb-6 group-hover:bg-green-600 group-hover:text-white transition-colors text-green-600"><i className="fas fa-chart-line text-2xl"></i></div>
                            <h3 className="text-xl font-bold mb-3 text-gray-800 dark:text-gray-100">3. Acompanhe o Impacto</h3>
                            <p className="text-gray-600 dark:text-gray-300">Todos acompanham pelo app quando a coleta será feita e visualizam relatórios mensais de sustentabilidade.</p>
                        </div>
                    </div>
                </div>
            </section>

            {/* Assinaturas Section */}
            <section id="assinaturas" className="py-24 bg-gray-50 dark:bg-gray-900">
                <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 text-center">
                    <h2 className="text-3xl font-bold text-gray-800 dark:text-gray-100 mb-4">Escolha seu Plano</h2>
                    <p className="text-lg text-gray-600 dark:text-gray-300 mb-16 max-w-3xl mx-auto">Opções flexíveis para apoiar o meio ambiente, seja você um cidadão ou uma grande empresa.</p>

                    <div className="grid grid-cols-1 md:grid-cols-2 gap-8 max-w-4xl mx-auto">
                        {/* Plano Pessoa Física */}
                        <div className="bg-white dark:bg-gray-800 rounded-3xl p-8 shadow-md hover:shadow-xl transition-shadow border border-gray-100 dark:border-gray-700 relative">
                            <div className="absolute top-0 right-0 bg-gray-200 dark:bg-gray-700 text-gray-600 dark:text-gray-300 text-xs font-bold py-1 px-3 rounded-bl-xl rounded-tr-3xl uppercase tracking-widest">Cidadão</div>
                            <h3 className="text-2xl font-bold text-gray-800 dark:text-gray-100 mb-2 mt-4 text-left">Pessoa Física</h3>
                            <p className="text-gray-500 dark:text-gray-400 text-left mb-6 min-h-[48px]">Faça a sua parte separando o lixo em casa. O básico para começar hoje.</p>
                            <div className="text-5xl font-extrabold text-green-600 text-left mb-8">Grátis<span className="text-lg text-gray-500 dark:text-gray-400 font-normal">/sempre</span></div>
                            <ul className="space-y-4 mb-8 text-left text-gray-600 dark:text-gray-300">
                                <li className="flex items-center"><i className="fas fa-check text-green-500 mr-3"></i> Cadastro ilimitado de resíduos</li>
                                <li className="flex items-center"><i className="fas fa-check text-green-500 mr-3"></i> Acompanhamento de coletas</li>
                                <li className="flex items-center"><i className="fas fa-check text-green-500 mr-3"></i> Chat direto com as cooperativas</li>
                            </ul>
                            <button onClick={onRegisterClick} className="w-full py-4 rounded-xl border-2 border-green-600 text-green-600 font-bold hover:bg-green-50 transition-colors">Criar Conta Grátis</button>
                        </div>

                        {/* Plano Empresa */}
                        <div className="bg-gradient-to-b from-green-600 to-green-800 rounded-3xl p-8 shadow-xl text-white relative transform md:-translate-y-4">
                            <div className="absolute top-0 right-0 bg-yellow-400 text-yellow-900 text-xs font-bold py-1 px-3 rounded-bl-xl rounded-tr-3xl uppercase tracking-widest">Mais Popular</div>
                            <h3 className="text-2xl font-bold text-white mb-2 mt-4 text-left">Empresas & Geradoras</h3>
                            <p className="text-green-100 text-left mb-6 min-h-[48px]">Ideal para estabelecimentos comerciais, grandes geradores e condomínios.</p>
                            <div className="text-5xl font-extrabold text-white text-left mb-8">R$ 99<span className="text-lg text-green-200 font-normal">/mês</span></div>
                            <ul className="space-y-4 mb-8 text-left text-green-50">
                                <li className="flex items-center"><i className="fas fa-check text-yellow-400 mr-3"></i> Gestão de múltiplas rotas</li>
                                <li className="flex items-center"><i className="fas fa-check text-yellow-400 mr-3"></i> Relatórios avançados ESG</li>
                                <li className="flex items-center"><i className="fas fa-check text-yellow-400 mr-3"></i> Suporte prioritário</li>
                                <li className="flex items-center"><i className="fas fa-check text-yellow-400 mr-3"></i> Selo Empresa Sustentável</li>
                            </ul>
                            <button onClick={onRegisterClick} className="w-full py-4 rounded-xl bg-yellow-400 hover:bg-yellow-300 text-yellow-900 font-bold transition-colors shadow-lg">Assinar Plano Empresa</button>
                        </div>
                    </div>
                </div>
            </section>

            {/* Suporte AI Section */}
            <section id="suporte" className="py-24 bg-gradient-to-b from-white to-gray-50/50 dark:from-gray-900 dark:to-gray-900 border-t border-gray-100 dark:border-gray-700">
                <div className="max-w-5xl mx-auto px-4 sm:px-6 lg:px-8">
                    <h2 className="text-3xl font-bold text-center text-gray-800 dark:text-gray-100 mb-12 relative inline-block left-1/2 transform -translate-x-1/2">
                        Precisa de Ajuda?
                        <div className="absolute -bottom-3 left-0 w-full h-1 bg-gradient-to-r from-green-400 to-teal-500 rounded-full opacity-50"></div>
                    </h2>
                    <div className="bg-white dark:bg-gray-800 rounded-3xl p-8 md:p-10 shadow-[0_10px_40px_-10px_rgba(0,0,0,0.05)] border border-gray-100 dark:border-gray-700 flex flex-col md:flex-row gap-10 items-center relative overflow-hidden group">
                        <div className="absolute top-0 right-0 w-64 h-64 bg-green-50 dark:bg-green-950 rounded-full blur-3xl -translate-y-1/2 translate-x-1/2 opacity-60 group-hover:opacity-100 transition-opacity duration-700 pointer-events-none"></div>
                        
                        <div className="w-32 h-32 md:w-40 md:h-40 bg-gradient-to-br from-gray-900 to-gray-800 rounded-full flex shrink-0 items-center justify-center text-green-400 shadow-[0_15px_30px_rgba(0,0,0,0.15)] border-4 border-white relative z-10 transform group-hover:scale-105 transition-transform duration-500">
                            <div className="absolute inset-0 rounded-full bg-gradient-to-br from-green-400/20 to-teal-500/0 opacity-50"></div>
                            <i className="fas fa-robot text-5xl md:text-6xl drop-shadow-[0_0_15px_rgba(74,222,128,0.5)]"></i>
                            <div className="absolute bottom-2 right-2 w-5 h-5 bg-green-400 rounded-full border-2 border-slate-900 animate-pulse"></div>
                        </div>
                        
                        <div className="flex-1 text-center md:text-left relative z-10">
                            <div className="inline-flex items-center justify-center space-x-2 bg-green-50 dark:bg-green-950 text-green-700 dark:text-green-300 px-3 py-1 rounded-full text-xs font-bold uppercase tracking-wider mb-4 border border-green-100 shadow-sm">
                                <i className="fas fa-bolt text-yellow-500"></i>
                                <span>Suporte Integrado com IA</span>
                            </div>
                            <h3 className="text-2xl md:text-3xl font-extrabold text-gray-800 dark:text-gray-100 mb-4 tracking-tight">Agente Rota Verde</h3>
                            <p className="text-gray-600 dark:text-gray-300 text-lg leading-relaxed mb-6">Nosso <strong className="text-gray-900 dark:text-gray-100 font-bold">assistente de Inteligência Artificial</strong> é treinado para tirar suas dúvidas instantaneamente e guiar a sua empresa rumo a um futuro mais limpo e sustentável.</p>
                            
                            <div className="flex flex-col sm:flex-row items-center justify-center md:justify-start gap-4 text-sm font-medium text-gray-500 dark:text-gray-400">
                                <span className="flex items-center"><i className="fas fa-check-circle text-green-500 mr-2"></i> Respostas Instantâneas</span>
                                <span className="hidden sm:inline-block w-1.5 h-1.5 rounded-full bg-gray-300"></span>
                                <span className="flex items-center"><i className="fas fa-check-circle text-green-500 mr-2"></i> Disponível 24/7</span>
                            </div>
                        </div>
                        
                        <div className="w-full md:w-auto mt-2 md:mt-0 relative z-10 flex flex-col items-center">
                            <button 
                                onClick={() => setIsAiChatOpen(true)}
                                className="relative group/btn w-full md:w-auto px-8 py-5 bg-gradient-to-r from-green-600 to-teal-500 text-white font-bold text-lg rounded-2xl overflow-hidden shadow-[0_10px_25px_rgba(16,185,129,0.3)] hover:shadow-[0_15px_35px_rgba(16,185,129,0.4)] transition-all duration-300 hover:-translate-y-1">
                                <div className="absolute inset-0 w-full h-full bg-gradient-to-r from-teal-500 to-green-600 opacity-0 group-hover/btn:opacity-100 transition-opacity duration-500"></div>
                                <div className="relative flex items-center justify-center">
                                    <i className="fas fa-comment-dots text-2xl mr-3 group-hover/btn:animate-pulse"></i> 
                                    Falar com a IA
                                </div>
                            </button>
                            <a href="mailto:contato@rotaverde.com" className="mt-4 text-sm text-gray-400 dark:text-gray-500 hover:text-green-600 font-medium transition-colors flex items-center">
                                <i className="far fa-envelope mr-1.5"></i> Preferir contato via E-mail
                            </a>
                        </div>
                    </div>
                </div>
            </section>

            {/* Footer */}
            <footer className="bg-gray-900 text-gray-400 dark:text-gray-500 py-12">
                <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 grid grid-cols-1 md:grid-cols-4 gap-8">
                    <div className="col-span-1 md:col-span-2">
                        <div className="flex items-center mb-4">
                            <i className="fas fa-seedling text-2xl text-green-500 mr-2"></i>
                            <span className="font-bold text-xl text-white">Rota Verde</span>
                        </div>
                        <p className="text-sm max-w-sm mb-6">Transformando o processo de reciclagem e unindo a sociedade para construir um planeta mais limpo.</p>
                        <div className="flex space-x-4">
                            <a href="#" className="w-10 h-10 rounded-full bg-gray-800 flex items-center justify-center hover:bg-green-600 hover:text-white transition-colors"><i className="fab fa-instagram"></i></a>
                            <a href="#" className="w-10 h-10 rounded-full bg-gray-800 flex items-center justify-center hover:bg-blue-600 hover:text-white transition-colors"><i className="fab fa-linkedin-in"></i></a>
                            <a href="#" className="w-10 h-10 rounded-full bg-gray-800 flex items-center justify-center hover:bg-blue-400 hover:text-white transition-colors"><i className="fab fa-twitter"></i></a>
                        </div>
                    </div>
                    <div>
                        <h4 className="text-white font-bold mb-4">Links Rápidos</h4>
                        <ul className="space-y-2 text-sm">
                            <li><a href="#home" onClick={(e) => scrollToSection(e, 'home')} className="hover:text-green-400 transition">Início</a></li>
                            <li><a href="#sobre" onClick={(e) => scrollToSection(e, 'sobre')} className="hover:text-green-400 transition">Sobre nós</a></li>
                            <li><a href="#assinaturas" onClick={(e) => scrollToSection(e, 'assinaturas')} className="hover:text-green-400 transition">Planos de Assinatura</a></li>
                            <li><a href="#suporte" onClick={(e) => scrollToSection(e, 'suporte')} className="hover:text-green-400 transition">Suporte</a></li>
                        </ul>
                    </div>
                    <div>
                        <h4 className="text-white font-bold mb-4">Legal</h4>
                        <ul className="space-y-2 text-sm">
                            <li><a href="#" className="hover:text-white transition">Termos de Uso</a></li>
                            <li><a href="#" className="hover:text-white transition">Política de Privacidade</a></li>
                            <li><a href="#" className="hover:text-white transition">Cookies</a></li>
                        </ul>
                    </div>
                </div>
                <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 mt-12 pt-8 border-t border-gray-800 text-sm text-center">
                    © {new Date().getFullYear()} Rota Verde. Todos os direitos reservados.
                </div>
            </footer>
        </div>
    );
};
