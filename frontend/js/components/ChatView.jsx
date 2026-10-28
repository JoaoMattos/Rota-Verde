// ============================
// COMPONENTE DE CHAT
// ============================

// A lista de conversas vem com o status cru do banco. Mostrar 'em_transito' na
// tela seria vazar nome de coluna para o usuário.
const ROTULO_STATUS_CONVERSA = {
    disponivel: 'Pendente',
    negociando: 'Negociando',
    agendada: 'Agendada',
    em_transito: 'Em Trânsito',
    finalizada: 'Recolhida',
    cancelada: 'Cancelada'
};

// 'participante' é quem escreveu na conversa e depois perdeu o vínculo com a
// coleta. O servidor não sabe qual papel essa pessoa tinha, e a tela também não
// pode inventar um.
const ROTULO_PAPEL_CONVERSA = {
    gerador: 'VENDA',
    comprador: 'COMPRADOR',
    transportadora: 'TRANSPORTE',
    participante: 'HISTÓRICO'
};

const ESTILO_PAPEL_CONVERSA = {
    gerador: 'bg-purple-100 text-purple-700 dark:bg-purple-900 dark:text-purple-300',
    comprador: 'bg-blue-100 text-blue-700 dark:bg-blue-900 dark:text-blue-300',
    transportadora: 'bg-amber-100 text-amber-700 dark:bg-amber-900 dark:text-amber-300',
    participante: 'bg-gray-100 text-gray-600 dark:bg-gray-700 dark:text-gray-300'
};

// Rótulo e ícone de cada evento de sistema (issue #40, critério "eventos da
// transação aparecem na conversa"). A lista É a mesma do enum MensagemEvento
// em api/prisma/schema.prisma — sete valores, seis deles já disparados pelo
// código hoje e 'transporte_a_caminho' reservado para quando a partida do
// veículo passar a escrever `coleta.status = 'em_transito'`. O fallback
// ('fa-info-circle' / 'Atualização da transação') existe para não quebrar a
// tela no dia em que um oitavo evento nascer no banco antes deste arquivo ser
// atualizado — e para as duas peneiras (ícone e rótulo) ficarem no mesmo
// lugar, uma só vez.
const ICONE_EVENTO_SISTEMA = {
    compra_aceita: 'fa-handshake',
    pagamento_confirmado: 'fa-money-check',
    transporte_contratado: 'fa-truck',
    documentos_emitidos: 'fa-file-invoice',
    entrega_confirmada: 'fa-box-open',
    compra_cancelada: 'fa-ban',
    transporte_a_caminho: 'fa-route'
};

const ROTULO_EVENTO_SISTEMA = {
    compra_aceita: 'Compra aceita',
    pagamento_confirmado: 'Pagamento confirmado',
    transporte_contratado: 'Transporte contratado',
    documentos_emitidos: 'Documentos emitidos',
    entrega_confirmada: 'Entrega confirmada',
    compra_cancelada: 'Compra cancelada',
    transporte_a_caminho: 'Transporte a caminho'
};

// Cadência do polling (critério "mensagem nova aparece sem recarregar").
//
// É POLLING, E NÃO WEBSOCKET, DE PROPÓSITO. A infraestrutura de tempo real é
// a issue #13, que está ABERTA; instalar @nestjs/websockets por baixo do
// pano aqui seria entregar a #13 sem a decisão de arquitetura que ela pede.
// Em vez disso: rota de delta barata (fakeApi.getMensagensNovas) + polling
// no cliente, só com a aba visível, com recuo quando a conversa está ociosa
// — 5s -> 10s -> 20s, teto de 30s — voltando a 5s assim que chega mensagem
// nova ou o usuário envia uma.
const INTERVALO_POLLING_MIN_MS = 5000;
const INTERVALO_POLLING_MAX_MS = 30000;
const CICLOS_VAZIOS_PARA_RECUAR = 2;

// Mesma conta de api/src/mensagens/dto/enviar-mensagem.dto.ts
// (LIMITE_ANEXO_CARACTERES): 2 MB decodificados cabem em
// 4 * ceil(bytes / 3) caracteres base64, mais folga para o prefixo
// 'data:image/jpeg;base64,'. Checar aqui evita a viagem até o servidor só
// para descobrir que a imagem redimensionada ainda estourou o teto.
const LIMITE_ANEXO_BYTES = 2 * 1024 * 1024;
const LIMITE_ANEXO_CARACTERES_CLIENTE = 4 * Math.ceil(LIMITE_ANEXO_BYTES / 3) + 64;
const LADO_MAXIMO_ANEXO = 1280;

// Imagem de uma mensagem: carregada SOB DEMANDA por fakeApi.getAnexoMensagem,
// nunca junto da lista. anexoConteudo é uma data URL de até 2 MB e não sai
// nem da carga inicial da conversa nem do polling — o polling repetiria isso
// a cada ciclo de 5s, e é justamente esse tráfego que a rota separada evita.
// `anexo === undefined` é "ainda buscando", `anexo === null` é "falhou".
const AnexoDaMensagem = ({ anexo, onAmpliar }) => {
    if (anexo === undefined) {
        return (
            <div className="w-40 h-28 rounded bg-black bg-opacity-10 dark:bg-opacity-30 animate-pulse flex items-center justify-center text-[10px] opacity-70">
                Carregando imagem...
            </div>
        );
    }
    if (!anexo) {
        return <div className="text-[11px] italic opacity-80">Não foi possível carregar a imagem.</div>;
    }
    return (
        <img
            src={anexo.conteudo}
            alt={anexo.nome || 'imagem anexada'}
            className="max-w-[220px] max-h-[220px] rounded cursor-pointer object-cover"
            onClick={() => onAmpliar(anexo.conteudo, anexo.nome)}
        />
    );
};

const ChatView = ({ currentUser, initialCollectionId }) => {
    const [conversas, setConversas] = useState([]);
    const [isLoadingConversas, setIsLoadingConversas] = useState(true);
    const [erroConversas, setErroConversas] = useState('');
    const [selectedCollectionId, setSelectedCollectionId] = useState(initialCollectionId || null);
    const [messages, setMessages] = useState([]);
    const [isLoadingMessages, setIsLoadingMessages] = useState(false);
    const [erroMensagens, setErroMensagens] = useState('');
    const [truncado, setTruncado] = useState(false);
    // Recibo de leitura por OUTRA PARTE da coleta (ConversaLeitura), nunca um
    // booleano só: a coleta pode ter até três partes (gerador, comprador,
    // transportadora), e "visto" sozinho não sabe responder por quem. Vem do
    // backend como uma linha por parte: { usuarioId, nome, avatarUrl, papel,
    // ultimaLeituraEm | null }.
    const [recibosLeitura, setRecibosLeitura] = useState([]);
    // mensagemId -> { tipo, nome, conteudo } | null (falhou) | ausente (nunca pedido).
    const [anexos, setAnexos] = useState({});
    const [imagemAmpliada, setImagemAmpliada] = useState(null);

    const [newMessageText, setNewMessageText] = useState('');
    const [anexoPendente, setAnexoPendente] = useState(null);
    const [carregandoAnexo, setCarregandoAnexo] = useState(false);
    const [erroAnexo, setErroAnexo] = useState('');
    const [erroEnvio, setErroEnvio] = useState('');
    const [enviando, setEnviando] = useState(false);

    const [termoBusca, setTermoBusca] = useState('');

    const messagesEndRef = useRef(null);
    const inputArquivoRef = useRef(null);

    // Guarda a conversa que está sendo carregada agora, para uma resposta de
    // rede atrasada de uma conversa antiga não sobrescrever a que o usuário
    // já trocou para ver.
    const conversaCarregandoRef = useRef(null);

    // Estado do polling. Vivem em refs (não em state) porque mudam a cada
    // ciclo de 5 a 30 segundos e não devem disparar re-render nem re-executar
    // o efeito que os lê.
    const ultimoIdRef = useRef(0);
    const delayPollingRef = useRef(INTERVALO_POLLING_MIN_MS);
    const ciclosVaziosRef = useRef(0);
    const timeoutPollingRef = useRef(null);
    const cicloPollingRef = useRef(null);

    // A lista sai do servidor, e não das coletas carregadas na tela: a conversa
    // pode existir sem coleta em andamento, e pode até não ter mensagem nenhuma
    // — que é o caso de quem acabou de concluir a compra e pediu para falar com
    // o vendedor.
    const carregarConversas = () => {
        return fakeApi.getConversas()
            .then(resposta => {
                const lista = Array.isArray(resposta) ? resposta : ((resposta && resposta.data) || []);
                setConversas(lista);
                setErroConversas('');
            })
            .catch(err => {
                setErroConversas(err.message || 'Não foi possível carregar as conversas.');
            })
            .finally(() => setIsLoadingConversas(false));
    };

    useEffect(() => {
        carregarConversas();
    }, []);

    // Se o initialCollectionId mudar por fora (novo clique de Aprovar, ou a
    // pergunta da compra concluída), reseta o selecionado
    useEffect(() => {
        if (initialCollectionId) {
            setSelectedCollectionId(initialCollectionId);
        }
    }, [initialCollectionId]);

    // Carga da conversa inteira. Extraída em função nomeada (e não só dentro
    // do efeito) para o botão "Tentar de novo" poder chamar a mesma lógica
    // sem duplicar nada.
    const carregarMensagens = () => {
        if (!selectedCollectionId) return;
        const coletaAlvo = selectedCollectionId;
        conversaCarregandoRef.current = coletaAlvo;
        setIsLoadingMessages(true);
        setErroMensagens('');

        return fakeApi.getMessages(coletaAlvo)
            .then(resposta => {
                if (conversaCarregandoRef.current !== coletaAlvo) return;
                const lista = resposta.data || [];
                setMessages(lista);
                setRecibosLeitura(resposta.leitura || []);
                setTruncado(!!resposta.truncado);
                ultimoIdRef.current = lista.length > 0 ? lista[lista.length - 1].id : 0;
                // Conversa recém-aberta começa no ritmo rápido do polling.
                delayPollingRef.current = INTERVALO_POLLING_MIN_MS;
                ciclosVaziosRef.current = 0;
            })
            .catch(err => {
                if (conversaCarregandoRef.current !== coletaAlvo) return;
                // Erro de CARGA INICIAL aparece na tela. Diferente do polling
                // (mais abaixo), que falha em silêncio: aqui é o único jeito
                // de o usuário saber que a conversa não abriu.
                setErroMensagens(err.message || 'Não foi possível carregar as mensagens.');
            })
            .finally(() => {
                if (conversaCarregandoRef.current !== coletaAlvo) return;
                setIsLoadingMessages(false);
                // Quem apaga o selo "Novo" e zera o contador é o próprio GET de
                // mensagens, no servidor. Sem recarregar a lista aqui, o aviso
                // continuaria na tela avisando de algo que já foi lido.
                carregarConversas();
            });
    };

    useEffect(() => {
        if (!selectedCollectionId) {
            conversaCarregandoRef.current = null;
            setMessages([]);
            setRecibosLeitura([]);
            setTruncado(false);
            setErroMensagens('');
            setAnexos({});
            setImagemAmpliada(null);
            ultimoIdRef.current = 0;
            return;
        }

        setTermoBusca('');
        setAnexoPendente(null);
        setErroAnexo('');
        setErroEnvio('');
        carregarMensagens();

        // NÃO chamar marcarConversaLida aqui. O GET acima (findByColeta) já
        // registra a leitura antes de ler.
        //
        // A versão anterior chamava os dois, com o comentário de que era
        // "redundante e por isso inofensivo, porque o upsert é idempotente".
        // Idempotente no RESULTADO, sim; ATÔMICO, não. Os dois saíam no mesmo
        // milissegundo, os dois faziam upsert na mesma linha de
        // ConversaLeitura, e quem perdia a corrida batia no índice único e
        // voltava 500 — o "Internal server error" aleatório que o autor viu
        // em 20/09/2026, e que sumia ao clicar em "Tentar de novo" porque aí
        // a linha já existia.
        //
        // O servidor passou a tolerar essa corrida, mas provocá-la de graça
        // seria pedir para o defeito voltar por outro caminho.
    }, [selectedCollectionId]);

    /**
     * POLLING do delta, só com a aba visível, com recuo quando ocioso.
     *
     * LIMPEZA: o retorno do efeito cancela o timeout pendente e remove o
     * listener de visibilidade sempre que a conversa muda ou o componente
     * desmonta. Sem isto, cada troca de conversa deixaria um ciclo de
     * polling zumbi rodando para sempre — dez trocas de conversa virariam
     * dez requisições por ciclo, batendo em conversas que ninguém mais olha.
     */
    useEffect(() => {
        if (!selectedCollectionId) return;
        if (typeof fakeApi.getMensagensNovas !== 'function') return;

        let cancelado = false;

        const ciclo = () => {
            if (cancelado) return;

            // Só com a aba visível. Em segundo plano não gasta requisição —
            // só reagenda para tentar de novo no próximo intervalo.
            if (document.visibilityState !== 'visible') {
                timeoutPollingRef.current = setTimeout(ciclo, delayPollingRef.current);
                return;
            }

            fakeApi.getMensagensNovas(selectedCollectionId, ultimoIdRef.current)
                .then(resposta => {
                    if (cancelado) return;
                    const novas = resposta.data || [];
                    if (resposta.leitura) setRecibosLeitura(resposta.leitura);

                    if (novas.length > 0) {
                        setMessages(anteriores => {
                            // Guarda contra duplicata: se o envio já colocou a
                            // mensagem na lista (a resposta do POST chegou
                            // antes deste ciclo), não duplica o balão.
                            const idsConhecidos = new Set(anteriores.map(m => m.id));
                            const ineditas = novas.filter(m => !idsConhecidos.has(m.id));
                            return ineditas.length > 0 ? [...anteriores, ...ineditas] : anteriores;
                        });
                        ultimoIdRef.current = resposta.ultimoId ?? ultimoIdRef.current;
                        ciclosVaziosRef.current = 0;
                        delayPollingRef.current = INTERVALO_POLLING_MIN_MS;
                        carregarConversas();
                    } else {
                        ciclosVaziosRef.current += 1;
                        if (ciclosVaziosRef.current >= CICLOS_VAZIOS_PARA_RECUAR) {
                            delayPollingRef.current = Math.min(
                                delayPollingRef.current * 2,
                                INTERVALO_POLLING_MAX_MS
                            );
                        }
                    }
                })
                .catch(() => {
                    // FALHA EM SILÊNCIO DE PROPÓSITO: erro de rede aqui não
                    // pode encher a tela de aviso vermelho a cada 5 segundos.
                    // Só a carga inicial (carregarMensagens, acima) mostra
                    // erro — é o único momento em que o usuário está
                    // olhando e esperando uma resposta.
                })
                .finally(() => {
                    if (!cancelado) {
                        timeoutPollingRef.current = setTimeout(ciclo, delayPollingRef.current);
                    }
                });
        };

        cicloPollingRef.current = ciclo;
        timeoutPollingRef.current = setTimeout(ciclo, delayPollingRef.current);

        const aoVisibilidadeMudar = () => {
            if (document.visibilityState !== 'visible') return;

            // "Chame fakeApi.marcarConversaLida(coletaId) quando a aba ficar
            // visível" — é este o sinal. Volta a olhar: reseta o recuo e
            // força um ciclo imediato, em vez de esperar o intervalo
            // alargado que a aba oculta acumulou.
            if (typeof fakeApi.marcarConversaLida === 'function') {
                fakeApi.marcarConversaLida(selectedCollectionId)
                    .then(r => {
                        if (!cancelado && r && r.leitura) setRecibosLeitura(r.leitura);
                    })
                    .catch(() => {});
            }
            clearTimeout(timeoutPollingRef.current);
            delayPollingRef.current = INTERVALO_POLLING_MIN_MS;
            ciclosVaziosRef.current = 0;
            timeoutPollingRef.current = setTimeout(ciclo, 0);
        };
        document.addEventListener('visibilitychange', aoVisibilidadeMudar);

        return () => {
            cancelado = true;
            clearTimeout(timeoutPollingRef.current);
            document.removeEventListener('visibilitychange', aoVisibilidadeMudar);
            cicloPollingRef.current = null;
        };
    }, [selectedCollectionId]);

    // Busca de anexo sob demanda. A CHAVE é uma STRING (ids com anexo ainda
    // sem conteúdo, juntados por vírgula), nunca a lista em si: um array
    // literal como dependência de efeito ganha uma referência nova a cada
    // render mesmo com o mesmo conteúdo, e o efeito entraria em loop. Mesmo
    // padrão de `chavePagamentos`/`chaveDocumentos` em MinhasCompras.jsx.
    const idsAnexoPendente = messages
        .filter(m => m.temAnexo && anexos[m.id] === undefined)
        .map(m => m.id);
    const chaveAnexoPendente = idsAnexoPendente.join(',');

    useEffect(() => {
        if (!chaveAnexoPendente) return;
        if (typeof fakeApi.getAnexoMensagem !== 'function') return;

        let cancelado = false;
        const ids = chaveAnexoPendente.split(',').map(Number);

        ids.forEach(id => {
            fakeApi.getAnexoMensagem(id)
                .then(anexo => {
                    if (cancelado) return;
                    setAnexos(anterior => Object.assign({}, anterior, { [id]: anexo }));
                })
                .catch(() => {
                    if (cancelado) return;
                    setAnexos(anterior => Object.assign({}, anterior, { [id]: null }));
                });
        });

        return () => { cancelado = true; };
    }, [chaveAnexoPendente]);

    const buscando = termoBusca.trim().length > 0;
    const termoNormalizado = termoBusca.trim().toLowerCase();
    const mensagensFiltradas = buscando
        ? messages.filter(m => (m.texto || '').toLowerCase().includes(termoNormalizado))
        : messages;

    // "Enquanto a busca estiver ativa, não role automaticamente para o fim."
    // A chave é uma STRING (contagem + id da última mensagem + se há busca
    // ativa), não o array `messages`: rolar depende de a LISTA ter mudado, e
    // é exatamente isso que esta chave resume num único primitivo.
    const chaveRolagem = `${messages.length}:${messages[messages.length - 1]?.id ?? 0}:${buscando ? '1' : '0'}`;
    useEffect(() => {
        if (buscando) return;
        messagesEndRef.current?.scrollIntoView({ behavior: 'smooth' });
    }, [chaveRolagem]);

    const conversaSelecionada = conversas.find(c => c.coletaId === selectedCollectionId) || null;

    const nomeDasOutrasPartes = (conversa) => {
        const partes = (conversa && conversa.outrasPartes) || [];
        if (partes.length === 0) return `Coleta #${conversa ? conversa.coletaId : ''}`;
        return partes.length > 1
            ? `${partes[0].nomeCompleto} +${partes.length - 1}`
            : partes[0].nomeCompleto;
    };

    const avatarDaConversa = (conversa) => {
        const partes = (conversa && conversa.outrasPartes) || [];
        return partes.length > 0 ? partes[0].avatarUrl : null;
    };

    const previaDaConversa = (conversa) => {
        const ultima = conversa.ultimaMensagem;
        if (!ultima) return 'Nenhuma mensagem ainda';

        if (ultima.tipo === 'sistema') {
            return ROTULO_EVENTO_SISTEMA[ultima.evento] || 'Atualização da transação';
        }

        const minha = ultima.remetenteId === currentUser.id;
        const prefixo = minha ? 'Você: ' : '';
        if (ultima.texto) return `${prefixo}${ultima.texto}`;
        if (ultima.anexoTipo) return `${prefixo}📷 Imagem`;
        return 'Nenhuma mensagem ainda';
    };

    // Conversa de ontem com hora e sem data confunde; conversa de hoje com data
    // completa ocupa espaço à toa.
    const formatMomentoLista = (isoString) => {
        if (!isoString) return '';
        const d = new Date(isoString);
        if (isNaN(d.getTime())) return '';
        const hoje = new Date();
        const mesmoDia = d.getDate() === hoje.getDate() &&
            d.getMonth() === hoje.getMonth() &&
            d.getFullYear() === hoje.getFullYear();
        return mesmoDia
            ? d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })
            : d.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' });
    };

    const formatTime = (isoString) => {
        try {
            const d = new Date(isoString);
            if (isNaN(d.getTime())) return isoString;
            return d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
        } catch (e) {
            return isoString;
        }
    };

    /**
     * RECIBO DE LEITURA, lido a partir de ConversaLeitura via `recibosLeitura`
     * — nunca das colunas `lida`/`lidaEm` de Mensagem. Aquelas duas estão
     * MORTAS no banco (nenhum código escreve nelas) e continuam mortas de
     * propósito: um booleano por mensagem não responde "lida por quem", e a
     * coleta pode ter até três partes.
     *
     * O QUE "VISTO" SIGNIFICA AQUI: uma mensagem MINHA está "visto" quando
     * TODAS as outras partes da coleta já a leram — ou seja, toda linha de
     * `recibosLeitura` tem `ultimaLeituraEm >= mensagem.criadoEm`. Com duas
     * outras partes, uma ter lido e a outra não NÃO é "visto": é "enviado",
     * porque inventar "visto" com metade das partes teria lido seria mentir
     * para quem está perguntando "todo mundo já viu isso?". Quem quiser saber
     * o detalhe por parte lê o `titulo` (atributo HTML title do indicador),
     * que só aparece quando há mais de uma outra parte — com uma só, o ícone
     * de enviado/visto já basta.
     */
    const statusLeituraDaMensagem = (mensagem) => {
        if (recibosLeitura.length === 0) {
            return { estado: 'enviado', titulo: '' };
        }

        const dataMensagem = new Date(mensagem.criadoEm).getTime();
        const vistoPor = recibosLeitura.filter(
            r => r.ultimaLeituraEm && new Date(r.ultimaLeituraEm).getTime() >= dataMensagem
        );
        const todasViram = vistoPor.length === recibosLeitura.length;

        const titulo = recibosLeitura.length > 1
            ? (vistoPor.length > 0 ? `Visto por: ${vistoPor.map(r => r.nome).join(', ')}` : 'Ainda não visto')
            : '';

        return { estado: todasViram ? 'visto' : 'enviado', titulo };
    };

    // Destaca o trecho buscado dentro do texto (critério "busca dentro da
    // conversa"). Escapa o termo antes de virar RegExp: um usuário buscando
    // por "(" ou "*" não pode quebrar a expressão regular.
    const destacarTrecho = (texto, termo) => {
        if (!texto || !termo) return texto;
        const termoEscapado = termo.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        const partes = texto.split(new RegExp(`(${termoEscapado})`, 'gi'));
        if (partes.length === 1) return texto;
        return partes.map((parte, i) =>
            parte.toLowerCase() === termo.toLowerCase()
                ? <mark key={i} className="bg-yellow-300 dark:bg-yellow-500 text-gray-900 rounded px-0.5">{parte}</mark>
                : <React.Fragment key={i}>{parte}</React.Fragment>
        );
    };

    const abrirImagemAmpliada = (src, nome) => setImagemAmpliada({ src, nome });

    // Reduz a imagem ANTES de enviar — o mesmo padrão de `prepararImagem` em
    // MinhasCompras.jsx:121 (canvas, lado máximo 1280, JPEG de qualidade
    // 0.8). Vira anexo como data URL PORQUE NÃO HÁ ARMAZENAMENTO DE ARQUIVO
    // ainda (issue #3, aberta, sem Multer nem bucket): é um compromisso
    // conhecido, seguindo o mesmo precedente já usado para a evidência de
    // entrega (compras.service.ts:1129-1138), não uma decisão nova desta
    // tela. O tipo de saída é sempre 'image/jpeg': o servidor exige que o
    // prefixo da data URL bata exatamente com o tipo declarado, e o canvas só
    // sabe exportar para os formatos que `toDataURL` aceita.
    const prepararAnexo = (arquivo) => {
        setErroAnexo('');
        if (!arquivo) return;
        if (!arquivo.type || arquivo.type.indexOf('image/') !== 0) {
            setErroAnexo('Escolha um arquivo de imagem.');
            return;
        }

        setCarregandoAnexo(true);
        const leitor = new FileReader();
        leitor.onload = () => {
            const img = new Image();
            img.onload = () => {
                const escala = Math.min(1, LADO_MAXIMO_ANEXO / Math.max(img.width, img.height));
                const tela = document.createElement('canvas');
                tela.width = Math.round(img.width * escala);
                tela.height = Math.round(img.height * escala);
                tela.getContext('2d').drawImage(img, 0, 0, tela.width, tela.height);

                // Tenta qualidade 0.8 primeiro; se ainda estourar o teto do
                // servidor (2 MB decodificados), cai para 0.5 antes de
                // desistir. O teto real é sempre conferido de novo no
                // servidor — isto aqui só evita a viagem de rede inútil.
                let dataUrl = tela.toDataURL('image/jpeg', 0.8);
                if (dataUrl.length > LIMITE_ANEXO_CARACTERES_CLIENTE) {
                    dataUrl = tela.toDataURL('image/jpeg', 0.5);
                }
                if (dataUrl.length > LIMITE_ANEXO_CARACTERES_CLIENTE) {
                    setErroAnexo('Imagem muito grande mesmo após reduzir. Tente outra foto.');
                    setCarregandoAnexo(false);
                    return;
                }

                setAnexoPendente({
                    tipo: 'image/jpeg',
                    nome: (arquivo.name || 'imagem.jpg').slice(0, 200),
                    conteudo: dataUrl
                });
                setCarregandoAnexo(false);
            };
            img.onerror = () => {
                setErroAnexo('Não foi possível ler a imagem.');
                setCarregandoAnexo(false);
            };
            img.src = leitor.result;
        };
        leitor.onerror = () => {
            setErroAnexo('Não foi possível ler o arquivo.');
            setCarregandoAnexo(false);
        };
        leitor.readAsDataURL(arquivo);
    };

    const handleSendMessage = (e) => {
        e.preventDefault();
        const texto = newMessageText.trim();
        if ((!texto && !anexoPendente) || !selectedCollectionId || enviando) return;

        setEnviando(true);
        setErroEnvio('');
        const anexoParaEnviar = anexoPendente;

        fakeApi.enviarMensagem(
            selectedCollectionId,
            texto,
            anexoParaEnviar
                ? { tipo: anexoParaEnviar.tipo, nome: anexoParaEnviar.nome, conteudo: anexoParaEnviar.conteudo }
                : null
        )
            .then(novaMensagem => {
                setMessages(anteriores =>
                    anteriores.some(m => m.id === novaMensagem.id) ? anteriores : [...anteriores, novaMensagem]
                );
                ultimoIdRef.current = Math.max(ultimoIdRef.current, novaMensagem.id);

                // A imagem que acabou de ser enviada já está na mão do
                // cliente (é a mesma que foi redimensionada para o envio):
                // preenche o cache do anexo direto, sem esperar a viagem
                // redonda a GET /mensagens/anexo/:id que o efeito de carga
                // sob demanda faria de qualquer forma.
                if (anexoParaEnviar) {
                    setAnexos(anterior => Object.assign({}, anterior, {
                        [novaMensagem.id]: {
                            tipo: novaMensagem.anexoTipo || anexoParaEnviar.tipo,
                            nome: novaMensagem.anexoNome || anexoParaEnviar.nome,
                            conteudo: anexoParaEnviar.conteudo
                        }
                    }));
                }

                setNewMessageText('');
                setAnexoPendente(null);
                setErroAnexo('');

                // "Volte a 5s assim que chegar mensagem ou o usuário enviar
                // uma": reseta o recuo do polling e antecipa o próximo ciclo.
                delayPollingRef.current = INTERVALO_POLLING_MIN_MS;
                ciclosVaziosRef.current = 0;
                if (cicloPollingRef.current) {
                    clearTimeout(timeoutPollingRef.current);
                    timeoutPollingRef.current = setTimeout(cicloPollingRef.current, INTERVALO_POLLING_MIN_MS);
                }

                // A prévia da lista precisa refletir o que acabou de ser dito.
                carregarConversas();
            })
            .catch(err => {
                setErroEnvio(err.message || 'Não foi possível enviar a mensagem.');
            })
            .finally(() => setEnviando(false));
    };

    const renderMensagem = (m) => {
        if (m.tipo === 'sistema') {
            // Mensagem de sistema NÃO é bolha de ninguém: centralizada, cinza,
            // menor, com ícone por evento. Não tem avatar e não conta nem
            // como "minha" nem como "dela" — por isso nem chega a chamar
            // `statusLeituraDaMensagem`, que só faz sentido para quem enviou.
            return (
                <div key={m.id} className="flex justify-center">
                    <div className="flex items-center gap-1.5 bg-gray-200 dark:bg-gray-700 text-gray-600 dark:text-gray-300 text-[11px] px-3 py-1 rounded-full max-w-[85%] text-center">
                        <i className={`fas ${ICONE_EVENTO_SISTEMA[m.evento] || 'fa-info-circle'} shrink-0`}></i>
                        <span>{destacarTrecho(m.texto || ROTULO_EVENTO_SISTEMA[m.evento] || 'Atualização da transação', termoNormalizado)}</span>
                    </div>
                </div>
            );
        }

        const isMe = m.remetenteId === currentUser.id;
        const anexo = m.temAnexo ? anexos[m.id] : undefined;
        const status = isMe ? statusLeituraDaMensagem(m) : null;

        return (
            <div key={m.id} className={`flex ${isMe ? 'justify-end' : 'justify-start'}`}>
                <div className={`max-w-[70%] p-3 rounded-lg shadow-sm ${isMe ? 'bg-green-600 text-white rounded-br-none' : 'bg-white dark:bg-gray-700 text-gray-800 dark:text-gray-100 rounded-bl-none'}`}>
                    {!isMe && (
                        <span className="text-[10px] font-bold text-gray-500 dark:text-gray-400 block mb-1">{m.remetenteNome}</span>
                    )}
                    {m.temAnexo && (
                        <AnexoDaMensagem anexo={anexo} onAmpliar={abrirImagemAmpliada} />
                    )}
                    {m.texto && (
                        <p className={`text-sm break-words ${m.temAnexo ? 'mt-1.5' : ''}`}>
                            {destacarTrecho(m.texto, termoNormalizado)}
                        </p>
                    )}
                    <span className={`text-[10px] mt-1 flex items-center justify-end gap-1 ${isMe ? 'text-green-200' : 'text-gray-400 dark:text-gray-400'}`}>
                        {formatTime(m.criadoEm)}
                        {isMe && status && (
                            <i
                                className={`fas ${status.estado === 'visto' ? 'fa-check-double' : 'fa-check'}`}
                                title={status.titulo}
                            ></i>
                        )}
                    </span>
                </div>
            </div>
        );
    };

    return (
        <>
            <div className="flex flex-col md:flex-row h-full gap-4">
                <Card className="w-full md:w-1/3 flex flex-col h-[70vh] p-0 overflow-hidden">
                    <div className="p-4 border-b dark:border-gray-700 bg-gray-50 dark:bg-gray-900 flex items-center">
                        <i className="fas fa-list mr-2 text-gray-500 dark:text-gray-400"></i>
                        <h3 className="font-bold text-gray-700 dark:text-gray-300">Conversas</h3>
                    </div>
                    <div className="flex-1 overflow-y-auto">
                        {isLoadingConversas ? (
                            <p className="p-4 text-center text-gray-500 dark:text-gray-400 text-sm">Carregando conversas...</p>
                        ) : erroConversas ? (
                            <div className="p-4 text-center text-sm">
                                <p className="text-red-600 dark:text-red-400 mb-2">{erroConversas}</p>
                                <button
                                    onClick={() => { setIsLoadingConversas(true); carregarConversas(); }}
                                    className="text-green-700 dark:text-green-400 font-semibold hover:underline"
                                >
                                    Tentar de novo
                                </button>
                            </div>
                        ) : conversas.length === 0 ? (
                            <p className="p-4 text-center text-gray-500 dark:text-gray-400 text-sm">Nenhuma conversa ainda. Elas aparecem aqui quando você compra, vende ou transporta um resíduo.</p>
                        ) : (
                            conversas.map(conversa => (
                                <div
                                    key={conversa.coletaId}
                                    onClick={() => setSelectedCollectionId(conversa.coletaId)}
                                    className={`p-4 border-b dark:border-gray-700 cursor-pointer hover:bg-gray-100 dark:hover:bg-gray-700 ${selectedCollectionId === conversa.coletaId ? 'bg-green-50 dark:bg-green-900/30 border-l-4 border-l-green-500' : ''}`}
                                >
                                    <div className="flex items-start justify-between gap-2">
                                        <div className="font-semibold text-gray-800 dark:text-gray-100 flex items-center gap-2 min-w-0">
                                            <span className="truncate">{nomeDasOutrasPartes(conversa)}</span>
                                            {conversa.novo && (
                                                <span className="shrink-0 bg-green-600 text-white px-1.5 py-0.5 rounded text-[10px] font-bold">Novo</span>
                                            )}
                                        </div>
                                        <div className="flex items-center gap-2 shrink-0">
                                            <span className="text-[10px] text-gray-400 dark:text-gray-400">
                                                {formatMomentoLista(conversa.ultimaMensagem && conversa.ultimaMensagem.criadoEm)}
                                            </span>
                                            {conversa.naoLidas > 0 && (
                                                <span className="bg-red-500 text-white min-w-[20px] h-5 px-1.5 rounded-full text-[10px] font-bold flex items-center justify-center">
                                                    {conversa.naoLidas > 99 ? '99+' : conversa.naoLidas}
                                                </span>
                                            )}
                                        </div>
                                    </div>

                                    <div className="text-xs text-gray-600 dark:text-gray-300 mt-1 flex items-center gap-2 min-w-0">
                                        <span className={`shrink-0 px-1.5 py-0.5 rounded text-[10px] font-bold ${ESTILO_PAPEL_CONVERSA[conversa.papel] || ESTILO_PAPEL_CONVERSA.participante}`}>
                                            {ROTULO_PAPEL_CONVERSA[conversa.papel] || conversa.papel}
                                        </span>
                                        <span className="truncate">{conversa.resumoMaterial}</span>
                                    </div>

                                    <p className={`text-xs mt-1 truncate ${conversa.naoLidas > 0 ? 'text-gray-800 dark:text-gray-100 font-medium' : 'text-gray-500 dark:text-gray-400'}`}>
                                        {previaDaConversa(conversa)}
                                    </p>

                                    <div className="text-[10px] text-gray-400 dark:text-gray-400 mt-1">
                                        Coleta #{conversa.coletaId} · {ROTULO_STATUS_CONVERSA[conversa.statusColeta] || conversa.statusColeta}
                                    </div>
                                </div>
                            ))
                        )}
                    </div>
                </Card>

                <Card className="w-full md:w-2/3 flex flex-col h-[70vh] p-0 overflow-hidden relative">
                    {!selectedCollectionId ? (
                        <div className="flex-1 flex flex-col items-center justify-center text-gray-400 dark:text-gray-500">
                            <i className="fas fa-comments text-5xl mb-4"></i>
                            <p>Selecione uma conversa para começar</p>
                        </div>
                    ) : (
                        <>
                            <div className="p-4 border-b dark:border-gray-700 flex justify-between items-center bg-gray-50 dark:bg-gray-900">
                                <div className="flex items-center min-w-0">
                                    <div className="w-10 h-10 rounded-full bg-gray-300 dark:bg-gray-600 flex items-center justify-center mr-3 overflow-hidden shrink-0">
                                        {avatarDaConversa(conversaSelecionada) ? (
                                            <img src={avatarDaConversa(conversaSelecionada)} alt="" className="w-full h-full object-cover" />
                                        ) : (
                                            <i className="fas fa-user text-white"></i>
                                        )}
                                    </div>
                                    <div className="min-w-0">
                                        <h3 className="font-bold text-gray-800 dark:text-gray-100 text-lg leading-tight truncate">
                                            {conversaSelecionada ? nomeDasOutrasPartes(conversaSelecionada) : `Coleta #${selectedCollectionId}`}
                                        </h3>
                                        <p className="text-xs text-gray-500 dark:text-gray-400 truncate">
                                            Coleta #{selectedCollectionId}
                                            {conversaSelecionada ? ` · ${conversaSelecionada.resumoMaterial}` : ''}
                                        </p>
                                    </div>
                                </div>
                                {conversaSelecionada && conversaSelecionada.statusColeta && (
                                    <StatusBadge status={ROTULO_STATUS_CONVERSA[conversaSelecionada.statusColeta] || conversaSelecionada.statusColeta} />
                                )}
                            </div>

                            {truncado && (
                                <div className="px-4 py-1 bg-amber-50 dark:bg-amber-900/30 text-amber-700 dark:text-amber-300 text-[11px] text-center border-b dark:border-gray-700 shrink-0">
                                    Mostrando só as mensagens mais recentes desta conversa.
                                </div>
                            )}

                            <div className="px-4 py-2 border-b dark:border-gray-700 bg-white dark:bg-gray-800 flex items-center gap-2 shrink-0">
                                <i className="fas fa-search text-gray-400 dark:text-gray-400 text-sm"></i>
                                <input
                                    type="text"
                                    value={termoBusca}
                                    onChange={(e) => setTermoBusca(e.target.value)}
                                    placeholder="Buscar nesta conversa..."
                                    className="flex-1 text-sm outline-none bg-transparent min-w-0 text-gray-800 dark:text-gray-100"
                                />
                                {buscando && (
                                    <>
                                        <span className="text-xs text-gray-500 dark:text-gray-400 shrink-0 whitespace-nowrap">
                                            {mensagensFiltradas.length} {mensagensFiltradas.length === 1 ? 'resultado' : 'resultados'}
                                        </span>
                                        <button
                                            type="button"
                                            onClick={() => setTermoBusca('')}
                                            className="text-gray-400 dark:text-gray-400 hover:text-gray-600 dark:hover:text-gray-200 shrink-0"
                                            title="Limpar busca"
                                        >
                                            <i className="fas fa-times"></i>
                                        </button>
                                    </>
                                )}
                            </div>

                            <div className="flex-1 p-4 overflow-y-auto bg-gray-100 dark:bg-gray-900 flex flex-col space-y-2">
                                {isLoadingMessages ? (
                                    <p className="text-center text-gray-500 dark:text-gray-400">Carregando...</p>
                                ) : erroMensagens ? (
                                    <div className="text-center text-sm">
                                        <p className="text-red-600 dark:text-red-400 mb-2">{erroMensagens}</p>
                                        <button onClick={carregarMensagens} className="text-green-700 dark:text-green-400 font-semibold hover:underline">
                                            Tentar de novo
                                        </button>
                                    </div>
                                ) : mensagensFiltradas.length === 0 ? (
                                    <p className="text-center text-gray-500 dark:text-gray-400 text-sm">
                                        {buscando ? 'Nenhuma mensagem encontrada.' : 'Envie uma mensagem para iniciar o chat.'}
                                    </p>
                                ) : (
                                    mensagensFiltradas.map(m => renderMensagem(m))
                                )}
                                <div ref={messagesEndRef} />
                            </div>

                            <div className="p-3 bg-white dark:bg-gray-800 border-t dark:border-gray-700">
                                {(anexoPendente || carregandoAnexo) && (
                                    <div className="flex items-center gap-2 mb-2">
                                        {carregandoAnexo ? (
                                            <span className="text-xs text-gray-500 dark:text-gray-400">Preparando imagem...</span>
                                        ) : (
                                            <>
                                                <img
                                                    src={anexoPendente.conteudo}
                                                    alt="Prévia do anexo"
                                                    className="w-14 h-14 object-cover rounded border dark:border-gray-600"
                                                />
                                                <button
                                                    type="button"
                                                    onClick={() => setAnexoPendente(null)}
                                                    className="text-xs text-red-600 dark:text-red-400 hover:underline"
                                                >
                                                    Remover
                                                </button>
                                            </>
                                        )}
                                    </div>
                                )}
                                {erroAnexo && <p className="text-xs text-red-600 dark:text-red-400 mb-2">{erroAnexo}</p>}
                                {erroEnvio && <p className="text-xs text-red-600 dark:text-red-400 mb-2">{erroEnvio}</p>}

                                <form onSubmit={handleSendMessage} className="flex gap-2 items-center">
                                    <input
                                        type="file"
                                        accept="image/jpeg,image/png,image/webp"
                                        ref={inputArquivoRef}
                                        className="hidden"
                                        onChange={(e) => {
                                            prepararAnexo(e.target.files && e.target.files[0]);
                                            e.target.value = '';
                                        }}
                                    />
                                    <button
                                        type="button"
                                        onClick={() => inputArquivoRef.current && inputArquivoRef.current.click()}
                                        disabled={carregandoAnexo}
                                        className="w-10 h-10 rounded-full flex items-center justify-center text-gray-500 dark:text-gray-400 hover:bg-gray-100 dark:hover:bg-gray-700 transition shrink-0 disabled:opacity-50"
                                        title="Anexar imagem"
                                    >
                                        <i className="fas fa-paperclip"></i>
                                    </button>
                                    <input
                                        type="text"
                                        className="flex-1 px-4 py-2 border dark:border-gray-600 rounded-full focus:outline-none focus:border-green-500 bg-gray-50 dark:bg-gray-900 text-gray-800 dark:text-gray-100 text-sm min-w-0"
                                        placeholder="Escreva sua mensagem..."
                                        value={newMessageText}
                                        onChange={(e) => setNewMessageText(e.target.value)}
                                    />
                                    <button
                                        type="submit"
                                        className="bg-green-600 text-white w-10 h-10 rounded-full flex items-center justify-center hover:bg-green-700 transition disabled:bg-gray-300 dark:disabled:bg-gray-600 shrink-0"
                                        disabled={enviando || (!newMessageText.trim() && !anexoPendente)}
                                    >
                                        <i className={`fas ${enviando ? 'fa-spinner fa-spin' : 'fa-paper-plane'}`}></i>
                                    </button>
                                </form>
                            </div>
                        </>
                    )}
                </Card>
            </div>

            {imagemAmpliada && (
                <div
                    className="fixed inset-0 bg-black bg-opacity-80 flex items-center justify-center z-50 p-4"
                    onClick={() => setImagemAmpliada(null)}
                >
                    <img
                        src={imagemAmpliada.src}
                        alt={imagemAmpliada.nome || 'imagem ampliada'}
                        className="max-w-[90vw] max-h-[90vh] rounded shadow-2xl"
                    />
                    <button
                        type="button"
                        onClick={() => setImagemAmpliada(null)}
                        className="absolute top-4 right-4 text-white text-2xl w-10 h-10 flex items-center justify-center"
                        title="Fechar"
                    >
                        <i className="fas fa-times"></i>
                    </button>
                </div>
            )}
        </>
    );
};
