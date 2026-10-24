// ===================================================================
// LOADER - Carrega e compila os arquivos JSX em sequência
// Usa XMLHttpRequest síncrono para funcionar com file:// e http://
// ===================================================================
(function () {
    const { useState, useEffect, useRef } = React;

    // Torna os hooks disponíveis globalmente para os componentes
    window.useState = useState;
    window.useEffect = useEffect;
    window.useRef = useRef;

    const jsxFiles = [
        'js/components/common.jsx',
        'js/components/LandingPage.jsx',
        'js/components/AuthPage.jsx',
        'js/components/EditProfileModal.jsx',
        'js/components/DocumentViewer.jsx',
        'js/components/UserProfileModal.jsx',
        'js/components/ChatView.jsx',
        'js/components/MapComponent.jsx',
        'js/components/MapFilterBar.jsx',
        'js/components/PainelCompra.jsx',
        // Antes da GestaoDeRotas, que o usa. Depois do MapComponent, de onde
        // vem agruparColetasPorVendedor.
        'js/components/PerfilEmpresaMapa.jsx',
        'js/components/GestaoDeRotas.jsx',
        'js/components/AppLayout.jsx',
        'js/components/UserAppLayout.jsx',
        'js/components/MinhaRota.jsx',
        'js/components/Relatorios.jsx',
        'js/components/SeletorDeLocal.jsx',
        'js/components/CadastrarResiduo.jsx',
        'js/components/MinhasColetasUsuario.jsx',
        // Antes de MinhasCompras de proposito: e ela quem monta o modal de
        // pagamento, e a lista do loader e a ordem real de carregamento.
        'js/components/PagamentoModal.jsx',
        'js/components/EsperaTransportadora.jsx',
        // Antes de MinhasCompras pelo mesmo motivo do PagamentoModal acima: é
        // MinhasCompras quem monta <DocumentosDaCompra> dentro do card de cada
        // compra paga, e a lista do loader é a ordem real de carregamento —
        // fora de ordem, o Babel compila os dois arquivos sem reclamar e o
        // erro só aparece no navegador, como ReferenceError em tempo de render.
        'js/components/DocumentosDaCompra.jsx',
        'js/components/MinhasCompras.jsx',
        'js/components/PropostasRecebidas.jsx',
        'js/components/TransportesDisponiveis.jsx',
        'js/components/AgendamentoModal.jsx',
        // EscolhaEntregaModal saiu daqui: nenhuma tela o monta desde que a
        // escolha do transporte passou para Minhas Compras, e ele ainda chamava
        // definirLogistica com os quatro parâmetros antigos. Carregar código
        // morto que quebra se alguém o ligar custa uma requisição síncrona por
        // visita e esconde uma armadilha.
        'js/components/CompraConcluidaModal.jsx',
        'js/components/Toast.jsx',
        // Antes de App.jsx pelo mesmo motivo dos outros comentários desta
        // lista: é App.jsx quem monta <Configuracoes> dentro de renderView(),
        // e a lista do loader é a ordem real de carregamento — fora de
        // ordem, Configuracoes ainda não existiria como global quando
        // App.jsx tentasse usá-la.
        'js/components/Configuracoes.jsx',
        // Painel de administração. AdminCommon primeiro: é dele que as oito
        // telas e a moldura tiram os helpers (useAdminDados, AdminTopo...), e a
        // lista do loader é a ordem real de carregamento — fora de ordem, o
        // Babel compila tudo sem reclamar e o erro só aparece no navegador,
        // como ReferenceError na hora de renderizar. AdminFinanceiro antes de
        // AdminPedidos (que usa as cores de situação de pagamento dele), e
        // AdminLayout por último do grupo: é ele quem monta as telas.
        'js/components/AdminCommon.jsx',
        'js/components/AdminTorre.jsx',
        'js/components/AdminAuditoria.jsx',
        'js/components/AdminSaude.jsx',
        'js/components/AdminFinanceiro.jsx',
        'js/components/AdminAnuncios.jsx',
        'js/components/AdminPedidos.jsx',
        'js/components/AdminContas.jsx',
        'js/components/AdminLogs.jsx',
        'js/components/AdminAjustes.jsx',
        'js/components/AdminLayout.jsx',
        // Entram antes de App.jsx porque esta lista é a ordem de definição dos
        // componentes, e App.jsx é a raiz que monta todo o resto.
        'js/App.jsx',
        'js/main.jsx'
    ];

    // Versão herdada da própria tag <script> em index.html.
    //
    // Sem isso as correções não chegavam ao usuário: o .htaccess do servidor
    // manda guardar javascript por uma semana, e o navegador servia o arquivo
    // antigo sem sequer revalidar. Basta trocar o ?v= no index.html para que
    // todos os .jsx passem a ser buscados de novo.
    var VERSAO = (function () {
        var tag = document.currentScript ||
                  document.querySelector('script[src*="loader.js"]');
        var achado = tag && tag.src && tag.src.match(/[?&]v=([^&]+)/);
        return achado ? achado[1] : '';
    })();

    for (var i = 0; i < jsxFiles.length; i++) {
        try {
            var endereco = jsxFiles[i] + (VERSAO ? '?v=' + VERSAO : '');
            var xhr = new XMLHttpRequest();
            xhr.open('GET', endereco, false); // síncrono
            xhr.send(null);

            if (xhr.status === 200 || xhr.status === 0) { // status 0 = file://
                var code = xhr.responseText;
                var compiled = Babel.transform(code, { presets: [['react', { runtime: 'classic' }]] }).code;
                var script = document.createElement('script');
                script.textContent = compiled;
                document.body.appendChild(script);
            } else {
                console.error('Erro ao carregar ' + endereco + ': HTTP ' + xhr.status);
                relatar('Componente não carregou: ' + jsxFiles[i] + ' (HTTP ' + xhr.status + ')', endereco, null);
            }
        } catch (error) {
            console.error('Erro ao carregar componente ' + jsxFiles[i] + ':', error);
            relatar('Componente não carregou ou não compilou: ' + jsxFiles[i] + ' — ' + (error && error.message), endereco, error && error.stack);
        }
    }

    // Vai para Logs > Erros no navegador, no painel (js/registro-navegador.js).
    // Um .jsx que falha aqui só aparecia no console de quem estava usando.
    function relatar(mensagem, url, detalhe) {
        try {
            if (typeof window.registrarErroNavegador === 'function') {
                window.registrarErroNavegador({ tipo: 'carregamento', mensagem: mensagem, url: url, detalhe: detalhe || undefined });
            }
        } catch (e) { /* o console acima continua valendo */ }
    }
})();
