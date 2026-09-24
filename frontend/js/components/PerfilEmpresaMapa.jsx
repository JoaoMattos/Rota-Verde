// ===================================================================
// PERFIL DA EMPRESA NO MAPA (issue #35)
//
// O PROBLEMA: o card de resíduo usa a localização da empresa. Quando a
// mesma empresa publica vários resíduos, os marcadores caem no mesmo ponto,
// um em cima do outro, e só o de cima pode ser clicado — os outros ficam
// invisíveis para quem compra.
//
// A SAÍDA: um marcador por empresa. Clicar nele abre este painel, antes do
// card de compra:
//
//   esquerda  → quem vende: foto, nome, local, sobre, há quanto tempo está
//               na plataforma e nota
//   direita   → tudo o que essa empresa tem à venda agora, em lista curta:
//               miniatura, nome, local, preço e formas de entrega
//
// Clicar num item da lista abre, POR CIMA da lista, o CardFlutuanteCompra de
// sempre — o fluxo de compra não muda. Fechar o card volta para a lista, e
// não para o mapa: quem está comparando ofertas da mesma empresa não perde o
// lugar.
//
// De onde vêm os dados:
//   - a lista vem das coletas que já estão na tela, com os filtros do mapa
//     aplicados. Não há requisição nova para ela.
//   - o perfil vem de GET /users/:id/profile. Se essa chamada falhar, o painel
//     segue com o que a própria coleta já traz (nome, foto, cidade) — um
//     perfil incompleto não pode impedir ninguém de comprar.
// ===================================================================
//
// Tudo fica dentro de uma função que devolve o componente: o loader executa
// cada .jsx como script comum, e todo `const` de topo vira global,
// compartilhado entre arquivos. Um auxiliar chamado `reais` ou `ENTREGA`
// solto aqui derrubaria a tela inteira no dia em que outro arquivo usasse o
// mesmo nome. Só `PerfilEmpresaMapa` sai daqui.
const PerfilEmpresaMapa = (() => {

// Ícone e cor por material, para a miniatura. As coletas ainda não têm foto
// própria (a "Foto do local de coleta" do card é um espaço reservado), então
// a miniatura identifica o material em vez de mostrar uma imagem vazia.
const MINIATURA_POR_MATERIAL = [
    { chaves: ['plást', 'plast', 'pet', 'pead', 'pp'], icone: 'fa-bottle-water', cor: 'bg-blue-100 dark:bg-blue-900 text-blue-600 dark:text-blue-300' },
    { chaves: ['papel', 'papelão', 'papelao'], icone: 'fa-box', cor: 'bg-amber-100 dark:bg-amber-900 text-amber-700 dark:text-amber-300' },
    { chaves: ['metal', 'ferro', 'aço', 'aco', 'alum', 'cobre', 'sucata'], icone: 'fa-gears', cor: 'bg-gray-200 dark:bg-gray-700 text-gray-700 dark:text-gray-200' },
    { chaves: ['vidro'], icone: 'fa-wine-bottle', cor: 'bg-teal-100 dark:bg-teal-900 text-teal-700 dark:text-teal-300' },
    { chaves: ['madeira'], icone: 'fa-tree', cor: 'bg-orange-100 dark:bg-orange-900 text-orange-700 dark:text-orange-300' },
    { chaves: ['eletr', 'eletrôn', 'eletron'], icone: 'fa-microchip', cor: 'bg-purple-100 dark:bg-purple-900 text-purple-700 dark:text-purple-300' },
    { chaves: ['orgân', 'organ'], icone: 'fa-seedling', cor: 'bg-lime-100 dark:bg-lime-900 text-lime-700 dark:text-lime-300' },
];
const MINIATURA_PADRAO = { icone: 'fa-recycle', cor: 'bg-green-100 dark:bg-green-900 text-green-700 dark:text-green-300' };

const miniaturaDe = (coleta) => {
    const texto = (coleta.materiais || []).join(' ').toLowerCase();
    return MINIATURA_POR_MATERIAL.find(m => m.chaves.some(ch => texto.includes(ch))) || MINIATURA_PADRAO;
};

// Mesmo texto e mesmos ícones do card de compra, para a pessoa reconhecer a
// forma de entrega quando o card abrir.
const ENTREGA = {
    retirada: { icone: '🚗', rotulo: 'Retirada' },
    entrega_gerador: { icone: '📦', rotulo: 'Vendedor entrega' },
    terceirizada: { icone: '🚚', rotulo: 'Transportadora' },
};

const listaDe = (valor) => {
    if (Array.isArray(valor)) return valor;
    if (typeof valor === 'string') { try { return JSON.parse(valor); } catch (e) { return []; } }
    return [];
};

const reais = (v) => Number(v || 0).toFixed(2).replace('.', ',');

// O preço mostrado na lista segue a regra do card: vale o acordado, senão o
// anunciado. Oferta só por proposta não tem preço para mostrar.
const precoDe = (coleta) => {
    const valor = coleta.preco_final || coleta.preco_sugerido;
    if (valor) return `R$ ${reais(valor)}`;
    if (coleta.modelo_preco === 'negociavel') return 'Aceita proposta';
    return 'Preço a combinar';
};

const nomeDaColeta = (coleta) => {
    const materiais = (coleta.materiais || []).filter(Boolean);
    const base = materiais.length ? materiais.join(', ') : `Coleta #${coleta.collection_id}`;
    return coleta.quantidade ? `${base} · ${coleta.quantidade}` : base;
};

const iniciaisDe = (nome) => (nome || '?')
    .split(' ').filter(Boolean).slice(0, 2).map(p => p[0].toUpperCase()).join('');

const anoDe = (data) => {
    if (!data) return null;
    const d = new Date(data);
    return isNaN(d.getTime()) ? null : d.getFullYear();
};

const PainelPerfilEmpresa = ({ coletas, onSelecionarColeta, onFechar }) => {
    const primeira = coletas[0] || {};
    const vendedorId = primeira.user_id;

    const [perfil, setPerfil] = useState(null);
    const [perfilFalhou, setPerfilFalhou] = useState(false);

    useEffect(() => {
        if (!vendedorId) return;
        let ativo = true;
        setPerfil(null);
        setPerfilFalhou(false);
        fakeApi.getPerfilPublico(vendedorId)
            .then(dados => { if (ativo) setPerfil(dados); })
            .catch(() => { if (ativo) setPerfilFalhou(true); });
        return () => { ativo = false; };
    }, [vendedorId]);

    // Dados do perfil com reserva nos dados da coleta.
    const empresa = perfil?.empresa || null;
    const nome = empresa?.nomeFantasia || empresa?.razaoSocial || perfil?.nomeCompleto || primeira.company_name || 'Empresa';
    const avatar = perfil?.avatarUrl || primeira.vendedor_avatar || null;
    const cidade = perfil?.cidade || empresa?.cidade || primeira.vendedor_cidade;
    const estado = perfil?.estado || empresa?.estado || primeira.vendedor_estado;
    const local = [cidade, estado].filter(Boolean).join(' / ') || primeira.address || 'Local não informado';
    const sobre = perfil?.sobre;
    const desde = anoDe(perfil?.noAppDesde);
    const avaliacoes = perfil?.avaliacoesRecebidas || [];
    const nota = avaliacoes.length
        ? (avaliacoes.reduce((s, a) => s + Number(a.nota || 0), 0) / avaliacoes.length)
        : null;

    const abrirPerfilCompleto = () => {
        if (window.__setProfileUserId && vendedorId) window.__setProfileUserId(vendedorId);
    };

    return (
        <div
            className="absolute inset-0 z-[700] flex items-center justify-center p-3 md:p-6"
            onClick={(e) => { if (e.target === e.currentTarget) onFechar(); }}
        >
            <div className="absolute inset-0 bg-black bg-opacity-30 pointer-events-none"></div>

            <div
                className="relative w-full max-w-4xl bg-white dark:bg-gray-800 rounded-xl shadow-2xl border border-gray-200 dark:border-gray-700 overflow-y-auto md:overflow-hidden flex flex-col md:flex-row"
                style={{ maxHeight: 'calc(100vh - 110px)' }}
                role="dialog"
                aria-label={`Ofertas de ${nome}`}
            >
                {/* ---------------- ESQUERDA: quem vende ---------------- */}
                <aside className="md:w-72 shrink-0 border-b md:border-b-0 md:border-r border-gray-200 dark:border-gray-700 bg-gray-50 dark:bg-gray-900 p-5 md:overflow-y-auto">
                    <div className="flex md:flex-col items-center md:items-start gap-4">
                        {avatar ? (
                            <img src={avatar} alt="" className="w-16 h-16 md:w-20 md:h-20 rounded-full object-cover border border-gray-200 dark:border-gray-700 shrink-0" />
                        ) : (
                            <div className="w-16 h-16 md:w-20 md:h-20 rounded-full bg-green-600 text-white flex items-center justify-center text-xl md:text-2xl font-bold shrink-0">
                                {iniciaisDe(nome)}
                            </div>
                        )}
                        <div className="min-w-0">
                            <h3 className="text-lg font-bold text-gray-900 dark:text-gray-100 leading-tight break-words">{nome}</h3>
                            {empresa?.razaoSocial && empresa?.nomeFantasia && empresa.razaoSocial !== empresa.nomeFantasia && (
                                <p className="text-xs text-gray-500 dark:text-gray-400 break-words">{empresa.razaoSocial}</p>
                            )}
                            <p className="text-sm text-gray-600 dark:text-gray-300 mt-1">
                                <i className="fas fa-location-dot mr-1.5 text-green-600 dark:text-green-400"></i>{local}
                            </p>
                        </div>
                    </div>

                    <div className="mt-4 flex flex-wrap gap-2 text-xs">
                        {nota !== null && (
                            <span className="px-2 py-1 rounded-full bg-yellow-100 dark:bg-yellow-900 text-yellow-800 dark:text-yellow-300">
                                <i className="fas fa-star mr-1"></i>{nota.toFixed(1)} ({avaliacoes.length})
                            </span>
                        )}
                        {desde && (
                            <span className="px-2 py-1 rounded-full bg-gray-200 dark:bg-gray-700 text-gray-700 dark:text-gray-300">
                                No app desde {desde}
                            </span>
                        )}
                        <span className="px-2 py-1 rounded-full bg-green-100 dark:bg-green-900 text-green-800 dark:text-green-300">
                            {coletas.length} {coletas.length === 1 ? 'oferta' : 'ofertas'}
                        </span>
                    </div>

                    {sobre ? (
                        <div className="mt-4">
                            <p className="text-xs font-semibold uppercase tracking-wide text-gray-500 dark:text-gray-400 mb-1">Sobre</p>
                            <p className="text-sm text-gray-700 dark:text-gray-300 whitespace-pre-line break-words">{sobre}</p>
                        </div>
                    ) : (
                        !perfil && !perfilFalhou && (
                            <p className="mt-4 text-sm text-gray-500 dark:text-gray-400">Carregando perfil…</p>
                        )
                    )}

                    <button
                        onClick={abrirPerfilCompleto}
                        className="mt-5 w-full text-sm font-semibold px-3 py-2 rounded-lg border border-green-600 text-green-700 dark:text-green-300 hover:bg-green-50 dark:hover:bg-green-950 transition"
                    >
                        Ver perfil completo
                    </button>
                </aside>

                {/* ---------------- DIREITA: o que está à venda ---------------- */}
                <section className="flex-1 flex flex-col min-h-0">
                    <header className="flex items-center justify-between px-5 py-3 border-b border-gray-200 dark:border-gray-700">
                        <h4 className="font-semibold text-gray-900 dark:text-gray-100">Resíduos à venda</h4>
                        <button
                            onClick={onFechar}
                            className="text-gray-400 dark:text-gray-500 hover:text-gray-600 dark:hover:text-gray-300 text-2xl leading-none"
                            aria-label="Fechar"
                        >&times;</button>
                    </header>

                    <ul className="md:flex-1 md:overflow-y-auto divide-y divide-gray-200 dark:divide-gray-700">
                        {coletas.map(coleta => {
                            const mini = miniaturaDe(coleta);
                            const entregas = listaDe(coleta.modalidades_entrega);
                            const emNegociacao = (coleta.status || '').toLowerCase() === 'negociando';
                            return (
                                <li key={coleta.collection_id}>
                                    <button
                                        onClick={() => onSelecionarColeta(coleta.collection_id)}
                                        className="w-full text-left flex items-center gap-3 px-5 py-3 hover:bg-gray-50 dark:hover:bg-gray-700 transition focus:outline-none focus:bg-gray-50 dark:focus:bg-gray-700"
                                    >
                                        <div className={`w-11 h-11 rounded-lg flex items-center justify-center shrink-0 ${mini.cor}`}>
                                            <i className={`fas ${mini.icone} text-lg`}></i>
                                        </div>

                                        <div className="flex-1 min-w-0">
                                            <p className="text-sm font-semibold text-gray-900 dark:text-gray-100 truncate">{nomeDaColeta(coleta)}</p>
                                            <p className="text-xs text-gray-500 dark:text-gray-400 truncate">
                                                <i className="fas fa-location-dot mr-1"></i>{coleta.address || 'Local não informado'}
                                            </p>
                                            <div className="mt-1 flex flex-wrap gap-1">
                                                {entregas.length > 0 ? entregas.map(tipo => (
                                                    <span key={tipo} className="text-[11px] px-1.5 py-0.5 rounded bg-gray-100 dark:bg-gray-700 text-gray-700 dark:text-gray-300">
                                                        {(ENTREGA[tipo] || { icone: '•', rotulo: tipo }).icone} {(ENTREGA[tipo] || { rotulo: tipo }).rotulo}
                                                    </span>
                                                )) : (
                                                    <span className="text-[11px] text-gray-500 dark:text-gray-400">Entrega a combinar</span>
                                                )}
                                                {emNegociacao && (
                                                    <span className="text-[11px] px-1.5 py-0.5 rounded bg-yellow-100 dark:bg-yellow-900 text-yellow-800 dark:text-yellow-300">Em negociação</span>
                                                )}
                                            </div>
                                        </div>

                                        <div className="text-right shrink-0">
                                            <p className="text-sm font-bold text-green-700 dark:text-green-300 whitespace-nowrap">{precoDe(coleta)}</p>
                                            <i className="fas fa-chevron-right text-xs text-gray-400 dark:text-gray-500"></i>
                                        </div>
                                    </button>
                                </li>
                            );
                        })}
                    </ul>
                </section>
            </div>
        </div>
    );
};

return PainelPerfilEmpresa;
})();
