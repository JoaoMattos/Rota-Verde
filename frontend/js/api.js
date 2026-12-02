// =============================================================
// API REAL - Conexão com o backend NestJS no Render
// =============================================================
// A API de cada ambiente, escolhida pelo endereço do site. Os três sites
// (dev, qas e produção) recebem o mesmo pacote; é o endereço aberto no
// navegador que decide com qual serviço e banco ele conversa.
//
// Enquanto a homologação e a produção não tiverem o seu próprio serviço na
// Render (ver "Plano dos 7 requisitos", passo F5), os três usam a API da
// branch Dev. Quando os serviços novos existirem, troca-se só o endereço da
// linha do ambiente aqui (e o mapa `_enderecoDaApi` do aplicativo, em
// mobile/lib/core/config/env.dart).
const API_DA_DEV = 'https://rota-verde-api.onrender.com/api';
const API_POR_SITE = {
    'dev.rottaverde.com': API_DA_DEV,
    'qas.rottaverde.com': API_DA_DEV,
    'rottaverde.com': API_DA_DEV,
    'www.rottaverde.com': API_DA_DEV,
};
const API_BASE_URL = (typeof location !== 'undefined' && API_POR_SITE[location.hostname]) || API_DA_DEV;

const getAuthHeaders = () => {
    const token = localStorage.getItem('authToken');
    return {
        'Content-Type': 'application/json',
        ...(token ? { 'Authorization': `Bearer ${token}` } : {})
    };
};

const handleResponse = async (response) => {
    const data = await response.json().catch(() => null);
    if (!response.ok) {
        const message = data?.message || `Erro ${response.status}`;
        throw new Error(Array.isArray(message) ? message.join(', ') : message);
    }
    return data;
};

// A primeira foto utilizavel entre os materiais de um residuo.
//
// `Material.fotos` e JSON no banco. Desde o RF09 (30/11/2026) o cadastro do
// residuo grava ali as fotos como data URL de imagem (`data:image/jpeg;...`),
// todas no primeiro material, e a publicacao exige ao menos uma. Os anuncios
// anteriores nao tem foto, e linhas antigas guardaram o TEXTO '[]': por isso
// continua aceitando lista ou texto JSON, e cada item como texto ou como
// objeto com `url`/`src`. So devolve endereco http(s) ou imagem embutida
// (`data:image/`) — qualquer outra coisa vira nulo, e a tela mostra o icone
// do material no lugar.
//
// Na LISTA (`GET /coletas`) o servidor manda so a MINIATURA da primeira foto
// do anuncio (desde 02/12/2026; uns 30 KB) e o total em `totalDeFotos`. A
// foto inteira nunca vem na lista: sai pela rota da foto (`urlDaFotoDoResiduo`).
// Na leitura do card cada foto vem como `{ miniatura, url }`, com o endereco
// relativo a API — aqui a miniatura vale como capa.
function fotoDoResiduo(materiais) {
    for (const material of (materiais || [])) {
        let fotos = material && material.fotos;
        if (typeof fotos === 'string') {
            try { fotos = JSON.parse(fotos); } catch (e) { fotos = []; }
        }
        if (!Array.isArray(fotos)) continue;
        for (const item of fotos) {
            let endereco = typeof item === 'string' ? item : (item && (item.miniatura || item.url || item.src));
            if (typeof endereco === 'string' && endereco.indexOf('/coletas/') === 0) {
                endereco = API_BASE_URL + endereco;
            }
            if (typeof endereco === 'string' && /^(https?:\/\/|data:image\/)/i.test(endereco)) {
                return endereco;
            }
        }
    }
    return null;
}

// O endereco da foto INTEIRA de um anuncio, pela ordem (0 e a capa). E uma
// imagem de verdade, com cache de uma semana no navegador: serve direto no
// `src` de um <img>, sem passar pelo fetch nem pelo token.
function urlDaFotoDoResiduo(coletaId, indice) {
    return `${API_BASE_URL}/coletas/${coletaId}/fotos/${indice}`;
}

// Os enderecos das fotos inteiras de um anuncio, a partir do total que a
// lista manda ao lado da miniatura. Servidor antigo nao manda o total: lista
// vazia, e a tela fica so com a miniatura, como era.
function fotosDoResiduoInteiras(coletaId, totalDeFotos) {
    const total = Number(totalDeFotos) || 0;
    if (!coletaId || total <= 0) return [];
    return Array.from({ length: total }, (_, i) => urlDaFotoDoResiduo(coletaId, i));
}

// Os papéis do usuário como LISTA, venha o campo como vier.
//
// A API devolve `roles` de duas formas, dependendo de como a linha foi
// gravada: um array de verdade, ou um TEXTO com o JSON do array (o cadastro
// grava `JSON.stringify(roles)` numa coluna Json). O mapeamento antigo só
// aceitava array e, para o outro formato, caía em 'gerador' em silêncio — o
// que bastava enquanto só se lia o primeiro papel, e deixou de bastar quando
// existiu um papel que muda a tela inteira (admin). Espelha `extrairRoles` do
// backend (api/src/auth/roles.ts).
function normalizarRoles(roles) {
    if (Array.isArray(roles)) return roles.filter(r => typeof r === 'string');
    if (typeof roles === 'string') {
        try {
            const lido = JSON.parse(roles);
            return Array.isArray(lido) ? lido.filter(r => typeof r === 'string') : [];
        } catch (e) {
            return roles.trim() ? [roles.trim()] : [];
        }
    }
    return [];
}

// Só decide qual TELA mostrar. Quem decide se a pessoa PODE ver o painel é o
// servidor: toda rota de /admin confere o papel de novo a cada requisição, e
// editar `localStorage` para ganhar a tela vazia não traz um dado sequer.
function ehAdministrador(user) {
    return !!user && normalizarRoles(user.roles).indexOf('admin') !== -1;
}

// Mesma ideia para os papéis de operação: decide o que o MENU mostra. As rotas
// de /transporte exigem `transportadora` no servidor, e oferecer a tela a quem
// não tem o papel só produzia um 403 em tela cheia para todo mundo (o cadastro
// não dá esse papel a ninguém). `role` entra como reserva para a sessão salva
// antes de existir `roles` no usuário guardado no navegador.
function temPapel(user, papel) {
    if (!user) return false;
    return normalizarRoles(user.roles).indexOf(papel) !== -1 || user.role === papel;
}

// ?a=1&b=2 sem os vazios. `false` também sai: os filtros booleanos do painel
// têm `false` como padrão, e mandar "false" só serve para dar trabalho.
function montarQueryAdmin(params) {
    const q = new URLSearchParams();
    Object.keys(params || {}).forEach(chave => {
        const valor = params[chave];
        if (valor === undefined || valor === null || valor === '' || valor === false) return;
        q.set(chave, String(valor));
    });
    const texto = q.toString();
    return texto ? `?${texto}` : '';
}

const fakeApi = {
    // ==================== AUTH ====================
    login: async (email, password) => {
        const response = await fetch(`${API_BASE_URL}/auth/login`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ email, password })
        });
        const data = await handleResponse(response);
        // Mapear resposta do backend para o formato esperado pelo frontend
        const user = {
            id: data.user.id,
            company_id: data.user.empresaId,
            full_name: data.user.nomeCompleto,
            email: data.user.email,
            role: Array.isArray(data.user.roles) ? data.user.roles[0] : 'gerador',
            // Lista completa dos papéis. `role` acima fica como estava: é o
            // que o resto do app lê, e mudá-lo mudaria a tela de todo mundo.
            roles: normalizarRoles(data.user.roles),
            cpf: data.user.cpf,
            cnpj: data.user.cnpj,
            address: data.user.endereco,
            cep: data.user.cep,
            number: data.user.numero,
            latitude: data.user.latitude,
            longitude: data.user.longitude,
            sobre: data.user.sobre,
            avatarUrl: data.user.avatarUrl,
            fundada_em: data.user.fundadaEm,
            no_app_desde: data.user.noAppDesde,
            certificados: data.user.certificados || [],
            documentos: data.user.documentos || []
        };
        return { token: data.access_token, user };
    },

    register: async (userData) => {
        const body = {
            nomeCompleto: userData.fullName,
            email: userData.email,
            password: userData.password,
            cpf: userData.userType === 'Pessoa Fisica' ? userData.cpf : undefined,
            cnpj: userData.userType === 'Empresa' ? userData.cnpj : undefined,
            endereco: userData.address,
            cep: userData.cep,
            numero: userData.number,
            userType: userData.userType,
            latitude: userData.latitude,
            longitude: userData.longitude
        };
        const response = await fetch(`${API_BASE_URL}/auth/register`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(body)
        });
        return await handleResponse(response);
    },

    // A recuperação de senha pela tela de login saiu dos requisitos (decisão
    // do João, 30/11/2026): o servidor só guardava o código na memória, sem
    // enviar e-mail nenhum, e a tela mandava a pessoa procurar o código no
    // console do navegador. As rotas continuam na API; a web só não as chama.

    // ==================== COLETAS ====================
    getColetas: async () => {
        const response = await fetch(`${API_BASE_URL}/coletas`, {
            headers: getAuthHeaders()
        });
        const data = await handleResponse(response);
        // Mapear do formato backend para o formato esperado pelo frontend
        return (data.data || data || []).map(c => ({
            collection_id: c.id,
            company_id: c.gerador?.empresaId || null,
            user_id: c.geradorId,
            comprador_id: c.compradorId || null,
            transportadora_id: c.transportadoraId || null,
            status: mapStatus(c.status),
            modelo_preco: c.modeloPreco || 'fixo',
            preco_sugerido: c.precoSugerido || null,
            preco_final: c.precoFinal || null,
            tipo_logistica: c.tipoLogistica || null,
            formas_pagamento: c.formasPagamento || null,
            address: c.enderecoOrigem,
            latitude: c.latOrigem,
            longitude: c.lngOrigem,
            notes: c.observacoes,
            cliente: c.gerador?.nomeCompleto || 'Desconhecido',
            empresa: c.gerador?.nomeCompleto || 'Desconhecido',
            company_name: c.gerador?.nomeCompleto || 'Desconhecido',
            // Para o painel da empresa no mapa (#35). O `GET /coletas` ja
            // seleciona estes tres campos do gerador; so nao eram lidos.
            vendedor_avatar: c.gerador?.avatarUrl || null,
            vendedor_cidade: c.gerador?.cidade || null,
            vendedor_estado: c.gerador?.estado || null,
            // Miniatura do painel da empresa: a primeira foto de algum dos
            // materiais do residuo. Nao usa `c.fotos`: aquele campo e a
            // EVIDENCIA DE ENTREGA que o comprador tira ao receber, e
            // mostra-la como foto do anuncio seria exibir a entrega de
            // alguem como vitrine.
            foto_residuo: fotoDoResiduo(c.materiais),
            // As fotos inteiras, uma por endereco, para o painel da oferta.
            // A capa acima e so a miniatura: serve ao mapa e as listas, nao a
            // quem quer conferir o material.
            total_de_fotos: Number(c.totalDeFotos) || 0,
            fotos_residuo: fotosDoResiduoInteiras(c.id, c.totalDeFotos),
            materiais: (c.materiais || []).map(m => m.descricao),
            quantidade: c.quantidadeEstimada || '',
            observacoes: c.observacoes,
            scheduled_date: c.agendadaPara ? c.agendadaPara.split('T')[0] : null,
            // agendada_para carrega data E hora. scheduled_date fica como está
            // porque só tem a data e há tela dependendo desse recorte.
            agendada_para: c.agendadaPara || null,
            preco_frete: c.precoFrete || null,
            frete_sugerido: c.freteSugerido || null,
            // União das modalidades das janelas, calculada pelo servidor. Quem
            // manda no que o comprador pode escolher continua sendo a janela
            // reservada, que é o recorte mais restritivo.
            modalidades_entrega: c.modalidadesEntrega || [],
            // Quem faz o transporte nas janelas do card (terceiro, comprador,
            // vendedor) e o total do comprador em cada modalidade, os dois
            // calculados pelo servidor. É a prévia que faz o total mudar na
            // hora em "Você tem transporte próprio?" sem conta nesta tela.
            // Servidor antigo não manda: lista vazia e nulo, e as telas caem
            // no comportamento de antes.
            modos_transporte: c.modosTransporte || [],
            previa_fechamento: c.previaFechamento || null,
            expira_em: c.expiraEm || null
        }));
    },

    // Perfil publico de quem vende: nome, foto, sobre, cidade, empresa e
    // avaliacoes. Rota ja existente no backend, que ate aqui so o
    // UserProfileModal chamava por conta propria.
    getPerfilPublico: async (userId) => {
        const response = await fetch(`${API_BASE_URL}/users/${userId}/profile`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    createCollection: async (collectionData) => {
        // O endereço vem do perfil; as coordenadas, quando o perfil já as tem.
        // Sem elas, o servidor geocodifica o endereço da coleta. Não há mais
        // fallback fixo: um ponto padrão jogava toda coleta no mesmo lugar.
        let userAddress = '';
        let userLat = null;
        let userLng = null;
        try {
            const storedUser = JSON.parse(localStorage.getItem('authUser'));
            if (storedUser) {
                userAddress = `${storedUser.address || ''}, ${storedUser.number || ''}`;
                userLat = storedUser.latitude ?? null;
                userLng = storedUser.longitude ?? null;
            }
        } catch(e) {}

        const body = {
            enderecoOrigem: collectionData.endereco || userAddress,
            latOrigem: collectionData.latitude ?? userLat ?? undefined,
            lngOrigem: collectionData.longitude ?? userLng ?? undefined,
            observacoes: collectionData.observacoes,
            quantidadeEstimada: collectionData.quantidade,
            materiais: (collectionData.materiais || []).map(m => ({
                categoria: mapCategoria(m),
                descricao: m
            }))
        };
        const response = await fetch(`${API_BASE_URL}/coletas`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify(body)
        });
        const data = await handleResponse(response);
        const storedUser = JSON.parse(localStorage.getItem('authUser') || '{}');
        return {
            collection_id: data.id,
            user_id: data.geradorId,
            status: 'Pendente',
            address: data.enderecoOrigem,
            latitude: data.latOrigem,
            longitude: data.lngOrigem,
            observacoes: data.observacoes,
            materiais: collectionData.materiais,
            quantidade: collectionData.quantidade,
            cliente: storedUser.full_name || '',
            empresa: storedUser.full_name || ''
        };
    },

    // ==================== USERS ====================
    updateUser: async (userId, updatedData) => {
        const body = {};
        if (updatedData.full_name) body.nomeCompleto = updatedData.full_name;
        if (updatedData.email) body.email = updatedData.email;
        if (updatedData.address) body.endereco = updatedData.address;
        if (updatedData.cep) body.cep = updatedData.cep;
        if (updatedData.number) body.numero = updatedData.number;
        if (updatedData.sobre !== undefined) body.sobre = updatedData.sobre;
        if (updatedData.telefone) body.telefone = updatedData.telefone;
        // O modal já enviava latitude e longitude; era aqui que elas sumiam, por
        // o corpo ser montado campo a campo. Sem isto o perfil nunca ganha
        // coordenada, e a coleta que depende dela como último recurso falha.
        if (updatedData.latitude != null) body.latitude = updatedData.latitude;
        if (updatedData.longitude != null) body.longitude = updatedData.longitude;

        const response = await fetch(`${API_BASE_URL}/users/me`, {
            method: 'PATCH',
            headers: getAuthHeaders(),
            body: JSON.stringify(body)
        });
        const data = await handleResponse(response);
        return {
            id: data.id,
            company_id: data.empresaId,
            full_name: data.nomeCompleto,
            email: data.email,
            role: Array.isArray(data.roles) ? data.roles[0] : 'gerador',
            roles: normalizarRoles(data.roles),
            cpf: data.cpf,
            cnpj: data.cnpj,
            address: data.endereco,
            cep: data.cep,
            number: data.numero,
            latitude: data.latitude,
            longitude: data.longitude,
            sobre: data.sobre,
            avatarUrl: data.avatarUrl
        };
    },

    // ==================== NOTIFICAÇÕES ====================
    getNotifications: async () => {
        try {
            const response = await fetch(`${API_BASE_URL}/notificacoes`, {
                headers: getAuthHeaders()
            });
            const data = await handleResponse(response);
            const items = data.data || data || [];
            return (Array.isArray(items) ? items : []).map(n => ({
                id: n.id,
                type: n.tipo,
                message: n.mensagem || n.titulo,
                time: formatTimeAgo(n.criadoEm),
                unread: !n.lida
            }));
        } catch (e) {
            console.warn('Erro ao buscar notificações:', e.message);
            return [];
        }
    },

    markNotificationsAsRead: async () => {
        try {
            const response = await fetch(`${API_BASE_URL}/notificacoes/mark-read`, {
                method: 'PATCH',
                headers: getAuthHeaders()
            });
            const data = await handleResponse(response);
            const items = data.data || data || [];
            return (Array.isArray(items) ? items : []).map(n => ({
                id: n.id,
                type: n.tipo,
                message: n.mensagem || n.titulo,
                time: formatTimeAgo(n.criadoEm),
                unread: !n.lida
            }));
        } catch (e) {
            console.warn('Erro ao marcar notificações:', e.message);
            return [];
        }
    },

    // ==================== MATERIAIS ====================
    getMaterialTypes: async () => {
        try {
            const response = await fetch(`${API_BASE_URL}/materiais/tipos`);
            const data = await handleResponse(response);
            return (data.data || data || []).map(m => m.label || m);
        } catch (e) {
            // Fallback para tipos locais
            return [
                "Plástico (PET, Embalagens)",
                "Papel (Jornal, Revista)",
                "Papelão (Caixas)",
                "Vidro (Garrafas, Potes)",
                "Metal (Latas de Alumínio, Aço)",
                "Óleo de Cozinha Usado",
                "Eletrônicos (Pequeno porte)"
            ];
        }
    },

    // ==================== COMPRAS ====================
    aceitarPrecoFixo: async (coletaId) => {
        const response = await fetch(`${API_BASE_URL}/compras/${coletaId}/aceitar`, {
            method: 'POST',
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    enviarProposta: async (coletaId, valorProposto, justificativa, negociacaoPaiId) => {
        const body = { valorProposto, justificativa };
        if (negociacaoPaiId) body.negociacaoPaiId = negociacaoPaiId;
        const response = await fetch(`${API_BASE_URL}/compras/${coletaId}/proposta`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify(body)
        });
        return await handleResponse(response);
    },

    aceitarNegociacao: async (negociacaoId) => {
        const response = await fetch(`${API_BASE_URL}/compras/negociacao/${negociacaoId}/aceitar`, {
            method: 'PATCH',
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    recusarNegociacao: async (negociacaoId) => {
        const response = await fetch(`${API_BASE_URL}/compras/negociacao/${negociacaoId}/recusar`, {
            method: 'PATCH',
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // RF23. A contraproposta do vendedor (e a nova proposta do comprador em
    // resposta a ela) vai pela MESMA rota da proposta, com negociacaoPaiId:
    // quem decide o que ela é, pela negociação respondida, é o servidor. A
    // resposta de quem recebe usa aceitarNegociacao/recusarNegociacao.
    contrapropor: async (coletaId, negociacaoPaiId, valorProposto, justificativa) =>
        fakeApi.enviarProposta(coletaId, valorProposto, justificativa, negociacaoPaiId),

    // As rodadas em ordem, para as duas partes; aceita o id de qualquer rodada.
    getRodadasNegociacao: async (negociacaoId) => {
        const response = await fetch(`${API_BASE_URL}/compras/negociacao/${negociacaoId}/rodadas`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    getMinhasPropostas: async () => {
        const response = await fetch(`${API_BASE_URL}/compras/minhas-propostas`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    getPropostasRecebidas: async () => {
        const response = await fetch(`${API_BASE_URL}/compras/propostas-recebidas`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // ==================== AGENDAMENTO ====================
    getDisponibilidades: async (coletaId) => {
        const response = await fetch(`${API_BASE_URL}/coletas/${coletaId}/disponibilidades`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    cadastrarDisponibilidades: async (coletaId, disponibilidades) => {
        const response = await fetch(`${API_BASE_URL}/coletas/${coletaId}/disponibilidades`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify({ disponibilidades })
        });
        return await handleResponse(response);
    },

    // `tipoLogistica` entra JUNTO com a data: é a mesma decisão do comprador,
    // tomada na mesma tela, e mandá-la aqui é o que faz o sistema parar de
    // perguntar de novo depois que o vendedor aceita.
    agendarColeta: async (coletaId, disponibilidadeId, tipoLogistica) => {
        const corpo = { disponibilidadeId };
        if (tipoLogistica) corpo.tipoLogistica = tipoLogistica;
        const response = await fetch(`${API_BASE_URL}/compras/${coletaId}/agendar`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify(corpo)
        });
        return await handleResponse(response);
    },

    // ==================== FRETE ====================
    // A fórmula da sugestão mora só no servidor. O front pergunta e mostra;
    // recalcular aqui criaria uma segunda verdade livre para divergir da que
    // fica gravada em frete_sugerido. A quantidade aproximada vai como o
    // vendedor escreveu: é o servidor que lê o peso nela ("1kg", "1,5 t").
    sugerirFrete: async (materiais, cepOrigem, quantidadeEstimada) => {
        const response = await fetch(`${API_BASE_URL}/frete/sugestao`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify({ materiais, cepOrigem, quantidadeEstimada })
        });
        return await handleResponse(response);
    },

    // ==================== LOGÍSTICA / TRANSPORTE ====================
    // O preço do frete agora é do vendedor, definido na criação do card, então
    // modeloPrecoTransporte e valorFreteFixo saíram: o comprador só escolhe a
    // modalidade. A resposta traz resumoFinanceiro com o que ele vai pagar.
    definirLogistica: async (coletaId, tipoLogistica) => {
        const body = { tipoLogistica };
        const response = await fetch(`${API_BASE_URL}/compras/${coletaId}/logistica`, {
            method: 'PATCH',
            headers: getAuthHeaders(),
            body: JSON.stringify(body)
        });
        return await handleResponse(response);
    },

    getTransportesDisponiveis: async () => {
        const response = await fetch(`${API_BASE_URL}/transporte/disponiveis`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    aceitarTransporteFixo: async (propostaId) => {
        const response = await fetch(`${API_BASE_URL}/transporte/${propostaId}/aceitar-fixo`, {
            method: 'PATCH',
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    enviarPropostaFrete: async (propostaId, valorFrete, prazoEstimado, observacoes) => {
        const body = { valorFrete };
        if (prazoEstimado) body.prazoEstimado = prazoEstimado;
        if (observacoes) body.observacoes = observacoes;
        const response = await fetch(`${API_BASE_URL}/transporte/${propostaId}/proposta-preco`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify(body)
        });
        return await handleResponse(response);
    },

    aceitarPropostaFrete: async (propostaId) => {
        const response = await fetch(`${API_BASE_URL}/transporte/${propostaId}/aceitar-proposta`, {
            method: 'PATCH',
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    recusarPropostaFrete: async (propostaId) => {
        const response = await fetch(`${API_BASE_URL}/transporte/${propostaId}/recusar-proposta`, {
            method: 'PATCH',
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // "A Minha Rota" (RF32): as paradas do dia de quem está logado, já em
    // sequência e com o contato de cada empresa. `dia` é AAAA-MM-DD; sem ele
    // o servidor usa hoje em America/Sao_Paulo.
    getMinhaRota: async (dia) => {
        const consulta = dia ? `?dia=${encodeURIComponent(dia)}` : '';
        const response = await fetch(`${API_BASE_URL}/rota/minha${consulta}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    getMinhasPropostasTransporte: async () => {
        const response = await fetch(`${API_BASE_URL}/transporte/minhas-propostas`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // ==================== FINALIZAÇÃO E PAGAMENTO ====================
    // O backend ja expunha PATCH /coletas/:id/status com a maquina de
    // transicoes (approve, start_transit, complete, cancel). Nada no front
    // chamava, e por isso a aba "Em Transito" nunca recebia nenhuma coleta.
    // Compra interrompida volta ao mercado. Sem isto a coleta ficava presa
    // com um comprador que nunca concluiu, e o card sumia para todo mundo.
    desistirCompra: async (coletaId) => {
        const response = await fetch(`${API_BASE_URL}/compras/${coletaId}/desistir`, {
            method: 'PATCH',
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // O vendedor aceita ou recusa a compra depois da escolha de data e hora.
    responderCompra: async (coletaId, aceitar, motivo) => {
        const response = await fetch(`${API_BASE_URL}/compras/${coletaId}/responder-compra`, {
            method: 'PATCH',
            headers: getAuthHeaders(),
            body: JSON.stringify({ aceitar, motivo })
        });
        return await handleResponse(response);
    },

    alterarStatusColeta: async (coletaId, action) => {
        const response = await fetch(`${API_BASE_URL}/coletas/${coletaId}/status`, {
            method: 'PATCH',
            headers: getAuthHeaders(),
            body: JSON.stringify({ action })
        });
        return await handleResponse(response);
    },

    finalizarEntrega: async (coletaId, quantidadeRealKg, observacoes, fotos) => {
        const body = {};
        if (quantidadeRealKg) body.quantidadeRealKg = quantidadeRealKg;
        if (observacoes) body.observacoes = observacoes;
        if (fotos) body.fotos = fotos;
        const response = await fetch(`${API_BASE_URL}/compras/${coletaId}/finalizar-entrega`, {
            method: 'PATCH',
            headers: getAuthHeaders(),
            body: JSON.stringify(body)
        });
        return await handleResponse(response);
    },

    getTransacao: async (coletaId) => {
        const response = await fetch(`${API_BASE_URL}/compras/${coletaId}/transacao`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // ==================== DOCUMENTOS FISCAIS (NF-e / MTR) ====================
    // Rota pública de propósito: mesma razão de getProvedorPagamento — quem
    // avalia o sistema confere em um clique se o emissor é simulado (sem
    // certificado A1 da SEFAZ nem credencial da FEAM), sem precisar de conta.
    getProvedorDocumentos: async () => {
        const response = await fetch(`${API_BASE_URL}/documentos/provedor`);
        return await handleResponse(response);
    },

    // Os documentos (NF-e e MTR) daquela compra. Só participante da coleta
    // (comprador, gerador ou transportadora) enxerga; quem decide isso é o
    // servidor, não esta função.
    getDocumentosDaCompra: async (coletaId) => {
        const response = await fetch(`${API_BASE_URL}/documentos/${coletaId}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // O conteúdo em si (XML da NF-e ou JSON do manifesto), embrulhado em JSON
    // junto com `simulado` e `aviso` — quem transforma isso em arquivo para
    // baixar é a tela, não esta função.
    baixarDocumento: async (documentoId) => {
        const response = await fetch(`${API_BASE_URL}/documentos/item/${documentoId}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // O PDF vem como ARQUIVO, não embrulhado em JSON como o XML acima.
    //
    // A diferença é proposital e está explicada no controller: o XML vai
    // embrulhado para o navegador não tratar um documento simulado como
    // documento fiscal; o PDF já carrega a tarja de "SEM VALOR FISCAL"
    // impressa na primeira página, então se explica sozinho ao ser aberto.
    //
    // Devolve { blob, nomeArquivo }. Não usa handleResponse porque a resposta
    // não é JSON — mas o corpo de ERRO é, e por isso o caminho de falha lê
    // como texto e tenta interpretar antes de desistir.
    baixarDocumentoPdf: async (documentoId, dadosDoDocumento) => {
        const response = await fetch(`${API_BASE_URL}/documentos/item/${documentoId}/pdf`, {
            headers: getAuthHeaders()
        });

        if (!response.ok) {
            const texto = await response.text().catch(() => '');
            let mensagem = `Erro ${response.status}`;
            try {
                const corpo = JSON.parse(texto);
                if (corpo && corpo.message) {
                    mensagem = Array.isArray(corpo.message) ? corpo.message.join(', ') : corpo.message;
                }
            } catch (e) { /* corpo não é JSON: fica a mensagem genérica */ }
            throw new Error(mensagem);
        }

        // O nome vem no Content-Disposition, que é quem sabe o nome certo.
        //
        // ATENÇÃO, e isto custou um defeito: `Content-Disposition` NÃO é um
        // cabeçalho seguro do CORS. Como a API está em outra origem, este
        // `get` devolvia null mesmo com o servidor mandando o cabeçalho, e
        // todo download caía no nome de reserva — foi assim que o usuário
        // baixou `documento-3.pdf` em 20/09/2026. A correção de verdade está
        // no servidor (`exposedHeaders` em `main.ts`); aqui ficam as duas
        // defesas que continuam valendo.
        //
        // Defesa 1: ler também a forma `filename*=UTF-8''...`, que é a que
        // carrega acento e é a que alguns servidores mandam sozinha.
        const disposicao = response.headers.get('Content-Disposition') || '';
        const estendido = /filename\*\s*=\s*UTF-8''([^;]+)/i.exec(disposicao);
        const simples = /filename\s*=\s*"([^"]+)"/i.exec(disposicao)
            || /filename\s*=\s*([^;]+)/i.exec(disposicao);

        let nomeArquivo = '';
        if (estendido) {
            try { nomeArquivo = decodeURIComponent(estendido[1]); } catch (e) { nomeArquivo = estendido[1]; }
        } else if (simples) {
            nomeArquivo = simples[1].trim().replace(/^"|"$/g, '');
        }

        // Defesa 2: o nome de reserva deixa de ser genérico. Se o cabeçalho
        // sumir de novo, o arquivo ainda sai identificável em vez de virar
        // `documento-3.pdf` na pasta de downloads de quem baixou dez.
        if (!nomeArquivo) {
            nomeArquivo = `${dadosDoDocumento?.chaveAcesso || 'documento-' + documentoId}-danfe.pdf`;
        }

        return { blob: await response.blob(), nomeArquivo };
    },

    reemitirDocumentos: async (coletaId) => {
        const response = await fetch(`${API_BASE_URL}/documentos/${coletaId}/reemitir`, {
            method: 'POST',
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // ==================== PAGAMENTOS ====================
    // Rota pública de propósito: quem avalia o sistema confere em um clique
    // qual provedor está ligado, sem precisar de conta nem do código.
    getProvedorPagamento: async () => {
        const response = await fetch(`${API_BASE_URL}/pagamentos/provedor`);
        return await handleResponse(response);
    },

    // cartaoTeste é a chave de um cartão do catálogo de simulação, nunca um
    // número digitado: aceitar dígitos reais numa tela sem PCI-DSS seria
    // irresponsável, e guardá-los, ilegal.
    criarPagamento: async (coletaId, meio, opcoes) => {
        const body = { meio };
        const extras = opcoes || {};
        if (extras.cartaoTeste) body.cartaoTeste = extras.cartaoTeste;
        if (extras.parcelas) body.parcelas = extras.parcelas;
        const response = await fetch(`${API_BASE_URL}/pagamentos/${coletaId}`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify(body)
        });
        return await handleResponse(response);
    },

    getPagamento: async (coletaId) => {
        const response = await fetch(`${API_BASE_URL}/pagamentos/${coletaId}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // Só o Pix simulado passa por aqui: não existe banco para avisar que o
    // comprador pagou, então quem fecha o ciclo é o próprio botão da tela.
    confirmarPagamentoSimulado: async (pagamentoId, resultado) => {
        const response = await fetch(`${API_BASE_URL}/pagamentos/${pagamentoId}/confirmar-simulado`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify({ resultado })
        });
        return await handleResponse(response);
    },

    cancelarPagamento: async (pagamentoId) => {
        const response = await fetch(`${API_BASE_URL}/pagamentos/${pagamentoId}/cancelar`, {
            method: 'PATCH',
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // ==================== MENSAGENS ====================
    // O selo "Novo" sai daqui: o servidor compara a conversa com o que este
    // usuário já leu. Uma conversa pode existir sem mensagem nenhuma, que é o
    // caso de quem acabou de concluir a compra e clicou para falar com o outro.
    getConversas: async () => {
        const response = await fetch(`${API_BASE_URL}/mensagens/conversas`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // Abre a conversa inteira. NÃO tem try/catch interno de propósito — ao
    // contrário de getNotifications/getMaterialTypes (widgets secundários
    // onde falhar em silêncio é aceitável), esta é a tela principal do chat:
    // ChatView precisa saber que a carga inicial falhou para mostrar o aviso
    // de erro, igual ao que getConversas já permite para a lista lateral. Os
    // ciclos de POLLING (getMensagensNovas, abaixo) é que engolem erro, e só
    // eles: falha de rede a cada 5s não pode acender um aviso vermelho na
    // tela inteira, mas a carga inicial pode e deve avisar.
    //
    // O formato da resposta mudou nesta issue: GET /mensagens/:coletaId
    // passou a devolver { data, leitura, truncado, busca }, e cada mensagem
    // ganhou tipo/evento/temAnexo/anexoTipo/anexoNome — texto sozinho não dá
    // mais conta (mensagem pode ser só imagem, ou nem ter remetente humano).
    getMessages: async (collectionId) => {
        const response = await fetch(`${API_BASE_URL}/mensagens/${collectionId}`, {
            headers: getAuthHeaders()
        });
        const data = await handleResponse(response);
        const items = data.data || data || [];
        return {
            data: (Array.isArray(items) ? items : []).map(mapearMensagem),
            // Recibo de leitura por outra parte da coleta (ConversaLeitura),
            // nunca um booleano: com até três partes (gerador, comprador,
            // transportadora), "visto" sozinho não sabe responder por quem.
            leitura: data.leitura || [],
            truncado: !!data.truncado
        };
    },

    // Delta do polling: só o que entrou depois do id que o cliente já tem.
    // Isto atende "mensagem nova aparece sem recarregar" com POLLING, e não
    // com WebSocket — a infraestrutura de tempo real é a issue #13, ainda
    // aberta, e instalar @nestjs/websockets por baixo do pano aqui seria
    // entregar a #13 sem a decisão de arquitetura que ela pede. Falha em
    // silêncio é responsabilidade de quem chama (ChatView), não desta função:
    // aqui o erro sempre é propagado, para o chamador decidir engolir.
    getMensagensNovas: async (collectionId, depoisDe) => {
        const params = new URLSearchParams();
        if (depoisDe) params.set('depoisDe', String(depoisDe));
        const query = params.toString();
        const response = await fetch(`${API_BASE_URL}/mensagens/${collectionId}/novas${query ? `?${query}` : ''}`, {
            headers: getAuthHeaders()
        });
        const data = await handleResponse(response);
        return {
            data: (Array.isArray(data.data) ? data.data : []).map(mapearMensagem),
            leitura: data.leitura || [],
            ultimoId: data.ultimoId ?? depoisDe ?? 0,
            completo: data.completo !== false
        };
    },

    // Leitura explícita: chamada quando a aba volta a ficar visível e ao
    // abrir a conversa. O GET da conversa (getMessages) já faz o upsert de
    // ConversaLeitura no servidor antes de ler (exceto durante busca); esta
    // chamada é redundante nesse caso e por isso mesmo inofensiva — o upsert
    // é idempotente — e é ela quem cobre o caso que o GET não cobre: a aba
    // que estava em segundo plano e voltou sem trocar de conversa.
    marcarConversaLida: async (collectionId) => {
        const response = await fetch(`${API_BASE_URL}/mensagens/${collectionId}/lida`, {
            method: 'POST',
            headers: getAuthHeaders()
        });
        const data = await handleResponse(response);
        return {
            ultimaLeituraEm: data.ultimaLeituraEm,
            leitura: data.leitura || []
        };
    },

    // Conteúdo do anexo (data URL), uma imagem por vez. anexoConteudo NUNCA
    // sai das rotas de listagem — nem da carga inicial, nem do polling —
    // porque é uma data URL de até 2 MB e o polling repetiria isso a cada
    // ciclo. Por isso a tela busca aqui, sob demanda, só para a mensagem que
    // vai desenhar.
    getAnexoMensagem: async (mensagemId) => {
        const response = await fetch(`${API_BASE_URL}/mensagens/anexo/${mensagemId}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // Envio de mensagem com texto e/ou anexo. `anexo`, quando vem, é
    // { tipo, nome, conteudo } — o mesmo formato que prepararImagem (veja
    // MinhasCompras.jsx) produz: conteudo é a data URL já redimensionada no
    // cliente, lado máximo 1280px. O servidor valida de novo (lista branca de
    // tipo, prefixo batendo com o tipo, base64 canônico, teto de 2 MB); o
    // redimensionamento do cliente é conveniência, não é a fronteira de
    // segurança.
    enviarMensagem: async (collectionId, texto, anexo) => {
        const body = {};
        if (texto && texto.trim()) body.texto = texto;
        if (anexo) body.anexo = anexo;
        const response = await fetch(`${API_BASE_URL}/mensagens/${collectionId}`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify(body)
        });
        const data = await handleResponse(response);
        return mapearMensagem(data);
    },

    // CASCA MANTIDA DE PROPÓSITO: sendMessage é a assinatura antiga (id,
    // papel, texto solto), preservada só para não quebrar quem ainda a
    // chamar. Todo caminho novo (ChatView reescrito nesta issue) usa
    // enviarMensagem, que também aceita anexo. Sem chamador conhecido
    // restante depois desta entrega — se sobrar algum, ele continua
    // funcionando, só sem a parte de anexo.
    sendMessage: async (collectionId, senderRole, text) => {
        try {
            const msg = await fakeApi.enviarMensagem(collectionId, text, null);
            return { id: msg.id, collection_id: msg.coletaId, sender_role: senderRole, text: msg.texto, timestamp: msg.criadoEm };
        } catch (e) {
            console.warn('Erro ao enviar mensagem:', e.message);
            return { id: Date.now(), collection_id: collectionId, sender_role: senderRole, text, timestamp: new Date().toISOString() };
        }
    },

    // ==================== PREFERÊNCIAS / CONFIGURAÇÕES (issue #31) ====================
    // Contrato do backend: GET devolve { aparencia, notificacoes, categorias, temas }
    // e PATCH aceita um subconjunto ({ aparencia?, notificacoes? }) e devolve o MESMO
    // formato do GET — por isso as duas funções não precisam de mapeamento próprio,
    // igual a outras rotas desta API (ex.: getDisponibilidades/cadastrarDisponibilidades).
    getPreferencias: async () => {
        const response = await fetch(`${API_BASE_URL}/preferencias`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    salvarPreferencias: async (prefs) => {
        const response = await fetch(`${API_BASE_URL}/preferencias`, {
            method: 'PATCH',
            headers: getAuthHeaders(),
            body: JSON.stringify(prefs)
        });
        return await handleResponse(response);
    },

    // A regra de força da nova senha é a mesma do cadastro (ver PasswordValidator
    // em common.jsx); quem confere de verdade — inclusive a senha atual — é o
    // servidor, e é a mensagem dele que a tela mostra em caso de recusa.
    trocarSenha: async (senhaAtual, novaSenha) => {
        const response = await fetch(`${API_BASE_URL}/auth/senha`, {
            method: 'PATCH',
            headers: getAuthHeaders(),
            body: JSON.stringify({ senhaAtual, novaSenha })
        });
        return await handleResponse(response);
    },

    // ==================== ADMINISTRAÇÃO ====================
    // Painel de administração. Todas as rotas exigem o papel `admin` NO
    // SERVIDOR; quem não o tem recebe 403, e a tela mostra isso em vez de
    // ficar vazia.
    getAdminTorre: async () => {
        const response = await fetch(`${API_BASE_URL}/admin/torre`, { headers: getAuthHeaders() });
        return await handleResponse(response);
    },

    getAdminAuditoria: async (filtros) => {
        const response = await fetch(`${API_BASE_URL}/admin/auditoria${montarQueryAdmin(filtros)}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    getAdminAuditoriaResumo: async () => {
        const response = await fetch(`${API_BASE_URL}/admin/auditoria/resumo`, { headers: getAuthHeaders() });
        return await handleResponse(response);
    },

    // CSV da auditoria com os MESMOS filtros da tela. Devolve o Blob e o nome;
    // quem chama decide como salvar. O nome vem do Content-Disposition (que o
    // servidor expõe via CORS em main.ts) e, se sumir, cai num nome com a data.
    baixarAdminAuditoriaCsv: async (filtros) => {
        const response = await fetch(`${API_BASE_URL}/admin/auditoria/exportar${montarQueryAdmin(filtros)}`, {
            headers: getAuthHeaders()
        });
        if (!response.ok) {
            const corpo = await response.json().catch(() => null);
            const mensagem = corpo && corpo.message ? corpo.message : `Erro ${response.status}`;
            throw new Error(Array.isArray(mensagem) ? mensagem.join(', ') : mensagem);
        }
        const disposicao = response.headers.get('Content-Disposition') || '';
        const achado = /filename\s*=\s*"?([^";]+)"?/i.exec(disposicao);
        const nomeArquivo = achado ? achado[1] : `auditoria-${new Date().toISOString().slice(0, 10)}.csv`;
        return { blob: await response.blob(), nomeArquivo };
    },

    getAdminSaude: async () => {
        const response = await fetch(`${API_BASE_URL}/admin/saude`, { headers: getAuthHeaders() });
        return await handleResponse(response);
    },

    getAdminFinanceiro: async (periodo) => {
        const response = await fetch(`${API_BASE_URL}/admin/financeiro${montarQueryAdmin({ periodo })}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // ----- Pedidos (rastreabilidade) -----
    getAdminPedidos: async (filtros) => {
        const response = await fetch(`${API_BASE_URL}/admin/pedidos${montarQueryAdmin(filtros)}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    getAdminPedido: async (id) => {
        const response = await fetch(`${API_BASE_URL}/admin/pedidos/${encodeURIComponent(id)}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    baixarAdminPedidosCsv: async (filtros) => baixarCsvAdmin(`/admin/pedidos/exportar${montarQueryAdmin(filtros)}`, 'pedidos'),

    // Varre as compras e acerta os pedidos agora (o painel já faz isso sozinho
    // no máximo uma vez por minuto; o botão serve para não esperar).
    sincronizarAdminPedidos: async () => {
        const response = await fetch(`${API_BASE_URL}/admin/pedidos/sincronizar`, {
            method: 'POST',
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // NF-e (XML) ou MTR (JSON) do pedido, como arquivo para salvar. A API
    // devolve o conteúdo embrulhado com o aviso de simulação; o arquivo sai
    // com o nome padrão do documento.
    baixarDocumentoDoPedido: async (pedidoId, documentoId) => {
        const response = await fetch(
            `${API_BASE_URL}/admin/pedidos/${encodeURIComponent(pedidoId)}/documentos/${encodeURIComponent(documentoId)}`,
            { headers: getAuthHeaders() }
        );
        const doc = await handleResponse(response);
        return {
            blob: new Blob([doc.conteudo], { type: doc.contentType || 'text/plain;charset=utf-8' }),
            nomeArquivo: doc.nomeArquivo || `documento-${documentoId}.txt`
        };
    },

    // O impresso em PDF (DANFE ou MTR), gerado na hora pela API.
    baixarPdfDoPedido: async (pedidoId, documentoId) =>
        baixarArquivoAdmin(
            `/admin/pedidos/${encodeURIComponent(pedidoId)}/documentos/${encodeURIComponent(documentoId)}/pdf`,
            `documento-${documentoId}.pdf`
        ),

    // ----- Anúncios (coletas), com ou sem compra -----
    getAdminAnuncios: async (filtros) => {
        const response = await fetch(`${API_BASE_URL}/admin/anuncios${montarQueryAdmin(filtros)}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    getAdminAnuncio: async (id) => {
        const response = await fetch(`${API_BASE_URL}/admin/anuncios/${encodeURIComponent(id)}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    baixarAdminAnunciosCsv: async (filtros) => baixarCsvAdmin(`/admin/anuncios/exportar${montarQueryAdmin(filtros)}`, 'anuncios'),

    // ----- Contas -----
    getAdminContas: async (filtros) => {
        const response = await fetch(`${API_BASE_URL}/admin/contas${montarQueryAdmin(filtros)}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    getAdminConta: async (id) => {
        const response = await fetch(`${API_BASE_URL}/admin/contas/${encodeURIComponent(id)}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    alterarSituacaoConta: async (id, ativo, motivo) => {
        const response = await fetch(`${API_BASE_URL}/admin/contas/${encodeURIComponent(id)}/situacao`, {
            method: 'PATCH',
            headers: getAuthHeaders(),
            body: JSON.stringify({ ativo: ativo, motivo: motivo || undefined })
        });
        return await handleResponse(response);
    },

    // `motivo` é obrigatório quando a edição concede ou retira o acesso de
    // administrador; nos papéis de operação, pode ir vazio.
    alterarPapeisConta: async (id, papeis, motivo) => {
        const response = await fetch(`${API_BASE_URL}/admin/contas/${encodeURIComponent(id)}/papeis`, {
            method: 'PATCH',
            headers: getAuthHeaders(),
            body: JSON.stringify({ papeis: papeis, motivo: motivo || undefined })
        });
        return await handleResponse(response);
    },

    // ----- Logs: chamadas à API e processos -----
    getAdminLogsApi: async (filtros) => {
        const response = await fetch(`${API_BASE_URL}/admin/logs/api${montarQueryAdmin(filtros)}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    getAdminLogsApiResumo: async () => {
        const response = await fetch(`${API_BASE_URL}/admin/logs/api/resumo`, { headers: getAuthHeaders() });
        return await handleResponse(response);
    },

    baixarAdminLogsApiCsv: async (filtros) => baixarCsvAdmin(`/admin/logs/api/exportar${montarQueryAdmin(filtros)}`, 'logs-api'),

    // Erros que aconteceram no navegador (log_navegador), relatados por
    // js/registro-navegador.js.
    getAdminLogsNavegador: async (filtros) => {
        const response = await fetch(`${API_BASE_URL}/admin/logs/navegador${montarQueryAdmin(filtros)}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    baixarAdminLogsNavegadorCsv: async (filtros) => baixarCsvAdmin(`/admin/logs/navegador/exportar${montarQueryAdmin(filtros)}`, 'logs-navegador'),

    getAdminProcessos: async (filtros) => {
        const response = await fetch(`${API_BASE_URL}/admin/logs/processos${montarQueryAdmin(filtros)}`, {
            headers: getAuthHeaders()
        });
        return await handleResponse(response);
    },

    // ----- Ajustes -----
    getAdminAjustes: async () => {
        const response = await fetch(`${API_BASE_URL}/admin/ajustes`, { headers: getAuthHeaders() });
        return await handleResponse(response);
    }
};

// Baixa um CSV do painel e devolve { blob, nomeArquivo }. O nome vem do
// Content-Disposition (exposto via CORS em main.ts); sem ele, cai num nome
// com a data. Mesmo comportamento de baixarAdminAuditoriaCsv, para as três
// exportações do painel saírem iguais.
async function baixarCsvAdmin(caminho, prefixo) {
    return baixarArquivoAdmin(caminho, `${prefixo}-${new Date().toISOString().slice(0, 10)}.csv`);
}

// Qualquer arquivo do painel (CSV, PDF): { blob, nomeArquivo }, com o nome
// tirado do Content-Disposition quando a API manda.
async function baixarArquivoAdmin(caminho, nomePadrao) {
    const response = await fetch(`${API_BASE_URL}${caminho}`, { headers: getAuthHeaders() });
    if (!response.ok) {
        const corpo = await response.json().catch(() => null);
        const mensagem = corpo && corpo.message ? corpo.message : `Erro ${response.status}`;
        throw new Error(Array.isArray(mensagem) ? mensagem.join(', ') : mensagem);
    }
    const disposicao = response.headers.get('Content-Disposition') || '';
    const achado = /filename\s*=\s*"?([^";]+)"?/i.exec(disposicao);
    const nomeArquivo = achado ? achado[1] : nomePadrao;
    return { blob: await response.blob(), nomeArquivo };
}

// ==================== HELPERS ====================
function mapStatus(backendStatus) {
    const map = {
        'disponivel': 'Pendente',
        'negociando': 'Negociando',
        'agendada': 'Agendada',
        'em_transito': 'Em Trânsito',
        'finalizada': 'Recolhida',
        'cancelada': 'Cancelada'
    };
    return map[backendStatus] || backendStatus;
}

function mapCategoria(descricao) {
    const desc = (descricao || '').toLowerCase();
    if (desc.includes('plástico') || desc.includes('plastico') || desc.includes('pet')) return 'plastico';
    if (desc.includes('papel') && !desc.includes('papelão')) return 'papel';
    if (desc.includes('papelão') || desc.includes('papelao') || desc.includes('caixa')) return 'papelao';
    if (desc.includes('vidro')) return 'vidro';
    if (desc.includes('metal') || desc.includes('aço') || desc.includes('lata') || desc.includes('alumínio')) return 'metal';
    if (desc.includes('óleo') || desc.includes('oleo')) return 'oleo';
    if (desc.includes('eletrônico') || desc.includes('eletronico')) return 'eletronico';
    if (desc.includes('orgânico') || desc.includes('organico')) return 'organico';
    return 'outro';
}

// Achata a mensagem que o servidor devolve (já sem anexoConteudo, veja o
// comentário de getAnexoMensagem) para o formato que ChatView desenha.
//
// O NOME 'Sistema' DEIXOU DE SER FALLBACK DE GENTE. Antes desta issue,
// `m.remetente?.nomeCompleto || 'Sistema'` usava 'Sistema' para dois casos
// bem diferentes: um humano cujo vínculo com a mensagem tinha se perdido
// (remetente null por algum motivo) e — agora que o backend grava tipo
// 'sistema' de verdade para os eventos da transação — uma mensagem que não
// tem autor humano nenhum. Misturar os dois debaixo do mesmo rótulo escondia
// justamente a diferença que "eventos da transação aparecem na conversa"
// precisa mostrar. A partir de agora: `tipo === 'sistema'` é o evento de
// verdade (remetenteNome fica null, e é o `evento` que decide o ícone e o
// texto); sem remetente E sem ser evento de sistema é um participante que
// saiu da coleta — a FK de remetente_id virou ON DELETE SET NULL nesta
// mesma issue — e chama-se 'Usuário removido', não 'Sistema'.
function mapearMensagem(m) {
    const ehSistema = m.tipo === 'sistema';
    const nomeRemetente = ehSistema ? null : (m.remetente?.nomeCompleto || 'Usuário removido');
    return {
        id: m.id,
        coletaId: m.coletaId,
        remetenteId: m.remetenteId,
        tipo: m.tipo || 'usuario',
        evento: m.evento || null,
        texto: m.texto,
        temAnexo: !!m.temAnexo,
        anexoTipo: m.anexoTipo || null,
        anexoNome: m.anexoNome || null,
        criadoEm: m.criadoEm,
        remetenteNome: nomeRemetente,
        remetenteAvatarUrl: m.remetente?.avatarUrl || null,
        // Campos de compatibilidade com o formato antigo (collection_id/
        // sender_role/text/timestamp), para o dia em que outra tela vier a
        // ler mensagem sem passar por ChatView.
        collection_id: m.coletaId,
        sender_role: ehSistema ? 'Sistema' : nomeRemetente,
        text: m.texto,
        timestamp: m.criadoEm
    };
}

function formatTimeAgo(dateStr) {
    if (!dateStr) return '';
    const date = new Date(dateStr);
    const now = new Date();
    const diffMs = now - date;
    const diffMin = Math.floor(diffMs / 60000);
    const diffHours = Math.floor(diffMs / 3600000);
    const diffDays = Math.floor(diffMs / 86400000);

    if (diffMin < 1) return 'Agora mesmo';
    if (diffMin < 60) return `Há ${diffMin} min`;
    if (diffHours < 24) return `Há ${diffHours} horas`;
    if (diffDays === 1) return 'Ontem';
    return `${diffDays} dias atrás`;
}
