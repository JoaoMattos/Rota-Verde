// LAYOUT PRINCIPAL DO APP (Empresa/Cooperativa)
//
// Moldura de toda tela logada, no design J (o mesmo do app mobile):
//
// - tablet e computador (>= 768 px): menu lateral com os itens agrupados
//   nas mesmas áreas das abas do app (Mapa, Comprar, Vender, Fretes e rota,
//   Mensagens, Mais);
// - celular (< 768 px): barra de abas de vidro embaixo, como o app, com
//   "Mais" abrindo uma folha com o resto. Ela substitui o menu "hambúrguer".
//
// As telas e os ids de cada uma (currentView) não mudaram: o agrupamento é
// só de navegação. As cores vêm dos tokens j- (css/j-tokens.css), que trocam
// sozinhos com o tema — por isso não há mais pares dark: aqui.

// Ícone e tom de cada tipo de notificação. O tom acompanha o ícone, nunca vai
// sozinho: o texto da notificação continua dizendo o que aconteceu.
const ICONE_DA_NOTIFICACAO = {
    nova_negociacao: ['request_quote', 'info'],
    negociacao_aceita: ['check_circle', 'ok'],
    negociacao_recusada: ['cancel', 'bad'],
    compra_aceita: ['shopping_bag', 'ok'],
    compra_finalizada: ['task_alt', 'ok'],
    coleta_agendada: ['event_available', 'info'],
    coleta_finalizada: ['check_circle', 'ok'],
    coleta_expirada: ['schedule', 'warn'],
    proposta_transporte: ['local_shipping', 'vidro'],
    transporte_aceito: ['local_shipping', 'ok'],
    transporte_recusado: ['local_shipping', 'bad'],
    mensagem_chat: ['forum', 'info'],
    new_collection: ['local_shipping', 'info'],
    route_completed: ['check_circle', 'ok'],
    system_alert: ['warning', 'warn']
};

// Para onde cada notificação leva (o mesmo destino de antes).
const destinoDaNotificacao = (tipo) => {
    if (tipo === 'nova_negociacao' || tipo === 'compra_aceita') return 'propostas-recebidas';
    if (tipo === 'negociacao_aceita' || tipo === 'negociacao_recusada' || tipo === 'compra_finalizada') return 'minhas-compras';
    if (tipo === 'coleta_agendada' || tipo === 'coleta_finalizada') return 'minhas-coletas';
    if (tipo === 'mensagem_chat') return 'chat';
    return null;
};

// Lista de notificações, usada no painel do sino (desktop) e na folha (celular).
const ListaDeNotificacoes = ({ notifications, onAbrir }) => {
    if (!notifications.length) {
        return <JEmpty icone="notifications_off" titulo="Nada por aqui">Quando alguém negociar, comprar ou mandar mensagem, o aviso aparece aqui.</JEmpty>;
    }
    return (
        <JGroup icones>
            {notifications.map(n => {
                const [icone, tom] = ICONE_DA_NOTIFICACAO[n.type] || ['notifications', 'neutral'];
                return (
                    <JRow
                        key={n.id}
                        icone={icone}
                        tom={tom}
                        titulo={<span style={{ fontWeight: n.unread ? 600 : 400, fontSize: '0.9375rem' }}>{n.message}</span>}
                        subtitulo={<span>{n.unread ? 'Nova · ' : ''}{n.time}</span>}
                        onClick={() => onAbrir(n)}
                        seta={false}
                        style={n.unread ? undefined : { opacity: 0.75 }}
                    />
                );
            })}
        </JGroup>
    );
};

// A moldura em si, compartilhada com UserAppLayout (que vem depois no
// loader). `areas` = [{ titulo, itens: [{ id, icone, rotulo, selo }] }];
// `abas` = as até 5 abas do celular: [{ id, icone, rotulo, views, selo }],
// onde `views` diz quais telas acendem aquela aba; a aba 'mais' abre a folha.
const MolduraJ = ({ user, onLogout, children, currentView, onNavigate, onBackToSite, areas, abas, maisItens, titulos, notifications, onMarkAsRead, headerExtra }) => {
    const [painelNotificacoes, setPainelNotificacoes] = useState(false);
    const [menuPerfil, setMenuPerfil] = useState(false);
    const [folhaMais, setFolhaMais] = useState(false);
    const perfilRef = useRef(null);
    const sinoRef = useRef(null);

    const lista = notifications || [];
    const naoLidas = lista.filter(n => n.unread).length;
    const temSino = !!notifications;

    // Fecha o menu do perfil e o painel do sino ao clicar fora deles.
    useEffect(() => {
        if (!menuPerfil && !painelNotificacoes) return undefined;
        const aoClicar = (e) => {
            if (menuPerfil && perfilRef.current && !perfilRef.current.contains(e.target)) setMenuPerfil(false);
            // No celular o sino abre uma folha (fora do sinoRef): quem fecha é ela.
            if (painelNotificacoes && window.innerWidth >= 768 && sinoRef.current && !sinoRef.current.contains(e.target)) setPainelNotificacoes(false);
        };
        const aoTeclar = (e) => { if (e.key === 'Escape') { setMenuPerfil(false); setPainelNotificacoes(false); } };
        document.addEventListener('mousedown', aoClicar);
        document.addEventListener('keydown', aoTeclar);
        return () => { document.removeEventListener('mousedown', aoClicar); document.removeEventListener('keydown', aoTeclar); };
    }, [menuPerfil, painelNotificacoes]);

    const ir = (id) => { setFolhaMais(false); setMenuPerfil(false); onNavigate(id); };

    // Abrir o sino marca como lidas, como antes.
    const abrirNotificacoes = () => {
        const abrindo = !painelNotificacoes;
        setPainelNotificacoes(abrindo);
        setMenuPerfil(false);
        if (abrindo && naoLidas > 0 && onMarkAsRead) onMarkAsRead();
    };
    const abrirNotificacao = (n) => {
        setPainelNotificacoes(false);
        setFolhaMais(false);
        const destino = destinoDaNotificacao(n.type);
        if (destino) onNavigate(destino);
    };

    const tituloDaTela = (titulos && titulos[currentView]) || '';
    const papel = user.role || 'Não definido';
    const celular = typeof window !== 'undefined' && window.innerWidth < 768;

    return (
        <div className="flex h-screen bg-j-bg text-j-fg">
            {/* Menu lateral (tablet e computador) */}
            <aside className="j-side hidden md:flex" aria-label="Menu principal">
                <button type="button" className="j-side__marca" onClick={onBackToSite} title="Voltar para a página inicial">
                    <JIcon nome="eco" cheio />Rota Verde
                </button>
                <nav className="j-side__nav">
                    {areas.map((area, i) => (
                        <div key={area.titulo || i}>
                            {area.titulo && <div className="j-side__grupo">{area.titulo}</div>}
                            {area.itens.map(item => (
                                <a
                                    key={item.id}
                                    href="#"
                                    aria-current={currentView === item.id ? 'page' : undefined}
                                    onClick={(e) => { e.preventDefault(); ir(item.id); }}
                                    className={`j-nav-item ${currentView === item.id ? 'j-nav-item--on' : ''}`}
                                >
                                    <JIcon nome={item.icone} />
                                    <span className="flex-1 min-w-0 truncate">{item.rotulo}</span>
                                    {item.selo > 0 && <span className="j-badge j-badge--inline" aria-label={`${item.selo} novas`}>{item.selo > 99 ? '99+' : item.selo}</span>}
                                </a>
                            ))}
                        </div>
                    ))}
                </nav>
                <div className="j-side__rodape" ref={perfilRef}>
                    {menuPerfil && (
                        <div className="j-menu-flutuante" style={{ bottom: 'calc(100% - 4px)', left: 12, right: 12 }} role="menu">
                            {/* Configurações mora no menu do perfil, como antes: é
                                "ajustar a própria conta". Editar Perfil fica
                                dentro de Configurações, na seção Conta. */}
                            <button type="button" role="menuitem" className="j-nav-item" onClick={() => ir('configuracoes')}><JIcon nome="settings" />Configurações</button>
                            <button type="button" role="menuitem" className="j-nav-item j-nav-item--sair" onClick={onLogout}><JIcon nome="logout" />Sair</button>
                        </div>
                    )}
                    <button type="button" className="j-nav-item" onClick={() => { setMenuPerfil(!menuPerfil); setPainelNotificacoes(false); }} aria-expanded={menuPerfil ? 'true' : 'false'}>
                        <JAvatar nome={user.full_name || 'Usuário'} />
                        <span className="flex-1 min-w-0 text-left">
                            <span className="block truncate font-semibold">{user.full_name || 'Usuário'}</span>
                            <span className="block truncate j-body-sm text-j-fg2">{papel}</span>
                        </span>
                        <JIcon nome="unfold_more" className="text-j-fg2" style={{ fontSize: '1.25rem' }} />
                    </button>
                </div>
            </aside>

            <main className="flex-1 flex flex-col relative z-0 overflow-y-auto min-w-0">
                {/* Faixa superior de vidro: título (no celular), extra da tela
                    (filtros do mapa) e o sino. z 700 fica acima dos controles
                    do Leaflet (400). */}
                <header className="j-topo">
                    <button type="button" className="j-topo__marca" onClick={onBackToSite} aria-label="Rota Verde — voltar para a página inicial">
                        <JIcon nome="eco" cheio style={{ fontSize: '1.375rem' }} />
                    </button>
                    {headerExtra
                        ? <div className="flex-1 min-w-0">{headerExtra}</div>
                        : <div className="j-topo__titulo">{tituloDaTela}</div>}
                    {temSino && (
                        <div className="relative flex-shrink-0" ref={sinoRef}>
                            <JCircleButton icone="notifications" rotulo="Notificações" selo={naoLidas} onClick={abrirNotificacoes} aria-expanded={painelNotificacoes ? 'true' : 'false'} />
                            {painelNotificacoes && !celular && (
                                <div className="j-menu-flutuante" style={{ top: 'calc(100% + 8px)', right: 0, width: '24rem', maxWidth: 'calc(100vw - 32px)' }}>
                                    <div className="px-2 pt-1 pb-2 j-title-md">Notificações</div>
                                    <div style={{ maxHeight: '26rem', overflowY: 'auto' }}>
                                        <ListaDeNotificacoes notifications={lista} onAbrir={abrirNotificacao} />
                                    </div>
                                </div>
                            )}
                        </div>
                    )}
                </header>

                <div className="flex-1 p-4 md:p-8 overflow-y-auto relative z-0">{children}</div>
                <div className="j-espaco-abas md:hidden" aria-hidden="true"></div>
            </main>

            {/* No celular as notificações abrem em folha, como no app. */}
            {celular && (
                <JSheet aberto={painelNotificacoes} onFechar={() => setPainelNotificacoes(false)} titulo="Notificações">
                    <ListaDeNotificacoes notifications={lista} onAbrir={abrirNotificacao} />
                </JSheet>
            )}

            {/* Barra de abas de vidro (celular) */}
            <nav className="j-tabbar md:hidden" aria-label="Abas">
                {abas.map(aba => {
                    const ativa = aba.id === 'mais'
                        ? folhaMais || (aba.views || []).indexOf(currentView) !== -1
                        : (aba.views || [aba.id]).indexOf(currentView) !== -1;
                    return (
                        <button
                            key={aba.id}
                            type="button"
                            className={`j-tab ${ativa ? 'j-tab--on' : ''}`}
                            aria-current={ativa && aba.id !== 'mais' ? 'page' : undefined}
                            onClick={() => (aba.id === 'mais' ? setFolhaMais(true) : ir(aba.destino || aba.id))}
                        >
                            <JIcon nome={aba.icone} />
                            <span>{aba.rotulo}</span>
                            {aba.selo > 0 && <span className="j-badge" aria-label={`${aba.selo} novas`}>{aba.selo > 99 ? '99+' : aba.selo}</span>}
                        </button>
                    );
                })}
            </nav>

            {/* Folha "Mais" (celular) */}
            <JSheet aberto={folhaMais} onFechar={() => setFolhaMais(false)} titulo="Mais">
                <JGroup className="mb-4">
                    <JRow inicio={<JAvatar nome={user.full_name || 'Usuário'} grande />} titulo={<span className="font-semibold">{user.full_name || 'Usuário'}</span>} subtitulo={papel} />
                </JGroup>
                <JGroup icones>
                    {maisItens.map(item => (
                        <JRow key={item.id} icone={item.icone} tom={item.tom || 'neutral'} titulo={item.rotulo} valor={item.selo > 0 ? <JPill tom="bad">{item.selo} novas</JPill> : undefined} onClick={() => ir(item.id)} />
                    ))}
                </JGroup>
                <JGroup icones className="mt-4">
                    <JRow icone="home" titulo="Página inicial do site" onClick={() => { setFolhaMais(false); onBackToSite(); }} />
                    <JRow icone="logout" tom="bad" titulo="Sair" destrutiva onClick={onLogout} seta={false} />
                </JGroup>
            </JSheet>
        </div>
    );
};

// Barra das telas de uma mesma área (Vender: Cadastrar, Minhas Coletas,
// Propostas). No app elas são uma aba só; aqui a aba "Vender" do celular
// leva a Minhas Coletas, e esta barra, no alto da tela, leva às outras.
// No computador o menu lateral já mostra as três, então ela só aparece no
// celular.
const BarraDaArea = ({ itens, atual, onNavigate }) => (
    <div className="md:hidden j-chips j-chips--rolagem mb-4" role="navigation" aria-label="Telas desta área">
        {itens.map(item => (
            <JChip key={item.id} ligado={item.id === atual} icone={item.icone} onClick={() => onNavigate(item.id)} aria-current={item.id === atual ? 'page' : undefined}>
                {item.rotulo}{item.selo > 0 ? ` (${item.selo})` : ''}
            </JChip>
        ))}
    </div>
);

const AppLayout = ({ user, onLogout, children, currentView, onNavigate, onOpenEditProfile, notifications, onMarkAsRead, onBackToSite, headerExtra }) => {
    // Notificações de proposta ainda não lidas: selo em Propostas Recebidas.
    const unreadPropostas = notifications.filter(n => n.unread && (n.type === 'nova_negociacao' || n.type === 'compra_aceita')).length;
    // Transportes só para quem TEM o papel: o servidor recusa as rotas de
    // /transporte aos demais, e mostrar o item a todos deixava cada clique
    // num erro de perfil.
    const ehTransportadora = temPapel(user, 'transportadora');

    const itensVender = [
        { id: 'cadastrar', icone: 'add_circle', rotulo: 'Cadastrar Resíduo' },
        { id: 'minhas-coletas', icone: 'sell', rotulo: 'Minhas Coletas' },
        { id: 'propostas-recebidas', icone: 'request_quote', rotulo: 'Propostas Recebidas', selo: unreadPropostas }
    ];
    const itensFrete = [
        ...(ehTransportadora ? [{ id: 'transportes', icone: 'local_shipping', rotulo: 'Transportes' }] : []),
        { id: 'minha-rota', icone: 'route', rotulo: 'A Minha Rota' }
    ];

    // As mesmas áreas das abas do app (decisão do João em 25/10/2026:
    // Comprar e Vender separados, porque nem sempre quem compra é quem vende).
    const areas = [
        { titulo: null, itens: [{ id: 'gestao', icone: 'map', rotulo: 'Mapa' }] },
        { titulo: 'Comprar', itens: [{ id: 'minhas-compras', icone: 'shopping_bag', rotulo: 'Minhas Compras' }] },
        { titulo: 'Vender', itens: itensVender },
        { titulo: 'Fretes e rota', itens: itensFrete },
        { titulo: 'Mensagens', itens: [{ id: 'chat', icone: 'forum', rotulo: 'Chat' }] },
        { titulo: 'Mais', itens: [{ id: 'relatorios', icone: 'bar_chart', rotulo: 'Relatórios' }, { id: 'configuracoes', icone: 'settings', rotulo: 'Configurações' }] }
    ];

    // Celular: cinco abas, rótulo de uma palavra, como no app.
    const abas = [
        { id: 'gestao', icone: 'map', rotulo: 'Mapa' },
        { id: 'minhas-compras', icone: 'shopping_bag', rotulo: 'Comprar' },
        { id: 'vender', destino: 'minhas-coletas', icone: 'sell', rotulo: 'Vender', views: itensVender.map(i => i.id), selo: unreadPropostas },
        { id: 'chat', icone: 'forum', rotulo: 'Mensagens' },
        { id: 'mais', icone: 'more_horiz', rotulo: 'Mais', views: ['transportes', 'minha-rota', 'relatorios', 'configuracoes'] }
    ];
    const maisItens = [
        ...(ehTransportadora ? [{ id: 'transportes', icone: 'local_shipping', rotulo: 'Transportes', tom: 'vidro' }] : []),
        { id: 'minha-rota', icone: 'route', rotulo: 'A Minha Rota', tom: 'info' },
        { id: 'relatorios', icone: 'bar_chart', rotulo: 'Relatórios', tom: 'ok' },
        { id: 'configuracoes', icone: 'settings', rotulo: 'Configurações' }
    ];
    const titulos = {
        'gestao': 'Mapa', 'minhas-compras': 'Minhas Compras', 'cadastrar': 'Cadastrar Resíduo', 'minhas-coletas': 'Minhas Coletas',
        'propostas-recebidas': 'Propostas Recebidas', 'transportes': 'Transportes', 'minha-rota': 'A Minha Rota',
        'chat': 'Mensagens', 'relatorios': 'Relatórios', 'configuracoes': 'Configurações'
    };

    const naAreaVender = itensVender.some(i => i.id === currentView);
    const naAreaFrete = itensFrete.length > 1 && itensFrete.some(i => i.id === currentView);

    return (
        <MolduraJ
            user={user}
            onLogout={onLogout}
            currentView={currentView}
            onNavigate={onNavigate}
            onBackToSite={onBackToSite}
            areas={areas}
            abas={abas}
            maisItens={maisItens}
            titulos={titulos}
            notifications={notifications}
            onMarkAsRead={onMarkAsRead}
            headerExtra={headerExtra}
        >
            {naAreaVender && <BarraDaArea itens={itensVender} atual={currentView} onNavigate={onNavigate} />}
            {naAreaFrete && <BarraDaArea itens={itensFrete} atual={currentView} onNavigate={onNavigate} />}
            {children}
        </MolduraJ>
    );
};
