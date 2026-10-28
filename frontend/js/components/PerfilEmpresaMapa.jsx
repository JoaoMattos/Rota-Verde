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
//   esquerda  → quem vende: capa, foto centralizada, nome, cidade, três
//               números (nota, ofertas, ano de entrada), sobre, e o botão
//               de perfil completo PRESO NO RODAPÉ da coluna
//   direita   → as ofertas em cartões: miniatura, nome, preço em selo,
//               quantidade e endereço, formas de entrega. Filtro por
//               material quando há mais de um, e o X que fecha o painel
//
// Desenho escolhido pelo autor em 24/09/2026, juntando dois protótipos: o
// perfil com capa de um e os cartões de oferta do outro.
//
// Clicar num cartão abre, POR CIMA do painel, o CardFlutuanteCompra de
// sempre — o fluxo de compra não muda. Fechar o card volta para o painel.
//
// De onde vêm os dados:
//   - as ofertas vêm das coletas que já estão na tela, com os filtros do
//     mapa aplicados. Não há requisição nova para elas.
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

// Grupo de material: dá o ícone da miniatura quando o resíduo não tem foto,
// e o nome do filtro. A ordem importa — "papelão" precisa cair em Papel e
// não em outro grupo que também case com o texto.
const GRUPOS_DE_MATERIAL = [
    { nome: 'Plástico', chaves: ['plást', 'plast', 'pet', 'pead', 'polie', 'pp '], icone: 'fa-bottle-water', cor: 'bg-blue-100 dark:bg-blue-900 text-blue-700 dark:text-blue-300' },
    { nome: 'Papel', chaves: ['papel', 'papelão', 'papelao', 'cartão', 'cartao'], icone: 'fa-box', cor: 'bg-amber-100 dark:bg-amber-900 text-amber-700 dark:text-amber-300' },
    { nome: 'Metal', chaves: ['metal', 'ferro', 'aço', 'aco', 'alum', 'cobre', 'sucata', 'lata'], icone: 'fa-gears', cor: 'bg-gray-100 dark:bg-gray-700 text-gray-600 dark:text-gray-300' },
    { nome: 'Vidro', chaves: ['vidro'], icone: 'fa-wine-bottle', cor: 'bg-teal-100 dark:bg-teal-900 text-teal-700 dark:text-teal-300' },
    { nome: 'Madeira', chaves: ['madeira'], icone: 'fa-tree', cor: 'bg-orange-100 dark:bg-orange-900 text-orange-700 dark:text-orange-300' },
    { nome: 'Eletrônico', chaves: ['eletr'], icone: 'fa-microchip', cor: 'bg-purple-100 dark:bg-purple-900 text-purple-700 dark:text-purple-300' },
    { nome: 'Orgânico', chaves: ['orgân', 'organ'], icone: 'fa-seedling', cor: 'bg-lime-100 dark:bg-lime-900 text-lime-700 dark:text-lime-300' },
];
const GRUPO_OUTROS = { nome: 'Outros', icone: 'fa-recycle', cor: 'bg-green-100 dark:bg-green-900 text-green-700 dark:text-green-300' };

const grupoDe = (coleta) => {
    const texto = (coleta.materiais || []).join(' ').toLowerCase() + ' ';
    return GRUPOS_DE_MATERIAL.find(g => g.chaves.some(ch => texto.includes(ch))) || GRUPO_OUTROS;
};

// Mesmos nomes do card de compra, para a pessoa reconhecer a forma de
// entrega quando o card abrir.
const ENTREGA = {
    retirada: { icone: 'fa-car', rotulo: 'Retirada' },
    entrega_gerador: { icone: 'fa-box', rotulo: 'Vendedor entrega' },
    terceirizada: { icone: 'fa-truck', rotulo: 'Transportadora' },
};

const listaDe = (valor) => {
    if (Array.isArray(valor)) return valor;
    if (typeof valor === 'string') { try { return JSON.parse(valor); } catch (e) { return []; } }
    return [];
};

const reais = (v) => Number(v || 0).toFixed(2).replace('.', ',');

// Vale o preço acordado; senão, o anunciado. Oferta só por proposta não tem
// preço para mostrar, e o selo muda de cor para não parecer um valor.
const precoDe = (coleta) => {
    const valor = coleta.preco_final || coleta.preco_sugerido;
    if (valor) return { texto: `R$ ${reais(valor)}`, valor: true };
    if (coleta.modelo_preco === 'negociavel') return { texto: 'Aceita proposta', valor: false };
    return { texto: 'A combinar', valor: false };
};

const nomeDaColeta = (coleta) => {
    const materiais = (coleta.materiais || []).filter(Boolean);
    return materiais.length ? materiais.join(', ') : `Coleta #${coleta.collection_id}`;
};

const iniciaisDe = (nome) => (nome || '?')
    .split(' ').filter(Boolean).slice(0, 2).map(p => p[0].toUpperCase()).join('');

const anoDe = (data) => {
    if (!data) return null;
    const d = new Date(data);
    return isNaN(d.getTime()) ? null : d.getFullYear();
};

// A miniatura: a foto do resíduo, se ele tiver; senão, o ícone do material.
//
// Se a imagem falhar ao carregar (endereço quebrado, arquivo apagado), cai
// para o ícone em vez de mostrar o quadrado de imagem quebrada do navegador.
const Miniatura = ({ coleta }) => {
    const [falhou, setFalhou] = useState(false);
    const grupo = grupoDe(coleta);
    if (coleta.foto_residuo && !falhou) {
        return (
            <img
                src={coleta.foto_residuo}
                alt={`Foto de ${nomeDaColeta(coleta)}`}
                loading="lazy"
                onError={() => setFalhou(true)}
                className="w-[72px] h-[72px] rounded-lg object-cover shrink-0 border border-gray-200 dark:border-gray-700"
            />
        );
    }
    return (
        <div className={`w-[72px] h-[72px] rounded-lg flex items-center justify-center shrink-0 ${grupo.cor}`} aria-hidden="true">
            <i className={`fas ${grupo.icone} text-2xl`}></i>
        </div>
    );
};

const Numero = ({ valor, rotulo, icone }) => (
    <div className="text-center">
        <p className="text-base font-bold text-gray-900 dark:text-gray-100 leading-tight">{valor}</p>
        <p className="text-[11px] text-gray-500 dark:text-gray-400 mt-0.5">
            {icone && <i className={`fas ${icone} text-yellow-500 mr-1`} aria-hidden="true"></i>}
            {rotulo}
        </p>
    </div>
);

const PainelPerfilEmpresa = ({ coletas, onSelecionarColeta, onFechar }) => {
    const primeira = coletas[0] || {};
    const vendedorId = primeira.user_id;

    const [perfil, setPerfil] = useState(null);
    const [perfilFalhou, setPerfilFalhou] = useState(false);
    const [filtro, setFiltro] = useState('Todas');

    useEffect(() => {
        if (!vendedorId) return;
        let ativo = true;
        setPerfil(null);
        setPerfilFalhou(false);
        setFiltro('Todas');
        fakeApi.getPerfilPublico(vendedorId)
            .then(dados => { if (ativo) setPerfil(dados); })
            .catch(() => { if (ativo) setPerfilFalhou(true); });
        return () => { ativo = false; };
    }, [vendedorId]);

    // Filtro só existe quando há mais de um grupo de material: um filtro com
    // uma opção só é ruído.
    const grupos = [...new Set(coletas.map(c => grupoDe(c).nome))];
    const mostrarFiltro = grupos.length > 1;
    // Se a oferta filtrada foi vendida com o painel aberto e o grupo sumiu,
    // volta para Todas em vez de mostrar uma lista vazia sem explicação.
    const filtroValido = filtro === 'Todas' || grupos.includes(filtro) ? filtro : 'Todas';
    const visiveis = filtroValido === 'Todas' ? coletas : coletas.filter(c => grupoDe(c).nome === filtroValido);

    // Dados do perfil com reserva nos dados da coleta.
    const empresa = perfil?.empresa || null;
    const nome = empresa?.nomeFantasia || empresa?.razaoSocial || perfil?.nomeCompleto || primeira.company_name || 'Empresa';
    const avatar = perfil?.avatarUrl || primeira.vendedor_avatar || null;
    const cidade = perfil?.cidade || empresa?.cidade || primeira.vendedor_cidade;
    const estado = perfil?.estado || empresa?.estado || primeira.vendedor_estado;
    const local = [cidade, estado].filter(Boolean).join(', ') || 'Local não informado';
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

            {/* A altura máxima é a da ÁREA DO MAPA (max-h-full), não a da
                janela. Com um limite tirado da janela (100vh - 110px), o painel
                ficava mais alto que o mapa assim que as ofertas enchiam a lista;
                centralizado, vazava para baixo do cabeçalho e para fora da
                borda de baixo. Com 2 ou 3 ofertas o limite nunca era atingido,
                por isso o defeito só aparecia em quem publica muito. */}
            <div
                className="relative w-full max-w-4xl max-h-full bg-white dark:bg-gray-800 rounded-2xl shadow-2xl border border-gray-200 dark:border-gray-700 overflow-y-auto md:overflow-hidden flex flex-col md:flex-row"
                role="dialog"
                aria-label={`Ofertas de ${nome}`}
            >
                {/* ---------------- ESQUERDA: quem vende ---------------- */}
                {/* Coluna em flex: o conteúdo rola, e o botão fica num rodapé
                    fora da rolagem, sempre embaixo — com "sobre" curto, longo
                    ou ausente. No celular o painel inteiro rola, e o rodapé
                    simplesmente vem depois do conteúdo. */}
                <aside className="md:w-72 shrink-0 flex flex-col border-b md:border-b-0 md:border-r border-gray-200 dark:border-gray-700 md:min-h-0">
                    <div className="flex-1 md:min-h-0 md:overflow-y-auto">
                        <div className="h-16 bg-green-100 dark:bg-green-900"></div>
                        <div className="px-5 -mt-10">
                            {avatar ? (
                                <img src={avatar} alt="" className="w-20 h-20 mx-auto rounded-full object-cover border-4 border-white dark:border-gray-800 bg-white dark:bg-gray-800" />
                            ) : (
                                <div className="w-20 h-20 mx-auto rounded-full border-4 border-white dark:border-gray-800 bg-gray-100 dark:bg-gray-700 text-green-700 dark:text-green-300 flex items-center justify-center text-2xl font-bold">
                                    {iniciaisDe(nome)}
                                </div>
                            )}

                            <h3 className="mt-2 text-center text-lg font-bold text-gray-900 dark:text-gray-100 leading-tight break-words">{nome}</h3>
                            {empresa?.razaoSocial && empresa?.nomeFantasia && empresa.razaoSocial !== empresa.nomeFantasia && (
                                <p className="text-center text-xs text-gray-500 dark:text-gray-400 break-words">{empresa.razaoSocial}</p>
                            )}
                            <p className="text-center text-sm text-gray-600 dark:text-gray-300 mt-1">
                                <i className="fas fa-location-dot mr-1.5 text-green-600 dark:text-green-400" aria-hidden="true"></i>{local}
                            </p>

                            <div className="grid grid-cols-3 gap-1 mt-4 py-3 border-y border-gray-200 dark:border-gray-700">
                                <Numero valor={nota !== null ? nota.toFixed(1).replace('.', ',') : '—'} rotulo={nota !== null ? 'nota' : 'sem nota'} icone="fa-star" />
                                <Numero valor={coletas.length} rotulo={coletas.length === 1 ? 'oferta' : 'ofertas'} />
                                <Numero valor={desde || '—'} rotulo="no app" />
                            </div>

                            <div className="py-4">
                                {sobre ? (
                                    <p className="text-sm text-gray-600 dark:text-gray-300 whitespace-pre-line break-words leading-relaxed">{sobre}</p>
                                ) : perfil || perfilFalhou ? (
                                    <p className="text-sm text-gray-500 dark:text-gray-400 italic">A empresa ainda não escreveu uma apresentação.</p>
                                ) : (
                                    <p className="text-sm text-gray-500 dark:text-gray-400">Carregando perfil…</p>
                                )}
                            </div>
                        </div>
                    </div>

                    <div className="px-5 pb-5 pt-1">
                        <button
                            onClick={abrirPerfilCompleto}
                            className="w-full text-sm font-semibold px-3 py-2 rounded-lg border border-gray-300 dark:border-gray-600 text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-gray-700 transition"
                        >
                            Ver perfil completo
                        </button>
                    </div>
                </aside>

                {/* ---------------- DIREITA: o que está à venda ---------------- */}
                {/* Cabeçalho em ordem trocada no celular: título e X na primeira
                    linha, filtros embaixo. Sem isso, com os filtros ocupando a
                    largura, o X caía sozinho numa segunda linha.

                    O min-w-0 segura a coluna na largura do painel. Sem ele, a
                    largura mínima dela vira a do endereço mais longo numa linha
                    só (o truncate não reduz isso), a coluna passa da borda e o
                    painel corta o preço e o fim dos cartões. */}
                <section className="flex-1 flex flex-col min-h-0 min-w-0">
                    <header className="flex flex-wrap items-center gap-2 px-5 py-3 border-b border-gray-200 dark:border-gray-700">
                        <h4 className="order-1 font-semibold text-gray-900 dark:text-gray-100 mr-auto">
                            {/* Com filtro, diz quantas estão na tela e de quantas:
                                "4 ofertas" sobre uma lista de 2 parece defeito. */}
                            {filtroValido === 'Todas'
                                ? `${coletas.length} ${coletas.length === 1 ? 'oferta' : 'ofertas'}`
                                : `${visiveis.length} de ${coletas.length} ofertas`}
                        </h4>
                        {mostrarFiltro && (
                            <div className="order-3 md:order-2 w-full md:w-auto flex flex-wrap gap-1" role="group" aria-label="Filtrar por material">
                                {['Todas', ...grupos].map(g => (
                                    <button
                                        key={g}
                                        onClick={() => setFiltro(g)}
                                        aria-pressed={filtroValido === g}
                                        className={`text-xs px-2.5 py-1 rounded-md transition ${filtroValido === g
                                            ? 'bg-green-100 dark:bg-green-900 text-green-800 dark:text-green-300 font-semibold'
                                            : 'bg-gray-100 dark:bg-gray-700 text-gray-600 dark:text-gray-300 hover:bg-gray-200 dark:hover:bg-gray-600'}`}
                                    >
                                        {g}
                                    </button>
                                ))}
                            </div>
                        )}
                        <button
                            onClick={onFechar}
                            className="order-2 md:order-3 ml-1 w-8 h-8 shrink-0 rounded-lg border border-gray-300 dark:border-gray-600 text-gray-500 dark:text-gray-400 hover:bg-gray-100 dark:hover:bg-gray-700 hover:text-gray-700 dark:hover:text-gray-200 flex items-center justify-center transition"
                            aria-label="Fechar"
                            title="Fechar"
                        >
                            <i className="fas fa-xmark" aria-hidden="true"></i>
                        </button>
                    </header>

                    <ul className="md:flex-1 md:overflow-y-auto p-4 space-y-2">
                        {visiveis.map(coleta => {
                            const entregas = listaDe(coleta.modalidades_entrega);
                            const emNegociacao = (coleta.status || '').toLowerCase() === 'negociando';
                            const preco = precoDe(coleta);
                            return (
                                <li key={coleta.collection_id}>
                                    <button
                                        onClick={() => onSelecionarColeta(coleta.collection_id)}
                                        className="w-full text-left flex gap-3 p-3 rounded-xl border border-gray-200 dark:border-gray-700 hover:border-green-400 dark:hover:border-green-600 hover:bg-gray-50 dark:hover:bg-gray-700 transition focus:outline-none focus:ring-2 focus:ring-green-500"
                                    >
                                        <Miniatura coleta={coleta} />

                                        <div className="flex-1 min-w-0">
                                            <div className="flex items-start justify-between gap-2">
                                                <p className="text-sm font-semibold text-gray-900 dark:text-gray-100 truncate">{nomeDaColeta(coleta)}</p>
                                                <span className={`text-xs font-semibold px-2 py-0.5 rounded-md whitespace-nowrap ${preco.valor
                                                    ? 'bg-green-100 dark:bg-green-900 text-green-800 dark:text-green-300'
                                                    : 'bg-blue-100 dark:bg-blue-900 text-blue-800 dark:text-blue-300'}`}>
                                                    {preco.texto}
                                                </span>
                                            </div>
                                            <p className="text-xs text-gray-500 dark:text-gray-400 truncate mt-0.5">
                                                {coleta.quantidade ? `${coleta.quantidade} · ` : ''}{coleta.address || 'Endereço não informado'}
                                            </p>
                                            <div className="mt-2 flex flex-wrap gap-1">
                                                {entregas.length > 0 ? entregas.map(tipo => {
                                                    const e = ENTREGA[tipo] || { icone: 'fa-circle-info', rotulo: tipo };
                                                    return (
                                                        <span key={tipo} className="text-[11px] px-1.5 py-0.5 rounded bg-gray-100 dark:bg-gray-700 text-gray-600 dark:text-gray-300">
                                                            <i className={`fas ${e.icone} mr-1`} aria-hidden="true"></i>{e.rotulo}
                                                        </span>
                                                    );
                                                }) : (
                                                    <span className="text-[11px] text-gray-500 dark:text-gray-400">Entrega a combinar</span>
                                                )}
                                                {emNegociacao && (
                                                    <span className="text-[11px] px-1.5 py-0.5 rounded bg-yellow-100 dark:bg-yellow-900 text-yellow-800 dark:text-yellow-300">Em negociação</span>
                                                )}
                                            </div>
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
