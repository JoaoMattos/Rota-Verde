// LAYOUT DA PESSOA FÍSICA
//
// Mesma moldura do design J que AppLayout.jsx (MolduraJ, definida lá, que
// vem antes no loader), com os três itens de sempre: Cadastrar Resíduo,
// Minhas Coletas e Chat. Configurações fica no menu do perfil e em "Mais".
// Este layout ainda não é montado por App.jsx (só AppLayout é, hoje), mas
// continua dono da própria navegação.
const UserAppLayout = ({ user, onLogout, children, currentView, onNavigate, onOpenEditProfile, onBackToSite }) => {
    const areas = [
        {
            titulo: null, itens: [
                { id: 'cadastrar', icone: 'add_circle', rotulo: 'Cadastrar Resíduo' },
                { id: 'minhas-coletas', icone: 'sell', rotulo: 'Minhas Coletas' },
                { id: 'chat', icone: 'forum', rotulo: 'Chat' }
            ]
        }
    ];
    const abas = [
        { id: 'cadastrar', icone: 'add_circle', rotulo: 'Cadastrar' },
        { id: 'minhas-coletas', icone: 'sell', rotulo: 'Coletas' },
        { id: 'chat', icone: 'forum', rotulo: 'Mensagens' },
        { id: 'mais', icone: 'more_horiz', rotulo: 'Mais', views: ['configuracoes'] }
    ];
    const maisItens = [{ id: 'configuracoes', icone: 'settings', rotulo: 'Configurações' }];

    // Título da faixa superior por tela. Era um ternário só com dois casos
    // ('cadastrar' e um "senão" que dizia sempre "Minhas Coletas") — o que já
    // estava errado para 'chat'.
    const titulosPorView = {
        'cadastrar': 'Cadastrar Novo Resíduo',
        'minhas-coletas': 'Minhas Coletas',
        'chat': 'Chat',
        'configuracoes': 'Configurações'
    };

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
            titulos={titulosPorView}
        >
            {children}
        </MolduraJ>
    );
};
