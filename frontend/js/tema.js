// ===================================================================
// TEMA — infraestrutura de tema claro/escuro (issue #31)
//
// Script simples de propósito: sem JSX, sem React, sem depender do
// loader. Ele precisa rodar ANTES da primeira pintura da página, e
// nesse momento nem o Babel nem o React existem ainda.
//
// TRÊS VALORES, NÃO UM BOOLEANO: 'claro' | 'escuro' | 'sistema'.
// Um booleano "modoEscuro" não sabe dizer a diferença entre "eu quero
// claro" e "eu quero o que o sistema operacional estiver usando". São
// intenções diferentes: a primeira é fixa, a segunda muda sozinha
// quando o usuário troca o tema do Windows/Android ao anoitecer.
// 'sistema' é o padrão porque é a escolha que nunca contraria ninguém.
//
// COMO O TEMA CHEGA NA TELA: a classe 'dark' entra ou sai de
// <html> (document.documentElement) e o Tailwind faz o resto pelas
// variantes dark: — por isso o index.html configura
// `tailwind.config = { darkMode: 'class' }`. Trocar de tema NÃO
// re-renderiza nada no React: é o CSS que reage à classe. Isso é o
// que deixa a troca instantânea e o que permite acompanhar o sistema
// operacional em tempo real sem remontar a árvore de componentes.
// ===================================================================
(function (global) {
    'use strict';

    // Guarda contra carregamento duplicado (dois <script> apontando
    // para cá registrariam dois ouvintes de prefers-color-scheme).
    if (global.Tema && global.Tema.__rotaVerde) { return; }

    // Chave própria e prefixada. 'authToken' e 'authUser' já moram no
    // mesmo localStorage (js/api.js); um nome genérico como 'tema'
    // convidaria à colisão.
    var CHAVE = 'rotaverde.tema';
    var PADRAO = 'sistema';
    var VALORES = ['claro', 'escuro', 'sistema'];
    var CONSULTA_ESCURO = '(prefers-color-scheme: dark)';

    function ehValido(valor) {
        return typeof valor === 'string' && VALORES.indexOf(valor) !== -1;
    }

    // Qualquer coisa que não seja um dos três vira o padrão. Isso cobre
    // null, undefined, um localStorage corrompido à mão e o valor legado
    // que um dia possa vir do servidor com outro nome.
    function normalizar(valor) {
        return ehValido(valor) ? valor : PADRAO;
    }

    // ---------------------------------------------------------------
    // Leitura do sistema operacional
    //
    // matchMedia existe em todo navegador que nos interessa, mas não
    // existe em ambiente de teste sem DOM e pode lançar em contextos
    // restritos. Falhar aqui significaria não pintar a página; então
    // qualquer problema responde "o sistema prefere claro" e segue.
    // ---------------------------------------------------------------
    function sistemaPrefereEscuro() {
        try {
            if (typeof global.matchMedia !== 'function') { return false; }
            return global.matchMedia(CONSULTA_ESCURO).matches === true;
        } catch (erro) {
            return false;
        }
    }

    // Traduz a ESCOLHA (três valores) para o tema EFETIVO (dois).
    // 'sistema' só vira 'claro'/'escuro' aqui, no último instante.
    function efetivoDe(valor) {
        var escolha = normalizar(valor);
        if (escolha === 'sistema') {
            return sistemaPrefereEscuro() ? 'escuro' : 'claro';
        }
        return escolha;
    }

    // ---------------------------------------------------------------
    // Ouvintes — extra, não exigido pelo contrato mínimo
    //
    // O CSS reage sozinho à classe 'dark', então a tela inteira não
    // precisa disto. Serve para quem quer MOSTRAR o tema efetivo (por
    // exemplo o rótulo "Sistema (escuro agora)" na tela de
    // Configurações) e precisa re-renderizar quando o sistema
    // operacional muda debaixo do usuário.
    // ---------------------------------------------------------------
    var ouvintes = [];

    function avisar(efetivo) {
        for (var i = 0; i < ouvintes.length; i++) {
            try {
                ouvintes[i](efetivo);
            } catch (erro) {
                // Um ouvinte quebrado não pode impedir os outros de
                // receberem o aviso nem derrubar a aplicação do tema.
                if (global.console && console.error) {
                    console.error('Tema: ouvinte falhou', erro);
                }
            }
        }
    }

    function assinar(callback) {
        if (typeof callback !== 'function') { return function () {}; }
        ouvintes.push(callback);
        return function cancelar() {
            var i = ouvintes.indexOf(callback);
            if (i !== -1) { ouvintes.splice(i, 1); }
        };
    }

    // ---------------------------------------------------------------
    // aplicar — põe ou tira a classe 'dark' em <html>
    //
    // Recebe a ESCOLHA ('claro'|'escuro'|'sistema') e devolve o tema
    // EFETIVO que acabou de valer. Não grava nada: é só pintura.
    //
    // Também escreve data-tema no <html>. Ninguém precisa dele para o
    // Tailwind funcionar; ele existe para CSS escrito à mão poder
    // distinguir "escuro porque escolheram" de "escuro porque o
    // sistema está escuro", e para depurar abrindo o inspetor.
    // ---------------------------------------------------------------
    function aplicar(valor) {
        var escolha = normalizar(valor);
        var efetivo = efetivoDe(escolha);
        var raiz = global.document && global.document.documentElement;

        if (raiz) {
            if (efetivo === 'escuro') {
                raiz.classList.add('dark');
            } else {
                raiz.classList.remove('dark');
            }
            raiz.setAttribute('data-tema', escolha);
        }

        avisar(efetivo);
        return efetivo;
    }

    // ---------------------------------------------------------------
    // lido / guardar — localStorage, sempre dentro de try/catch
    //
    // POR QUE O try/catch NÃO É PARANOIA: em aba anônima com cookies
    // bloqueados, e em navegador com "bloquear dados de sites", o
    // simples ACESSO a localStorage LANÇA. Como este script roda no
    // <head>, antes de tudo, uma exceção aqui derrubaria o
    // carregamento da página inteira — o usuário veria tela branca, e
    // não um tema errado. O comportamento degradado correto é: sem
    // armazenamento, o tema é o padrão e a escolha vale só até o
    // recarregamento.
    // ---------------------------------------------------------------
    function lido() {
        try {
            var bruto = global.localStorage.getItem(CHAVE);
            return normalizar(bruto);
        } catch (erro) {
            return PADRAO;
        }
    }

    function guardar(valor) {
        var escolha = normalizar(valor);
        try {
            global.localStorage.setItem(CHAVE, escolha);
        } catch (erro) {
            // Segue sem persistir: aplicar() abaixo ainda pinta a tela.
            // Vale mais um tema certo que some no F5 do que um erro.
        }
        return aplicar(escolha);
    }

    // ---------------------------------------------------------------
    // escutarSistema — acompanha o sistema operacional em tempo real
    //
    // Só faz efeito quando a escolha guardada é 'sistema': se o
    // usuário fixou 'claro' ou 'escuro', o sistema operacional não
    // manda mais nada. Repare que a condição é relida A CADA evento
    // (lido() dentro do callback), e não capturada uma vez — assim o
    // ouvinte continua correto depois de o usuário trocar a escolha.
    //
    // Registra uma única vez. Chamar de novo é barato e não duplica.
    // addListener é o caminho antigo (Safari < 14) e ainda é o único
    // disponível em parte da base instalada de iPhone.
    // ---------------------------------------------------------------
    var jaEscuta = false;

    function escutarSistema() {
        if (jaEscuta) { return true; }
        if (typeof global.matchMedia !== 'function') { return false; }

        var consulta;
        try {
            consulta = global.matchMedia(CONSULTA_ESCURO);
        } catch (erro) {
            return false;
        }
        if (!consulta) { return false; }

        var aoMudar = function () {
            if (lido() === 'sistema') { aplicar('sistema'); }
        };

        if (typeof consulta.addEventListener === 'function') {
            consulta.addEventListener('change', aoMudar);
        } else if (typeof consulta.addListener === 'function') {
            consulta.addListener(aoMudar);
        } else {
            return false;
        }

        jaEscuta = true;
        return true;
    }

    // ---------------------------------------------------------------
    // reconciliar — localStorage x servidor
    //
    // São duas fontes com papéis diferentes:
    //   - localStorage é a fonte RÁPIDA. Está disponível antes da
    //     primeira pintura, sem rede, e é o que evita o lampejo.
    //   - o servidor é a fonte VERDADEIRA. É ele que faz a preferência
    //     acompanhar a conta entre o celular e o computador.
    //
    // QUEM VENCE NA DIVERGÊNCIA: o SERVIDOR. Motivo: localStorage é
    // cache de UM dispositivo e pode estar velho (o usuário trocou o
    // tema no celular; este navegador nunca soube). O servidor é o
    // estado da CONTA. Deixar o local vencer significaria que o
    // dispositivo mais desatualizado desfaria a escolha mais recente,
    // e a preferência nunca conseguiria viajar entre aparelhos.
    //
    // ÚNICA EXCEÇÃO: quando o servidor não tem nada guardado (conta
    // antiga, anterior a esta tela), o local vence — não há escolha
    // remota para respeitar, e jogar fora a preferência local seria
    // uma regressão visível. Nesse caso devolvemos precisaSubir=true
    // para o app gravar o valor local no servidor e as duas fontes
    // passarem a concordar.
    //
    // Devolve { valor, precisaSubir }.
    // ---------------------------------------------------------------
    function reconciliar(doServidor) {
        var local = lido();

        if (ehValido(doServidor)) {
            // O servidor manda: grava por cima do cache local e aplica.
            guardar(doServidor);
            return { valor: doServidor, precisaSubir: false };
        }

        // Servidor sem preferência: o local continua valendo e sobe.
        aplicar(local);
        return { valor: local, precisaSubir: true };
    }

    var Tema = {
        __rotaVerde: true,
        CHAVE: CHAVE,
        PADRAO: PADRAO,
        VALORES: VALORES,
        aplicar: aplicar,
        lido: lido,
        guardar: guardar,
        escutarSistema: escutarSistema,
        // Extras: a escolha resolvida em 'claro'|'escuro' (string, boa
        // como dependência de useEffect) e a reconciliação com o servidor.
        efetivo: function () { return efetivoDe(lido()); },
        reconciliar: reconciliar,
        assinar: assinar
    };

    global.Tema = Tema;

    // -------------------------------------------------------------------
    // APLICAÇÃO IMEDIATA — DE PROPÓSITO, E É O PONTO PRINCIPAL DO ARQUIVO
    //
    // Estas duas linhas rodam durante o parse do <head>, antes de o
    // <body> existir e antes da primeira pintura. É isso que evita o
    // defeito clássico desta funcionalidade: se o tema só fosse
    // aplicado depois de o React montar (o que aqui é ainda mais
    // tarde, porque o loader compila cada .jsx com o Babel no
    // navegador), quem escolheu escuro veria um lampejo BRANCO de tela
    // cheia em toda visita. Não é detalhe estético: é o bug que mais
    // aparece em relato de tema escuro.
    //
    // Por isso a tag deste script no index.html é síncrona, sem defer
    // e sem async, e vem antes de tudo. Bloquear o parse por um
    // arquivo local pequeno é o preço combinado.
    // -------------------------------------------------------------------
    aplicar(lido());
    escutarSistema();

})(typeof window !== 'undefined' ? window : this);
