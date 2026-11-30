// ===================================================================
// MINHAS COMPRAS — onde a compra acontece depois do aceite do vendedor
// ===================================================================
//
// Esta tela é o painel de operação do comprador. A ordem do fluxo é: ele
// escolhe data, o vendedor aceita, ele escolhe o transporte, PAGA, e só então o
// transporte segue e a entrega acontece. O pagamento é portão: sem ele
// aprovado, o card de transporte não nasce e nada anda.
//
// Por isso cada compra mostra duas coisas: em que ponto do fluxo ela está e o
// que falta fazer agora. Compra parada sem dizer por que está parada vira
// chamado de suporte.
//
// Nenhuma conta de dinheiro é feita aqui. Os valores vêm do servidor, que
// calcula em centavos inteiros; a tela só formata.
//
// O aviso de espera por transportadora não é montado aqui de propósito: ele
// mora no App, para acompanhar o comprador em qualquer tela. Montá-lo também
// nesta tela colocaria dois avisos na mesma quina.
const MinhasCompras = ({ coletas, user, onNavigateChat, onAtualizar, onCompraConcluida, atualizadoEm }) => {
    const [filtroStatus, setFiltroStatus] = useState('todos');

    // Confirmação de recebimento: qual compra está sendo confirmada, a imagem
    // escolhida e o estado do envio.
    const [confirmando, setConfirmando] = useState(null);
    const [evidencia, setEvidencia] = useState(null);
    const [enviando, setEnviando] = useState(false);
    const [erroEvidencia, setErroEvidencia] = useState('');

    // Situação do pagamento por coleta. Não vem junto da lista de coletas: é
    // consultada à parte, porque quem pode ver o pagamento é só quem participa
    // da operação.
    const [pagamentos, setPagamentos] = useState({});
    const [pagamentosCarregados, setPagamentosCarregados] = useState(false);

    // Documentos fiscais (NF-e/MTR) por coleta, no mesmo molde de `pagamentos`:
    // mapa coletaId -> lista, buscado à parte porque só participante da coleta
    // pode ver, e `provedorDocumentos` é a mesma descrição pública que a faixa
    // de advertência do card usa (espelha `provedor` do pagamento).
    const [documentos, setDocumentos] = useState({});
    const [documentosCarregados, setDocumentosCarregados] = useState(false);
    const [provedorDocumentos, setProvedorDocumentos] = useState(null);
    // Qual coleta está reemitindo agora (uma por vez), não um booleano solto:
    // reemitir é por compra, e dois cliques em compras diferentes não podem se
    // confundir.
    const [reemitindo, setReemitindo] = useState(null);

    // Escolha do transporte, e o resumo financeiro que o servidor devolve nela.
    const [escolhendoTransporte, setEscolhendoTransporte] = useState(null);
    const [tipoEscolhido, setTipoEscolhido] = useState(null);
    const [salvandoLogistica, setSalvandoLogistica] = useState(false);
    const [erroLogistica, setErroLogistica] = useState('');
    const [resumos, setResumos] = useState({});

    const [pagando, setPagando] = useState(null);

    // Negociações (RF29). As propostas do comprador vêm à parte, de
    // /compras/minhas-propostas: enquanto o vendedor não aceita, o comprador
    // ainda não está gravado na coleta, e a proposta não aparecia em lugar
    // nenhum desta tela. Cada proposta traz a contraproposta do vendedor
    // aninhada (`contraproposta`), quando houver.
    const [propostas, setPropostas] = useState([]);
    const [maxRodadas, setMaxRodadas] = useState(5);
    const [agindoNaNegociacao, setAgindoNaNegociacao] = useState(null);
    const [novaPropostaPara, setNovaPropostaPara] = useState(null);
    const [rodadasAbertas, setRodadasAbertas] = useState({});
    const [versaoPropostas, setVersaoPropostas] = useState(0);

    useEffect(() => {
        if (!fakeApi || typeof fakeApi.getMinhasPropostas !== 'function') return undefined;
        let cancelado = false;
        fakeApi.getMinhasPropostas()
            .then(resposta => {
                if (cancelado) return;
                setPropostas((resposta && (resposta.data || resposta)) || []);
                if (resposta && resposta.maxRodadas) setMaxRodadas(resposta.maxRodadas);
            })
            .catch(() => { /* a lista de compras continua valendo sem as negociações */ });
        return () => { cancelado = true; };
    }, [atualizadoEm, versaoPropostas]);

    // Uma negociação por anúncio: a proposta mais recente de cada um. As mais
    // antigas da mesma cadeia aparecem no histórico de rodadas.
    const negociacoes = (() => {
        const porColeta = {};
        (Array.isArray(propostas) ? propostas : []).forEach(p => {
            const chave = p.coletaId || (p.coleta && p.coleta.id);
            const atual = porColeta[chave];
            if (!atual || new Date(p.criadoEm) > new Date(atual.criadoEm)) porColeta[chave] = p;
        });
        const abertas = (p) => (p.contraproposta && p.contraproposta.status === 'pendente') || p.status === 'pendente';
        return Object.keys(porColeta).map(k => porColeta[k])
            .sort((a, b) => (abertas(b) ? 1 : 0) - (abertas(a) ? 1 : 0) || new Date(b.criadoEm) - new Date(a.criadoEm));
    })();

    // Em que pé está a negociação, dito do lado do comprador.
    const situacaoDaNegociacao = (p) => {
        const c = p.contraproposta;
        if (c && c.status === 'pendente') return { tom: 'info', texto: 'O vendedor sugeriu outro valor' };
        if (c && c.status === 'aceita') return { tom: 'ok', texto: 'Você aceitou a contraproposta' };
        if (c && c.status === 'recusada') return { tom: 'bad', texto: 'Você recusou a contraproposta' };
        if (c && c.status === 'expirada') return { tom: 'neutral', texto: 'A contraproposta expirou' };
        if (c && c.status === 'contra_proposta') return { tom: 'info', texto: 'Você respondeu com outro valor' };
        const porStatus = {
            pendente: { tom: 'warn', texto: 'Aguardando o vendedor' },
            aceita: { tom: 'ok', texto: 'Proposta aceita' },
            recusada: { tom: 'bad', texto: 'Proposta recusada' },
            expirada: { tom: 'neutral', texto: 'Proposta expirada' },
            contra_proposta: { tom: 'info', texto: 'O vendedor sugeriu outro valor' }
        };
        return porStatus[p.status] || { tom: 'neutral', texto: p.status };
    };

    const responderContraproposta = async (proposta, aceitar) => {
        const contra = proposta.contraproposta;
        const pergunta = aceitar
            ? `Aceitar ${reaisJ(contra.valorProposto)}? A compra fecha com você por esse valor e o próximo passo é escolher a data.`
            : 'Recusar a contraproposta? A negociação termina aqui.';
        if (!confirm(pergunta)) return;
        setAgindoNaNegociacao(contra.id);
        try {
            if (aceitar) await fakeApi.aceitarNegociacao(contra.id);
            else await fakeApi.recusarNegociacao(contra.id);
            window.showToast && window.showToast(aceitar
                ? { type: 'success', title: 'Contraproposta aceita!', message: 'Escolha a data e o horário no card do resíduo, no mapa.' }
                : { type: 'warning', title: 'Contraproposta recusada', message: 'O vendedor foi avisado.' });
            setVersaoPropostas(v => v + 1);
            if (onAtualizar) onAtualizar();
        } catch (err) {
            window.showToast && window.showToast({ type: 'error', title: 'Erro', message: err.message });
        } finally {
            setAgindoNaNegociacao(null);
        }
    };

    // Nova proposta em resposta à contraproposta: a rodada seguinte, do
    // comprador, ligada à contraproposta pelo servidor.
    const enviarNovaProposta = async (valor, justificativa) => {
        const proposta = novaPropostaPara;
        const coletaId = proposta.coletaId || (proposta.coleta && proposta.coleta.id);
        await fakeApi.contrapropor(coletaId, proposta.contraproposta.id, valor, justificativa);
        setNovaPropostaPara(null);
        window.showToast && window.showToast({ type: 'success', title: 'Proposta enviada', message: 'Aguarde a resposta do vendedor.' });
        setVersaoPropostas(v => v + 1);
        if (onAtualizar) onAtualizar();
    };

    // Só formata o que o servidor mandou.
    const emReais = (valor) => {
        if (valor === null || valor === undefined || valor === '') return null;
        const n = Number(valor);
        if (!isFinite(n)) return null;
        return 'R$ ' + n.toFixed(2).replace('.', ',');
    };

    const freteDaCompra = (compra) => {
        const bruto = compra.preco_frete !== undefined && compra.preco_frete !== null
            ? compra.preco_frete
            : compra.precoFrete;
        const n = Number(bruto);
        return isFinite(n) && n > 0 ? n : 0;
    };

    const minhasCompras = coletas.filter(c => c.comprador_id === user.id);

    // O pagamento só existe depois que a compra foi aceita e o transporte
    // escolhido; consultar as outras seria bater no servidor à toa.
    const idsComPagamento = minhasCompras
        .filter(c => c.tipo_logistica && ['Agendada', 'Em Trânsito', 'Recolhida'].indexOf(c.status) >= 0)
        .map(c => c.collection_id);
    const chavePagamentos = idsComPagamento.join(',');

    useEffect(() => {
        if (!chavePagamentos) {
            setPagamentosCarregados(true);
            return;
        }
        // A camada de API pode ainda não expor a consulta em uma versão antiga
        // do arquivo em cache do navegador; sem esta guarda a tela inteira
        // quebraria em vez de só deixar de mostrar o pagamento.
        if (!fakeApi || typeof fakeApi.getPagamento !== 'function') {
            setPagamentosCarregados(true);
            return;
        }

        let cancelado = false;
        const ids = chavePagamentos.split(',');
        Promise.all(ids.map(id =>
            fakeApi.getPagamento(id)
                // A rota pode devolver a cobrança solta ou embrulhada, e devolve
                // vazio quando a compra ainda não tem nenhuma.
                .then(resposta => {
                    const registro = resposta && (resposta.pagamento || resposta);
                    return [id, registro && registro.id ? registro : null];
                })
                .catch(() => [id, null])
        )).then(pares => {
            if (cancelado) return;
            const mapa = {};
            pares.forEach(par => { mapa[par[0]] = par[1]; });
            setPagamentos(mapa);
            setPagamentosCarregados(true);
        });

        return () => { cancelado = true; };
    }, [chavePagamentos, atualizadoEm]);

    const pagamentoDe = (compra) => pagamentos[compra.collection_id] || null;

    // O campo da máquina de estados do pagamento chama `situacao`.
    const situacaoDe = (pag) => (pag && (pag.situacao || pag.status)) || null;

    // Em custódia já é pago: o dinheiro saiu do comprador. Liberado é o mesmo
    // pagamento depois da confirmação de recebimento.
    const estaPago = (pag) => {
        const s = situacaoDe(pag);
        return s === 'em_custodia' || s === 'liberado';
    };

    // Os documentos fiscais só existem depois que o pagamento entra em
    // custódia: nascem no servidor no exato momento da confirmação
    // (`DocumentosService.emitirPorPagamento`, chamado de dentro do fluxo de
    // pagamento). Por isso a lista de ids é filtrada por `estaPago`, e não
    // pelo status da coleta — é a mesma pergunta que decide a etapa 'pagar'.
    //
    // ARMADILHA JÁ CONHECIDA: `aoPagar` (abaixo) só atualiza o estado local de
    // `pagamentos`; não recarrega documento nenhum. A solução não é chamar
    // fetch dentro de `aoPagar`: é deixar que a própria mudança de
    // `pagamentos` resolva isso sozinha. `chaveDocumentos` deriva de
    // `pagamentos` a cada render; assim que `aoPagar` grava o novo registro
    // pago, essa string ganha o id da coleta recém-paga, o valor da chave
    // muda, e o useEffect dispara de novo — sem gatilho manual e sem duplicar
    // a lógica de "quando buscar" que já existe para os próprios pagamentos.
    const idsComDocumentos = minhasCompras
        .filter(c => estaPago(pagamentoDe(c)))
        .map(c => c.collection_id);
    const chaveDocumentos = idsComDocumentos.join(',');

    useEffect(() => {
        if (!chaveDocumentos) {
            setDocumentosCarregados(true);
            return;
        }
        // Mesma guarda da consulta de pagamentos: numa aba com o JS antigo em
        // cache, `fakeApi.getDocumentosDaCompra` pode não existir ainda. Sem
        // isto a tela inteira quebraria em vez de só deixar de mostrar os
        // documentos.
        if (!fakeApi || typeof fakeApi.getDocumentosDaCompra !== 'function') {
            setDocumentosCarregados(true);
            return;
        }

        let cancelado = false;
        const ids = chaveDocumentos.split(',');
        Promise.all(ids.map(id =>
            fakeApi.getDocumentosDaCompra(id)
                .then(lista => [id, Array.isArray(lista) ? lista : []])
                .catch(() => [id, []])
        )).then(pares => {
            if (cancelado) return;
            const mapa = {};
            pares.forEach(par => { mapa[par[0]] = par[1]; });
            setDocumentos(mapa);
            setDocumentosCarregados(true);
        });

        return () => { cancelado = true; };
    }, [chaveDocumentos]);

    // O provedor de documentos é buscado uma única vez: é a mesma descrição
    // pública para qualquer compra, e é dela que sai o texto da faixa de
    // advertência (nunca escrito nesta tela — ver DocumentosDaCompra.jsx).
    useEffect(() => {
        if (!fakeApi || typeof fakeApi.getProvedorDocumentos !== 'function') return;
        let cancelado = false;
        fakeApi.getProvedorDocumentos()
            .then(p => { if (!cancelado) setProvedorDocumentos(p); })
            .catch(() => {});
        return () => { cancelado = true; };
    }, []);

    const documentosDe = (compra) => documentos[compra.collection_id] || [];

    const reemitirDocumentosDaCompra = async (coletaId) => {
        if (!fakeApi || typeof fakeApi.reemitirDocumentos !== 'function') return;
        setReemitindo(coletaId);
        try {
            const lista = await fakeApi.reemitirDocumentos(coletaId);
            setDocumentos(anterior => {
                const novo = Object.assign({}, anterior);
                novo[coletaId] = Array.isArray(lista) ? lista : [];
                return novo;
            });
        } catch (err) {
            window.showToast && window.showToast({
                type: 'error',
                title: 'Não foi possível reemitir',
                message: err.message || 'Tente novamente em instantes.',
            });
        } finally {
            setReemitindo(null);
        }
    };

    // Reduz a imagem antes de enviar. A foto vai como data URL dentro do
    // registro da coleta, porque o disco da hospedagem é efêmero e ainda não há
    // provedor de armazenamento. Sem reduzir, foto de celular estoura o limite
    // de 2 MB que o servidor impõe.
    const prepararImagem = (arquivo) => {
        setErroEvidencia('');
        if (!arquivo) return;
        if (!arquivo.type || arquivo.type.indexOf('image/') !== 0) {
            setErroEvidencia('Escolha um arquivo de imagem.');
            return;
        }

        const leitor = new FileReader();
        leitor.onload = () => {
            const img = new Image();
            img.onload = () => {
                const LADO_MAX = 1280;
                const escala = Math.min(1, LADO_MAX / Math.max(img.width, img.height));
                const tela = document.createElement('canvas');
                tela.width = Math.round(img.width * escala);
                tela.height = Math.round(img.height * escala);
                tela.getContext('2d').drawImage(img, 0, 0, tela.width, tela.height);
                setEvidencia(tela.toDataURL('image/jpeg', 0.8));
            };
            img.onerror = () => setErroEvidencia('Nao foi possivel ler a imagem.');
            img.src = leitor.result;
        };
        leitor.onerror = () => setErroEvidencia('Nao foi possivel ler o arquivo.');
        leitor.readAsDataURL(arquivo);
    };

    const confirmarRecebimento = async () => {
        if (!evidencia) {
            setErroEvidencia('Anexe a foto do material recebido.');
            return;
        }
        setEnviando(true);
        setErroEvidencia('');
        try {
            const coletaId = confirmando;
            await fakeApi.finalizarEntrega(coletaId, null, null, [evidencia]);
            setConfirmando(null);
            setEvidencia(null);
            if (onAtualizar) onAtualizar();
            // A conclusão da compra abre o convite para falar com o vendedor. O
            // aviso de sucesso só aparece quando esse convite não existe, para
            // não empilhar dois avisos da mesma coisa.
            if (onCompraConcluida) {
                onCompraConcluida(coletaId);
            } else {
                window.showToast && window.showToast({
                    type: 'success',
                    title: 'Recebimento confirmado',
                    message: 'A compra foi concluida e o pagamento foi liberado ao vendedor.',
                });
            }
        } catch (err) {
            setErroEvidencia(err.message || 'Nao foi possivel confirmar.');
        } finally {
            setEnviando(false);
        }
    };

    const abrirEscolhaTransporte = (coletaId) => {
        setEscolhendoTransporte(coletaId);
        // Nos modos de transportadora e de vendedor só existe uma modalidade:
        // já vem escolhida, e a tela só diz quem leva.
        const compra = minhasCompras.filter(c => c.collection_id === coletaId)[0];
        const modo = compra ? modoDaCompra(compra) : null;
        setTipoEscolhido(modo && modo !== 'comprador' ? TIPOS_DO_MODO[modo][0] : null);
        setErroLogistica('');
    };

    const salvarLogistica = async (coletaId) => {
        if (!tipoEscolhido) return;
        setSalvandoLogistica(true);
        setErroLogistica('');
        try {
            const resposta = await fakeApi.definirLogistica(coletaId, tipoEscolhido);
            const resumo = resposta && (resposta.resumoFinanceiro || resposta.resumo_financeiro);
            if (resumo) {
                setResumos(anterior => {
                    const novo = Object.assign({}, anterior);
                    novo[coletaId] = resumo;
                    return novo;
                });
            }
            window.showToast && window.showToast({
                type: 'success',
                title: 'Transporte definido',
                message: 'Falta o pagamento para o transporte seguir.',
            });
            setEscolhendoTransporte(null);
            setTipoEscolhido(null);
            if (onAtualizar) onAtualizar();
            // O pagamento é o passo imediatamente seguinte no fluxo, e é ele
            // que destrava o transporte. Abrir direto evita que a compra fique
            // parada sem o comprador entender o motivo.
            setPagando(coletaId);
        } catch (err) {
            setErroLogistica(err.message || 'Não foi possível definir o transporte.');
        } finally {
            setSalvandoLogistica(false);
        }
    };

    const aoPagar = (registro) => {
        if (registro && pagando) {
            setPagamentos(anterior => {
                const novo = Object.assign({}, anterior);
                novo[pagando] = registro;
                return novo;
            });
        }
        setPagando(null);
        if (onAtualizar) onAtualizar();
    };

    const comprasFiltradas = filtroStatus === 'todos'
        ? minhasCompras
        : minhasCompras.filter(c => {
            const statusMap = {
                'negociando': 'Negociando',
                'agendada': 'Agendada',
                'em_transito': 'Em Trânsito',
                'finalizada': 'Recolhida',
                'cancelada': 'Cancelada'
            };
            return c.status === statusMap[filtroStatus] || c.status.toLowerCase() === filtroStatus;
        });

    const getStatusColor = (status) => {
        const colors = {
            'Pendente': 'bg-j-warn-bg text-j-warn  ',
            'Negociando': 'bg-j-warn-bg text-j-warn  ',
            'Agendada': 'bg-j-blue-bg text-j-blue  ',
            'Em Trânsito': 'bg-j-vidro-bg text-j-vidro  ',
            'Recolhida': 'bg-j-tint-bg text-j-tint  ',
            'Cancelada': 'bg-j-bad-bg text-j-bad  '
        };
        return colors[status] || 'bg-j-fill text-j-fg  ';
    };

    const INFO_MODALIDADE = {
        retirada: {
            icone: '🚗',
            label: 'Você busca (transporte próprio)',
            desc: 'Você busca o material no endereço do vendedor, com transporte próprio.',
            temFrete: false
        },
        entrega_gerador: {
            icone: '📦',
            label: 'O vendedor entrega',
            desc: 'O vendedor leva o material até o seu endereço, com transporte próprio.',
            temFrete: true
        },
        terceirizada: {
            icone: '🚚',
            label: 'Transportadora',
            desc: 'Uma transportadora parceira da região faz o transporte.',
            temFrete: true
        }
    };

    // Quem faz o transporte nesta compra, quando o anúncio tem um modo só
    // (com mais de um, a janela reservada é que decide, e a tela fica com a
    // lista de antes). Servidor antigo não manda os modos: nulo.
    const modoDaCompra = (compra) => {
        const modos = compra.modos_transporte || [];
        return modos.length === 1 ? modos[0] : null;
    };

    // O total que o servidor calculou para a modalidade (prévia), ou nulo.
    const totalPrevisto = (compra, tipo) => {
        const previa = compra.previa_fechamento;
        return previa && tipo && previa[tipo] ? previa[tipo] : null;
    };

    const PASSOS_TOTAIS = 6;

    // As sete situações em que uma compra pode estar depois de fechada. A
    // etapa decide o texto e a ação, e é ela que responde "por que isto está
    // parado".
    const etapaDe = (compra) => {
        if (compra.status === 'Cancelada') {
            return { chave: 'cancelada', passo: 0, rotulo: 'Cancelada', instrucao: 'Esta compra foi cancelada.' };
        }
        if (compra.status === 'Pendente' || compra.status === 'Negociando') {
            if (!compra.scheduled_date) {
                return {
                    chave: 'escolher_data', passo: 1, rotulo: 'Escolher data e hora',
                    instrucao: 'Escolha data e hora no mapa, no card deste resíduo.'
                };
            }
            return {
                chave: 'aguardando_vendedor', passo: 2, rotulo: 'Aguardando o vendedor',
                instrucao: 'O vendedor tem até 48 h para aceitar a compra.'
            };
        }
        if (compra.status === 'Agendada' && !compra.tipo_logistica) {
            return {
                chave: 'escolher_transporte', passo: 3, rotulo: 'Escolher o transporte',
                instrucao: 'Escolha como o material chega até você.'
            };
        }
        if (compra.status === 'Agendada') {
            if (!pagamentosCarregados) {
                return { chave: 'verificando', passo: 4, rotulo: 'Verificando pagamento', instrucao: 'Consultando a situação do pagamento...' };
            }
            const pag = pagamentoDe(compra);
            if (!estaPago(pag)) {
                return {
                    chave: 'pagar', passo: 4, rotulo: 'Pagamento pendente',
                    instrucao: 'Enquanto o pagamento não for confirmado, o transporte não segue.'
                };
            }
            if (compra.tipo_logistica === 'terceirizada' && !compra.transportadora_id) {
                return {
                    chave: 'aguardando_transportadora', passo: 5, rotulo: 'Procurando transportadora',
                    instrucao: 'Pagamento em custódia. Aguardando uma transportadora aceitar o transporte.'
                };
            }
            return {
                chave: 'aguardando_transporte', passo: 5, rotulo: 'Aguardando o transporte',
                instrucao: 'Pagamento em custódia. Aguardando a saída do material.'
            };
        }
        if (compra.status === 'Em Trânsito') {
            return {
                chave: 'em_transito', passo: 5, rotulo: 'Em trânsito',
                instrucao: 'Confirme o recebimento quando o material chegar.'
            };
        }
        if (compra.status === 'Recolhida') {
            return { chave: 'concluida', passo: 6, rotulo: 'Concluída', instrucao: 'Compra concluída.' };
        }
        return { chave: 'outro', passo: 0, rotulo: compra.status, instrucao: '' };
    };

    const contadores = {
        todos: minhasCompras.length,
        negociando: minhasCompras.filter(c => c.status === 'Pendente' || c.status === 'Negociando').length,
        agendada: minhasCompras.filter(c => c.status === 'Agendada').length,
        em_transito: minhasCompras.filter(c => c.status === 'Em Trânsito').length,
        finalizada: minhasCompras.filter(c => c.status === 'Recolhida').length,
    };

    const compraEmPagamento = pagando
        ? minhasCompras.filter(c => c.collection_id === pagando)[0]
        : null;

    return (
        <div>
            <h2 className="text-3xl font-bold mb-6 text-j-fg ">Minhas Compras</h2>

            {/* Filtros */}
            <div className="flex flex-wrap gap-2 mb-6">
                {[
                    { key: 'todos', label: 'Todas' },
                    { key: 'negociando', label: 'Negociando' },
                    { key: 'agendada', label: 'Agendadas' },
                    { key: 'em_transito', label: 'Em Trânsito' },
                    { key: 'finalizada', label: 'Finalizadas' },
                ].map(f => (
                    <button
                        key={f.key}
                        onClick={() => setFiltroStatus(f.key)}
                        className={`px-3 py-1.5 rounded-full text-sm font-medium transition-colors ${
                            filtroStatus === f.key
                                ? 'bg-j-tint text-j-tint-ink'
                                : 'bg-j-fill text-j-fg2 hover:bg-j-fill '
                        }`}
                    >
                        {f.label} {contadores[f.key] > 0 && `(${contadores[f.key]})`}
                    </button>
                ))}
            </div>

            {/* Negociações (RF29): propostas, contrapropostas e as rodadas. */}
            {(filtroStatus === 'todos' || filtroStatus === 'negociando') && negociacoes.length > 0 && (
                <div className="mb-6">
                    <h3 className="text-lg font-semibold mb-1 text-j-fg">Propostas e contrapropostas</h3>
                    <p className="text-sm text-j-fg2 mb-3">
                        A negociação vai em rodadas, até {maxRodadas}. Quando o vendedor sugere outro valor,
                        você aceita, recusa ou responde com outra proposta; na última rodada só cabe aceitar ou recusar.
                    </p>
                    <div className="space-y-3">
                        {negociacoes.map(p => {
                            const situacao = situacaoDaNegociacao(p);
                            const contra = p.contraproposta;
                            const contraAberta = contra && contra.status === 'pendente';
                            const materiais = ((p.coleta && p.coleta.materiais) || []).map(m => m.descricao).join(', ') || 'Resíduo';
                            return (
                                <Card key={p.id} className={contraAberta ? 'border-l-4 border-l-j-blue' : ''}>
                                    <div className="flex justify-between items-start gap-3 flex-wrap">
                                        <div className="flex-1 min-w-0">
                                            <p className="font-semibold text-j-fg">{materiais}</p>
                                            <p className="text-sm text-j-fg2">
                                                {(p.coleta && p.coleta.gerador && p.coleta.gerador.nomeCompleto) || 'Vendedor'}
                                                {p.coleta && p.coleta.enderecoOrigem ? ' · ' + p.coleta.enderecoOrigem : ''}
                                            </p>
                                            <p className="text-sm text-j-fg mt-1">
                                                Sua proposta: <strong>{reaisJ(p.valorProposto)}</strong>
                                                <span className="text-xs text-j-fg2"> · rodada {p.rodada} de {maxRodadas}</span>
                                            </p>
                                        </div>
                                        <JPill tom={situacao.tom}>{situacao.texto}</JPill>
                                    </div>

                                    {contraAberta && (
                                        <div className="mt-3 pt-3 border-t space-y-3">
                                            <JBanner tom="info" titulo={'O vendedor sugeriu ' + reaisJ(contra.valorProposto)}>
                                                {contra.justificativa ? '“' + contra.justificativa + '” · ' : ''}
                                                Responda até {dataHoraCurtaJ(contra.expiraEm)}.
                                                {contra.rodada >= maxRodadas ? ' É a última rodada: só cabe aceitar ou recusar.' : ''}
                                            </JBanner>
                                            <div className="flex gap-2 flex-wrap">
                                                <JButton tamanho="md" icone="check" carregando={agindoNaNegociacao === contra.id}
                                                    onClick={() => responderContraproposta(p, true)}>
                                                    Aceitar {reaisJ(contra.valorProposto)}
                                                </JButton>
                                                {contra.rodada < maxRodadas && (
                                                    <JButton tamanho="md" tipo="tonal" icone="swap_horiz"
                                                        disabled={agindoNaNegociacao === contra.id}
                                                        onClick={() => setNovaPropostaPara(p)}>
                                                        Nova proposta
                                                    </JButton>
                                                )}
                                                <JButton tamanho="md" tipo="alt" icone="close"
                                                    disabled={agindoNaNegociacao === contra.id}
                                                    onClick={() => responderContraproposta(p, false)}>
                                                    Recusar
                                                </JButton>
                                            </div>
                                        </div>
                                    )}

                                    {(p.rodada > 1 || contra) && (
                                        <div className="mt-3 pt-3 border-t">
                                            <button type="button"
                                                onClick={() => setRodadasAbertas(a => ({ ...a, [p.id]: !a[p.id] }))}
                                                className="text-sm text-j-blue hover:underline inline-flex items-center gap-1">
                                                <JIcon nome={rodadasAbertas[p.id] ? 'expand_less' : 'history'} style={{ fontSize: '1.1rem' }} />
                                                {rodadasAbertas[p.id] ? 'Esconder as rodadas' : 'Ver as rodadas da negociação'}
                                            </button>
                                            {rodadasAbertas[p.id] && (
                                                <div className="mt-2">
                                                    <RodadasDaNegociacao negociacaoId={p.id} eu="comprador" atualizadoEm={versaoPropostas} />
                                                </div>
                                            )}
                                        </div>
                                    )}
                                </Card>
                            );
                        })}
                    </div>
                </div>
            )}

            {novaPropostaPara && (
                <FolhaDeValorJ
                    titulo="Nova proposta"
                    subtitulo={'O vendedor sugeriu ' + reaisJ(novaPropostaPara.contraproposta.valorProposto) +
                        '. Esta será a rodada ' + (novaPropostaPara.contraproposta.rodada + 1) + ' de ' + maxRodadas + '.'}
                    rotuloBotao="Enviar proposta"
                    onEnviar={enviarNovaProposta}
                    onFechar={() => setNovaPropostaPara(null)}
                />
            )}

            {/* Lista de compras */}
            {comprasFiltradas.length === 0 ? (
                <Card className="text-center text-j-fg2 py-8">
                    <i className="fas fa-shopping-bag text-4xl mb-3 text-j-fg2"></i>
                    <p>Nenhuma compra encontrada.</p>
                    <p className="text-sm mt-1">Acesse o mapa para comprar resíduos disponíveis.</p>
                </Card>
            ) : (
                <div className="space-y-4">
                    {comprasFiltradas.map(compra => {
                        const etapa = etapaDe(compra);
                        const pag = pagamentoDe(compra);
                        const frete = freteDaCompra(compra);
                        const resumo = resumos[compra.collection_id];
                        const escolhendo = escolhendoTransporte === compra.collection_id;

                        // A lista vem do card como referência, mas quem manda é a
                        // janela reservada, e é o servidor que a valida. Lista
                        // vazia não pode apagar as opções: isso deixaria a compra
                        // sem saída na tela.
                        const modalidadesDoCard = compra.modalidades_entrega || compra.modalidadesEntrega || [];
                        const modalidades = (modalidadesDoCard.length
                            ? modalidadesDoCard
                            : ['retirada', 'entrega_gerador', 'terceirizada']).filter(t => INFO_MODALIDADE[t]);

                        const valorAPagar = pag
                            ? (pag.valorTotal !== undefined ? pag.valorTotal : pag.valor_total)
                            : (resumo ? resumo.totalComprador : null);

                        return (
                            <div key={compra.collection_id} id={'compra-' + compra.collection_id}>
                            <Card>
                                <div className="flex justify-between items-start">
                                    <div className="flex-1">
                                        <div className="flex items-center gap-2 mb-1">
                                            <h3 className="text-lg font-bold text-j-fg ">{compra.empresa}</h3>
                                            <span className={`px-2 py-0.5 rounded-full text-xs font-medium ${getStatusColor(compra.status)}`}>
                                                {compra.status}
                                            </span>
                                        </div>
                                        <p className="text-sm text-j-fg2 ">{compra.address}</p>
                                    </div>
                                    {compra.preco_final && (
                                        <div className="text-right">
                                            <p className="text-lg font-bold text-j-tint ">
                                                {emReais(compra.preco_final)}
                                            </p>
                                            {frete > 0 && compra.tipo_logistica !== 'retirada' && (
                                                <p className="text-xs text-j-fg2 ">
                                                    {compra.tipo_logistica
                                                        ? '+ ' + emReais(frete) + ' de frete'
                                                        : '+ ' + emReais(frete) + ' de frete se houver transporte'}
                                                </p>
                                            )}
                                        </div>
                                    )}
                                </div>

                                <div className="mt-3 pt-3 border-t ">
                                    <div className="grid grid-cols-2 gap-2 text-sm">
                                        <div>
                                            <span className="text-j-fg2 ">Materiais:</span>
                                            <span className="ml-1 text-j-fg ">{compra.materiais ? compra.materiais.join(', ') : 'N/D'}</span>
                                        </div>
                                        <div>
                                            <span className="text-j-fg2 ">Quantidade:</span>
                                            <span className="ml-1 text-j-fg ">{compra.quantidade || 'N/D'}</span>
                                        </div>
                                        {compra.scheduled_date && (
                                            <div>
                                                <span className="text-j-fg2 ">Agendada:</span>
                                                <span className="ml-1 text-j-fg ">{new Date(compra.scheduled_date).toLocaleDateString('pt-BR')}</span>
                                            </div>
                                        )}
                                        {compra.tipo_logistica && (
                                            <div>
                                                <span className="text-j-fg2 ">Entrega:</span>
                                                <span className="ml-1 text-j-fg ">
                                                    {INFO_MODALIDADE[compra.tipo_logistica]
                                                        ? INFO_MODALIDADE[compra.tipo_logistica].icone + ' ' + INFO_MODALIDADE[compra.tipo_logistica].label
                                                        : compra.tipo_logistica}
                                                </span>
                                            </div>
                                        )}
                                    </div>
                                </div>

                                {/* Etapa atual: onde a compra está e o que falta. */}
                                <div className="mt-3 pt-3 border-t ">
                                    <div className="flex items-center gap-2 text-sm flex-wrap">
                                        <span className="font-medium text-j-blue ">{etapa.rotulo}</span>
                                        {etapa.passo > 0 && (
                                            <span className="text-xs text-j-fg2 ">
                                                etapa {etapa.passo} de {PASSOS_TOTAIS}
                                            </span>
                                        )}
                                    </div>
                                    {etapa.instrucao && (
                                        <p className="text-sm text-j-fg2 mt-1">{etapa.instrucao}</p>
                                    )}
                                </div>

                                {/* Ações da etapa */}
                                <div className="mt-3 pt-3 border-t ">
                                    {etapa.chave === 'escolher_data' && (
                                        <p className="text-sm text-j-fg2 ">
                                            <i className="fas fa-map-location-dot mr-1"></i>
                                            A escolha da data é feita no card do resíduo, no mapa.
                                        </p>
                                    )}

                                    {etapa.chave === 'aguardando_vendedor' && (
                                        <p className="text-sm text-j-fg2 ">
                                            <i className="fas fa-hourglass-half mr-1"></i>
                                            Aguardando o vendedor aceitar. Você é avisado assim que ele responder.
                                        </p>
                                    )}

                                    {etapa.chave === 'escolher_transporte' && !escolhendo && (
                                        <button
                                            onClick={() => abrirEscolhaTransporte(compra.collection_id)}
                                            className="px-4 py-2 bg-j-tint text-j-tint-ink text-sm font-semibold rounded-xl hover:opacity-90"
                                        >
                                            <i className="fas fa-truck mr-1"></i> Escolher o transporte
                                        </button>
                                    )}

                                    {etapa.chave === 'pagar' && (
                                        <div className="space-y-2">
                                            {/* O pagamento é portão: sem ele o transporte não
                                                começa. Isso precisa estar escrito, não só
                                                implícito no botão. */}
                                            <div className="bg-j-warn-bg border border-j-sep rounded-xl p-3">
                                                <p className="text-sm text-j-warn font-medium">
                                                    <i className="fas fa-lock mr-1"></i>
                                                    O transporte só segue depois do pagamento.
                                                </p>
                                                <p className="text-xs text-j-warn mt-1">
                                                    O valor fica em custódia e só é liberado ao vendedor quando
                                                    você confirmar o recebimento do material.
                                                </p>
                                            </div>
                                            <button
                                                onClick={() => setPagando(compra.collection_id)}
                                                className="px-5 py-2.5 bg-j-tint text-j-tint-ink text-sm font-bold rounded-xl hover:opacity-90 "
                                            >
                                                <i className="fas fa-credit-card mr-1"></i>
                                                Pagar agora{emReais(valorAPagar) ? ' — ' + emReais(valorAPagar) : ''}
                                            </button>
                                            {situacaoDe(pag) === 'aguardando' && (
                                                <p className="text-xs text-j-fg2 ">
                                                    Há uma cobrança em aberto para esta compra.
                                                </p>
                                            )}
                                            {situacaoDe(pag) === 'recusado' && (
                                                <p className="text-xs text-j-bad ">
                                                    A última tentativa foi recusada. Abra o pagamento para tentar outro meio.
                                                </p>
                                            )}
                                        </div>
                                    )}

                                    {etapa.chave === 'aguardando_transportadora' && (
                                        <p className="text-sm text-j-fg2 ">
                                            <i className="fas fa-truck mr-1"></i>
                                            Solicitação enviada às transportadoras da região.
                                        </p>
                                    )}

                                    {etapa.chave === 'aguardando_transporte' && (
                                        <p className="text-sm text-j-fg2 ">
                                            <i className="fas fa-box mr-1"></i>
                                            {compra.tipo_logistica === 'retirada'
                                                ? 'Você busca o material na data combinada: a parada está em A Minha Rota, com o contato do vendedor.'
                                                : compra.tipo_logistica === 'terceirizada'
                                                    ? 'A transportadora busca o material na data combinada.'
                                                    : 'Aguardando o vendedor iniciar a entrega.'}
                                        </p>
                                    )}

                                    {etapa.chave === 'em_transito' && confirmando !== compra.collection_id && (
                                        <button
                                            onClick={() => { setConfirmando(compra.collection_id); setEvidencia(null); setErroEvidencia(''); }}
                                            className="px-4 py-2 bg-j-tint text-j-tint-ink text-sm font-semibold rounded-xl hover:opacity-90"
                                        >
                                            <i className="fas fa-camera mr-1"></i> Confirmar recebimento
                                        </button>
                                    )}

                                    {etapa.chave === 'concluida' && (
                                        <div className="flex items-center gap-3 flex-wrap">
                                            <span className="text-sm text-j-tint font-medium">
                                                <i className="fas fa-circle-check mr-1"></i> Compra concluída
                                            </span>
                                            <button
                                                onClick={() => onNavigateChat && onNavigateChat(compra.collection_id)}
                                                className="px-4 py-2 border border-j-tint text-j-tint text-sm font-semibold rounded-xl hover:bg-j-tint-bg "
                                            >
                                                <i className="fas fa-comment mr-1"></i> Mensagem
                                            </button>
                                        </div>
                                    )}
                                </div>

                                {/* Documentos fiscais (NF-e/MTR) daquela compra: mais um
                                    bloco com border-t, como os demais desta tela. Só
                                    aparece depois de paga — é exatamente quando eles
                                    nascem no servidor, e antes disso não há nada para
                                    mostrar (nem pendente vale a pena listar, porque o
                                    card de "pagar" já ocupa este espaço). */}
                                {estaPago(pag) && (
                                    <div className="mt-3 pt-3 border-t ">
                                        <DocumentosDaCompra
                                            coletaId={compra.collection_id}
                                            documentos={documentosDe(compra)}
                                            provedor={provedorDocumentos}
                                            carregando={!documentosCarregados}
                                            erro=""
                                            onReemitir={reemitirDocumentosDaCompra}
                                            reemitindo={reemitindo === compra.collection_id}
                                        />
                                    </div>
                                )}

                                {/* Escolha do transporte. O alerta do frete é exigência do
                                    fluxo: o comprador não pode descobrir que a entrega
                                    encarece a compra só na hora de pagar. */}
                                {escolhendo && modoDaCompra(compra) && (
                                    <div className="mt-3 pt-3 border-t space-y-3">
                                        {/* Quem faz o transporte (decisão do João, 30/11/2026).
                                            No modo do comprador a pergunta é uma só; nos outros
                                            dois não há o que perguntar, só dizer quem leva. */}
                                        {modoDaCompra(compra) === 'comprador' ? (
                                            <div>
                                                <p className="text-sm font-semibold text-j-fg mb-2">Você tem transporte próprio?</p>
                                                <JSegmented
                                                    rotulo="Você tem transporte próprio?"
                                                    valor={tipoEscolhido}
                                                    onChange={setTipoEscolhido}
                                                    opcoes={[
                                                        { valor: 'retirada', rotulo: 'Sim, eu busco' },
                                                        { valor: 'terceirizada', rotulo: 'Não, quero uma transportadora' }
                                                    ]}
                                                />
                                                <p className="text-xs text-j-fg2 mt-2">
                                                    {tipoEscolhido === 'retirada'
                                                        ? 'Você busca o material no endereço do vendedor. O frete não entra no total.'
                                                        : tipoEscolhido === 'terceirizada'
                                                            ? 'Depois do pagamento, a solicitação vai para as transportadoras da região. O frete entra no total.'
                                                            : 'Responda para ver o total.'}
                                                </p>
                                            </div>
                                        ) : (
                                            <JBanner tom="info" titulo={INFO_DO_MODO[modoDaCompra(compra)].rotuloParaComprador || INFO_DO_MODO[modoDaCompra(compra)].rotulo}>
                                                {INFO_DO_MODO[modoDaCompra(compra)].compra}
                                            </JBanner>
                                        )}

                                        {totalPrevisto(compra, tipoEscolhido) && (
                                            <JKeyValues itens={[
                                                ['Material', reaisJ(totalPrevisto(compra, tipoEscolhido).valorMaterial)],
                                                ['Frete', Number(totalPrevisto(compra, tipoEscolhido).freteCobrado) > 0 ? reaisJ(totalPrevisto(compra, tipoEscolhido).freteCobrado) : 'sem frete'],
                                                ['Taxa da plataforma', reaisJ(totalPrevisto(compra, tipoEscolhido).comissaoComprador)],
                                                ['Total', <span className="j-total">{reaisJ(totalPrevisto(compra, tipoEscolhido).totalComprador)}</span>]
                                            ]} />
                                        )}

                                        {erroLogistica && (
                                            <p className="text-sm text-j-bad ">{erroLogistica}</p>
                                        )}

                                        <div className="flex gap-2">
                                            <button
                                                onClick={() => salvarLogistica(compra.collection_id)}
                                                disabled={!tipoEscolhido || salvandoLogistica}
                                                className="px-4 py-2 bg-j-tint text-j-tint-ink text-sm font-semibold rounded-xl hover:opacity-90 disabled:opacity-40 "
                                            >
                                                {salvandoLogistica ? 'Salvando...' : 'Confirmar e ir para o pagamento'}
                                            </button>
                                            <button
                                                onClick={() => { setEscolhendoTransporte(null); setTipoEscolhido(null); setErroLogistica(''); }}
                                                className="px-4 py-2 border border-j-sep text-j-fg text-sm rounded-xl"
                                            >
                                                Cancelar
                                            </button>
                                        </div>
                                    </div>
                                )}

                                {escolhendo && !modoDaCompra(compra) && (
                                    <div className="mt-3 pt-3 border-t space-y-3">
                                        <p className="text-sm font-semibold text-j-fg ">Como o material chega até você?</p>

                                        {frete > 0 ? (
                                            <div className="bg-j-warn-bg border border-j-warn rounded-xl p-3">
                                                <p className="text-sm text-j-warn font-semibold">
                                                    <i className="fas fa-triangle-exclamation mr-1"></i>
                                                    Entrega tem frete de {emReais(frete)}.
                                                </p>
                                                <p className="text-xs text-j-warn mt-1">
                                                    Esse valor é somado ao preço final da compra. Retirar no local
                                                    não tem frete.
                                                </p>
                                            </div>
                                        ) : (
                                            <div className="bg-j-fill border border-j-sep rounded-xl p-3">
                                                <p className="text-xs text-j-fg2 ">
                                                    O valor do frete é confirmado pelo servidor ao definir a entrega.
                                                </p>
                                            </div>
                                        )}

                                        <div className="space-y-2">
                                            {modalidades.map(tipo => {
                                                const info = INFO_MODALIDADE[tipo];
                                                const selecionado = tipoEscolhido === tipo;
                                                return (
                                                    <button
                                                        key={tipo}
                                                        onClick={() => setTipoEscolhido(tipo)}
                                                        className={`w-full p-3 border rounded-xl text-left transition-all ${
                                                            selecionado
                                                                ? 'border-j-tint bg-j-tint-bg ring-2 ring-j-tint-bg '
                                                                : 'border-j-sep hover:border-j-tint hover:bg-j-fill '
                                                        }`}
                                                    >
                                                        <div className="flex items-center justify-between gap-3">
                                                            <div className="flex items-center gap-3">
                                                                <span className="text-2xl">{info.icone}</span>
                                                                <div>
                                                                    <p className="font-semibold text-j-fg text-sm">{info.label}</p>
                                                                    <p className="text-xs text-j-fg2 ">{info.desc}</p>
                                                                </div>
                                                            </div>
                                                            {info.temFrete && frete > 0 ? (
                                                                <span className="text-xs font-semibold text-j-warn whitespace-nowrap">
                                                                    + {emReais(frete)}
                                                                </span>
                                                            ) : (
                                                                <span className="text-xs text-j-fg2 whitespace-nowrap">sem frete</span>
                                                            )}
                                                        </div>
                                                    </button>
                                                );
                                            })}
                                        </div>

                                        <p className="text-xs text-j-fg2 ">
                                            As opções vêm da janela de horário que você reservou. O servidor
                                            confere a escolha antes de gravar.
                                        </p>

                                        {erroLogistica && (
                                            <p className="text-sm text-j-bad ">{erroLogistica}</p>
                                        )}

                                        <div className="flex gap-2">
                                            <button
                                                onClick={() => salvarLogistica(compra.collection_id)}
                                                disabled={!tipoEscolhido || salvandoLogistica}
                                                className="px-4 py-2 bg-j-tint text-j-tint-ink text-sm font-semibold rounded-xl hover:opacity-90 disabled:opacity-40 "
                                            >
                                                {salvandoLogistica ? 'Salvando...' : 'Confirmar e ir para o pagamento'}
                                            </button>
                                            <button
                                                onClick={() => { setEscolhendoTransporte(null); setTipoEscolhido(null); setErroLogistica(''); }}
                                                className="px-4 py-2 border border-j-sep text-j-fg text-sm rounded-xl"
                                            >
                                                Cancelar
                                            </button>
                                        </div>
                                    </div>
                                )}

                                {confirmando === compra.collection_id && (
                                    <div className="mt-3 pt-3 border-t space-y-3">
                                        <p className="text-sm text-j-fg ">
                                            Anexe uma foto do material recebido. Ela fica registrada como
                                            comprovação da entrega, e é ela que libera o pagamento da custódia.
                                        </p>
                                        <input type="file" accept="image/*" className="text-sm text-j-fg"
                                            onChange={e => prepararImagem(e.target.files && e.target.files[0])} />

                                        {evidencia && (
                                            <img src={evidencia} alt="Evidência do recebimento"
                                                style={{ maxHeight: '180px' }} className="rounded-xl border " />
                                        )}
                                        {erroEvidencia && (
                                            <p className="text-sm text-j-bad ">{erroEvidencia}</p>
                                        )}

                                        <div className="flex gap-2">
                                            <button onClick={confirmarRecebimento} disabled={!evidencia || enviando}
                                                className="px-4 py-2 bg-j-tint text-j-tint-ink text-sm font-semibold rounded-xl disabled:opacity-40 ">
                                                {enviando ? 'Enviando...' : 'Confirmar e concluir'}
                                            </button>
                                            <button onClick={() => { setConfirmando(null); setEvidencia(null); setErroEvidencia(''); }}
                                                className="px-4 py-2 border border-j-sep text-j-fg text-sm rounded-xl">
                                                Cancelar
                                            </button>
                                        </div>
                                    </div>
                                )}
                            </Card>
                            </div>
                        );
                    })}
                </div>
            )}

            {pagando && (
                <PagamentoModal
                    isOpen={true}
                    coletaId={pagando}
                    compra={compraEmPagamento}
                    resumo={resumos[pagando]}
                    onClose={() => setPagando(null)}
                    onPago={aoPagar}
                />
            )}
        </div>
    );
};
