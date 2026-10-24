// ============================
// COMPONENTES DA UI (Comuns)
// ============================
const Card = ({ children, className = '' }) => (
    <div className={`bg-white dark:bg-gray-800 p-6 rounded-xl shadow-md ${className}`}>{children}</div>
);

// ===================================================================
// LIMITE DE ERRO — uma tela que quebra não leva o app inteiro junto
//
// Sem isto, qualquer erro durante a renderização desmonta o React todo e
// sobra a página vazia, sem menu e sem mensagem — foi o que o CEP
// inexistente fez no cadastro de resíduo em 24/10/2026. Com ele, só a parte
// quebrada vira um aviso, e o erro vai para os Logs do painel (aba Erros no
// navegador) pelo js/registro-navegador.js.
//
// `variante`: 'tela' (dentro do app, com o menu ao lado), 'admin' (moldura
// escura do painel) ou 'pagina' (último recurso, em volta de tudo). Quem usa
// passa `key` com o nome da tela: navegar para outra monta um limite novo, e
// o erro de uma tela não persegue a pessoa pelas outras.
//
// Classe porque é o único jeito: o React não tem hook para pegar erro de
// renderização.
// ===================================================================
class LimiteDeErro extends React.Component {
    constructor(props) {
        super(props);
        this.state = { erro: null };
        this.tentarDeNovo = this.tentarDeNovo.bind(this);
    }

    static getDerivedStateFromError(erro) {
        return { erro: erro || new Error('Erro desconhecido') };
    }

    componentDidCatch(erro, info) {
        try {
            if (typeof window.registrarErroNavegador === 'function') {
                window.registrarErroNavegador({
                    tipo: 'tela',
                    mensagem: (erro && erro.message) || String(erro),
                    detalhe: ((erro && erro.stack) || '') + (info && info.componentStack ? '\n\nComponentes:' + info.componentStack : ''),
                    tela: this.props.tela
                });
            }
        } catch (e) { /* o aviso na tela continua valendo */ }
    }

    tentarDeNovo() {
        this.setState({ erro: null });
    }

    render() {
        if (!this.state.erro) return this.props.children;
        const variante = this.props.variante || 'tela';

        if (variante === 'admin') {
            return (
                <main className="adm-main">
                    <div className="adm-banner erro" role="alert"><div>
                        <b>ESTA TELA QUEBROU.</b> {this.state.erro.message || 'Erro desconhecido.'} O erro foi registrado em Logs → Erros no navegador.
                    </div></div>
                    <div className="adm-filtros">
                        <button type="button" className="adm-btn pri" onClick={this.tentarDeNovo}>Tentar de novo</button>
                        <button type="button" className="adm-btn" onClick={() => window.location.reload()}>Recarregar a página</button>
                    </div>
                </main>
            );
        }

        return (
            <div className={variante === 'pagina' ? 'min-h-screen flex items-center justify-center p-4 bg-gray-50 dark:bg-gray-900' : 'py-8'}>
                <div role="alert" className="max-w-lg w-full mx-auto bg-white dark:bg-gray-800 p-6 rounded-xl shadow-md text-center">
                    <i className="fas fa-triangle-exclamation text-3xl text-amber-500 mb-3" aria-hidden="true"></i>
                    <h2 className="text-xl font-bold mb-2 text-gray-900 dark:text-gray-100">Algo deu errado nesta tela</h2>
                    <p className="text-sm text-gray-600 dark:text-gray-300 mb-5">
                        O problema foi registrado para a equipe do Rota Verde. O que você já tinha salvo continua salvo.
                    </p>
                    <div className="flex gap-2 justify-center flex-wrap">
                        <button type="button" onClick={this.tentarDeNovo}
                            className="px-4 py-2 rounded-lg bg-green-600 text-white font-semibold hover:bg-green-700">
                            Tentar de novo
                        </button>
                        <button type="button" onClick={() => window.location.reload()}
                            className="px-4 py-2 rounded-lg border border-gray-300 dark:border-gray-600 text-gray-700 dark:text-gray-200 hover:bg-gray-50 dark:hover:bg-gray-700">
                            Recarregar a página
                        </button>
                    </div>
                </div>
            </div>
        );
    }
}

const StatusBadge = ({ status }) => {
    // Fundo claro + texto escuro no tema claro; no escuro invertemos para fundo escuro do
    // proprio tom (ex.: green-900) com texto claro (ex.: green-300), senao o texto some.
    const styles = {
        Recolhida: "bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-300",
        Agendada: "bg-blue-100 text-blue-800 dark:bg-blue-900 dark:text-blue-300",
        Pendente: "bg-yellow-100 text-yellow-800 dark:bg-yellow-900 dark:text-yellow-300"
    };
    const statusText = status.charAt(0).toUpperCase() + status.slice(1);
    return (
        <span className={`px-3 py-1 text-sm font-medium rounded-full ${styles[statusText] || 'bg-gray-100 text-gray-800 dark:bg-gray-700 dark:text-gray-200'}`}>
            {statusText}
        </span>
    );
};

const PasswordValidator = ({ rules }) => {
    const ruleItems = [
        { id: 'minLength', text: 'Pelo menos 8 caracteres', met: rules.minLength },
        { id: 'hasUpper', text: 'Uma letra maiúscula', met: rules.hasUpper },
        { id: 'hasNumber', text: 'Pelo menos 1 número', met: rules.hasNumber },
        { id: 'hasSpecial', text: 'Um caractere especial (!@#...)', met: rules.hasSpecial }
    ];
    return (
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-x-4 gap-y-1 text-xs text-gray-600 dark:text-gray-300 mt-2 mb-2">
            {ruleItems.map(rule => (
                <span key={rule.id} className={rule.met ? 'text-green-600 dark:text-green-400 font-medium' : 'text-gray-500 dark:text-gray-400'}>
                    <i className={`fas ${rule.met ? 'fa-check-circle' : 'fa-times-circle'} mr-1.5`}></i>
                    {rule.text}
                </span>
            ))}
        </div>
    );
};
