// ===================================================================
// REGISTRO DO NAVEGADOR — relata à API o que dá errado aqui dentro
//
// A API só vê o que chega até ela. Uma tela que quebra, um serviço de fora
// (ViaCEP, AwesomeAPI) que responde erro ou uma chamada que nem sai do
// navegador não deixam rastro nenhum no servidor. Foi assim que, em
// 24/10/2026, um CEP inexistente deixou o cadastro de resíduo em branco sem
// aparecer nos Logs do painel.
//
// Este arquivo:
//   - escuta os erros de JavaScript e as promessas rejeitadas sem tratamento;
//   - escuta os arquivos da página (script e CSS) que não carregam. Imagem
//     não entra: azulejo do mapa que falha não quebra nada e encheria o log;
//   - embrulha o fetch: chamada que falha na rede vira "rede"; serviço de
//     fora que responde 4xx/5xx vira "servico_externo". Os erros da PRÓPRIA
//     API não entram aqui: o servidor já os grava em log_requisicao;
//   - expõe window.registrarErroNavegador, chamado pelo loader (componente
//     que não carrega) e pelo LimiteDeErro (tela que quebra).
//
// Carrega cedo, logo depois de tema.js, para pegar até o React ou o Babel
// que não vieram da CDN. Não depende de nada: a URL da API é lida de
// api.js só na hora de enviar.
//
// O envio vai em lotes, alguns segundos depois do erro, para POST
// /api/logs/navegador. Se a API não responder (fora do ar, Render
// acordando), o lote fica guardado no navegador e sai na próxima visita.
//
// Nunca derruba nada: tudo está em try/catch, e um erro do próprio relatório
// é engolido em silêncio — relatar o erro do relatório seria um laço.
// ===================================================================
(function () {
    var API_PADRAO = 'https://rota-verde-api.onrender.com/api';
    var CHAVE_PENDENTES = 'rvErrosPendentes';
    var MAXIMO_POR_PAGINA = 60;     // eventos novos por carregamento de página
    var ENVIOS_DO_MESMO_ERRO = 5;   // o mesmo erro, por carregamento de página
    var MAXIMO_GUARDADOS = 30;
    var LOTE = 10;

    var fila = [];
    var enviosPorAssinatura = {};
    var novosNestaPagina = 0;
    var temporizador = null;
    var enviando = false;

    var VERSAO = (function () {
        try {
            var tag = document.currentScript || document.querySelector('script[src*="registro-navegador.js"]');
            var achado = tag && tag.src && tag.src.match(/[?&]v=([^&]+)/);
            return achado ? achado[1] : '';
        } catch (e) {
            return '';
        }
    })();

    function urlDaApi() {
        try {
            if (typeof API_BASE_URL === 'string' && API_BASE_URL) return API_BASE_URL;
        } catch (e) { /* api.js ainda não carregou */ }
        return API_PADRAO;
    }

    function origemDe(url) {
        var m = /^https?:\/\/[^/]+/i.exec(String(url || ''));
        return m ? m[0].toLowerCase() : '';
    }

    function hostDe(url) {
        return origemDe(url).replace(/^https?:\/\//, '') || 'outro endereço';
    }

    function cortar(texto, maximo) {
        var t = texto === null || texto === undefined ? '' : String(texto);
        return t.length > maximo ? t.slice(0, maximo) : t;
    }

    // Endereço sem query string nem fragmento: token e filtro não saem daqui.
    function semQuery(url) {
        return url ? String(url).split(/[?#]/)[0] : url;
    }

    function descrever(motivo) {
        if (motivo && motivo.message) return motivo.message;
        if (typeof motivo === 'string') return motivo;
        try { return JSON.stringify(motivo); } catch (e) { return String(motivo); }
    }

    // ---------------------------------------------------------------
    // Fila
    // ---------------------------------------------------------------
    function registrar(evento) {
        try {
            if (!evento || !evento.tipo || !evento.mensagem) return;
            var e = {
                tipo: evento.tipo,
                mensagem: cortar(evento.mensagem, 500),
                detalhe: evento.detalhe ? cortar(evento.detalhe, 3500) : undefined,
                url: evento.url ? cortar(semQuery(evento.url), 500) : undefined,
                metodo: evento.metodo || undefined,
                status: typeof evento.status === 'number' ? evento.status : undefined,
                tela: cortar(evento.tela || window.rotaVerdeTela || '', 100) || undefined,
                pagina: location.pathname,
                versao: VERSAO || undefined,
                ocorrencias: 1,
                ocorridoEm: new Date().toISOString()
            };
            var assinatura = e.tipo + '|' + e.mensagem + '|' + (e.url || '');

            // O mesmo erro ainda na fila só soma: uma tela em laço vira um
            // registro com a contagem, não cem.
            for (var i = 0; i < fila.length; i++) {
                if (fila[i].assinatura === assinatura) {
                    fila[i].evento.ocorrencias += 1;
                    return;
                }
            }
            if (novosNestaPagina >= MAXIMO_POR_PAGINA) return;
            if ((enviosPorAssinatura[assinatura] || 0) >= ENVIOS_DO_MESMO_ERRO) return;
            enviosPorAssinatura[assinatura] = (enviosPorAssinatura[assinatura] || 0) + 1;
            novosNestaPagina += 1;

            fila.push({ assinatura: assinatura, evento: e });
            agendar(2000);
        } catch (x) { /* nunca */ }
    }

    function agendar(ms) {
        if (temporizador) return;
        temporizador = setTimeout(function () {
            temporizador = null;
            enviar();
        }, ms);
    }

    function cabecalhos() {
        var h = { 'Content-Type': 'application/json' };
        try {
            var token = localStorage.getItem('authToken');
            if (token) h.Authorization = 'Bearer ' + token;
        } catch (e) { /* sem armazenamento: vai sem dizer quem é */ }
        return h;
    }

    function enviar() {
        if (enviando || fila.length === 0 || typeof window.fetch !== 'function') return;
        var lote = fila.splice(0, LOTE).map(function (item) { return item.evento; });
        enviando = true;

        var terminar = function () {
            enviando = false;
            if (fila.length) agendar(500);
        };
        try {
            window.fetch(urlDaApi() + '/logs/navegador', {
                method: 'POST',
                headers: cabecalhos(),
                body: JSON.stringify({ eventos: lote })
            }).then(function (resposta) {
                // 4xx: a API recusou (rota ainda não publicada, corpo torto) —
                // tentar de novo daria o mesmo. 5xx: a API está com problema
                // e vale guardar para a próxima visita.
                if (resposta && resposta.status >= 500) guardar(lote);
                terminar();
            }, function () {
                guardar(lote);
                terminar();
            });
        } catch (e) {
            guardar(lote);
            terminar();
        }
    }

    // ---------------------------------------------------------------
    // Guardados para a próxima visita
    // ---------------------------------------------------------------
    function lerGuardados() {
        try {
            var bruto = localStorage.getItem(CHAVE_PENDENTES);
            var lista = bruto ? JSON.parse(bruto) : [];
            // O servidor descarta o que tem mais de 7 dias; nem vale mandar.
            var limite = Date.now() - 6 * 24 * 3600 * 1000;
            return Array.isArray(lista)
                ? lista.filter(function (e) { return e && e.tipo && Date.parse(e.ocorridoEm) > limite; })
                : [];
        } catch (e) {
            return [];
        }
    }

    function guardar(eventos) {
        try {
            var juntos = lerGuardados().concat(eventos).slice(-MAXIMO_GUARDADOS);
            localStorage.setItem(CHAVE_PENDENTES, JSON.stringify(juntos));
        } catch (e) { /* sem armazenamento: perde-se, e tudo bem */ }
    }

    function reenviarGuardados() {
        var lista = lerGuardados();
        if (lista.length === 0) return;
        try { localStorage.removeItem(CHAVE_PENDENTES); } catch (e) { /* idem */ }
        lista.forEach(function (e, i) {
            fila.push({ assinatura: 'guardado|' + i + '|' + e.ocorridoEm, evento: e });
        });
        agendar(0);
    }

    // Fechar a aba com erro na fila: guarda para a próxima visita em vez de
    // tentar um envio que o navegador cortaria no meio.
    window.addEventListener('pagehide', function () {
        try {
            if (fila.length) guardar(fila.splice(0, fila.length).map(function (item) { return item.evento; }));
        } catch (e) { /* nunca */ }
    });

    // ---------------------------------------------------------------
    // O que é escutado
    // ---------------------------------------------------------------

    // Fase de captura: é a única em que o erro de carregamento de um
    // <script>/<link> chega à janela (ele não borbulha).
    window.addEventListener('error', function (ev) {
        try {
            var alvo = ev.target;
            if (alvo && alvo !== window && alvo.tagName) {
                var tag = String(alvo.tagName).toLowerCase();
                if (tag !== 'script' && tag !== 'link') return;
                registrar({
                    tipo: 'recurso',
                    mensagem: tag === 'script' ? 'Script da página não carregou' : 'Folha de estilo não carregou',
                    url: alvo.src || alvo.href
                });
                return;
            }
            var erro = ev.error;
            registrar({
                tipo: 'erro_js',
                mensagem: (erro && erro.message) || ev.message || 'Erro de JavaScript',
                detalhe: (erro && erro.stack) || (ev.filename ? ev.filename + ':' + ev.lineno + ':' + ev.colno : undefined),
                url: ev.filename
            });
        } catch (x) { /* nunca */ }
    }, true);

    window.addEventListener('unhandledrejection', function (ev) {
        try {
            var motivo = ev.reason;
            // A falha de rede já foi relatada pelo fetch abaixo; cancelamento
            // de propósito não é erro.
            if (motivo && (motivo.__rvRegistrado || motivo.name === 'AbortError')) return;
            registrar({
                tipo: 'promessa',
                mensagem: cortar(descrever(motivo), 500) || 'Promessa rejeitada sem motivo',
                detalhe: motivo && motivo.stack
            });
        } catch (x) { /* nunca */ }
    });

    if (typeof window.fetch === 'function') {
        var fetchOriginal = window.fetch;
        window.fetch = function (entrada, opcoes) {
            var url = '';
            var metodo = 'GET';
            try {
                url = typeof entrada === 'string' ? entrada : (entrada && entrada.url) || String(entrada);
                metodo = String((opcoes && opcoes.method) || (entrada && entrada.method) || 'GET').toUpperCase();
            } catch (e) { /* segue sem saber */ }

            var promessa = fetchOriginal.apply(window, arguments);
            // O próprio relatório nunca se relata.
            if (!url || url.indexOf('/logs/navegador') !== -1) return promessa;

            var daApi = origemDe(url) !== '' && origemDe(url) === origemDe(urlDaApi());
            var doSite = !/^https?:/i.test(url);

            return promessa.then(function (resposta) {
                try {
                    if (resposta && !resposta.ok && !daApi) {
                        registrar(doSite
                            ? { tipo: 'recurso', mensagem: 'Arquivo do site respondeu ' + resposta.status, url: url, metodo: metodo, status: resposta.status }
                            : { tipo: 'servico_externo', mensagem: 'Serviço externo respondeu ' + resposta.status + ' (' + hostDe(url) + ')', url: url, metodo: metodo, status: resposta.status });
                    }
                } catch (e) { /* nunca */ }
                return resposta;
            }, function (erro) {
                try {
                    if (!(erro && erro.name === 'AbortError')) {
                        registrar({
                            tipo: 'rede',
                            mensagem: (daApi ? 'A chamada não chegou à API' : 'A chamada não chegou a ' + hostDe(url)) +
                                ': ' + ((erro && erro.message) || 'falha de rede'),
                            url: url,
                            metodo: metodo,
                            detalhe: erro && erro.stack
                        });
                        if (erro && typeof erro === 'object') erro.__rvRegistrado = true;
                    }
                } catch (e) { /* nunca */ }
                throw erro;
            });
        };
    }

    window.registrarErroNavegador = registrar;

    // O que ficou guardado da visita anterior sai depois que a página assenta.
    setTimeout(reenviarGuardados, 3000);
})();
