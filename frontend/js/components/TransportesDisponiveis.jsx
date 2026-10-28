// ===================================================================
// TRANSPORTES DISPONÍVEIS — a perna terceirizada, do lado de quem transporta
// ===================================================================
//
// Sem esta tela o fluxo terceirizado cobrava por um serviço que ninguém podia
// aceitar: o comprador paga o frete, o servidor cria o card de transporte
// quando o pagamento entra em custódia, e esse card não aparecia em lugar
// nenhum. O dinheiro ficava escriturado para uma transportadora que não tinha
// por onde entrar. As rotas já existiam em api.js e nenhum componente as
// chamava.
//
// Nenhuma conta de dinheiro acontece aqui. A aritmética das taxas mora só no
// servidor (comum/calculo-financeiro.ts), e a rota de listagem manda o frete
// cheio, não o líquido do repasse. Por isso a tela mostra o valor cheio e diz
// em palavras que a taxa de transporte sai no repasse — inventar o líquido aqui
// criaria uma segunda verdade, livre para divergir da que o servidor paga.
//
// Erro de rede nunca é desenhado como lista vazia: "não consegui perguntar" e
// "não há frete" são coisas diferentes, e confundir as duas faz a transportadora
// desistir de uma praça que na verdade tem carga esperando.

// Falha de consulta tem cara própria. Fica fora do componente de propósito:
// declarada dentro, ela seria um tipo novo a cada render e o React remontaria o
// botão de repetir a cada tecla, roubando o foco de quem está usando a tela.
const AvisoErroTransporte = ({ mensagem, onTentarDeNovo }) => (
    <Card className="border border-red-200 dark:border-red-800">
        <div className="flex items-start gap-3">
            <i className="fas fa-triangle-exclamation text-red-500 text-xl mt-0.5"></i>
            <div className="flex-1">
                <p className="font-semibold text-red-700 dark:text-red-300">Não foi possível carregar</p>
                <p className="text-sm text-gray-600 dark:text-gray-300 mt-1">{mensagem}</p>
                <p className="text-xs text-gray-500 dark:text-gray-400 mt-1">
                    Isto não quer dizer que não há frete: quer dizer que a consulta falhou.
                </p>
                <button
                    onClick={onTentarDeNovo}
                    className="mt-3 px-3 py-1.5 rounded-lg text-sm font-medium bg-gray-100 dark:bg-gray-800 text-gray-700 dark:text-gray-300 hover:bg-gray-200"
                >
                    <i className="fas fa-rotate-right mr-1.5"></i>Tentar de novo
                </button>
            </div>
        </div>
    </Card>
);

// Quem chega aqui sem o papel de transportadora (o item do menu já some para
// essa pessoa, mas o papel pode ter sido retirado com a tela aberta) recebe a
// explicação no lugar da consulta: a API responderia 403, e um "não foi
// possível carregar" faz parecer defeito o que é só falta de perfil.
const AvisoSemPerfilTransportadora = () => (
    <div>
        <h2 className="text-3xl font-bold mb-2">Transportes</h2>
        <Card className="border border-amber-200 dark:border-amber-800 mt-4">
            <div className="flex items-start gap-3">
                <i className="fas fa-truck text-amber-500 text-xl mt-0.5"></i>
                <div className="flex-1">
                    <p className="font-semibold text-gray-800 dark:text-gray-100">Esta área é das transportadoras</p>
                    <p className="text-sm text-gray-600 dark:text-gray-300 mt-1">
                        Aqui aparecem os fretes que esperam quem leve a carga. Para aceitar fretes, sua conta precisa
                        do perfil Transportadora: peça a um administrador do Rota Verde para habilitá-lo e depois
                        saia e entre de novo.
                    </p>
                </div>
            </div>
        </Card>
    </div>
);

const TransportesDisponiveis = ({ user, atualizadoEm, onAtualizar }) => {
    const [disponiveis, setDisponiveis] = useState([]);
    const [carregandoDisponiveis, setCarregandoDisponiveis] = useState(true);
    const [erroDisponiveis, setErroDisponiveis] = useState('');

    const [propostas, setPropostas] = useState([]);
    const [carregandoPropostas, setCarregandoPropostas] = useState(true);
    const [erroPropostas, setErroPropostas] = useState('');

    // Valor e prazo digitados no card de leilão, guardados por proposta. Ficam
    // fora da lista de propósito: a lista é recarregada sozinha a cada rodada de
    // atualização do App, e o que a pessoa está digitando não pode ser apagado
    // por uma resposta do servidor.
    const [lances, setLances] = useState({});

    const [emAcao, setEmAcao] = useState(null);
    const [erroDoCard, setErroDoCard] = useState({});

    // Resposta que chega depois da tela sair do ar não pode mexer em estado.
    const montado = useRef(true);
    useEffect(() => {
        montado.current = true;
        return () => { montado.current = false; };
    }, []);

    const meuId = user && user.id;

    // Chamada tolerante à camada de API. O front não tem build: o navegador
    // pode servir um api.js antigo de cache, e nesse caso a tela precisa dizer
    // o que houve em vez de mostrar uma lista vazia mentirosa.
    const chamar = (nome, ...args) => {
        if (!fakeApi || typeof fakeApi[nome] !== 'function') {
            return Promise.reject(new Error('Recurso de transporte indisponível nesta versão. Recarregue a página.'));
        }
        return fakeApi[nome].apply(fakeApi, args);
    };

    // A rota devolve { data: [...] }, mas uma versão anterior devolvia o array
    // solto. Aceitar as duas formas é mais barato que quebrar a tela.
    const listaDe = (resposta) => {
        if (!resposta) return [];
        if (Array.isArray(resposta)) return resposta;
        if (Array.isArray(resposta.data)) return resposta.data;
        return [];
    };

    // Só formata o que o servidor mandou.
    const emReais = (valor) => {
        if (valor === null || valor === undefined || valor === '') return null;
        const n = Number(valor);
        if (!isFinite(n)) return null;
        return 'R$ ' + n.toFixed(2).replace('.', ',');
    };

    const emDataHora = (valor) => {
        if (!valor) return null;
        const d = new Date(valor);
        if (isNaN(d.getTime())) return null;
        return d.toLocaleDateString('pt-BR') + ' às ' + d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
    };

    // O servidor publica o frete já convertido em número (valorFreteDefinido) e
    // mantém o campo cru do banco ao lado. O primeiro definido ganha.
    const freteDoCard = (p) => {
        const bruto = (p.valorFreteDefinido !== undefined && p.valorFreteDefinido !== null)
            ? p.valorFreteDefinido
            : p.valorFrete;
        const n = Number(bruto);
        return isFinite(n) && n > 0 ? n : null;
    };

    const ehLeilao = (p) => (p.modeloPreco || p.modeloPrecoTransporte) === 'negociavel';

    const materiaisDoCard = (coleta) => {
        const lista = (coleta && coleta.materiais) || [];
        const nomes = lista
            .map(m => m.categoria || m.descricao)
            .filter(nome => !!nome);
        return nomes.length ? nomes.join(', ') : 'Material não descrito';
    };

    // A coleta guarda a quantidade como texto livre ("uns 300 kg"). Quando esse
    // texto não existe, sobram os quilos declarados material a material.
    const quantidadeDoCard = (coleta) => {
        if (coleta && coleta.quantidadeEstimada) return coleta.quantidadeEstimada;
        const lista = (coleta && coleta.materiais) || [];
        let total = 0;
        for (let i = 0; i < lista.length; i++) {
            const n = Number(lista[i].quantidadeEstimadaKg);
            if (isFinite(n)) total += n;
        }
        return total > 0 ? total.toLocaleString('pt-BR') + ' kg' : 'Quantidade não informada';
    };

    // O guarda de papel do servidor responde "Forbidden resource" para quem não
    // é transportadora. Traduzir isso evita que a pessoa leia um erro de sistema
    // onde na verdade só faltou perfil.
    const traduzirErro = (err) => {
        const mensagem = (err && err.message) || 'Erro desconhecido';
        if (/forbidden|proibid|403/i.test(mensagem)) {
            return 'Esta área é das transportadoras. A sua conta não tem esse perfil.';
        }
        return mensagem;
    };

    const carregarDisponiveis = () => {
        setCarregandoDisponiveis(true);
        return chamar('getTransportesDisponiveis')
            .then(resposta => {
                if (!montado.current) return;
                setDisponiveis(listaDe(resposta));
                setErroDisponiveis('');
            })
            .catch(err => {
                if (!montado.current) return;
                // A lista some junto com o erro: mostrar carga velha ao lado de
                // um aviso de falha faria a pessoa clicar em card que já não
                // existe.
                setDisponiveis([]);
                setErroDisponiveis(traduzirErro(err));
            })
            .then(() => { if (montado.current) setCarregandoDisponiveis(false); });
    };

    const carregarPropostas = () => {
        setCarregandoPropostas(true);
        return chamar('getMinhasPropostasTransporte')
            .then(resposta => {
                if (!montado.current) return;
                setPropostas(listaDe(resposta));
                setErroPropostas('');
            })
            .catch(err => {
                if (!montado.current) return;
                setPropostas([]);
                setErroPropostas(traduzirErro(err));
            })
            .then(() => { if (montado.current) setCarregandoPropostas(false); });
    };

    const carregarTudo = () => Promise.all([carregarDisponiveis(), carregarPropostas()]);

    // `atualizadoEm` muda a cada rodada de atualização do App. É o que traz
    // carga nova sem a transportadora precisar recarregar a página.
    useEffect(() => { carregarTudo(); }, [atualizadoEm]);

    const registrarErroDoCard = (propostaId, mensagem) => {
        setErroDoCard(anterior => {
            const novo = Object.assign({}, anterior);
            if (mensagem) { novo[propostaId] = mensagem; } else { delete novo[propostaId]; }
            return novo;
        });
    };

    const alterarLance = (propostaId, campo, valor) => {
        setLances(anterior => {
            const novo = Object.assign({}, anterior);
            novo[propostaId] = Object.assign({}, novo[propostaId] || {});
            novo[propostaId][campo] = valor;
            return novo;
        });
        registrarErroDoCard(propostaId, '');
    };

    // "80,50", "R$ 80,50" e "80.50" são a mesma coisa para quem digita. O valor
    // é arredondado ao centavo antes de sair daqui: ponto flutuante com três
    // casas viraria uma cobrança que não fecha com o que foi combinado.
    const valorDigitado = (texto) => {
        if (texto === null || texto === undefined) return null;
        // Sinal de menos é recusado em vez de apagado: apagar transformaria
        // "-5" em uma proposta de R$ 5,00 que ninguém quis fazer.
        if (String(texto).indexOf('-') >= 0) return null;
        let limpo = String(texto).replace(/[^\d.,]/g, '').trim();
        if (!limpo) return null;
        if (limpo.indexOf(',') >= 0) {
            limpo = limpo.replace(/\./g, '').replace(',', '.');
        } else if (/^\d{1,3}(\.\d{3})+$/.test(limpo)) {
            // "1.200" aqui é mil e duzentos, não um e vinte. Sem esta leitura,
            // quem digitasse o frete com separador de milhar enviaria uma
            // proposta mil vezes menor do que pretendia.
            limpo = limpo.replace(/\./g, '');
        }
        const n = Number(limpo);
        if (!isFinite(n) || n <= 0) return null;
        return Math.round(n * 100) / 100;
    };

    const aceitarFixo = async (proposta) => {
        const valor = freteDoCard(proposta);
        if (!valor) return;
        setEmAcao(proposta.id);
        registrarErroDoCard(proposta.id, '');
        try {
            await chamar('aceitarTransporteFixo', proposta.id);
            window.showToast && window.showToast({
                type: 'success',
                title: 'Frete aceito',
                message: 'O transporte é seu. O comprador e o vendedor já foram avisados.',
            });
            await carregarTudo();
            if (onAtualizar) onAtualizar();
        } catch (err) {
            const mensagem = traduzirErro(err);
            registrarErroDoCard(proposta.id, mensagem);
            window.showToast && window.showToast({
                type: 'error', title: 'Não foi possível aceitar', message: mensagem,
            });
            // Duas transportadoras podem clicar no mesmo card ao mesmo tempo;
            // quem chega depois precisa ver a lista sem ele.
            carregarDisponiveis();
        } finally {
            if (montado.current) setEmAcao(null);
        }
    };

    const enviarProposta = async (proposta) => {
        const lance = lances[proposta.id] || {};
        const valor = valorDigitado(lance.valor);
        if (!valor) {
            registrarErroDoCard(proposta.id, 'Informe um valor de frete maior que zero.');
            return;
        }
        setEmAcao(proposta.id);
        registrarErroDoCard(proposta.id, '');
        try {
            await chamar('enviarPropostaFrete', proposta.id, valor, lance.prazo || undefined);
            window.showToast && window.showToast({
                type: 'success',
                title: 'Proposta enviada',
                message: 'O comprador foi avisado e decide se aceita o valor.',
            });
            await carregarTudo();
            if (onAtualizar) onAtualizar();
        } catch (err) {
            const mensagem = traduzirErro(err);
            registrarErroDoCard(proposta.id, mensagem);
            window.showToast && window.showToast({
                type: 'error', title: 'Não foi possível enviar', message: mensagem,
            });
            carregarDisponiveis();
        } finally {
            if (montado.current) setEmAcao(null);
        }
    };

    const ROTULO_PROPOSTA = {
        pendente: { texto: 'Aguardando o comprador', cor: 'bg-yellow-100 text-yellow-800' },
        aceita: { texto: 'Aceita', cor: 'bg-green-100 text-green-800' },
        recusada: { texto: 'Recusada', cor: 'bg-red-100 text-red-800' },
        expirada: { texto: 'Expirada', cor: 'bg-gray-100 text-gray-600' },
    };

    const ROTULO_COLETA = {
        disponivel: 'Disponível',
        negociando: 'Negociando',
        agendada: 'Agendada',
        em_transito: 'Em trânsito',
        finalizada: 'Finalizada',
        cancelada: 'Cancelada',
    };

    return (
        <div>
            <div className="flex flex-wrap items-center justify-between gap-3 mb-2">
                <h2 className="text-3xl font-bold">Transportes Disponíveis</h2>
                <button
                    onClick={carregarTudo}
                    className="px-3 py-1.5 rounded-lg text-sm font-medium bg-gray-100 dark:bg-gray-800 text-gray-700 dark:text-gray-300 hover:bg-gray-200"
                >
                    <i className="fas fa-rotate-right mr-1.5"></i>Atualizar
                </button>
            </div>
            <p className="text-gray-600 dark:text-gray-300 mb-6">
                Cargas com o pagamento já em custódia, esperando quem leve. Os valores são o
                frete cheio da operação; a taxa de transporte da plataforma é descontada no
                repasse.
            </p>

            {carregandoDisponiveis && disponiveis.length === 0 && !erroDisponiveis ? (
                <Card className="text-center text-gray-500 dark:text-gray-400 py-8">
                    <i className="fas fa-spinner fa-spin text-3xl mb-3 text-gray-300"></i>
                    <p>Carregando fretes...</p>
                </Card>
            ) : erroDisponiveis ? (
                <AvisoErroTransporte mensagem={erroDisponiveis} onTentarDeNovo={carregarDisponiveis} />
            ) : disponiveis.length === 0 ? (
                <Card className="text-center text-gray-500 dark:text-gray-400 py-8">
                    <i className="fas fa-truck text-4xl mb-3 text-gray-300"></i>
                    <p>Nenhum frete disponível no momento.</p>
                    <p className="text-sm mt-1">Assim que um comprador pagar um transporte da sua região, ele aparece aqui.</p>
                </Card>
            ) : (
                <div className="space-y-4">
                    {disponiveis.map(proposta => {
                        const coleta = proposta.coleta || {};
                        const leilao = ehLeilao(proposta);
                        const frete = freteDoCard(proposta);
                        const ocupado = emAcao === proposta.id;
                        const erro = erroDoCard[proposta.id];
                        const lance = lances[proposta.id] || {};
                        // O servidor mantém o card na lista mesmo depois de uma
                        // proposta minha, porque no leilão o status só muda com
                        // a resposta do comprador. Dizer isso evita que a pessoa
                        // ache que o envio não funcionou.
                        const jaPropus = leilao && meuId && proposta.transportadoraId === meuId;
                        const dataAgendada = emDataHora(coleta.agendadaPara);

                        return (
                            <Card key={proposta.id}>
                                <div className="flex flex-wrap justify-between items-start gap-3">
                                    <div className="flex-1 min-w-0">
                                        <div className="flex flex-wrap items-center gap-2 mb-1">
                                            <h3 className="text-lg font-bold text-gray-800 dark:text-gray-100">
                                                {materiaisDoCard(coleta)}
                                            </h3>
                                            <span className={`px-2 py-0.5 rounded-full text-xs font-medium ${leilao ? 'bg-amber-100 text-amber-800' : 'bg-green-100 dark:bg-green-900 text-green-800 dark:text-green-300'}`}>
                                                {leilao ? 'Leilão de frete' : 'Preço fixo'}
                                            </span>
                                            {jaPropus && (
                                                <span className="px-2 py-0.5 rounded-full text-xs font-medium bg-blue-100 dark:bg-blue-900 text-blue-800 dark:text-blue-300">
                                                    Você já propôs
                                                </span>
                                            )}
                                        </div>
                                        <p className="text-sm text-gray-600 dark:text-gray-300">
                                            <i className="fas fa-weight-hanging w-5 text-gray-400 dark:text-gray-500"></i>
                                            {quantidadeDoCard(coleta)}
                                        </p>
                                        <p className="text-sm text-gray-600 dark:text-gray-300">
                                            <i className="fas fa-location-dot w-5 text-gray-400 dark:text-gray-500"></i>
                                            Origem: {coleta.enderecoOrigem || 'Endereço não informado'}
                                        </p>
                                        {coleta.enderecoDestino && (
                                            <p className="text-sm text-gray-600 dark:text-gray-300">
                                                <i className="fas fa-flag-checkered w-5 text-gray-400 dark:text-gray-500"></i>
                                                Destino: {coleta.enderecoDestino}
                                            </p>
                                        )}
                                        <p className="text-sm text-gray-600 dark:text-gray-300">
                                            <i className="fas fa-calendar-day w-5 text-gray-400 dark:text-gray-500"></i>
                                            {dataAgendada ? 'Agendada para ' + dataAgendada : 'Sem data agendada'}
                                        </p>
                                    </div>

                                    {!leilao && (
                                        <div className="text-right">
                                            <p className="text-xs text-gray-500 dark:text-gray-400">Frete</p>
                                            <p className="text-2xl font-bold text-green-700 dark:text-green-300">
                                                {frete ? emReais(frete) : '—'}
                                            </p>
                                        </div>
                                    )}
                                </div>

                                <div className="mt-4 pt-4 border-t">
                                    {leilao ? (
                                        <div className="flex flex-wrap items-end gap-3">
                                            <div className="flex-1 min-w-[10rem]">
                                                <label className="block text-xs font-medium text-gray-600 dark:text-gray-300 mb-1">
                                                    Seu valor de frete (R$)
                                                </label>
                                                <input
                                                    type="text"
                                                    inputMode="decimal"
                                                    value={lance.valor || ''}
                                                    onChange={(e) => alterarLance(proposta.id, 'valor', e.target.value)}
                                                    placeholder="Ex.: 120,00"
                                                    className="w-full border rounded-lg px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-green-500"
                                                />
                                            </div>
                                            <div className="flex-1 min-w-[10rem]">
                                                <label className="block text-xs font-medium text-gray-600 dark:text-gray-300 mb-1">
                                                    Prazo estimado (opcional)
                                                </label>
                                                <input
                                                    type="text"
                                                    value={lance.prazo || ''}
                                                    onChange={(e) => alterarLance(proposta.id, 'prazo', e.target.value)}
                                                    placeholder="Ex.: 2 dias úteis"
                                                    className="w-full border rounded-lg px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-green-500"
                                                />
                                            </div>
                                            <button
                                                onClick={() => enviarProposta(proposta)}
                                                disabled={ocupado}
                                                className="px-4 py-2 rounded-lg text-sm font-semibold text-white bg-green-600 hover:bg-green-700 disabled:opacity-50 disabled:cursor-not-allowed"
                                            >
                                                {ocupado
                                                    ? 'Enviando...'
                                                    : (jaPropus ? 'Atualizar proposta' : 'Enviar proposta')}
                                            </button>
                                        </div>
                                    ) : frete ? (
                                        <button
                                            onClick={() => aceitarFixo(proposta)}
                                            disabled={ocupado}
                                            className="px-4 py-2 rounded-lg text-sm font-semibold text-white bg-green-600 hover:bg-green-700 disabled:opacity-50 disabled:cursor-not-allowed"
                                        >
                                            {ocupado ? 'Aceitando...' : `Aceitar frete por ${emReais(frete)}`}
                                        </button>
                                    ) : (
                                        // Card antigo, de antes do frete do vendedor. Oferecer
                                        // "aceitar por R$ 0,00" seria convidar a trabalhar de
                                        // graça, então o botão não existe.
                                        <p className="text-sm text-gray-500 dark:text-gray-400">
                                            <i className="fas fa-circle-info mr-1.5"></i>
                                            Este card não tem valor de frete informado. Fale com o comprador antes de assumir a viagem.
                                        </p>
                                    )}

                                    {erro && (
                                        <p className="text-sm text-red-600 dark:text-red-400 mt-3">{erro}</p>
                                    )}
                                </div>
                            </Card>
                        );
                    })}
                </div>
            )}

            {/* ============ MINHAS PROPOSTAS ============ */}
            <h3 className="text-xl font-bold mt-10 mb-4">Minhas propostas</h3>

            {carregandoPropostas && propostas.length === 0 && !erroPropostas ? (
                <Card className="text-center text-gray-500 dark:text-gray-400 py-6">
                    <i className="fas fa-spinner fa-spin text-2xl mb-2 text-gray-300"></i>
                    <p className="text-sm">Carregando propostas...</p>
                </Card>
            ) : erroPropostas ? (
                <AvisoErroTransporte mensagem={erroPropostas} onTentarDeNovo={carregarPropostas} />
            ) : propostas.length === 0 ? (
                <Card className="text-center text-gray-500 dark:text-gray-400 py-6">
                    <p className="text-sm">Você ainda não aceitou nem propôs nenhum frete.</p>
                </Card>
            ) : (
                <div className="space-y-3">
                    {propostas.map(proposta => {
                        const coleta = proposta.coleta || {};
                        const situacao = ROTULO_PROPOSTA[proposta.status] ||
                            { texto: proposta.status || 'Situação desconhecida', cor: 'bg-gray-100 text-gray-600' };
                        // Enquanto o comprador não responde, o que vale é o valor
                        // que eu propus; depois do aceite, o combinado passa a
                        // ser o valorFrete gravado pelo servidor.
                        const valor = (proposta.valorFretePropostos !== null && proposta.valorFretePropostos !== undefined)
                            ? proposta.valorFretePropostos
                            : proposta.valorFrete;
                        const dataAgendada = emDataHora(coleta.agendadaPara);

                        return (
                            <Card key={proposta.id}>
                                <div className="flex flex-wrap justify-between items-start gap-3">
                                    <div className="flex-1 min-w-0">
                                        <div className="flex flex-wrap items-center gap-2 mb-1">
                                            <h4 className="font-semibold text-gray-800 dark:text-gray-100">
                                                {materiaisDoCard(coleta)}
                                            </h4>
                                            <span className={`px-2 py-0.5 rounded-full text-xs font-medium ${situacao.cor}`}>
                                                {situacao.texto}
                                            </span>
                                            {coleta.status && (
                                                <span className="px-2 py-0.5 rounded-full text-xs font-medium bg-gray-100 dark:bg-gray-800 text-gray-600 dark:text-gray-300">
                                                    Coleta: {ROTULO_COLETA[coleta.status] || coleta.status}
                                                </span>
                                            )}
                                        </div>
                                        <p className="text-sm text-gray-600 dark:text-gray-300 truncate">
                                            <i className="fas fa-location-dot w-5 text-gray-400 dark:text-gray-500"></i>
                                            {coleta.enderecoOrigem || 'Endereço não informado'}
                                        </p>
                                        {dataAgendada && (
                                            <p className="text-sm text-gray-600 dark:text-gray-300">
                                                <i className="fas fa-calendar-day w-5 text-gray-400 dark:text-gray-500"></i>
                                                Agendada para {dataAgendada}
                                            </p>
                                        )}
                                        {proposta.prazoEstimado && (
                                            <p className="text-sm text-gray-500 dark:text-gray-400">
                                                <i className="fas fa-clock w-5 text-gray-400 dark:text-gray-500"></i>
                                                Prazo informado: {proposta.prazoEstimado}
                                            </p>
                                        )}
                                    </div>
                                    <div className="text-right">
                                        <p className="text-xs text-gray-500 dark:text-gray-400">Frete</p>
                                        <p className="text-lg font-bold text-gray-800 dark:text-gray-100">
                                            {emReais(valor) || '—'}
                                        </p>
                                    </div>
                                </div>
                            </Card>
                        );
                    })}
                </div>
            )}
        </div>
    );
};
