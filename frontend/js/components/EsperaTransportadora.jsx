// ===================================================================
// ESPERA POR TRANSPORTADORA — aviso flutuante, nunca bloqueante
// ===================================================================
//
// Depois do pagamento, a compra com transporte terceirizado fica parada até
// alguma transportadora aceitar. Essa espera não tem hora para acabar, então
// prender o comprador numa tela de espera seria prendê-lo por tempo
// indeterminado: o aviso vive no canto da tela e o resto do sistema continua
// inteiro à disposição.
//
// Fica abaixo dos modais de propósito (z-40 contra o z-50 deles): quando o
// comprador abre um pagamento ou uma confirmação, o aviso sai da frente.
//
// Não há infraestrutura de tempo real neste projeto. O App já busca
// notificações a cada 10 s; a prop `atualizadoEm` muda junto com essa busca e é
// o que diz a este aviso que a informação na tela acabou de ser conferida.
const EsperaTransportadora = ({ compras, atualizadoEm, onAbrirCompra, onAtualizarAgora }) => {
    // Nasce minimizado, como um chip. Quem acabou de pagar não pediu para ver
    // uma caixa de espera: ele quer voltar a usar o sistema. O aviso se anuncia
    // pequeno, no canto, e só ocupa espaço quando a pessoa clica nele.
    const [minimizado, setMinimizado] = useState(true);
    const [verificadoEm, setVerificadoEm] = useState(null);

    useEffect(() => {
        setVerificadoEm(new Date());
    }, [atualizadoEm]);

    const lista = compras || [];
    if (lista.length === 0) return null;

    const horaVerificacao = verificadoEm
        ? verificadoEm.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' })
        : '--:--';

    if (minimizado) {
        return (
            <button
                onClick={() => setMinimizado(false)}
                className="fixed bottom-4 right-4 z-40 flex items-center gap-2 bg-j-card border border-j-vidro shadow-lg rounded-full pl-3 pr-4 py-2 hover:bg-j-vidro-bg"
                title="Aguardando transportadora"
            >
                <span className="relative flex h-2.5 w-2.5">
                    <span className="animate-ping absolute inline-flex h-full w-full rounded-full bg-j-vidro opacity-75"></span>
                    <span className="relative inline-flex rounded-full h-2.5 w-2.5 bg-j-vidro"></span>
                </span>
                <i className="fas fa-truck text-j-vidro"></i>
                <span className="text-sm font-semibold text-j-vidro">
                    {lista.length === 1 ? 'Aguardando transportadora' : `${lista.length} aguardando transportadora`}
                </span>
            </button>
        );
    }

    return (
        <div
            style={{ maxWidth: 'calc(100vw - 2rem)' }}
            className="fixed bottom-4 right-4 z-40 w-80 bg-j-card border border-j-vidro rounded-xl shadow-xl overflow-hidden">
            <div className="flex items-center justify-between bg-j-vidro text-white px-4 py-2.5">
                <div className="flex items-center gap-2">
                    <i className="fas fa-truck"></i>
                    <span className="text-sm font-semibold">Procurando transportadora</span>
                </div>
                <button
                    onClick={() => setMinimizado(true)}
                    className="text-white/80 hover:text-white text-lg leading-none px-1"
                    title="Minimizar"
                >
                    &minus;
                </button>
            </div>

            <div className="p-4 space-y-3">
                {/* O texto dizia que a solicitação "foi enviada às
                    transportadoras da região", e não é isso que acontece: o
                    servidor publica a viagem no painel de transportes e as
                    transportadoras a encontram lá. Ninguém é avisado um a um.
                    Dizer "enviada" faz o comprador esperar por um telefone que
                    não vai tocar. */}
                <p className="text-sm text-j-fg ">
                    O pagamento está em custódia e a viagem já está publicada para as
                    transportadoras. Assim que uma aceitar, a compra anda sozinha.
                </p>
                <p className="text-xs text-j-fg2 ">
                    Pode continuar usando o sistema normalmente: este aviso não trava nada.
                </p>

                <div className="space-y-2">
                    {lista.map(compra => {
                        const id = compra.collection_id || compra.id;
                        return (
                            <button
                                key={id}
                                onClick={() => onAbrirCompra && onAbrirCompra(id)}
                                className="w-full text-left border rounded-xl px-3 py-2 hover:bg-j-vidro-bg hover:border-j-vidro"
                            >
                                <p className="text-sm font-medium text-j-fg truncate">
                                    {compra.empresa || compra.cliente || 'Compra'}
                                </p>
                                <p className="text-xs text-j-fg2 truncate">
                                    {compra.address || 'Endereço não informado'}
                                </p>
                            </button>
                        );
                    })}
                </div>

                <div className="flex items-center justify-between pt-1 border-t">
                    <span className="text-xs text-j-fg2 ">Verificado às {horaVerificacao}</span>
                    {onAtualizarAgora && (
                        <button
                            onClick={onAtualizarAgora}
                            className="text-xs font-medium text-j-vidro hover:text-j-vidro"
                        >
                            <i className="fas fa-rotate-right mr-1"></i> Verificar agora
                        </button>
                    )}
                </div>
            </div>
        </div>
    );
};
