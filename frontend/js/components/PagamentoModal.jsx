// ===================================================================
// PAGAMENTO — cobrança do comprador
// ===================================================================
//
// A tela só pode afirmar o que sabe. Quem diz se o dinheiro é de verdade é o
// servidor, no campo `simulado`, e existem TRÊS respostas possíveis, não duas:
// simulado, real e desconhecido. Enquanto houve um texto fixo de "SIMULAÇÃO"
// como reserva, a tela afirmava simulação sem ter confirmado nada — e no dia do
// provedor real ela continuaria afirmando isso sobre dinheiro de verdade. Os
// dois lados dessa mentira são ruins, então o desconhecido virou um estado
// próprio: a tela não afirma nada e BLOQUEIA o pagamento até confirmar.
//
// Bloquear parece severo, e é de propósito: deixar alguém pagar sem saber se o
// dinheiro é real é pior do que fazer a pessoa clicar em "tentar de novo".
//
// Não existe campo para digitar número de cartão, e isso não é simplificação:
// aceitar dígitos de cartão real numa tela sem PCI-DSS seria irresponsável, e
// guardá-los, ilegal. O que a tela oferece é o catálogo de cartões de teste que
// o próprio servidor publica.
//
// Nenhum valor é calculado aqui. Todos os números vêm do servidor, que faz a
// conta em centavos inteiros. A tela só formata.
const PagamentoModal = ({ isOpen, coletaId, compra, resumo, onClose, onPago }) => {
    const [provedor, setProvedor] = useState(null);
    // Separado do `provedor` de propósito: `null` sozinho não distingue "ainda
    // não consultei" de "consultei e falhou", e é justamente essa diferença que
    // decide se a tela pode afirmar alguma coisa.
    const [erroProvedor, setErroProvedor] = useState('');
    const [pagamento, setPagamento] = useState(null);
    const [metodo, setMetodo] = useState(null);
    const [parcelas, setParcelas] = useState(1);
    const [cartaoEscolhido, setCartaoEscolhido] = useState(null);
    const [carregando, setCarregando] = useState(false);
    const [processando, setProcessando] = useState(false);
    const [erro, setErro] = useState('');
    const [copiado, setCopiado] = useState(false);

    // Só formata o que o servidor mandou. Qualquer conta de dinheiro é do
    // backend, que trabalha em centavos inteiros.
    const emReais = (valor) => {
        if (valor === null || valor === undefined || valor === '') return null;
        const n = Number(valor);
        if (!isFinite(n)) return null;
        return 'R$ ' + n.toFixed(2).replace('.', ',');
    };

    // Chamada tolerante à camada de API. O front não tem build: o navegador
    // pode estar com uma versão antiga de api.js em cache, e nesse caso o modal
    // mostra o erro em vez de derrubar a tela inteira.
    const chamar = (nome, ...args) => {
        if (!fakeApi || typeof fakeApi[nome] !== 'function') {
            return Promise.reject(new Error('Recurso de pagamento indisponível nesta versão. Recarregue a página.'));
        }
        return fakeApi[nome].apply(fakeApi, args);
    };

    const limpar = () => {
        setPagamento(null);
        setMetodo(null);
        setParcelas(1);
        setCartaoEscolhido(null);
        setErro('');
        setErroProvedor('');
        setCopiado(false);
    };

    // Botão de "tentar de novo" da faixa: refaz só a consulta do provedor, que é
    // o que está faltando. Recarregar a cobrança junto derrubaria um Pix já
    // gerado da tela sem necessidade nenhuma.
    const reconsultarProvedor = () => {
        setErroProvedor('');
        setCarregando(true);
        chamar('getProvedorPagamento')
            .then(p => { setProvedor(p); setErroProvedor(''); })
            .catch(err => {
                setProvedor(null);
                setErroProvedor(err.message || 'A consulta ao provedor não respondeu.');
            })
            .finally(() => setCarregando(false));
    };

    useEffect(() => {
        if (!isOpen) return;
        limpar();

        let cancelado = false;
        setCarregando(true);

        // O aviso e a marca de simulação vêm do servidor de propósito: a mesma
        // rota pública que qualquer pessoa consulta para saber qual provedor
        // está ligado é a que abastece esta faixa. Assim tela e dado não
        // divergem — e quando ela falha, a tela assume que não sabe.
        const buscaProvedor = chamar('getProvedorPagamento')
            .then(p => { if (!cancelado) { setProvedor(p); setErroProvedor(''); } })
            .catch(err => {
                if (cancelado) return;
                setProvedor(null);
                setErroProvedor(err.message || 'A consulta ao provedor não respondeu.');
            });

        // Cobrança já aberta é retomada em vez de duplicada: um Pix gerado e
        // não pago continua valendo, e criar outro deixaria dois em aberto.
        const buscaPagamento = chamar('getPagamento', coletaId)
            .then(resposta => {
                // A rota pode devolver a cobranca solta ou embrulhada; e o mesmo
                // registro nos dois casos.
                const registro = resposta && (resposta.pagamento || resposta);
                if (cancelado || !registro || !registro.id) return;
                setPagamento(registro);
                if (registro.meio) setMetodo(registro.meio);
            })
            .catch(() => {});

        Promise.all([buscaProvedor, buscaPagamento]).then(() => {
            if (!cancelado) setCarregando(false);
        });

        return () => { cancelado = true; };
    }, [isOpen, coletaId]);

    if (!isOpen) return null;

    // Só é resposta quando é booleano. Campo ausente é campo que não respondeu,
    // e não pode virar `false` por conta do JavaScript.
    const marcaDeSimulacao = (origem) =>
        origem && typeof origem.simulado === 'boolean' ? origem.simulado : null;

    // A cobrança já aberta vem na frente do catálogo: ela guarda a marca do
    // provedor que a criou, e é esse provedor que está cobrando este dinheiro.
    // Se alguém trocar o provedor com um Pix em aberto, o catálogo passa a
    // falar da próxima cobrança, não desta.
    const simuladoDoPagamento = marcaDeSimulacao(pagamento);
    const eSimulado = simuladoDoPagamento !== null
        ? simuladoDoPagamento
        : marcaDeSimulacao(provedor);
    // Nem simulado nem real: a tela não sabe, e por isso não afirma nem cobra.
    const provedorDesconhecido = eSimulado === null;

    // Sufixo dos rótulos. Enquanto ele era fixo, "(simulação)" aparecia até em
    // tela que não tinha confirmado nada.
    const sufixoSimulacao = eSimulado === true ? ' (simulação)' : '';

    const avisoSimulacao = (provedor && (provedor.aviso || provedor.mensagem)) ||
        (pagamento && pagamento.aviso) ||
        'Nenhum pagamento real é processado e nenhum dinheiro é movimentado.';
    const nomeProvedor = (pagamento && pagamento.provedor) ||
        (provedor && (provedor.provedor || provedor.nome)) || '';

    // Nomes diferentes para a mesma lista dependendo de como o servidor a
    // publica; a tela não pode inventar cartão nenhum por conta própria.
    const cartoesTeste = (provedor && (provedor.cartoesTeste || provedor.cartoes_teste || provedor.cartoes)) || [];
    const parcelasMaximas = (provedor && (provedor.parcelasMaximas || provedor.maxParcelas)) || 12;

    // O pagamento recém-criado é a fonte mais confiável dos valores; antes dele
    // vale o resumo que a definição de logística devolveu. O primeiro campo
    // presente ganha — o mesmo número chega com nome diferente conforme a
    // origem da resposta.
    const primeiroDefinido = (candidatos) => {
        for (let i = 0; i < candidatos.length; i++) {
            if (candidatos[i] !== null && candidatos[i] !== undefined) return candidatos[i];
        }
        return null;
    };
    const p = pagamento || {};
    const r = resumo || {};
    const valorMaterial = primeiroDefinido([p.valorMaterial, p.valor_material, r.valorMaterial, r.valor_material]);
    const valorFrete = primeiroDefinido([p.valorFrete, p.freteCobrado, r.freteCobrado, r.valorFrete]);
    const taxaComprador = primeiroDefinido([p.taxaComprador, p.comissaoComprador, r.comissaoComprador, r.taxaComprador]);
    const valorTotal = primeiroDefinido([p.valorTotal, p.valor_total, r.totalComprador, r.valorTotal]);

    const codigoPix = pagamento && (pagamento.pixCopiaECola || pagamento.copiaECola || pagamento.codigoPix);
    const motivoRecusa = pagamento && (pagamento.motivoRecusa || pagamento.motivo || pagamento.mensagem);

    // O campo da maquina de estados do pagamento chama `situacao`.
    const situacao = pagamento ? (pagamento.situacao || pagamento.status) : null;
    const estaPago = situacao === 'em_custodia' || situacao === 'liberado';
    const foiRecusado = situacao === 'recusado';
    const expirou = situacao === 'expirado';
    // O que separa uma cobrança aguardando Pix de uma cobrança sem resposta é a
    // existência do copia e cola, não o nome do método: cartão nunca gera
    // código. Cartão parado em "aguardando" é o cartão de teste "sem resposta"
    // do catálogo, e isso não é recusa — o comprador precisa de saída.
    const aguardandoPix = situacao === 'aguardando' && !!codigoPix;
    const semResposta = situacao === 'aguardando' && !codigoPix;

    const copiarCodigo = () => {
        if (!codigoPix) return;
        // A área de transferência moderna é bloqueada fora de contexto seguro, e
        // este front roda também em file:// durante a apresentação. O textarea
        // escondido é o caminho que funciona nos dois casos.
        const tentativaAntiga = () => {
            const campo = document.createElement('textarea');
            campo.value = codigoPix;
            campo.style.position = 'fixed';
            campo.style.opacity = '0';
            document.body.appendChild(campo);
            campo.select();
            try { document.execCommand('copy'); } catch (e) {}
            document.body.removeChild(campo);
        };

        if (navigator.clipboard && navigator.clipboard.writeText) {
            navigator.clipboard.writeText(codigoPix).catch(tentativaAntiga);
        } else {
            tentativaAntiga();
        }
        setCopiado(true);
        window.setTimeout(() => setCopiado(false), 2500);
    };

    const avisarPago = (registro) => {
        // A marca sai da cobrança que acabou de ser confirmada, e não do estado
        // da tela: é ela que sabe quem processou este dinheiro, e um aviso fixo
        // de "(simulação)" viraria mentira no dia do provedor real.
        const marca = marcaDeSimulacao(registro);
        window.showToast && window.showToast({
            type: 'success',
            title: 'Pagamento confirmado' + (marca === true ? ' (simulação)' : ''),
            message: 'O valor ficou em custódia. O transporte já pode seguir.',
        });
        if (onPago) onPago(registro);
    };

    const cobrar = async () => {
        setErro('');
        if (!metodo) return;
        if (metodo !== 'pix' && !cartaoEscolhido) {
            setErro('Escolha um dos cartões de teste.');
            return;
        }

        setProcessando(true);
        try {
            const opcoes = {};
            if (metodo !== 'pix') {
                opcoes.cartaoTeste = cartaoEscolhido;
                if (metodo === 'credito') opcoes.parcelas = parcelas;
            }
            const resposta = await chamar('criarPagamento', coletaId, metodo, opcoes);
            const registro = (resposta && (resposta.pagamento || resposta)) || null;
            setPagamento(registro);
            const situacaoNova = registro && (registro.situacao || registro.status);
            if (situacaoNova === 'em_custodia' || situacaoNova === 'liberado') {
                avisarPago(registro);
            }
        } catch (err) {
            setErro(err.message || 'Não foi possível iniciar a cobrança.');
        } finally {
            setProcessando(false);
        }
    };

    // O cenario vai explicito porque o provedor simulado tambem sabe recusar, e
    // a apresentacao precisa conseguir mostrar os dois caminhos do Pix.
    const confirmarPix = async (cenario) => {
        setErro('');
        setProcessando(true);
        try {
            const resposta = await chamar('confirmarPagamentoSimulado', pagamento.id, cenario);
            const registro = (resposta && (resposta.pagamento || resposta)) || null;
            setPagamento(registro);
            const situacaoNova = registro && (registro.situacao || registro.status);
            if (situacaoNova === 'em_custodia' || situacaoNova === 'liberado') avisarPago(registro);
        } catch (err) {
            setErro(err.message || 'Não foi possível confirmar o pagamento.');
        } finally {
            setProcessando(false);
        }
    };

    // Trocar de meio de pagamento com uma cobrança ainda em aberto deixaria duas
    // esperando no servidor. Cancela a anterior antes de recomeçar.
    const escolherOutroMeio = async () => {
        setErro('');
        if (pagamento && (pagamento.situacao || pagamento.status) === 'aguardando') {
            setProcessando(true);
            try {
                await chamar('cancelarPagamento', pagamento.id);
            } catch (err) {
                setErro(err.message || 'Não foi possível cancelar a cobrança anterior.');
                setProcessando(false);
                return;
            }
            setProcessando(false);
        }
        setPagamento(null);
        setMetodo(null);
        setCartaoEscolhido(null);
        setParcelas(1);
        setCopiado(false);
    };

    const catalogoMeios = [
        { chave: 'pix', icone: 'fa-qrcode', titulo: 'Pix', desc: 'Código copia e cola' },
        { chave: 'credito', icone: 'fa-credit-card', titulo: 'Cartão de crédito', desc: 'Aceita parcelamento' },
        { chave: 'debito', icone: 'fa-money-check', titulo: 'Cartão de débito', desc: 'À vista' },
    ];
    // Quem diz o que aceita e o provedor. Oferecer um meio que ele nao atende
    // seria prometer na tela o que o servidor vai recusar.
    const meiosDoProvedor = (provedor && provedor.meios) || ['pix', 'credito', 'debito'];
    const meiosVisiveis = catalogoMeios.filter(m => meiosDoProvedor.indexOf(m.chave) >= 0);

    // O percentual do rótulo é a TAXA CONTRATADA, não a divisão do valor
    // cobrado pela base.
    //
    // A versão anterior dividia, para que o rótulo nunca discordasse do que
    // foi cobrado. A intenção era boa e o efeito foi o contrário: numa compra
    // de R$ 1,50, o 1% dá 1,5 centavo, arredonda para R$ 0,02, e a divisão
    // devolve 1,33% — a tela anunciava "Taxa da plataforma (1,3%)" para uma
    // taxa de 1%. O autor viu isso em 20/09/2026 e leu, com razão, como
    // cobrança errada.
    //
    // A cobrança estava certa: R$ 0,02 é o arredondamento correto de 1% de
    // R$ 1,50. Quem mentia era o rótulo derivado. Em valor pequeno o
    // arredondamento domina a fração, e nenhum arredondamento de exibição
    // conserta isso — 1 centavo em 1,50 já é 0,67 ponto percentual.
    //
    // Então o rótulo passa a dizer a taxa, e a linha ao lado diz o valor. Os
    // dois juntos são verdade, e o usuário confere um contra o outro.
    const TAXA_PLATAFORMA_TEXTO = '1%';

    const linhaResumo = (rotulo, valor, destaque) => {
        const texto = emReais(valor);
        if (texto === null) return null;
        return (
            <div className={`flex justify-between ${destaque ? 'text-base font-bold text-gray-900 dark:text-gray-100 pt-2 border-t' : 'text-sm text-gray-600 dark:text-gray-300'}`}>
                <span>{rotulo}</span>
                <span>{texto}</span>
            </div>
        );
    };

    return (
        <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-50 p-4">
            <div className="bg-white dark:bg-gray-800 rounded-xl max-w-lg w-full max-h-[88vh] overflow-y-auto">

                {/* Faixa do topo: três estados, porque são três as respostas
                    possíveis do servidor. Ela nunca fecha e nunca sai da
                    rolagem — o que ela diz é que muda, conforme o que se sabe. */}

                {/* Confirmado que é simulação: a advertência de que nenhum
                    dinheiro se move não pode sumir da vista em momento nenhum. */}
                {eSimulado === true && (
                    <div className="sticky top-0 z-10 bg-amber-400 text-amber-950 px-5 py-3 border-b-2 border-amber-600">
                        <p className="font-bold text-sm flex items-center gap-2">
                            <i className="fas fa-triangle-exclamation"></i>
                            AMBIENTE DE SIMULAÇÃO
                        </p>
                        <p className="text-xs mt-1 leading-snug">{avisoSimulacao}</p>
                        {nomeProvedor && (
                            <p className="text-xs mt-1 opacity-80">Provedor ativo: <strong>{nomeProvedor}</strong></p>
                        )}
                    </div>
                )}

                {/* Confirmado que é dinheiro de verdade: nada de faixa de
                    simulação. Só o nome de quem processa, que é informação e
                    não advertência. */}
                {eSimulado === false && nomeProvedor && (
                    <div className="sticky top-0 z-10 bg-gray-100 dark:bg-gray-800 text-gray-700 dark:text-gray-300 px-5 py-2 border-b">
                        <p className="text-xs">Pagamento processado por <strong>{nomeProvedor}</strong>.</p>
                    </div>
                )}

                {/* Não se sabe. A tela não afirma nem "simulação" nem "real": as
                    duas afirmações seriam invenção. Enquanto a consulta está em
                    curso não aparece faixa nenhuma — dizer que falhou antes de
                    ter falhado também seria afirmar o que não se sabe. */}
                {provedorDesconhecido && !carregando && (
                    <div className="sticky top-0 z-10 bg-red-600 text-white px-5 py-3 border-b-2 border-red-800">
                        <p className="font-bold text-sm flex items-center gap-2">
                            <i className="fas fa-circle-question"></i>
                            Não foi possível confirmar o provedor de pagamento
                        </p>
                        <p className="text-xs mt-1 leading-snug">
                            Enquanto isso não for confirmado, esta tela não tem como dizer se o
                            dinheiro é de verdade.
                        </p>
                    </div>
                )}

                <div className="p-6">
                    <div className="flex justify-between items-start mb-1">
                        <h3 className="text-xl font-bold text-gray-800 dark:text-gray-100">Pagamento da compra</h3>
                        <button onClick={onClose} className="text-gray-400 dark:text-gray-500 hover:text-gray-600 text-2xl leading-none">&times;</button>
                    </div>
                    {compra && (
                        <p className="text-sm text-gray-500 dark:text-gray-400 mb-4">{compra.empresa} — {compra.address}</p>
                    )}

                    {/* Resumo do valor. Os números são os que o servidor devolveu. */}
                    <div className="bg-gray-50 dark:bg-gray-900 rounded-lg p-4 space-y-1 mb-5">
                        {linhaResumo('Material', valorMaterial)}
                        {/* Na retirada não há frete: linha zerada só confundiria. */}
                        {linhaResumo('Frete', Number(valorFrete) > 0 ? valorFrete : null)}
                        {linhaResumo('Taxa da plataforma (' + TAXA_PLATAFORMA_TEXTO + ' do material)', taxaComprador)}
                        {linhaResumo('Total a pagar', valorTotal, true)}
                        {emReais(valorTotal) === null && (
                            <p className="text-sm text-gray-500 dark:text-gray-400">Os valores aparecem quando a cobrança é aberta.</p>
                        )}
                    </div>

                    {erro && (
                        <div className="bg-red-100 dark:bg-red-900 text-red-700 dark:text-red-300 p-3 rounded-lg mb-4 text-sm">{erro}</div>
                    )}

                    {carregando && (
                        <p className="text-sm text-gray-500 dark:text-gray-400 py-4">Carregando...</p>
                    )}

                    {/* Bloqueio por provedor não confirmado. Vem antes de tudo e
                        substitui qualquer caminho de pagar: enquanto a tela não
                        souber se o dinheiro é real, não é ela que vai deixar
                        alguém descobrir pagando. O único botão é o de tentar de
                        novo, porque um clique a mais custa menos do que uma
                        cobrança feita às cegas.

                        A cobrança já paga escapa do bloqueio porque ali não há
                        mais nada a cobrar — é recibo, não decisão. */}
                    {!carregando && provedorDesconhecido && !estaPago && (
                        <div className="space-y-4">
                            <div className="bg-red-50 dark:bg-red-950 border border-red-200 dark:border-red-800 rounded-lg p-4">
                                <p className="font-semibold text-red-800 dark:text-red-300 text-sm">
                                    <i className="fas fa-circle-question mr-1"></i> Pagamento bloqueado
                                </p>
                                <p className="text-sm text-red-700 dark:text-red-300 mt-1">
                                    Não foi possível confirmar o provedor de pagamento, e por isso não
                                    dá para saber se esta cobrança movimenta dinheiro de verdade.
                                    Pagar sem essa confirmação seria descobrir depois.
                                </p>
                                {erroProvedor && (
                                    <p className="text-xs text-red-600 dark:text-red-400 mt-2">{erroProvedor}</p>
                                )}
                            </div>
                            <button onClick={reconsultarProvedor} disabled={carregando}
                                className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                                <i className="fas fa-rotate-right mr-1"></i> Tentar de novo
                            </button>
                        </div>
                    )}

                    {!carregando && estaPago && (
                        <div className="text-center py-6">
                            <i className="fas fa-circle-check text-green-600 text-4xl mb-3"></i>
                            <p className="font-semibold text-gray-800 dark:text-gray-100">Pagamento confirmado{sufixoSimulacao}</p>
                            <p className="text-sm text-gray-600 dark:text-gray-300 mt-1">
                                O valor fica em custódia até você confirmar o recebimento do material.
                            </p>
                            <button onClick={onClose}
                                className="mt-5 px-5 py-2.5 bg-green-600 text-white text-sm font-semibold rounded-lg hover:bg-green-700">
                                Fechar
                            </button>
                        </div>
                    )}

                    {/* Recusa não é erro de tela: o comprador vê o motivo e
                        continua no fluxo com outro meio de pagamento. */}
                    {!carregando && !provedorDesconhecido && foiRecusado && (
                        <div className="space-y-4">
                            <div className="bg-red-50 dark:bg-red-950 border border-red-200 dark:border-red-800 rounded-lg p-4">
                                <p className="font-semibold text-red-800 dark:text-red-300 text-sm">
                                    <i className="fas fa-circle-xmark mr-1"></i> Pagamento recusado
                                </p>
                                <p className="text-sm text-red-700 dark:text-red-300 mt-1">
                                    {motivoRecusa || 'O provedor recusou a cobrança.'}
                                </p>
                            </div>
                            <button onClick={escolherOutroMeio} disabled={processando}
                                className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                                Tentar outro meio de pagamento
                            </button>
                        </div>
                    )}

                    {!carregando && !provedorDesconhecido && semResposta && (
                        <div className="space-y-4">
                            <div className="bg-yellow-50 dark:bg-yellow-950 border border-yellow-200 dark:border-yellow-800 rounded-lg p-4">
                                <p className="font-semibold text-yellow-800 dark:text-yellow-300 text-sm">
                                    <i className="fas fa-hourglass-half mr-1"></i> O provedor não respondeu
                                </p>
                                <p className="text-sm text-yellow-800 dark:text-yellow-300 mt-1">
                                    A cobrança ficou sem resposta. Você pode tentar outro meio de pagamento.
                                </p>
                            </div>
                            <button onClick={escolherOutroMeio} disabled={processando}
                                className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                                Tentar outro meio de pagamento
                            </button>
                        </div>
                    )}

                    {/* Pix já gerado. No provedor simulado o código é
                        propositalmente inválido e começa com SIMULACAO-, para
                        que nenhum aplicativo de banco o reconheça — mas isso é
                        característica daquele provedor, e não do Pix: quem diz
                        qual dos dois textos vale é a marca que veio do servidor. */}
                    {!carregando && !provedorDesconhecido && aguardandoPix && (
                        <div className="space-y-4">
                            <p className="text-sm text-gray-700 dark:text-gray-300">
                                {eSimulado
                                    ? 'Copie o código abaixo. Ele é um código de simulação e nenhum banco o reconhece.'
                                    : 'Copie o código abaixo e pague no aplicativo do seu banco.'}
                            </p>
                            <div className="bg-gray-100 dark:bg-gray-800 border rounded-lg p-3">
                                <p className="text-xs font-mono text-gray-700 dark:text-gray-300 break-all">{codigoPix}</p>
                            </div>
                            <button onClick={copiarCodigo}
                                className="w-full py-2.5 border border-green-600 text-green-700 dark:text-green-300 font-semibold rounded-lg hover:bg-green-50">
                                <i className="fas fa-copy mr-1"></i> {copiado ? 'Código copiado' : 'Copiar código'}
                            </button>
                            {/* Fechar o ciclo do Pix pela tela só existe porque
                                não há banco avisando na simulação. Com provedor
                                real quem avisa é o webhook dele, e um botão que
                                declara pago o que ninguém pagou não pode nem
                                aparecer. */}
                            {eSimulado === true && (
                                <>
                                    <button onClick={() => confirmarPix('aprovado')} disabled={processando}
                                        className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                                        {processando ? 'Confirmando...' : 'Confirmar pagamento (simulação)'}
                                    </button>
                                    <button onClick={() => confirmarPix('recusado')} disabled={processando}
                                        className="w-full py-2 text-sm text-gray-500 dark:text-gray-400 hover:text-gray-700 underline">
                                        Simular recusa do banco
                                    </button>
                                </>
                            )}
                            {eSimulado === false && (
                                <p className="text-xs text-gray-500 dark:text-gray-400 text-center">
                                    Depois de pagar no aplicativo do banco, feche e abra esta tela de
                                    novo para ver a confirmação.
                                </p>
                            )}
                            <button onClick={escolherOutroMeio} disabled={processando}
                                className="w-full py-2 text-sm text-gray-600 dark:text-gray-300 hover:text-gray-800">
                                Escolher outro meio de pagamento
                            </button>
                        </div>
                    )}

                    {!carregando && !provedorDesconhecido && !estaPago && !foiRecusado && !aguardandoPix && !semResposta && (
                        <div className="space-y-5">
                            {expirou && (
                                <div className="bg-yellow-50 dark:bg-yellow-950 border border-yellow-200 dark:border-yellow-800 rounded-lg p-3">
                                    <p className="text-sm text-yellow-800 dark:text-yellow-300">
                                        A cobrança anterior expirou. Escolha o meio de pagamento de novo.
                                    </p>
                                </div>
                            )}

                            <div>
                                <p className="text-sm font-semibold text-gray-700 dark:text-gray-300 mb-2">Como quer pagar?</p>
                                <div className="space-y-2">
                                    {meiosVisiveis.map(m => (
                                        <button key={m.chave}
                                            onClick={() => { setMetodo(m.chave); setCartaoEscolhido(null); setErro(''); }}
                                            className={`w-full p-3 border rounded-xl text-left transition-all flex items-center gap-3 ${
                                                metodo === m.chave
                                                    ? 'border-green-500 bg-green-50 dark:bg-green-950 ring-2 ring-green-200'
                                                    : 'border-gray-200 dark:border-gray-700 hover:border-green-300 hover:bg-gray-50 dark:hover:bg-gray-700'
                                            }`}>
                                            <i className={`fas ${m.icone} text-lg text-gray-600 dark:text-gray-300 w-6 text-center`}></i>
                                            <div>
                                                <p className="font-semibold text-gray-800 dark:text-gray-100 text-sm">{m.titulo}</p>
                                                <p className="text-xs text-gray-500 dark:text-gray-400">{m.desc}</p>
                                            </div>
                                        </button>
                                    ))}
                                </div>
                            </div>

                            {/* Catálogo de cartões publicado pelo provedor. Não
                                existe, e não pode existir, campo para digitar
                                cartão. O rótulo acompanha o que se sabe: chamar
                                de "teste" um cartão sem ter confirmado que o
                                provedor é simulado é a mesma mentira da faixa. */}
                            {metodo && metodo !== 'pix' && (
                                <div className="border-t pt-4">
                                    <p className="text-sm font-semibold text-gray-700 dark:text-gray-300 mb-1">
                                        {eSimulado ? 'Cartão de teste' : 'Cartão'}
                                    </p>
                                    <p className="text-xs text-gray-500 dark:text-gray-400 mb-3">
                                        Não há campo para digitar cartão: esta tela não processa dado real de cartão.
                                        {eSimulado
                                            ? ' Escolha um dos cartões publicados pelo provedor para simular o resultado.'
                                            : ' Escolha um dos cartões publicados pelo provedor.'}
                                    </p>

                                    {cartoesTeste.length === 0 ? (
                                        <p className="text-sm text-red-600 dark:text-red-400">
                                            O provedor não devolveu nenhum cartão de teste.
                                        </p>
                                    ) : (
                                        <div className="space-y-2">
                                            {cartoesTeste.map(c => {
                                                const id = c.id || c.codigo || c.chave;
                                                const rotulo = c.rotulo || c.label || c.nome || id;
                                                const desc = c.descricao || c.resultado || '';
                                                return (
                                                    <button key={id}
                                                        onClick={() => { setCartaoEscolhido(id); setErro(''); }}
                                                        className={`w-full p-3 border rounded-lg text-left transition-all ${
                                                            cartaoEscolhido === id
                                                                ? 'border-green-500 bg-green-50 dark:bg-green-950 ring-2 ring-green-200'
                                                                : 'border-gray-200 dark:border-gray-700 hover:border-green-300 hover:bg-gray-50 dark:hover:bg-gray-700'
                                                        }`}>
                                                        <p className="font-medium text-gray-800 dark:text-gray-100 text-sm">{rotulo}</p>
                                                        {desc && <p className="text-xs text-gray-500 dark:text-gray-400">{desc}</p>}
                                                    </button>
                                                );
                                            })}
                                        </div>
                                    )}

                                    {metodo === 'credito' && (
                                        <div className="mt-4">
                                            <label className="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">
                                                Parcelas
                                            </label>
                                            {/* Só o número de parcelas. O valor de cada uma é
                                                conta de dinheiro, e quem faz conta é o servidor. */}
                                            <select value={parcelas}
                                                onChange={e => setParcelas(Number(e.target.value))}
                                                className="w-full px-3 py-2 border rounded-lg focus:ring-2 focus:ring-green-200 focus:border-green-500">
                                                {Array.from({ length: parcelasMaximas }, (_, i) => i + 1).map(n => (
                                                    <option key={n} value={n}>{n}x</option>
                                                ))}
                                            </select>
                                        </div>
                                    )}
                                </div>
                            )}

                            {metodo && (
                                <button onClick={cobrar} disabled={processando}
                                    className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                                    {processando
                                        ? 'Processando...'
                                        : (metodo === 'pix'
                                            ? 'Gerar código Pix' + sufixoSimulacao
                                            : 'Pagar' + sufixoSimulacao)}
                                </button>
                            )}
                        </div>
                    )}
                </div>
            </div>
        </div>
    );
};
