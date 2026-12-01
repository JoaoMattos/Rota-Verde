// ============================
// COMPONENTES DA UI (Comuns)
// ============================

// ===================================================================
// DESIGN J — componentes comuns (o mesmo visual do app mobile)
//
// Par React das classes de css/j-componentes.css. Moram aqui porque
// common.jsx é o PRIMEIRO arquivo da lista do loader: tudo o que vem
// depois pode usá-los. Cada um espelha um componente do app
// (mobile/lib/core/ui), com as mesmas medidas; a especificação completa
// está no cofre, em "Especificação do Design Web (igual ao Mobile)".
//
// Nada aqui chama a API nem decide regra de negócio: é só aparência.
// ===================================================================

// Ícone do Material Symbols Rounded (o app usa Material Icons Rounded).
// `cheio` liga o preenchimento, como o ícone da aba ativa no app.
const JIcon = ({ nome, cheio = false, className = '', style, titulo }) => (
    <span
        className={`j-ico ${cheio ? 'j-ico--cheio' : ''} ${className}`}
        style={style}
        aria-hidden={titulo ? undefined : 'true'}
        role={titulo ? 'img' : undefined}
        aria-label={titulo}
    >{nome}</span>
);

// Botão. tipo: primary | tonal | alt | danger | plain.
// tamanho: lg (50) | capsula (50, cápsula) | md (42) | sm (36).
// Carregando: o spinner toma o lugar do ícone e o clique é ignorado.
const JButton = ({ tipo = 'primary', tamanho = 'lg', icone, carregando = false, block = false, className = '', children, type = 'button', disabled, onClick, ...resto }) => {
    const classeTamanho = tamanho === 'lg' ? '' : (tamanho === 'capsula' ? 'j-btn--capsula' : `j-btn--${tamanho}`);
    return (
        <button
            type={type}
            className={`j-btn j-btn--${tipo} ${classeTamanho} ${block ? 'j-btn--block' : ''} ${carregando ? 'j-btn--carregando' : ''} ${className}`}
            disabled={disabled}
            aria-busy={carregando ? 'true' : undefined}
            onClick={carregando ? undefined : onClick}
            {...resto}
        >
            {carregando ? <span className="j-spin" aria-hidden="true"></span> : (icone ? <JIcon nome={icone} /> : null)}
            {children !== undefined && children !== null && children !== false && <span className="j-btn__txt">{children}</span>}
        </button>
    );
};

// Selo de estado. tom: ok | warn | bad | info | neutral. Sempre com texto:
// estado nunca vai só na cor.
const JPill = ({ tom = 'neutral', icone, children, className = '' }) => (
    <span className={`j-pill j-pill--${tom} ${className}`}>
        {icone && <JIcon nome={icone} />}{children}
    </span>
);

// A tarja SIMULADO de pagamento, documentos e painel financeiro. Nunca some.
const JSimulado = ({ children = 'Simulado', titulo = 'Ambiente de demonstração: nenhum valor ou documento é real' }) => (
    <span className="j-simulado" title={titulo}><JIcon nome="science" style={{ fontSize: '0.8125rem' }} />{children}</span>
);

// Chip de filtro: solto (cinza) ou ligado (verde).
const JChip = ({ ligado = false, icone, ponto = false, onClick, children, className = '', ...resto }) => (
    <button type="button" className={`j-chip ${ligado ? 'j-chip--on' : ''} ${className}`} aria-pressed={ligado ? 'true' : 'false'} onClick={onClick} {...resto}>
        {ponto && <span className="j-chip__ponto" aria-hidden="true"></span>}
        {icone && <JIcon nome={icone} />}
        {children}
    </button>
);

// Controle segmentado: opcoes = [{ valor, rotulo }].
const JSegmented = ({ opcoes, valor, onChange, rotulo }) => (
    <div className="j-seg" role="group" aria-label={rotulo}>
        {opcoes.map(o => (
            <button key={o.valor} type="button" aria-pressed={valor === o.valor ? 'true' : 'false'} onClick={() => onChange(o.valor)}>{o.rotulo}</button>
        ))}
    </div>
);

// Aviso. tom: ok | warn | bad | info | neutral. Erro vira role="alert".
const ICONE_DO_TOM = { ok: 'check_circle', warn: 'warning', bad: 'error', info: 'info', neutral: 'info' };
const JBanner = ({ tom = 'info', titulo, icone, acao, onAcao, children, className = '' }) => (
    <div className={`j-banner j-banner--${tom} ${className}`} role={tom === 'bad' ? 'alert' : 'status'}>
        <JIcon nome={icone || ICONE_DO_TOM[tom] || 'info'} cheio />
        <div className="j-banner__txt">
            {titulo && <div className="j-banner__titulo">{titulo}</div>}
            {children && <div>{children}</div>}
            {acao && onAcao && <button type="button" className="j-banner__acao" onClick={onAcao}>{acao}</button>}
        </div>
    </div>
);

// Lista agrupada (cartão de raio 12 com fios entre as linhas).
const JSectionHeader = ({ children, className = '' }) => <div className={`j-section-header ${className}`}>{children}</div>;
const JSectionFooter = ({ children }) => <div className="j-section-footer">{children}</div>;
const JGroup = ({ children, icones = false, className = '', ...resto }) => (
    <div className={`j-group ${icones ? 'j-group--icones' : ''} ${className}`} {...resto}>{children}</div>
);

// Linha de lista: ícone/quadrinho à esquerda, título e subtítulo, valor e
// seta à direita. Com onClick vira botão; destrutiva pinta o título de vermelho.
const JRow = ({ icone, tom = 'neutral', inicio, titulo, subtitulo, valor, fim, onClick, seta, destrutiva = false, className = '', ...resto }) => {
    const Tag = onClick ? 'button' : 'div';
    const mostrarSeta = seta === undefined ? !!onClick : seta;
    return (
        <Tag type={onClick ? 'button' : undefined} className={`j-row ${destrutiva ? 'j-row--destrutiva' : ''} ${className}`} onClick={onClick} {...resto}>
            {inicio || (icone ? <span className={`j-tile j-tile--sm j-tom-${tom}`}><JIcon nome={icone} /></span> : null)}
            <span className="j-row__txt">
                <span className="j-row__titulo" style={{ display: 'block' }}>{titulo}</span>
                {subtitulo && <span className="j-row__sub" style={{ display: 'block' }}>{subtitulo}</span>}
            </span>
            {valor !== undefined && valor !== null && <span className="j-row__valor">{valor}</span>}
            {fim}
            {mostrarSeta && <JIcon nome="chevron_right" className="j-row__seta" />}
        </Tag>
    );
};

// Campo de texto do app: rótulo pequeno em cima, valor embaixo, anel de
// 2 px (verde com foco, vermelho com erro). Com erro, a mensagem toma o
// lugar do rótulo. `como` troca o elemento: 'input' | 'textarea' | 'select'.
let contadorDeCamposJ = 0;
const JField = ({ rotulo, erro, como = 'input', id, className = '', children, disabled, ...resto }) => {
    const idFinal = React.useMemo(() => id || ('jf-' + (++contadorDeCamposJ)), [id]);
    const Tag = como;
    return (
        <label htmlFor={idFinal} className={`j-field ${erro ? 'j-field--erro' : ''} ${disabled ? 'j-field--desabilitado' : ''} ${className}`}>
            <span className="j-field__rotulo" aria-live={erro ? 'polite' : undefined}>{erro || rotulo}</span>
            <Tag id={idFinal} className="j-field__input" disabled={disabled} aria-invalid={erro ? 'true' : undefined} {...resto}>{children}</Tag>
        </label>
    );
};
const JFieldGroup = ({ children, className = '' }) => <div className={`j-field-group ${className}`}>{children}</div>;

// Estado vazio: ícone, título, frase que diz o que fazer, ação opcional.
const JEmpty = ({ icone = 'inbox', titulo, children, acao, onAcao, iconeAcao }) => (
    <div className="j-empty">
        <JIcon nome={icone} />
        {titulo && <div className="j-empty__titulo">{titulo}</div>}
        {children && <div className="j-empty__texto">{children}</div>}
        {acao && onAcao && <JButton tamanho="md" icone={iconeAcao} onClick={onAcao}>{acao}</JButton>}
    </div>
);

const JLoading = ({ rotulo = 'Carregando…' }) => (
    <div className="j-loading" role="status"><span className="j-spin" aria-hidden="true"></span>{rotulo}</div>
);

// Título grande de página (34 pt no app) com subtítulo e ações à direita.
const JLargeTitle = ({ titulo, subtitulo, acoes, children }) => (
    <div className="j-large-title">
        <div className="j-large-title__txt">
            <h1 className="j-display-lg">{titulo}</h1>
            {subtitulo && <p className="j-body-md">{subtitulo}</p>}
            {children}
        </div>
        {acoes && <div className="j-large-title__acoes">{acoes}</div>}
    </div>
);

const JTile = ({ icone, tom = 'neutral', pequeno = false, className = '' }) => (
    <span className={`j-tile ${pequeno ? 'j-tile--sm' : ''} j-tom-${tom} ${className}`}><JIcon nome={icone} /></span>
);

// Avatar com iniciais; a cor sai do nome, para a mesma pessoa ter sempre a mesma.
const iniciaisDe = (nome) => {
    const partes = String(nome || '').trim().split(/\s+/).filter(Boolean);
    if (partes.length === 0) return '?';
    return ((partes[0][0] || '') + (partes.length > 1 ? partes[partes.length - 1][0] : '')).toUpperCase();
};
const JAvatar = ({ nome, grande = false }) => {
    const tons = ['ok', 'info', 'warn'];
    const soma = String(nome || '').split('').reduce((a, c) => a + c.charCodeAt(0), 0);
    return <span className={`j-avatar ${grande ? 'j-avatar--lg' : ''} j-tom-${tons[soma % 3]}`} aria-hidden="true">{iniciaisDe(nome)}</span>;
};

// Botão redondo (34) com selo numérico opcional: fechar, notificações, filtros.
const JCircleButton = ({ icone, rotulo, selo, vidro = false, onClick, className = '', ...resto }) => (
    <button type="button" className={`j-circ ${vidro ? 'j-circ--vidro' : ''} ${className}`} aria-label={selo ? `${rotulo} (${selo} novas)` : rotulo} title={rotulo} onClick={onClick} {...resto}>
        <JIcon nome={icone} />
        {selo ? <span className="j-badge" aria-hidden="true">{selo > 99 ? '99+' : selo}</span> : null}
    </button>
);

// Pares rótulo -> valor: itens = [[rotulo, valor], ...]; valor vazio some.
const JKeyValues = ({ itens, className = '' }) => (
    <dl className={`j-kv ${className}`}>
        {itens.filter(par => par && par[1] !== undefined && par[1] !== null && par[1] !== '').map(([rotulo, valor]) => (
            <React.Fragment key={rotulo}><dt>{rotulo}</dt><dd>{valor}</dd></React.Fragment>
        ))}
    </dl>
);

// Material do resíduo -> ícone e tom (tabela 7.2 da especificação). A web
// recebe o material escrito ("Papelão", "Plástico PET"); a comparação
// ignora acento e caixa. Papelão vem antes de papel de propósito: "papelao"
// contém "papel". Desconhecido cai em "Outro" e nunca quebra a lista.
const MATERIAIS_J = [
    { chave: 'plastico', icone: 'recycling', tom: 'info' },
    { chave: 'papelao', icone: 'inventory_2', tom: 'warn' },
    { chave: 'papel', icone: 'description', tom: 'warn' },
    { chave: 'vidro', icone: 'wine_bar', tom: 'vidro' },
    { chave: 'metal', icone: 'hardware', tom: 'neutral' },
    { chave: 'aluminio', icone: 'hardware', tom: 'neutral' },
    { chave: 'oleo', icone: 'oil_barrel', tom: 'neutral' },
    { chave: 'eletronico', icone: 'memory', tom: 'neutral' },
    { chave: 'organico', icone: 'compost', tom: 'ok' }
];
const materialJ = (texto) => {
    const limpo = String(texto || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
    return MATERIAIS_J.find(m => limpo.indexOf(m.chave) !== -1) || { chave: 'outro', icone: 'category', tom: 'neutral' };
};

// Miniatura colorida pelo material, com o ícone dele (72 ou 56). Com foto,
// mostra a foto no mesmo quadrado.
const JThumb = ({ material, pequena = false, foto }) => {
    const m = materialJ(material);
    if (foto) {
        return <img src={foto} alt="" className={`j-thumb ${pequena ? 'j-thumb--sm' : ''}`} style={{ objectFit: 'cover' }} />;
    }
    return <span className={`j-thumb ${pequena ? 'j-thumb--sm' : ''} j-tom-${m.tom}`} aria-hidden="true"><JIcon nome={m.icone} /></span>;
};

// Folha (celular: sobe de baixo, com alça) ou diálogo (tablet e desktop:
// centralizado). Esc fecha, o foco entra na folha ao abrir e volta para
// quem a abriu ao fechar; Tab fica preso dentro dela.
const JSheet = ({ aberto = true, onFechar, titulo, subtitulo, tag, largura, rodape, children, rotulo, semCabecalho = false, fecharNaCortina = true }) => {
    const folhaRef = useRef(null);
    const onFecharRef = useRef(onFechar);
    onFecharRef.current = onFechar;
    useEffect(() => {
        if (!aberto) return undefined;
        const anterior = document.activeElement;
        const folha = folhaRef.current;
        if (folha) folha.focus({ preventScroll: true });
        const aoTeclar = (e) => {
            if (e.key === 'Escape' && onFecharRef.current) { e.stopPropagation(); onFecharRef.current(); return; }
            if (e.key !== 'Tab' || !folhaRef.current) return;
            const focaveis = Array.from(folhaRef.current.querySelectorAll('a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])'));
            if (focaveis.length === 0) return;
            const primeiro = focaveis[0];
            const ultimo = focaveis[focaveis.length - 1];
            if (e.shiftKey && document.activeElement === primeiro) { e.preventDefault(); ultimo.focus(); }
            else if (!e.shiftKey && document.activeElement === ultimo) { e.preventDefault(); primeiro.focus(); }
        };
        document.addEventListener('keydown', aoTeclar);
        return () => {
            document.removeEventListener('keydown', aoTeclar);
            if (anterior && typeof anterior.focus === 'function' && document.contains(anterior)) {
                try { anterior.focus({ preventScroll: true }); } catch (e) { /* elemento saiu da tela */ }
            }
        };
    }, [aberto]);

    if (!aberto) return null;
    // Portal no <body>: a folha não pode morar dentro de um ancestral com
    // backdrop-filter ou transform (a faixa superior de vidro tem), que
    // prenderia o position: fixed dela ao tamanho desse ancestral.
    return ReactDOM.createPortal((
        <div className="j-cortina" onMouseDown={(e) => { if (fecharNaCortina && e.target === e.currentTarget && onFechar) onFechar(); }}>
            <div ref={folhaRef} className={`j-sheet ${largura ? 'j-sheet--' + largura : ''}`} role="dialog" aria-modal="true" aria-label={rotulo || (typeof titulo === 'string' ? titulo : undefined)} tabIndex={-1}>
                <div className="j-sheet__alca" aria-hidden="true"></div>
                {!semCabecalho && (
                    <div className="j-sheet__header">
                        <div className="j-sheet__titulos">
                            <h2 className="j-sheet__titulo">{titulo}{tag}</h2>
                            {subtitulo && <p className="j-sheet__sub">{subtitulo}</p>}
                        </div>
                        {onFechar && <JCircleButton icone="close" rotulo="Fechar" onClick={onFechar} />}
                    </div>
                )}
                <div className="j-sheet__corpo">{children}</div>
                {rodape && <div className="j-sheet__rodape">{rodape}</div>}
            </div>
        </div>
    ), document.body);
};

// Preço do lote em destaque (44 pt). O preço nunca encolhe nem vira
// reticências: quem cede é a legenda ao lado, que quebra de linha.
const formatoReaisJ = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' });
const JPrecoDoLote = ({ valor, legenda = 'preço fixo do lote', medio = false, nota }) => (
    <div>
        <div style={{ display: 'flex', alignItems: 'baseline', gap: '10px', flexWrap: 'wrap' }}>
            <span className={medio ? 'j-money-md' : 'j-money'} style={{ color: 'var(--j-fg)' }}>{typeof valor === 'number' ? formatoReaisJ.format(valor) : valor}</span>
            {legenda && <span className="j-footnote" style={{ color: 'var(--j-fg-2)' }}>{legenda}</span>}
        </div>
        {nota && <div className="j-footnote" style={{ color: 'var(--j-fg-2)', marginTop: '2px' }}>{nota}</div>}
    </div>
);


// Cartão das telas antigas. Mantido por compatibilidade, já no visual J:
// fundo do token (troca sozinho com o tema), raio 16 e sem sombra — no app
// os cartões são planos sobre o fundo cinza.
const Card = ({ children, className = '' }) => (
    <div className={`bg-j-card text-j-fg p-6 rounded-2xl ${className}`}>{children}</div>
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

        // Tela de erro do app (12.7): cartão com ícone âmbar, o texto de
        // sempre e as duas saídas.
        return (
            <div className={variante === 'pagina' ? 'min-h-screen flex items-center justify-center p-4 bg-j-bg' : 'py-8'}>
                <div role="alert" className="max-w-lg w-full mx-auto j-card p-6 text-center">
                    <span className="j-tile j-tom-warn mb-3"><JIcon nome="warning" cheio /></span>
                    <h2 className="j-title-lg mb-2 text-j-fg">Algo deu errado nesta tela</h2>
                    <p className="j-body-md text-j-fg2 mb-5">
                        O problema foi registrado para a equipe do Rota Verde. O que você já tinha salvo continua salvo.
                    </p>
                    <div className="flex gap-2 justify-center flex-wrap">
                        <JButton tamanho="md" icone="refresh" onClick={this.tentarDeNovo}>Tentar de novo</JButton>
                        <JButton tamanho="md" tipo="alt" onClick={() => window.location.reload()}>Recarregar a página</JButton>
                    </div>
                </div>
            </div>
        );
    }
}

// Selo de estado das coletas, agora como o JPill do app: o tom sai da
// tabela 7.1 da especificação (ok = concluído/disponível, warn = esperando
// alguém, info = em andamento, neutral = cancelado/expirado). O texto
// continua o que o servidor manda, só com a primeira letra maiúscula.
const TOM_DO_STATUS = {
    recolhida: 'ok', finalizada: 'ok', concluida: 'ok', 'concluída': 'ok', disponivel: 'ok', 'disponível': 'ok', aceita: 'ok',
    agendada: 'info', 'em transito': 'info', 'em trânsito': 'info', pagamento: 'info',
    pendente: 'warn', negociando: 'warn', aguardando: 'warn',
    recusada: 'bad', cancelada: 'neutral', expirada: 'neutral'
};
const StatusBadge = ({ status }) => {
    const texto = String(status || '');
    const statusText = texto.charAt(0).toUpperCase() + texto.slice(1);
    return <JPill tom={TOM_DO_STATUS[texto.toLowerCase()] || 'neutral'}>{statusText}</JPill>;
};

const PasswordValidator = ({ rules }) => {
    const ruleItems = [
        { id: 'minLength', text: 'Pelo menos 8 caracteres', met: rules.minLength },
        { id: 'hasUpper', text: 'Uma letra maiúscula', met: rules.hasUpper },
        { id: 'hasNumber', text: 'Pelo menos 1 número', met: rules.hasNumber },
        { id: 'hasSpecial', text: 'Um caractere especial (!@#...)', met: rules.hasSpecial }
    ];
    return (
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-x-4 gap-y-1 j-body-sm text-j-fg2 mt-2 mb-2">
            {ruleItems.map(rule => (
                <span key={rule.id} className={`flex items-center gap-1.5 ${rule.met ? 'text-j-tint font-medium' : 'text-j-fg2'}`}>
                    <JIcon nome={rule.met ? 'check_circle' : 'cancel'} cheio={rule.met} style={{ fontSize: '1rem' }} />
                    {rule.text}
                </span>
            ))}
        </div>
    );
};

// ===================================================================
// QUEM FAZ O TRANSPORTE (decisão do João, 30/11/2026)
//
// No cadastro do resíduo cada janela diz quem transporta. Não há campo
// novo: cada modo é uma combinação de `tiposLogistica`, a lista que a
// janela já guarda. A MESMA regra mora na API
// (api/src/comum/modo-transporte.ts) e no app
// (mobile/lib/features/mapa/data/modo_de_transporte.dart); quem decide
// e confere é o servidor — aqui é só para montar e mostrar.
//
//   terceiro   ['terceirizada']              transportadora; o frete entra
//   comprador  ['retirada', 'terceirizada']  "Você tem transporte próprio?"
//   vendedor   ['entrega_gerador']           o vendedor entrega; o frete entra
// ===================================================================
const MODOS_TRANSPORTE = ['terceiro', 'comprador', 'vendedor'];

const TIPOS_DO_MODO = {
    terceiro: ['terceirizada'],
    comprador: ['retirada', 'terceirizada'],
    vendedor: ['entrega_gerador']
};

const INFO_DO_MODO = {
    terceiro: {
        icone: 'local_shipping',
        rotulo: 'Transportadora (terceiro)',
        cadastro: 'O sistema calcula o frete e, depois do pagamento, abre a solicitação para as transportadoras da região.',
        compra: 'Uma transportadora parceira faz o transporte. O frete entra no total.'
    },
    comprador: {
        icone: 'person',
        rotulo: 'O comprador',
        cadastro: 'No pagamento o comprador diz se tem transporte próprio. Se tiver, ele busca e o frete sai do total; se não, uma transportadora leva.',
        compra: 'Quem cuida do transporte é você: busque com transporte próprio ou peça uma transportadora.'
    },
    vendedor: {
        icone: 'storefront',
        rotulo: 'Eu, o vendedor',
        rotuloParaComprador: 'O vendedor',
        cadastro: 'Você entrega com transporte próprio. O frete entra no total que o comprador paga e fica com você.',
        compra: 'O vendedor entrega com transporte próprio. O frete entra no total.'
    }
};

// A modalidade gravada na compra (`tipoLogistica`), dita para quem lê.
const ROTULO_DA_MODALIDADE = {
    retirada: 'Comprador busca (transporte próprio)',
    entrega_gerador: 'O vendedor entrega',
    terceirizada: 'Transportadora'
};

// A lista da janela como lista de textos, venha como vier (a coluna é JSON
// e já chegou como texto em registros antigos).
const lerTiposLogistica = (valor) => {
    let bruto = valor;
    if (typeof bruto === 'string') {
        try { bruto = JSON.parse(bruto); } catch (e) { return []; }
    }
    return Array.isArray(bruto) ? bruto.filter(t => typeof t === 'string') : [];
};

// O modo cuja lista é exatamente a da janela; nulo para combinação antiga.
const modoExatoDoTransporte = (tipos) => {
    const lidos = new Set(lerTiposLogistica(tipos));
    return MODOS_TRANSPORTE.find(m =>
        TIPOS_DO_MODO[m].length === lidos.size && TIPOS_DO_MODO[m].every(t => lidos.has(t))
    ) || null;
};

// O modo mais parecido (semelhança de Jaccard; empate na ordem de
// MODOS_TRANSPORTE). Serve para mostrar e editar janela antiga sem quebrar.
// Conta em frações inteiras, como a API e o app, para desempatarem igual.
const modoMaisProximoDoTransporte = (tipos) => {
    const lidos = new Set(lerTiposLogistica(tipos));
    if (lidos.size === 0) return null;
    let melhor = null, melhorInter = 0, melhorUniao = 1;
    MODOS_TRANSPORTE.forEach(m => {
        const doModo = new Set(TIPOS_DO_MODO[m]);
        let inter = 0;
        lidos.forEach(t => { if (doModo.has(t)) inter++; });
        const uniao = lidos.size + doModo.size - inter;
        if (inter > 0 && inter * melhorUniao > melhorInter * uniao) {
            melhor = m; melhorInter = inter; melhorUniao = uniao;
        }
    });
    return melhor;
};

// "R$ 1.234,50", do número que o servidor mandou (nunca de conta feita aqui).
const reaisJ = (valor) => {
    const n = Number(valor);
    return Number.isFinite(n) ? formatoReaisJ.format(n) : '—';
};

// ===================================================================
// RODADAS DA NEGOCIAÇÃO (RF23) — a mesma lista para comprador e vendedor
// ===================================================================
const SITUACAO_DA_RODADA = {
    pendente: { tom: 'warn', texto: 'Aguardando resposta' },
    aceita: { tom: 'ok', texto: 'Aceita' },
    recusada: { tom: 'bad', texto: 'Recusada' },
    expirada: { tom: 'neutral', texto: 'Expirada' },
    contra_proposta: { tom: 'info', texto: 'Respondida com outro valor' }
};

const dataHoraCurtaJ = (valor) => {
    if (!valor) return '';
    const d = new Date(valor);
    if (isNaN(d.getTime())) return '';
    return d.toLocaleString('pt-BR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
};

// Uma DATA SEM HORA ("2026-10-29", ou a mesma data como meia-noite UTC, que é
// como o servidor devolve uma coluna DATE) no formato 29/10/2026.
//
// `new Date('2026-10-29')` é meia-noite em UTC, e `toLocaleDateString` sem
// fuso mostra essa hora no fuso do navegador: no Brasil (UTC−3) vira 21h do
// dia 28, e a tela mostrava o dia anterior. Lida em UTC, a data é a que foi
// gravada — o mesmo critério de PainelCompra e de A Minha Rota.
const formatarDia = (valor, opcoes) => {
    if (!valor) return '';
    const d = new Date(valor);
    if (isNaN(d.getTime())) return '';
    return d.toLocaleDateString('pt-BR', Object.assign({}, opcoes || {}, { timeZone: 'UTC' }));
};

// Busca GET /compras/negociacao/:id/rodadas e mostra as rodadas em ordem:
// rodada, quem propôs, valor e situação. `eu` diz de que lado está quem lê,
// para a linha dizer "Você" em vez do próprio nome.
const RodadasDaNegociacao = ({ negociacaoId, eu, atualizadoEm }) => {
    const [estado, setEstado] = useState({ carregando: true, erro: '', dados: null });

    useEffect(() => {
        let cancelado = false;
        if (!fakeApi || typeof fakeApi.getRodadasNegociacao !== 'function') {
            setEstado({ carregando: false, erro: 'Histórico indisponível nesta versão.', dados: null });
            return undefined;
        }
        setEstado(e => ({ ...e, carregando: true, erro: '' }));
        fakeApi.getRodadasNegociacao(negociacaoId)
            .then(dados => { if (!cancelado) setEstado({ carregando: false, erro: '', dados }); })
            .catch(err => { if (!cancelado) setEstado({ carregando: false, erro: err.message || 'Não foi possível carregar as rodadas.', dados: null }); });
        return () => { cancelado = true; };
    }, [negociacaoId, atualizadoEm]);

    if (estado.carregando) return <p className="j-body-sm text-j-fg2 py-2">Carregando as rodadas…</p>;
    if (estado.erro) return <p className="j-body-sm text-j-bad py-2">{estado.erro}</p>;
    const dados = estado.dados || {};
    const rodadas = dados.rodadas || [];
    const max = dados.maxRodadas || 5;

    return (
        <div>
            <JSectionHeader>Rodadas da negociação ({rodadas.length} de {max})</JSectionHeader>
            <JGroup>
                {rodadas.map(r => {
                    const situacao = SITUACAO_DA_RODADA[r.status] || { tom: 'neutral', texto: r.status };
                    const quem = r.papel === eu
                        ? 'Você'
                        : (r.papel === 'vendedor' ? 'Vendedor' : 'Comprador') + (r.proponente && r.proponente.nomeCompleto ? ' · ' + r.proponente.nomeCompleto : '');
                    return (
                        <JRow
                            key={r.id}
                            inicio={<span className="j-tile j-tile--sm j-tom-neutral"><span className="j-label">{r.rodada}</span></span>}
                            titulo={<span>{reaisJ(r.valorProposto)} <span className="j-body-sm text-j-fg2">— {quem}</span></span>}
                            subtitulo={(r.justificativa ? '“' + r.justificativa + '” · ' : '') + dataHoraCurtaJ(r.criadoEm)}
                            fim={<JPill tom={situacao.tom}>{situacao.texto}</JPill>}
                        />
                    );
                })}
            </JGroup>
            {dados.pendente && dados.pendente.rodada >= max && (
                <JSectionFooter>Esta é a última rodada: só cabe aceitar ou recusar.</JSectionFooter>
            )}
        </div>
    );
};

// Folha de valor da contraproposta (vendedor) e da nova proposta
// (comprador): valor e justificativa opcional. A conta e as regras são do
// servidor; aqui só se recusa vazio e zero, como nas outras telas.
const FolhaDeValorJ = ({ titulo, subtitulo, rotuloBotao, valorSugerido, onEnviar, onFechar }) => {
    const [valor, setValor] = useState(valorSugerido ? String(valorSugerido) : '');
    const [justificativa, setJustificativa] = useState('');
    const [enviando, setEnviando] = useState(false);
    const [erro, setErro] = useState('');

    const enviar = async () => {
        const numero = parseFloat(String(valor).replace(',', '.'));
        if (!Number.isFinite(numero) || numero <= 0) { setErro('Informe um valor maior que zero.'); return; }
        setEnviando(true);
        setErro('');
        try {
            await onEnviar(numero, justificativa.trim() || undefined);
        } catch (err) {
            setErro(err.message || 'Não foi possível enviar.');
            setEnviando(false);
        }
    };

    return (
        <JSheet
            titulo={titulo}
            subtitulo={subtitulo}
            onFechar={enviando ? undefined : onFechar}
            rodape={<JButton block carregando={enviando} onClick={enviar}>{rotuloBotao}</JButton>}
        >
            <JFieldGroup>
                <JField rotulo="Valor (R$)" erro={erro} type="number" min="0" step="0.01" inputMode="decimal"
                    value={valor} onChange={e => setValor(e.target.value)} autoFocus />
                <JField rotulo="Justificativa (opcional)" value={justificativa}
                    onChange={e => setJustificativa(e.target.value)} maxLength={500} />
            </JFieldGroup>
        </JSheet>
    );
};
