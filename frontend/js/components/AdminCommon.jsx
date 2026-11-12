// ===================================================================
// ADMINISTRAÇÃO — peças comuns às quatro telas
//
// Nomes com prefixo Admin/adm: os componentes deste projeto são globais (não
// há módulos nem build), e um nome genérico como `Painel` ou `Contador`
// colidiria em silêncio com o próximo componente que alguém escrever.
// ===================================================================

const admFormatoNumero = new Intl.NumberFormat('pt-BR');
const admFormatoReais = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' });
const admFormatoReaisInteiro = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL', maximumFractionDigits: 0 });

const admNumero = (n) => (n === null || n === undefined ? '—' : admFormatoNumero.format(n));
const admReais = (n) => (n === null || n === undefined ? '—' : admFormatoReais.format(n));
const admReaisInteiro = (n) => (n === null || n === undefined ? '—' : admFormatoReaisInteiro.format(n));

const admPercentual = (fracao, casas = 1) =>
    (fracao === null || fracao === undefined ? '—' : `${(fracao * 100).toFixed(casas).replace('.', ',')}%`);

const admHora = (iso) => {
    if (!iso) return '—';
    return new Date(iso).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
};

const admDataHora = (iso) => {
    if (!iso) return '—';
    const d = new Date(iso);
    return `${d.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' })} ${d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' })}`;
};

const admBytes = (bytes) => {
    if (bytes === null || bytes === undefined) return '—';
    if (bytes < 1024) return `${bytes} B`;
    const unidades = ['KB', 'MB', 'GB', 'TB'];
    let valor = bytes / 1024;
    let i = 0;
    while (valor >= 1024 && i < unidades.length - 1) { valor /= 1024; i++; }
    return `${valor.toFixed(valor >= 100 ? 0 : 1).replace('.', ',')} ${unidades[i]}`;
};

const admDuracao = (segundos) => {
    if (segundos === null || segundos === undefined) return '—';
    const d = Math.floor(segundos / 86400);
    const h = Math.floor((segundos % 86400) / 3600);
    const m = Math.floor((segundos % 3600) / 60);
    if (d > 0) return `${d} d ${h} h`;
    if (h > 0) return `${h} h ${m} min`;
    return `${m} min`;
};

// Em que ambiente ESTE SITE está, olhando o endereço. A API é uma só para os
// três (ver Saúde), então isto descreve o front, não os dados.
const admAmbienteDoSite = () => {
    const host = (window.location.hostname || '').toLowerCase();
    if (host === 'localhost' || host === '127.0.0.1' || host === '' || host.endsWith('.localhost')) return 'LOCAL';
    if (host.indexOf('dev') !== -1) return 'DEV';
    if (host.indexOf('qas') !== -1) return 'QAS';
    return 'PRD';
};

// ---------------------------------------------------------------------
// useAdminDados — consulta e (opcionalmente) repete a consulta.
//
// As mesmas três regras do polling do chat e das listas de coleta, pelas
// mesmas razões:
//   - só com a aba VISÍVEL: aba em segundo plano não tem ninguém olhando, e a
//     API está num plano gratuito;
//   - ao voltar a ficar visível, consulta NA HORA;
//   - o timer morre ao trocar de tela, senão cada navegação deixaria um
//     intervalo vivo.
//
// Uma consulta que falha NÃO apaga os dados anteriores: o painel continua
// mostrando o último estado bom e sinaliza o erro. Tela de monitoramento que
// esvazia quando a rede pisca é pior do que uma que fica um pouco velha.
// ---------------------------------------------------------------------
const useAdminDados = (carregar, intervaloMs, dependencias) => {
    const [estado, setEstado] = useState({ dados: null, erro: null, carregando: true, atualizadoEm: null });
    const carregarRef = useRef(carregar);
    carregarRef.current = carregar;

    useEffect(() => {
        let cancelado = false;
        let timer = null;

        const buscar = async () => {
            try {
                const dados = await carregarRef.current();
                if (cancelado) return;
                setEstado({ dados: dados, erro: null, carregando: false, atualizadoEm: Date.now() });
            } catch (e) {
                if (cancelado) return;
                setEstado(anterior => ({ ...anterior, erro: (e && e.message) || 'Falha ao consultar a API.', carregando: false }));
            }
        };

        const ciclo = async (forcar) => {
            if (forcar || document.visibilityState === 'visible') await buscar();
            if (!cancelado && intervaloMs) timer = setTimeout(() => ciclo(false), intervaloMs);
        };

        const aoVoltarAVer = () => {
            if (document.visibilityState !== 'visible' || !intervaloMs) return;
            clearTimeout(timer);
            ciclo(true);
        };

        setEstado(anterior => ({ ...anterior, carregando: true }));
        ciclo(true);
        document.addEventListener('visibilitychange', aoVoltarAVer);

        return () => {
            cancelado = true;
            clearTimeout(timer);
            document.removeEventListener('visibilitychange', aoVoltarAVer);
        };
    }, dependencias || []);

    return estado;
};

// ---------------------------------------------------------------------
// Peças visuais
// ---------------------------------------------------------------------

// A mensagem que o servidor manda para quem não é administrador é técnica
// ("Esta operação exige um dos seguintes perfis: admin"). Aqui vira texto de
// gente, sem esconder o que aconteceu.
const AdminErro = ({ erro }) => {
    if (!erro) return null;
    const semAcesso = /perfis|Forbidden|Unauthorized|401|403/i.test(erro);
    return (
        <div className="adm-banner erro" role="alert">
            <div>
                <b>{semAcesso ? 'SEM ACESSO' : 'FALHA AO CONSULTAR'}</b>{' '}
                {semAcesso
                    ? 'Sua conta não tem permissão de administrador, ou a sessão expirou. Entre de novo; se persistir, peça a um administrador para conceder o papel.'
                    : `A API respondeu: ${erro}. Os números abaixo, se houver, são os da última consulta que deu certo.`}
            </div>
        </div>
    );
};

const AdminIndicadorAoVivo = ({ estado, intervaloSegundos }) => {
    let classe = '';
    let texto;
    if (estado.erro) { classe = 'err'; texto = 'Sem resposta da API'; }
    else if (!estado.atualizadoEm) { classe = 'off'; texto = 'Consultando…'; }
    else {
        texto = intervaloSegundos
            ? `Ao vivo · a cada ${intervaloSegundos} s · ${admHora(new Date(estado.atualizadoEm).toISOString())}`
            : `Atualizado às ${admHora(new Date(estado.atualizadoEm).toISOString())}`;
    }
    return <span className={`adm-live ${classe}`} role="status"><i></i>{texto}</span>;
};

const AdminTopo = ({ titulo, user, estado, intervaloSegundos, children }) => {
    const nome = (user && user.full_name) || 'Administrador';
    const iniciais = nome.split(' ').filter(Boolean).slice(0, 2).map(p => p[0].toUpperCase()).join('');
    return (
        <header className="adm-top">
            <h1>{titulo}</h1>
            <span className="adm-pill env" title="Em que ambiente este site está. A API é a mesma para DEV, QAS e PRD.">AMBIENTE · {admAmbienteDoSite()}</span>
            {estado ? <AdminIndicadorAoVivo estado={estado} intervaloSegundos={intervaloSegundos} /> : null}
            <div className="adm-spacer"></div>
            {children}
            <span className="adm-av" title={nome}>{iniciais || 'AD'}</span>
        </header>
    );
};

const AdminContador = ({ rotulo, valor, detalhe, tom }) => (
    <div className={`adm-c ${tom || ''}`}>
        <span>{rotulo}</span>
        <b>{valor}</b>
        {detalhe ? <small>{detalhe}</small> : null}
    </div>
);

// Linha de série pequena. Escala pelo maior valor da própria série: serve para
// ver forma e tendência, não para ler número (o número está ao lado).
const AdminSparkline = ({ valores, cor, rotulo }) => {
    const lista = valores && valores.length > 1 ? valores : [0, 0];
    const maximo = Math.max.apply(null, lista.concat([1]));
    const passo = 220 / (lista.length - 1);
    const pontos = lista.map((v, i) => `${(i * passo).toFixed(1)},${(40 - (v / maximo) * 36).toFixed(1)}`).join(' ');
    return (
        <svg viewBox="0 0 220 44" width="100%" role="img" aria-label={rotulo}>
            <polyline points={pontos} fill="none" style={{ stroke: cor }} strokeWidth="2" strokeLinejoin="round" />
        </svg>
    );
};

// Barra de funil / participação. `largura` já vem em porcentagem (0 a 100).
const AdminBarra = ({ rotulo, valor, largura, cor, sub }) => (
    <div className={`adm-fl ${sub ? 'sub' : ''}`}>
        <span>{rotulo}</span>
        <div className="t"><i style={{ width: `${Math.max(0, Math.min(100, largura))}%`, background: cor }}></i></div>
        <b>{valor}</b>
    </div>
);

const admDescarregarArquivo = (blob, nomeArquivo) => {
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = nomeArquivo;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    URL.revokeObjectURL(url);
};

// ---------------------------------------------------------------------
// Peças das telas Pedidos, Contas e Logs (22/10/2026)
// ---------------------------------------------------------------------

const ADM_STATUS_PEDIDO = {
    disponivel:  { rotulo: 'Disponível',  cor: 'g' },
    negociando:  { rotulo: 'Negociando',  cor: 'a' },
    agendada:    { rotulo: 'Agendada',    cor: 'b' },
    em_transito: { rotulo: 'Em trânsito', cor: 'c' },
    finalizada:  { rotulo: 'Finalizada',  cor: 'v' },
    cancelada:   { rotulo: 'Cancelada',   cor: 'r' }
};

const ADM_LOGISTICA = {
    retirada: 'Retirada pelo comprador',
    entrega_gerador: 'Vendedor entrega',
    terceirizada: 'Transportadora'
};

const AdminStatusPedido = ({ status }) => {
    const info = ADM_STATUS_PEDIDO[status] || { rotulo: status, cor: 'x' };
    return <span className={`adm-tag ${info.cor}`}>{info.rotulo}</span>;
};

// Status do PEDIDO (a compra), na ordem do fluxo. Espelha ROTULO_STATUS de
// api/src/pedidos/fluxo.ts; as cores agrupam: âmbar espera alguém, azul e
// ciano em andamento, verde concluído, vermelho cancelado.
const ADM_STATUS_VENDA = {
    aguardando_agendamento:    { rotulo: 'Aguardando agendamento', cor: 'a' },
    aguardando_aceite:         { rotulo: 'Aguardando aceite do vendedor', cor: 'a' },
    aguardando_pagamento:      { rotulo: 'Aguardando pagamento', cor: 'a' },
    aguardando_transportadora: { rotulo: 'Aguardando transportadora', cor: 'a' },
    pronto_para_coleta:        { rotulo: 'Pronto para coleta', cor: 'b' },
    em_transporte:             { rotulo: 'Em transporte', cor: 'c' },
    concluido:                 { rotulo: 'Concluído', cor: 'g' },
    cancelado:                 { rotulo: 'Cancelado', cor: 'r' }
};

const AdminStatusVenda = ({ status }) => {
    const info = ADM_STATUS_VENDA[status] || { rotulo: status, cor: 'x' };
    return <span className={`adm-tag ${info.cor}`}>{info.rotulo}</span>;
};

// Tom da situação HTTP: verde 2xx, âmbar 4xx, vermelho 5xx. O texto mostra o
// código, então a cor nunca é a única pista.
const admTomDoStatus = (status) => (status >= 500 ? 'r' : status >= 400 ? 'a' : status >= 300 ? 'b' : 'g');

// Painel lateral de detalhe. Fecha com Esc, com o X e clicando fora. O foco
// vai para o X ao abrir, para quem navega por teclado não ficar perdido atrás
// do véu.
const AdminGaveta = ({ titulo, subtitulo, aoFechar, children }) => {
    const fecharRef = useRef(null);
    useEffect(() => {
        if (fecharRef.current) fecharRef.current.focus();
        const aoTeclar = (e) => { if (e.key === 'Escape') aoFechar(); };
        document.addEventListener('keydown', aoTeclar);
        return () => document.removeEventListener('keydown', aoTeclar);
    }, []);
    return (
        <React.Fragment>
            <div className="adm-veu" onClick={aoFechar}></div>
            <aside className="adm-gaveta" role="dialog" aria-modal="true" aria-label={titulo}>
                <div className="adm-gaveta-topo">
                    <div>
                        <h2>{titulo}</h2>
                        {subtitulo ? <small>{subtitulo}</small> : null}
                    </div>
                    <button ref={fecharRef} className="adm-fechar" onClick={aoFechar} aria-label="Fechar">&times;</button>
                </div>
                <div className="adm-gaveta-corpo">{children}</div>
            </aside>
        </React.Fragment>
    );
};

// Uma pessoa citada numa tela, clicável quando há para onde ir.
const AdminPessoa = ({ pessoa, aoAbrir, vazio }) => {
    if (!pessoa) return <span className="t-m">{vazio || '—'}</span>;
    if (!aoAbrir) return <span>{pessoa.nome}</span>;
    return <button className="adm-link" onClick={() => aoAbrir(pessoa.id)}>{pessoa.nome}</button>;
};

const AdminPaginacao = ({ pagina, total, tamanho, aoMudar }) => {
    const paginas = Math.max(1, Math.ceil((total || 0) / tamanho));
    return (
        <div className="adm-pg">
            <span>{admNumero(total || 0)} no total · página {pagina} de {paginas}</span>
            <span className="adm-spacer"></span>
            <button className="adm-btn sm" disabled={pagina <= 1} onClick={() => aoMudar(pagina - 1)}>Anterior</button>
            <button className="adm-btn sm" disabled={pagina >= paginas} onClick={() => aoMudar(pagina + 1)}>Próxima</button>
        </div>
    );
};

const admHorasAtras = (horas) => new Date(Date.now() - horas * 3600 * 1000).toISOString();

const ADM_PERIODOS_FILTRO = [
    { id: '24h', rotulo: 'Últimas 24 horas', horas: 24 },
    { id: '7d', rotulo: 'Últimos 7 dias', horas: 24 * 7 },
    { id: '30d', rotulo: 'Últimos 30 dias', horas: 24 * 30 },
    { id: '90d', rotulo: 'Últimos 90 dias', horas: 24 * 90 },
    { id: 'tudo', rotulo: 'Desde o início', horas: null }
];

const admDesdeDoPeriodo = (id) => {
    const p = ADM_PERIODOS_FILTRO.find(x => x.id === id);
    return p && p.horas ? admHorasAtras(p.horas) : undefined;
};
