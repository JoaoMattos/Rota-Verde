// ===================================================================
// MODAL DE COMPRA CONCLUÍDA — Resumo da operação finalizada
//
// Última etapa do fluxo de compra: o comprador confirmou o recebimento, o
// pagamento saiu da custódia, e a tela pergunta se ele quer falar com o
// vendedor. Quem abre é a tela de Minhas Compras (ou o App, ao finalizar a
// entrega).
//
// Props:
//   isOpen            (bool)     controla a exibição
//   onClose           ()         fecha o modal; é o caminho que encerra
//   coletaId          (number)   coleta concluída; usado para buscar a transação
//   transacao         (obj|null) se o pai já tem a transação, evita o GET
//   coleta            (obj|null) usada para materiais e tipo de logística
//   onEnviarMensagem  (coletaId) leva o comprador ao chat da coleta
//   onVerCompras      ()         opcional; só desenha o botão se vier
// ===================================================================
const CompraConcluidaModal = ({ isOpen, onClose, coletaId, transacao, coleta, onEnviarMensagem, onVerCompras }) => {
    const [transacaoData, setTransacaoData] = useState(transacao || null);
    const [isLoading, setIsLoading] = useState(!transacao);
    const [erro, setErro] = useState('');

    useEffect(() => {
        if (!isOpen) return;

        // Transação vinda pronta do pai não precisa de ida ao servidor, mas
        // precisa ser adotada: o modal é reaproveitado entre compras.
        if (transacao) {
            setTransacaoData(transacao);
            setErro('');
            setIsLoading(false);
            return;
        }

        if (!coletaId) return;

        setIsLoading(true);
        fakeApi.getTransacao(coletaId)
            .then(data => { setTransacaoData(data); setErro(''); })
            .catch(err => { setTransacaoData(null); setErro(err.message || 'Erro ao buscar transação'); })
            .finally(() => setIsLoading(false));
    }, [isOpen, coletaId, transacao]);

    if (!isOpen) return null;

    const formatCurrency = (value) => {
        if (value === null || value === undefined) return '-';
        return `R$ ${Number(value).toFixed(2).replace('.', ',')}`;
    };

    // A taxa contratada, escrita como taxa — e o valor ao lado, como valor.
    //
    // Antes isto dividia o valor cobrado pela base, para o rótulo nunca
    // discordar da cobrança. Em compra pequena o arredondamento domina: 1% de
    // R$ 1,50 são 1,5 centavo, viram R$ 0,02, e a divisão anuncia 1,3%. O
    // rótulo passou a mentir justamente onde queria ser exato. Ver o mesmo
    // comentário em PagamentoModal.jsx.
    const TAXA_PLATAFORMA_TEXTO = '1%';

    const t = transacaoData || {};

    // O nome do campo mudou quando o frete passou a ser definido pelo vendedor;
    // ler os dois evita uma tela em branco enquanto a transação antiga existir.
    const valorMaterial = t.valorCompra;
    const freteCobrado = Number(t.freteCobrado !== undefined && t.freteCobrado !== null ? t.freteCobrado : (t.valorFrete || 0));
    const tipoLogistica = t.tipoLogistica || (coleta && coleta.tipoLogistica) || null;
    const liquidoTransportadora = Number(t.liquidoTransportadora || 0);

    // A lista de materiais chega em duas formas conforme a origem. A
    // transformação da lista de coletas entrega strings prontas
    // (`materiais: (c.materiais || []).map(m => m.descricao)`), e a coleta
    // detalhada entrega objetos. Tratar só objetos fazia o bloco sair com as
    // vírgulas e nada entre elas, que é a pior saída possível: parece defeito de
    // dado do usuário quando o defeito é da tela.
    const descreverMaterial = (material) => {
        if (typeof material === 'string') return material.trim();
        if (!material || typeof material !== 'object') return '';
        const nome = material.descricao || material.categoria || '';
        const kg = material.quantidadeRealKg || material.quantidadeEstimadaKg;
        if (!nome) return '';
        return kg ? `${nome} (${kg} kg)` : nome;
    };

    const materiaisDescritos = ((coleta && coleta.materiais) || [])
        .map(descreverMaterial)
        .filter(texto => !!texto);

    const getTipoEntregaLabel = () => {
        const map = {
            'retirada': '🚗 Retirada pelo comprador',
            'entrega_gerador': '📦 Entrega pelo vendedor',
            'terceirizada': '🚚 Transportadora'
        };
        return map[tipoLogistica] || tipoLogistica || '-';
    };

    // Com três modalidades, o mesmo valor de frete tem três destinos diferentes.
    // Sem dizer qual foi, o comprador vê um valor a mais na conta e não sabe
    // para quem ele foi.
    const destinoDoFrete = () => {
        if (tipoLogistica === 'terceirizada') {
            return 'O frete foi cobrado de você e vai para a transportadora.';
        }
        if (tipoLogistica === 'entrega_gerador') {
            return 'A entrega foi feita pelo vendedor, e o frete fica com ele.';
        }
        return '';
    };

    return (
        <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-50 p-4">
            <div className="bg-white dark:bg-gray-800 rounded-xl max-w-lg w-full max-h-[85vh] overflow-y-auto">
                <div className="p-6">
                    {/* Header com ícone de sucesso */}
                    <div className="text-center mb-6">
                        <div className="w-16 h-16 bg-green-100 dark:bg-green-900 rounded-full flex items-center justify-center mx-auto mb-3">
                            <span className="text-3xl">✅</span>
                        </div>
                        <h3 className="text-xl font-bold text-gray-800 dark:text-gray-100">Compra Concluída!</h3>
                        <p className="text-sm text-gray-500 dark:text-gray-400 mt-1">A entrega foi confirmada e o pagamento foi liberado ao vendedor.</p>
                    </div>

                    {isLoading ? (
                        <div className="text-center py-4 text-gray-500 dark:text-gray-400">Carregando resumo...</div>
                    ) : transacaoData ? (
                        <div className="space-y-4">
                            {/* Resumo da operação */}
                            <div className="bg-gray-50 dark:bg-gray-900 rounded-lg p-4 space-y-3">
                                <h4 className="font-semibold text-gray-700 dark:text-gray-300 text-sm uppercase">Resumo da Operação</h4>

                                <div className="flex justify-between text-sm">
                                    <span className="text-gray-600 dark:text-gray-300">Valor do material</span>
                                    <span className="font-medium">{formatCurrency(valorMaterial)}</span>
                                </div>

                                <div className="flex justify-between text-sm">
                                    <span className="text-gray-600 dark:text-gray-300">Tipo de entrega</span>
                                    <span className="font-medium">{getTipoEntregaLabel()}</span>
                                </div>

                                {freteCobrado > 0 && (
                                    <div>
                                        <div className="flex justify-between text-sm">
                                            <span className="text-gray-600 dark:text-gray-300">Frete</span>
                                            <span className="font-medium">{formatCurrency(freteCobrado)}</span>
                                        </div>
                                        {destinoDoFrete() && (
                                            <p className="text-xs text-gray-500 dark:text-gray-400 mt-1">{destinoDoFrete()}</p>
                                        )}
                                    </div>
                                )}

                                <hr className="border-gray-200 dark:border-gray-700" />

                                <div className="flex justify-between text-sm">
                                    <span className="text-gray-600 dark:text-gray-300">
                                        Taxa da plataforma (comprador, {TAXA_PLATAFORMA_TEXTO} do material)
                                    </span>
                                    <span className="text-orange-600 dark:text-orange-400">{formatCurrency(t.comissaoComprador)}</span>
                                </div>

                                <div className="flex justify-between text-sm">
                                    <span className="text-gray-600 dark:text-gray-300">
                                        Taxa da plataforma (vendedor, {TAXA_PLATAFORMA_TEXTO} do material)
                                    </span>
                                    <span className="text-orange-600 dark:text-orange-400">{formatCurrency(t.comissaoVendedor)}</span>
                                </div>

                                {Number(t.comissaoTransporte || 0) > 0 && (
                                    <div className="flex justify-between text-sm">
                                        <span className="text-gray-600 dark:text-gray-300">
                                            Taxa da plataforma (transporte, {TAXA_PLATAFORMA_TEXTO} do frete)
                                        </span>
                                        <span className="text-orange-600 dark:text-orange-400">{formatCurrency(t.comissaoTransporte)}</span>
                                    </div>
                                )}

                                <hr className="border-gray-200 dark:border-gray-700" />

                                <div className="flex justify-between font-semibold">
                                    <span className="text-gray-800 dark:text-gray-100">Total pago (comprador)</span>
                                    <span className="text-green-700 dark:text-green-300">{formatCurrency(t.totalComprador)}</span>
                                </div>

                                <div className="flex justify-between font-semibold">
                                    <span className="text-gray-800 dark:text-gray-100">Líquido recebido (vendedor)</span>
                                    <span className="text-green-700 dark:text-green-300">{formatCurrency(t.liquidoVendedor)}</span>
                                </div>

                                {liquidoTransportadora > 0 && (
                                    <div className="flex justify-between font-semibold">
                                        <span className="text-gray-800 dark:text-gray-100">Líquido recebido (transportadora)</span>
                                        <span className="text-green-700 dark:text-green-300">{formatCurrency(liquidoTransportadora)}</span>
                                    </div>
                                )}
                            </div>

                            {/* Material info */}
                            {materiaisDescritos.length > 0 && (
                                <div className="bg-blue-50 dark:bg-blue-950 rounded-lg p-4">
                                    <h4 className="font-semibold text-gray-700 dark:text-gray-300 text-sm uppercase mb-2">Material</h4>
                                    <div className="text-sm text-gray-600 dark:text-gray-300">
                                        {materiaisDescritos.join(', ')}
                                    </div>
                                </div>
                            )}
                        </div>
                    ) : (
                        <div className="text-center py-4 text-gray-500 dark:text-gray-400">
                            <p>Não foi possível carregar o resumo da transação.</p>
                            {erro && <p className="text-xs text-gray-400 dark:text-gray-500 mt-1">{erro}</p>}
                        </div>
                    )}

                    {/* Ações */}
                    <div className="mt-6 space-y-3">
                        {/* A promessa antiga era "A Minha Rota", e ela não se
                            cumpria: aquela tela só lista compra com status
                            Agendada ou Em Trânsito, e esta compra acabou de ser
                            concluída — nunca apareceria lá. Minhas Compras lista
                            todas as compras do comprador, concluídas inclusive.
                            Mandar alguém para uma tela onde não há nada é pior
                            do que não indicar tela nenhuma. */}
                        <p className="text-xs text-gray-500 dark:text-gray-400 text-center">
                            De qualquer forma, esta compra continua registrada em Minhas Compras.
                        </p>

                        <button
                            onClick={() => { if (onEnviarMensagem) onEnviarMensagem(coletaId); onClose(); }}
                            className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 transition-colors flex items-center justify-center gap-2"
                        >
                            <span>💬</span> Enviar mensagem ao vendedor
                        </button>

                        {onVerCompras && (
                            <button
                                onClick={() => { onVerCompras(); onClose(); }}
                                className="w-full py-3 border border-gray-300 dark:border-gray-600 text-gray-700 dark:text-gray-300 font-semibold rounded-lg hover:bg-gray-50 dark:hover:bg-gray-700 transition-colors"
                            >
                                Ver minhas compras
                            </button>
                        )}

                        <button
                            onClick={onClose}
                            className="w-full py-2 text-gray-500 dark:text-gray-400 text-sm hover:text-gray-700"
                        >
                            Agora não, encerrar
                        </button>
                    </div>
                </div>
            </div>
        </div>
    );
};
