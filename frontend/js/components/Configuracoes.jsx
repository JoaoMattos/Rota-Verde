// ===================================================================
// CONFIGURAÇÕES — issue #31: um lugar só onde o usuário ajusta a própria
// conta. Cinco seções: Conta, Aparência, Notificações, Sessões (desabilitada)
// e Privacidade.
//
// O tema desta tela é justamente o tema que ela deixa escolher, então ela já
// nasce com as variantes dark: aplicadas — não faria sentido a tela que
// oferece o tema escuro ficar ilegível nele.
//
// APARÊNCIA grava um bloco JSON opaco (o backend só confere `tema`, o resto
// passa livre — ver LOTE A). NOTIFICAÇÕES é o oposto: o backend LÊ e OBEDECE
// essa preferência ao criar cada notificação (NotificacoesService.criarSeQuiser),
// então aqui não é cosmético — é o que decide se a pessoa é avisada ou não.
// É por isso que a categoria 'sistema' (segurança/falha) vem travada: o
// servidor recusaria desligá-la mesmo que a tela deixasse.
const Configuracoes = ({ user, onOpenEditProfile }) => {
    // ---------------- Carga inicial ----------------
    const [carregando, setCarregando] = useState(true);
    const [erroCarga, setErroCarga] = useState('');
    // Formato exato do GET/PATCH /preferencias (ver api.js):
    // { aparencia: { tema, ... }, notificacoes: { chave: bool }, categorias: [...], temas: [...] }
    const [prefs, setPrefs] = useState(null);

    // Chamada tolerante à camada de API, no mesmo molde do PagamentoModal: o
    // front não tem build, então o navegador pode estar com um api.js antigo
    // em cache, e nesse caso a tela avisa em vez de quebrar.
    const chamar = (nome, ...args) => {
        if (!fakeApi || typeof fakeApi[nome] !== 'function') {
            return Promise.reject(new Error('Recurso indisponível nesta versão. Recarregue a página.'));
        }
        return fakeApi[nome].apply(fakeApi, args);
    };

    const carregarPreferencias = () => {
        setErroCarga('');
        setCarregando(true);
        chamar('getPreferencias')
            .then(resposta => {
                setPrefs(resposta);
                // A escolha de tema que o servidor devolve é a mesma que já
                // foi reconciliada com o localStorage na carga do app (ver
                // App.jsx); aqui só espelhamos para os cartões desenharem o
                // selecionado certo mesmo se algo tiver divergido.
                const temaDoServidor = resposta && resposta.aparencia && resposta.aparencia.tema;
                if (temaDoServidor && window.Tema) {
                    setTemaEscolhido(window.Tema.lido());
                }
            })
            .catch(err => setErroCarga(err.message || 'Não foi possível carregar as preferências.'))
            .finally(() => setCarregando(false));
    };

    useEffect(() => {
        carregarPreferencias();
        // Roda uma vez, na entrada da tela.
    }, []);

    // ================================================================
    // CONTA — troca de senha
    // ================================================================
    const [senhaAtual, setSenhaAtual] = useState('');
    const [novaSenha, setNovaSenha] = useState('');
    const [confirmarSenha, setConfirmarSenha] = useState('');
    const [regrasSenha, setRegrasSenha] = useState({ minLength: false, hasUpper: false, hasSpecial: false, hasNumber: false });
    const [erroSenha, setErroSenha] = useState('');
    const [sucessoSenha, setSucessoSenha] = useState('');
    const [trocandoSenha, setTrocandoSenha] = useState(false);

    // Mesma regra do cadastro (ver AuthPage.jsx e PasswordValidator em
    // common.jsx). Não é a fronteira de segurança — o servidor confere de
    // novo — mas evita uma ida e volta ao servidor por um requisito óbvio.
    const validarForcaSenha = (pw) => {
        const regras = {
            minLength: pw.length >= 8,
            hasUpper: /[A-Z]/.test(pw),
            hasSpecial: /[!@#$%^&*(),.?":{}|<>]/.test(pw),
            hasNumber: /[0-9]/.test(pw)
        };
        setRegrasSenha(regras);
        return regras.minLength && regras.hasUpper && regras.hasSpecial && regras.hasNumber;
    };

    const handleNovaSenhaChange = (e) => {
        const valor = e.target.value;
        setNovaSenha(valor);
        validarForcaSenha(valor);
    };

    const handleSubmitSenha = async (e) => {
        e.preventDefault();
        setErroSenha('');
        setSucessoSenha('');

        // Validação de cliente: só a confirmação. A força da senha nova já
        // aparece pelo PasswordValidator; quem decide se ela é aceitável de
        // verdade é o servidor, inclusive a senha atual — por isso não há
        // aqui nenhuma checagem de senhaAtual além de "não está vazia".
        if (!senhaAtual) {
            setErroSenha('Informe a senha atual.');
            return;
        }
        if (novaSenha !== confirmarSenha) {
            setErroSenha('A confirmação não é igual à nova senha.');
            return;
        }

        setTrocandoSenha(true);
        try {
            const resposta = await chamar('trocarSenha', senhaAtual, novaSenha);
            // A mensagem é a do servidor, de propósito: ele é a autoridade
            // sobre o que uma troca de senha bem-sucedida significa.
            setSucessoSenha((resposta && resposta.message) || 'Senha alterada.');
            setSenhaAtual('');
            setNovaSenha('');
            setConfirmarSenha('');
            setRegrasSenha({ minLength: false, hasUpper: false, hasSpecial: false, hasNumber: false });
            window.showToast && window.showToast({ type: 'success', title: 'Senha alterada', message: 'Sua senha foi atualizada.' });
        } catch (err) {
            // De novo: a mensagem que aparece é a que veio do servidor (senha
            // atual errada, senha repetida, regra de força etc.), não uma
            // reinterpretação nossa dela.
            setErroSenha(err.message || 'Não foi possível trocar a senha.');
        } finally {
            setTrocandoSenha(false);
        }
    };

    // ================================================================
    // APARÊNCIA — tema claro/escuro/sistema
    // ================================================================
    // Estado local iniciado do que já está aplicado na página (window.Tema),
    // não do que o servidor ainda vai responder: a troca tem que ser
    // instantânea, e esperar o GET terminar para desenhar o cartão certo
    // seria o oposto disso.
    const [temaEscolhido, setTemaEscolhido] = useState(() => (window.Tema ? window.Tema.lido() : 'sistema'));
    // String, de propósito, para servir de chave de dependência de useEffect
    // (convenção deste projeto — ver tema.js).
    const [temaEfetivo, setTemaEfetivo] = useState(() => (window.Tema ? window.Tema.efetivo() : 'claro'));
    const [erroTema, setErroTema] = useState('');
    const [salvandoTema, setSalvandoTema] = useState(false);

    // Acompanha o sistema operacional em tempo real só para o rótulo "Sistema
    // (escuro agora)" — o CSS já reage sozinho à classe 'dark', isto é cosmético.
    // Assina uma vez (setTemaEfetivo é estável); não há motivo para
    // reassinar a cada mudança de tema efetivo.
    useEffect(() => {
        if (!window.Tema || typeof window.Tema.assinar !== 'function') return;
        const cancelar = window.Tema.assinar((efetivo) => setTemaEfetivo(efetivo));
        return cancelar;
    }, []);

    const CARTOES_TEMA = [
        { valor: 'claro', titulo: 'Claro', icone: 'fa-sun', descricao: 'Fundo claro, sempre.' },
        { valor: 'escuro', titulo: 'Escuro', icone: 'fa-moon', descricao: 'Fundo escuro, sempre.' },
        { valor: 'sistema', titulo: 'Sistema', icone: 'fa-display', descricao: 'Acompanha o tema do seu aparelho.' }
    ];

    const escolherTema = (valor) => {
        if (!window.Tema) return;
        setErroTema('');

        // INSTANTÂNEO: aplica e grava local antes de qualquer chamada de rede.
        // O usuário já está vendo o tema novo no momento em que clica.
        window.Tema.guardar(valor);
        setTemaEscolhido(valor);
        setTemaEfetivo(window.Tema.efetivo());

        setSalvandoTema(true);
        chamar('salvarPreferencias', { aparencia: { tema: valor } })
            .then(resposta => setPrefs(resposta))
            .catch(err => {
                // Se a gravação falhar, avisamos — mas NÃO desfazemos a
                // escolha local. O usuário já está vendo o tema novo, e
                // revertê-lo na cara dele seria pior do que o erro: a próxima
                // visita neste mesmo navegador ainda vai respeitar a escolha,
                // só que o servidor (e outros aparelhos) ficam desatualizados
                // até a próxima tentativa de gravação bem-sucedida.
                setErroTema('O tema já está aplicado aqui, mas não foi possível salvar no servidor: ' + (err.message || 'erro desconhecido') + '. Ele pode não acompanhar você em outro aparelho até tentar de novo.');
            })
            .finally(() => setSalvandoTema(false));
    };

    // ================================================================
    // NOTIFICAÇÕES — um interruptor por categoria
    // ================================================================
    // Por categoria: 'salvando' enquanto a chamada está em voo, e uma
    // mensagem de erro se ela falhar. Objeto indexado por chave, não um
    // booleano solto — dois interruptores diferentes não podem se confundir.
    const [salvandoNotif, setSalvandoNotif] = useState({});
    const [erroNotif, setErroNotif] = useState({});

    const categorias = (prefs && prefs.categorias) || [];

    const alternarCategoria = (categoria) => {
        if (!categoria.podeDesligar && categoria.ligada) {
            // Categoria travada (ex.: 'sistema'). O próprio cartão já vem
            // desabilitado; isto é só um cinto de segurança.
            return;
        }
        const chave = categoria.chave;
        const novoValor = !categoria.ligada;

        // Otimista: a tela muda antes da resposta do servidor, mas aqui —
        // diferente do tema — se a gravação falhar nós REVERTEMOS. A
        // diferença importa: notificação é o backend quem cria, e mostrar um
        // interruptor "ligado" que na prática não está ligado enganaria
        // justamente o critério de aceite ("preferências são respeitadas").
        setPrefs(anterior => ({
            ...anterior,
            categorias: anterior.categorias.map(c => c.chave === chave ? { ...c, ligada: novoValor } : c),
            notificacoes: { ...anterior.notificacoes, [chave]: novoValor }
        }));
        setErroNotif(anterior => ({ ...anterior, [chave]: '' }));
        setSalvandoNotif(anterior => ({ ...anterior, [chave]: true }));

        chamar('salvarPreferencias', { notificacoes: { [chave]: novoValor } })
            .then(resposta => setPrefs(resposta))
            .catch(err => {
                // Reverte para o que estava antes do clique.
                setPrefs(anterior => ({
                    ...anterior,
                    categorias: anterior.categorias.map(c => c.chave === chave ? { ...c, ligada: categoria.ligada } : c),
                    notificacoes: { ...anterior.notificacoes, [chave]: categoria.ligada }
                }));
                setErroNotif(anterior => ({ ...anterior, [chave]: err.message || 'Não foi possível salvar.' }));
            })
            .finally(() => setSalvandoNotif(anterior => ({ ...anterior, [chave]: false })));
    };

    // ---------------- Peças de UI ----------------
    const Interruptor = ({ ligado, desabilitado, onClick }) => (
        <button
            type="button"
            role="switch"
            aria-checked={ligado}
            disabled={desabilitado}
            onClick={onClick}
            className={`relative inline-flex h-6 w-11 flex-shrink-0 items-center rounded-full transition-colors focus:outline-none focus:ring-2 focus:ring-green-300 dark:focus:ring-green-700 ${
                ligado ? 'bg-green-600' : 'bg-gray-300 dark:bg-gray-600'
            } ${desabilitado ? 'opacity-60 cursor-not-allowed' : 'cursor-pointer'}`}
        >
            <span className={`inline-block h-4 w-4 transform rounded-full bg-white transition-transform ${ligado ? 'translate-x-6' : 'translate-x-1'}`}></span>
        </button>
    );

    const SecaoTitulo = ({ icone, titulo, subtitulo }) => (
        <div className="mb-4">
            <h3 className="text-lg font-bold text-gray-800 dark:text-gray-100 flex items-center gap-2">
                <i className={`fas ${icone} text-green-600 dark:text-green-400`}></i>
                {titulo}
            </h3>
            {subtitulo && <p className="text-sm text-gray-500 dark:text-gray-400 mt-0.5">{subtitulo}</p>}
        </div>
    );

    // ---------------- Estados de carga/erro da tela inteira ----------------
    if (carregando) {
        return (
            <div className="max-w-3xl mx-auto">
                <h2 className="text-3xl font-bold mb-6 text-gray-800 dark:text-gray-100">Configurações</h2>
                <p className="text-gray-500 dark:text-gray-400 py-8 text-center">Carregando...</p>
            </div>
        );
    }

    if (erroCarga) {
        return (
            <div className="max-w-3xl mx-auto">
                <h2 className="text-3xl font-bold mb-6 text-gray-800 dark:text-gray-100">Configurações</h2>
                <div className="bg-red-50 dark:bg-red-900/30 border border-red-200 dark:border-red-800 rounded-lg p-4">
                    <p className="font-semibold text-red-800 dark:text-red-300 text-sm">
                        <i className="fas fa-circle-exclamation mr-1"></i> Não foi possível carregar suas preferências
                    </p>
                    <p className="text-sm text-red-700 dark:text-red-400 mt-1">{erroCarga}</p>
                    <button onClick={carregarPreferencias}
                        className="mt-3 px-4 py-2 bg-green-600 text-white text-sm font-semibold rounded-lg hover:bg-green-700">
                        <i className="fas fa-rotate-right mr-1"></i> Tentar de novo
                    </button>
                </div>
            </div>
        );
    }

    const rotuloTema = (valor) => {
        if (valor !== 'sistema') return null;
        return ` (${temaEfetivo === 'escuro' ? 'escuro' : 'claro'} agora)`;
    };

    return (
        <div className="max-w-3xl mx-auto space-y-6 pb-10">
            <h2 className="text-3xl font-bold text-gray-800 dark:text-gray-100">Configurações</h2>

            {/* ============================== CONTA ============================== */}
            <Card>
                <SecaoTitulo icone="fa-user-gear" titulo="Conta" subtitulo="Seus dados de acesso." />

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 mb-5">
                    <div>
                        <label className="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">E-mail</label>
                        <input type="text" disabled readOnly value={(user && user.email) || ''}
                            className="w-full px-4 py-2.5 border dark:border-gray-600 rounded-lg bg-gray-100 dark:bg-gray-700 text-gray-500 dark:text-gray-400" />
                    </div>
                    <div>
                        <label className="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">
                            {user && user.cnpj ? 'CNPJ' : 'CPF'}
                        </label>
                        <input type="text" disabled readOnly value={(user && (user.cnpj || user.cpf)) || ''}
                            className="w-full px-4 py-2.5 border dark:border-gray-600 rounded-lg bg-gray-100 dark:bg-gray-700 text-gray-500 dark:text-gray-400" />
                    </div>
                </div>
                <p className="text-sm text-gray-500 dark:text-gray-400 mb-5">
                    E-mail, documento e os demais dados de cadastro se editam no seu perfil.{' '}
                    <a href="#" onClick={(e) => { e.preventDefault(); onOpenEditProfile && onOpenEditProfile(); }}
                        className="text-green-600 dark:text-green-400 hover:underline font-medium">
                        Ir para o perfil <i className="fas fa-arrow-up-right-from-square text-xs ml-0.5"></i>
                    </a>
                </p>

                <hr className="border-gray-200 dark:border-gray-700 mb-5" />

                <h4 className="text-sm font-bold text-gray-700 dark:text-gray-200 mb-3">Trocar senha</h4>
                <form onSubmit={handleSubmitSenha} className="space-y-3">
                    <input type="password" placeholder="Senha atual" value={senhaAtual}
                        onChange={(e) => { setSenhaAtual(e.target.value); setErroSenha(''); setSucessoSenha(''); }}
                        className="w-full px-4 py-2.5 border dark:border-gray-600 rounded-lg bg-white dark:bg-gray-700 text-gray-800 dark:text-gray-100 placeholder-gray-400 dark:placeholder-gray-500" />
                    <input type="password" placeholder="Nova senha" value={novaSenha}
                        onChange={handleNovaSenhaChange}
                        className="w-full px-4 py-2.5 border dark:border-gray-600 rounded-lg bg-white dark:bg-gray-700 text-gray-800 dark:text-gray-100 placeholder-gray-400 dark:placeholder-gray-500" />
                    {novaSenha && <PasswordValidator rules={regrasSenha} />}
                    <input type="password" placeholder="Confirmar nova senha" value={confirmarSenha}
                        onChange={(e) => { setConfirmarSenha(e.target.value); setErroSenha(''); }}
                        className="w-full px-4 py-2.5 border dark:border-gray-600 rounded-lg bg-white dark:bg-gray-700 text-gray-800 dark:text-gray-100 placeholder-gray-400 dark:placeholder-gray-500" />

                    {erroSenha && (
                        <div className="bg-red-100 dark:bg-red-900/30 text-red-700 dark:text-red-300 p-3 rounded-lg text-sm">{erroSenha}</div>
                    )}
                    {sucessoSenha && (
                        <div className="bg-green-100 dark:bg-green-900/30 text-green-700 dark:text-green-300 p-3 rounded-lg text-sm">
                            <i className="fas fa-circle-check mr-1"></i> {sucessoSenha}
                        </div>
                    )}

                    <button type="submit" disabled={trocandoSenha}
                        className="px-5 py-2.5 bg-green-600 text-white text-sm font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400 dark:disabled:bg-gray-600">
                        {trocandoSenha ? 'Salvando...' : 'Trocar senha'}
                    </button>
                    <p className="text-xs text-gray-400 dark:text-gray-500">
                        Trocar a senha não desconecta sessões já abertas em outros aparelhos.
                    </p>
                </form>
            </Card>

            {/* ============================== APARÊNCIA ============================== */}
            <Card>
                <SecaoTitulo icone="fa-palette" titulo="Aparência" subtitulo="Como o Rota Verde aparece para você." />

                <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                    {CARTOES_TEMA.map(c => {
                        const selecionado = temaEscolhido === c.valor;
                        return (
                            <button key={c.valor} type="button" onClick={() => escolherTema(c.valor)}
                                className={`text-left border-2 rounded-xl p-4 transition-all ${
                                    selecionado
                                        ? 'border-green-500 ring-2 ring-green-200 dark:ring-green-800'
                                        : 'border-gray-200 dark:border-gray-600 hover:border-green-300'
                                }`}>
                                {/* Prévia em miniatura: não depende da classe 'dark' da
                                    página, ela mesma simula o resultado. */}
                                <div className={`h-12 rounded-lg mb-3 border flex items-center justify-end p-2 gap-1 ${
                                    c.valor === 'escuro' ? 'bg-gray-800 border-gray-600'
                                    : c.valor === 'claro' ? 'bg-gray-50 border-gray-200'
                                    : 'bg-gradient-to-r from-gray-50 to-gray-800 dark:from-gray-50 dark:to-gray-800 border-gray-300'
                                }`}>
                                    <span className={`block w-3 h-3 rounded-full ${c.valor === 'escuro' ? 'bg-gray-500' : 'bg-gray-300'}`}></span>
                                </div>
                                <p className="font-semibold text-gray-800 dark:text-gray-100 flex items-center gap-2">
                                    <i className={`fas ${c.icone} text-green-600 dark:text-green-400`}></i>
                                    {c.titulo}{rotuloTema(c.valor)}
                                    {selecionado && <i className="fas fa-circle-check text-green-600 dark:text-green-400 ml-auto"></i>}
                                </p>
                                <p className="text-xs text-gray-500 dark:text-gray-400 mt-1">{c.descricao}</p>
                            </button>
                        );
                    })}
                </div>

                {salvandoTema && <p className="text-xs text-gray-400 dark:text-gray-500 mt-3">Salvando no servidor...</p>}
                {erroTema && (
                    <div className="bg-yellow-50 dark:bg-yellow-900/30 border border-yellow-200 dark:border-yellow-800 text-yellow-800 dark:text-yellow-300 p-3 rounded-lg text-sm mt-3">
                        <i className="fas fa-triangle-exclamation mr-1"></i> {erroTema}
                    </div>
                )}
            </Card>

            {/* ============================== NOTIFICAÇÕES ============================== */}
            <Card>
                <SecaoTitulo icone="fa-bell" titulo="Notificações" subtitulo="O que avisamos e o que não avisamos." />

                {categorias.length === 0 ? (
                    <p className="text-sm text-gray-500 dark:text-gray-400">Nenhuma categoria de notificação disponível.</p>
                ) : (
                    <div className="divide-y divide-gray-100 dark:divide-gray-700">
                        {categorias.map(cat => {
                            const travada = !cat.podeDesligar;
                            return (
                                <div key={cat.chave} className="py-3 flex items-start justify-between gap-4">
                                    <div className="flex-1">
                                        <p className="font-medium text-gray-800 dark:text-gray-100 text-sm">
                                            {cat.titulo}
                                            {travada && (
                                                <span className="ml-2 text-xs font-normal text-gray-400 dark:text-gray-500">
                                                    <i className="fas fa-lock mr-0.5"></i> sempre ligada
                                                </span>
                                            )}
                                        </p>
                                        {cat.descricao && (
                                            <p className="text-xs text-gray-500 dark:text-gray-400 mt-0.5">{cat.descricao}</p>
                                        )}
                                        {travada && (
                                            <p className="text-xs text-gray-400 dark:text-gray-500 mt-0.5">
                                                Avisos de segurança e de falha não podem ser desligados.
                                            </p>
                                        )}
                                        {erroNotif[cat.chave] && (
                                            <p className="text-xs text-red-600 dark:text-red-400 mt-1">{erroNotif[cat.chave]}</p>
                                        )}
                                    </div>
                                    <div className="flex-shrink-0 pt-1">
                                        <Interruptor
                                            ligado={!!cat.ligada}
                                            desabilitado={travada || !!salvandoNotif[cat.chave]}
                                            onClick={() => alternarCategoria(cat)}
                                        />
                                    </div>
                                </div>
                            );
                        })}
                    </div>
                )}
            </Card>

            {/* ============================== SESSÕES (desabilitada) ============================== */}
            <Card className="opacity-90">
                <SecaoTitulo icone="fa-laptop-mobile" titulo="Sessões" subtitulo="Encerrar acesso em outros aparelhos." />
                <div className="bg-gray-50 dark:bg-gray-700/50 border border-gray-200 dark:border-gray-600 rounded-lg p-4">
                    <p className="text-sm text-gray-600 dark:text-gray-300">
                        <i className="fas fa-circle-info mr-1 text-gray-400 dark:text-gray-500"></i>
                        Esta seção ainda não funciona. Hoje, ao entrar, você recebe um token que
                        vale até expirar sozinho — não existe, por enquanto, um jeito de o
                        servidor derrubar esse acesso antes disso. Fazer isso direito é trabalho
                        próprio, que envolve o sistema passar a consultar cada acesso contra o
                        banco a cada requisição. Por honestidade, preferimos deixar a seção
                        visível e explicada a esconder a limitação ou desenhar um botão que não
                        faz nada.
                    </p>
                </div>
            </Card>

            {/* ============================== PRIVACIDADE ============================== */}
            <Card>
                <SecaoTitulo icone="fa-shield-halved" titulo="Privacidade" subtitulo="Quais dados guardamos." />
                <p className="text-sm text-gray-600 dark:text-gray-300 leading-relaxed">
                    Guardamos os dados do seu cadastro (nome, e-mail, endereço e documento),
                    o histórico das suas coletas e compras, as mensagens trocadas pelo chat
                    desta plataforma e as preferências desta tela. Eles existem para operar o
                    Rota Verde — encontrar coleta, calcular frete, emitir documento fiscal e
                    avisar você do que interessa — e não são usados para nada além disso.
                </p>
                <p className="text-sm text-gray-600 dark:text-gray-300 mt-3">
                    Dúvida sobre seus dados? Fale com a gente em{' '}
                    <a href="mailto:contato@rotaverde.com.br" className="text-green-600 dark:text-green-400 hover:underline font-medium">
                        contato@rotaverde.com.br
                    </a>.
                </p>
            </Card>
        </div>
    );
};
