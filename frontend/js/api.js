// =============================================================
// API REAL - Conexão com o backend NestJS no Render
// =============================================================
const API_BASE_URL = 'https://rota-verde-api.onrender.com/api';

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

    requestPasswordReset: async (email) => {
        const response = await fetch(`${API_BASE_URL}/auth/forgot-password`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ email })
        });
        return await handleResponse(response);
    },

    verifyRecoveryCode: async (email, code) => {
        const response = await fetch(`${API_BASE_URL}/auth/verify-code`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ email, code })
        });
        return await handleResponse(response);
    },

    resetPassword: async (email, code, newPassword) => {
        const response = await fetch(`${API_BASE_URL}/auth/reset-password`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ email, code, newPassword })
        });
        return await handleResponse(response);
    },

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
            expira_em: c.expiraEm || null
        }));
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

    agendarColeta: async (coletaId, disponibilidadeId) => {
        const response = await fetch(`${API_BASE_URL}/compras/${coletaId}/agendar`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify({ disponibilidadeId })
        });
        return await handleResponse(response);
    },

    // ==================== FRETE ====================
    // A fórmula da sugestão mora só no servidor. O front pergunta e mostra;
    // recalcular aqui criaria uma segunda verdade livre para divergir da que
    // fica gravada em frete_sugerido.
    sugerirFrete: async (materiais, cepOrigem) => {
        const response = await fetch(`${API_BASE_URL}/frete/sugestao`, {
            method: 'POST',
            headers: getAuthHeaders(),
            body: JSON.stringify({ materiais, cepOrigem })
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

    getMessages: async (collectionId) => {
        try {
            const response = await fetch(`${API_BASE_URL}/mensagens/${collectionId}`, {
                headers: getAuthHeaders()
            });
            const data = await handleResponse(response);
            const items = data.data || data || [];
            return (Array.isArray(items) ? items : []).map(m => ({
                id: m.id,
                collection_id: m.coletaId,
                sender_role: m.remetente?.nomeCompleto || 'Sistema',
                text: m.texto,
                timestamp: m.criadoEm
            }));
        } catch (e) {
            console.warn('Erro ao buscar mensagens:', e.message);
            return [];
        }
    },

    sendMessage: async (collectionId, senderRole, text) => {
        try {
            const response = await fetch(`${API_BASE_URL}/mensagens/${collectionId}`, {
                method: 'POST',
                headers: getAuthHeaders(),
                body: JSON.stringify({ texto: text })
            });
            const data = await handleResponse(response);
            return {
                id: data.id,
                collection_id: data.coletaId,
                sender_role: senderRole,
                text: data.texto,
                timestamp: data.criadoEm
            };
        } catch (e) {
            console.warn('Erro ao enviar mensagem:', e.message);
            return { id: Date.now(), collection_id: collectionId, sender_role: senderRole, text, timestamp: new Date().toISOString() };
        }
    }
};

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
