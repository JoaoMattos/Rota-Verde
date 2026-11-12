// ===================================================================
// ADMINISTRAÇÃO — moldura do painel
//
// Quem tem o papel `admin` vê ESTE painel no lugar do app de usuário
// (App.jsx decide). O painel tem a própria moldura (desde o design J, com
// os tokens do app e seguindo o tema da pessoa), e não reaproveita o
// AppLayout: aquele menu é de quem compra, vende e transporta,
// e um administrador não tem coleta, rota nem proposta para mostrar.
//
// Esconder a tela não é controle de acesso. O controle está no servidor: cada
// rota de /admin confere o papel de novo, e quem editar o localStorage para
// "virar admin" abre um painel que só mostra o erro de acesso negado.
// ===================================================================

const ADM_TELAS = [
    // Ícones do Material Symbols, os mesmos do bloco de administração do app.
    { id: 'torre', rotulo: 'Torre', icone: 'radar' },
    { id: 'pedidos', rotulo: 'Pedidos', icone: 'receipt_long' },
    { id: 'contas', rotulo: 'Contas', icone: 'groups' },
    { id: 'dinheiro', rotulo: 'Dinheiro', icone: 'payments' },
    { id: 'logs', rotulo: 'Logs', icone: 'list_alt' },
    { id: 'auditoria', rotulo: 'Auditoria', icone: 'shield' },
    { id: 'saude', rotulo: 'Saúde', icone: 'monitor_heart' },
    { id: 'ajustes', rotulo: 'Ajustes', icone: 'tune' }
];

const AdminApp = ({ user, onLogout, onBackToSite }) => {
    // A tela aberta sobrevive a um F5 (sessionStorage), mas não a um login
    // novo: quem entra de novo começa na Torre.
    const [tela, setTela] = useState(() => {
        try {
            const salva = sessionStorage.getItem('rvAdminTela');
            return ADM_TELAS.some(t => t.id === salva) ? salva : 'torre';
        } catch (e) {
            return 'torre';
        }
    });

    // `alvo` é o que outra tela pediu para abrir ao navegar: um pedido, uma
    // conta ou um filtro de logs. Vale só para a tela de destino.
    const [alvo, setAlvo] = useState(null);

    const abrir = (id, oQueAbrir) => {
        setTela(id);
        setAlvo(oQueAbrir === undefined ? null : { tela: id, valor: oQueAbrir });
        try { sessionStorage.setItem('rvAdminTela', id); } catch (e) { /* modo privado: segue sem lembrar */ }
    };

    // Contexto para o registro de erros do navegador (js/registro-navegador.js).
    useEffect(() => { window.rotaVerdeTela = 'admin/' + tela; }, [tela]);

    const alvoDe = (id) => (alvo && alvo.tela === id ? alvo.valor : null);
    // Contas e Logs falam de COLETA (o anúncio); o pedido numerado se abre
    // de dentro da tela Pedidos.
    const aoAbrirPedido = (coletaId) => abrir('pedidos', { tipo: 'anuncio', id: coletaId, n: Date.now() });
    const aoAbrirConta = (contaId) => abrir('contas', contaId);
    const aoVerChamadas = (contaId) => abrir('logs', { aba: 'api', filtros: { usuarioId: String(contaId), periodo: '30d' } });

    const renderTela = () => {
        switch (tela) {
            case 'pedidos': return <AdminPedidos user={user} alvo={alvoDe('pedidos')} aoAbrirConta={aoAbrirConta} />;
            case 'contas': return <AdminContas user={user} alvo={alvoDe('contas')} aoAbrirPedido={aoAbrirPedido} aoVerChamadas={aoVerChamadas} />;
            case 'logs': return <AdminLogs user={user} alvo={alvoDe('logs')} aoAbrirPedido={aoAbrirPedido} aoAbrirConta={aoAbrirConta} />;
            case 'ajustes': return <AdminAjustes user={user} aoAbrirConta={aoAbrirConta} />;
            case 'auditoria': return <AdminAuditoria user={user} />;
            case 'saude': return <AdminSaude user={user} />;
            case 'dinheiro': return <AdminFinanceiro user={user} />;
            default: return <AdminTorre user={user} />;
        }
    };

    return (
        <div className="adm-app">
            <nav className="adm-rail" aria-label="Painel de administração">
                <div className="adm-logo" aria-hidden="true"><JIcon nome="eco" cheio /></div>
                {ADM_TELAS.map(t => (
                    <button key={t.id} className={`adm-rn ${tela === t.id ? 'on' : ''}`} onClick={() => abrir(t.id)}
                        aria-current={tela === t.id ? 'page' : undefined}>
                        <JIcon nome={t.icone} />{t.rotulo}
                    </button>
                ))}
                <div className="adm-rail-fim">
                    <button className="adm-rn" onClick={onBackToSite} title="Voltar para a página inicial">
                        <JIcon nome="home" />Site
                    </button>
                    <button className="adm-rn" onClick={onLogout} title="Sair da conta">
                        <JIcon nome="logout" />Sair
                    </button>
                </div>
            </nav>
            <LimiteDeErro key={tela} tela={'admin/' + tela} variante="admin">
                {renderTela()}
            </LimiteDeErro>
        </div>
    );
};
