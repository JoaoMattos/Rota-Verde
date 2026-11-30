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
    { nome: 'Plástico', chaves: ['plást', 'plast', 'pet', 'pead', 'polie', 'pp '], icone: 'fa-bottle-water', cor: 'bg-j-blue-bg text-j-blue ' },
    { nome: 'Papel', chaves: ['papel', 'papelão', 'papelao', 'cartão', 'cartao'], icone: 'fa-box', cor: 'bg-j-warn-bg text-j-warn ' },
    { nome: 'Metal', chaves: ['metal', 'ferro', 'aço', 'aco', 'alum', 'cobre', 'sucata', 'lata'], icone: 'fa-gears', cor: 'bg-j-fill text-j-fg2 ' },
    { nome: 'Vidro', chaves: ['vidro'], icone: 'fa-wine-bottle', cor: 'bg-j-tint-bg text-j-tint ' },
    { nome: 'Madeira', chaves: ['madeira'], icone: 'fa-tree', cor: 'bg-j-warn-bg text-j-warn ' },
    { nome: 'Eletrônico', chaves: ['eletr'], icone: 'fa-microchip', cor: 'bg-j-vidro-bg text-j-vidro ' },
    { nome: 'Orgânico', chaves: ['orgân', 'organ'], icone: 'fa-seedling', cor: 'bg-j-tint-bg text-j-tint ' },
];
const GRUPO_OUTROS = { nome: 'Outros', icone: 'fa-recycle', cor: 'bg-j-tint-bg text-j-tint ' };

const grupoDe = (coleta) => {
    const texto = (coleta.materiais || []).join(' ').toLowerCase() + ' ';
    return GRUPOS_DE_MATERIAL.find(g => g.chaves.some(ch => texto.includes(ch))) || GRUPO_OUTROS;
};

// Mesmos nomes do card de compra, para a pessoa reconhecer a forma de
// entrega quando o card abrir.
const ENTREGA = {
    retirada: { icone: 'fa-car', rotulo: 'Comprador busca' },
    entrega_gerador: { icone: 'fa-box', rotulo: 'Vendedor entrega' },
    terceirizada: { icone: 'fa-truck', rotulo: 'Transportadora' },
};

// Quem faz o transporte (regra de 30/11/2026): quando o servidor manda os
// modos das janelas, o chip diz o modo, e não a lista de modalidades solta.
const MODO = {
    terceiro: { icone: 'fa-truck', rotulo: 'Transportadora' },
    comprador: { icone: 'fa-car', rotulo: 'Comprador busca ou transportadora' },
    vendedor: { icone: 'fa-box', rotulo: 'Vendedor entrega' },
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
                className="w-[72px] h-[72px] rounded-xl object-cover shrink-0 border border-j-sep "
            />
        );
    }
    return <JThumb material={(coleta.materiais || [])[0]} />;
};

// Um número da faixa de indicadores (JKpiStrip do app).
const Numero = ({ valor, rotulo, icone }) => (
    <div>
        <p className="j-kpi text-j-fg">{valor}</p>
        <small className="flex items-center justify-center gap-1">
            {icone && <JIcon nome={icone} cheio style={{ fontSize: '0.875rem', color: 'var(--j-warn)' }} />}
            {rotulo}
        </small>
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
            <div className="absolute inset-0 bg-j-dim pointer-events-none" style={{ opacity: 0.5 }}></div>

            {/* A altura máxima é a da ÁREA DO MAPA (max-h-full), não a da
                janela. Com um limite tirado da janela (100vh - 110px), o painel
                ficava mais alto que o mapa assim que as ofertas enchiam a lista;
                centralizado, vazava para baixo do cabeçalho e para fora da
                borda de baixo. Com 2 ou 3 ofertas o limite nunca era atingido,
                por isso o defeito só aparecia em quem publica muito. */}
            <div
                className="relative w-full max-w-4xl max-h-full rounded-[24px] overflow-y-auto md:overflow-hidden flex flex-col md:flex-row text-j-fg"
                style={{ background: 'var(--j-glass-2)', backdropFilter: 'blur(34px) saturate(180%)', WebkitBackdropFilter: 'blur(34px) saturate(180%)', border: '1px solid var(--j-glass-line)', boxShadow: '0 24px 60px -20px rgba(0,0,0,.45)' }}
                role="dialog"
                aria-label={`Ofertas de ${nome}`}
            >
                {/* ---------------- ESQUERDA: quem vende ---------------- */}
                {/* Coluna em flex: o conteúdo rola, e o botão fica num rodapé
                    fora da rolagem, sempre embaixo — com "sobre" curto, longo
                    ou ausente. No celular o painel inteiro rola, e o rodapé
                    simplesmente vem depois do conteúdo. */}
                <aside className="md:w-72 shrink-0 flex flex-col border-b md:border-b-0 md:border-r border-j-sep md:min-h-0">
                    <div className="flex-1 md:min-h-0 md:overflow-y-auto">
                        <div className="h-16 bg-j-tint-bg"></div>
                        <div className="px-5 -mt-10">
                            {avatar ? (
                                <img src={avatar} alt="" className="w-20 h-20 mx-auto rounded-full object-cover border-4 border-white bg-j-card " />
                            ) : (
                                <div className="w-20 h-20 mx-auto rounded-full border-4 border-white bg-j-tint text-j-tint-ink flex items-center justify-center text-2xl font-bold">
                                    {iniciaisDe(nome)}
                                </div>
                            )}

                            <h3 className="mt-2 text-center j-display-md text-j-fg break-words">{nome}</h3>
                            {empresa?.razaoSocial && empresa?.nomeFantasia && empresa.razaoSocial !== empresa.nomeFantasia && (
                                <p className="text-center text-xs text-j-fg2 break-words">{empresa.razaoSocial}</p>
                            )}
                            <p className="flex items-center justify-center gap-1 j-body-md text-j-fg2 mt-1">
                                <JIcon nome="location_on" style={{ fontSize: '1.125rem', color: 'var(--j-tint)' }} />{local}
                            </p>

                            <div className="j-kpis mt-4" style={{ background: 'var(--j-cell)' }}>
                                <Numero valor={nota !== null ? nota.toFixed(1).replace('.', ',') : '—'} rotulo={nota !== null ? 'nota' : 'sem nota'} icone="star" />
                                <Numero valor={coletas.length} rotulo={coletas.length === 1 ? 'oferta' : 'ofertas'} />
                                <Numero valor={desde || '—'} rotulo="no app" />
                            </div>

                            <div className="py-4">
                                {sobre ? (
                                    <p className="text-sm text-j-fg2 whitespace-pre-line break-words leading-relaxed">{sobre}</p>
                                ) : perfil || perfilFalhou ? (
                                    <p className="text-sm text-j-fg2 italic">A empresa ainda não escreveu uma apresentação.</p>
                                ) : (
                                    <p className="text-sm text-j-fg2 ">Carregando perfil…</p>
                                )}
                            </div>
                        </div>
                    </div>

                    <div className="px-5 pb-5 pt-1">
                        <JButton tipo="tonal" tamanho="md" icone="person" block onClick={abrirPerfilCompleto}>Ver perfil completo</JButton>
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
                    <header className="flex flex-wrap items-center gap-2 px-5 py-3 border-b border-j-sep ">
                        <h4 className="order-1 j-title-lg text-j-fg mr-auto">
                            {/* Com filtro, diz quantas estão na tela e de quantas:
                                "4 ofertas" sobre uma lista de 2 parece defeito. */}
                            {filtroValido === 'Todas'
                                ? `${coletas.length} ${coletas.length === 1 ? 'oferta' : 'ofertas'}`
                                : `${visiveis.length} de ${coletas.length} ofertas`}
                        </h4>
                        {mostrarFiltro && (
                            <div className="order-3 md:order-2 w-full md:w-auto j-chips" role="group" aria-label="Filtrar por material">
                                {['Todas', ...grupos].map(g => (
                                    <JChip key={g} ligado={filtroValido === g} onClick={() => setFiltro(g)}>{g}</JChip>
                                ))}
                            </div>
                        )}
                        <JCircleButton icone="close" rotulo="Fechar" onClick={onFechar} className="order-2 md:order-3 ml-1" />
                    </header>

                    <ul className="md:flex-1 md:overflow-y-auto p-4 space-y-2">
                        {visiveis.map(coleta => {
                            const modos = listaDe(coleta.modos_transporte).filter(m => MODO[m]);
                            const entregas = modos.length > 0 ? [] : listaDe(coleta.modalidades_entrega);
                            const emNegociacao = (coleta.status || '').toLowerCase() === 'negociando';
                            const preco = precoDe(coleta);
                            return (
                                <li key={coleta.collection_id}>
                                    <button
                                        onClick={() => onSelecionarColeta(coleta.collection_id)}
                                        className="w-full text-left flex gap-3 p-3 rounded-xl hover:bg-j-fill transition"
                                        style={{ background: 'var(--j-cell)' }}
                                    >
                                        <Miniatura coleta={coleta} />

                                        <div className="flex-1 min-w-0">
                                            <div className="flex items-start justify-between gap-2">
                                                <p className="j-title-md text-j-fg" style={{ overflowWrap: 'anywhere' }}>{nomeDaColeta(coleta)}</p>
                                                <span className="j-callout font-semibold text-j-fg whitespace-nowrap">
                                                    {preco.texto}
                                                </span>
                                            </div>
                                            <p className="j-body-md text-j-fg2 truncate mt-0.5">
                                                {coleta.quantidade ? `${coleta.quantidade} · ` : ''}{coleta.address || 'Endereço não informado'}
                                            </p>
                                            <div className="mt-2 flex flex-wrap gap-1">
                                                {modos.length > 0 ? modos.map(modo => (
                                                    <span key={modo} className="text-[11px] px-1.5 py-0.5 rounded bg-j-fill text-j-fg2 ">
                                                        <i className={`fas ${MODO[modo].icone} mr-1`} aria-hidden="true"></i>{MODO[modo].rotulo}
                                                    </span>
                                                )) : entregas.length > 0 ? entregas.map(tipo => {
                                                    const e = ENTREGA[tipo] || { icone: 'fa-circle-info', rotulo: tipo };
                                                    return (
                                                        <span key={tipo} className="text-[11px] px-1.5 py-0.5 rounded bg-j-fill text-j-fg2 ">
                                                            <i className={`fas ${e.icone} mr-1`} aria-hidden="true"></i>{e.rotulo}
                                                        </span>
                                                    );
                                                }) : (
                                                    <span className="text-[11px] text-j-fg2 ">Entrega a combinar</span>
                                                )}
                                                {emNegociacao && (
                                                    <span className="text-[11px] px-1.5 py-0.5 rounded bg-j-warn-bg text-j-warn ">Em negociação</span>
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
