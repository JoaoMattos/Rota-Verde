// ===================================================================
// MODAL DE AGENDAMENTO — Comprador escolhe data/hora
// ===================================================================
const AgendamentoModal = ({ isOpen, onClose, coletaId, onAgendado }) => {
    const [disponibilidades, setDisponibilidades] = useState([]);
    const [isLoading, setIsLoading] = useState(true);
    const [error, setError] = useState('');
    const [selectedSlot, setSelectedSlot] = useState(null);
    const [isSubmitting, setIsSubmitting] = useState(false);

    useEffect(() => {
        if (isOpen && coletaId) {
            setIsLoading(true);
            setError('');
            fakeApi.getDisponibilidades(coletaId)
                .then(data => {
                    setDisponibilidades(data.data || []);
                })
                .catch(err => setError(err.message))
                .finally(() => setIsLoading(false));
        }
    }, [isOpen, coletaId]);

    const handleAgendar = async () => {
        if (!selectedSlot) return;
        setIsSubmitting(true);
        setError('');

        try {
            const result = await fakeApi.agendarColeta(coletaId, selectedSlot.id);
            if (onAgendado) onAgendado(result);
            onClose();
        } catch (err) {
            setError(err.message);
        } finally {
            setIsSubmitting(false);
        }
    };

    // O dia e a hora da janela chegam como meia-noite UTC e como 1970-01-01
    // com a hora em UTC: lidos no fuso do navegador, o dia 30 virava 29 e as
    // 08:00 viravam 05:00. Em UTC, como PainelCompra já faz.
    const formatDate = (dateStr) => formatarDia(dateStr, { weekday: 'long', day: '2-digit', month: 'long' });

    const formatTime = (timeStr) => {
        const date = new Date(timeStr);
        return date.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit', timeZone: 'UTC' });
    };

    const getLogisticaIcon = (tipo) => {
        const icons = {
            'retirada': '🚗',
            'entrega_gerador': '📦',
            'terceirizada': '🚚'
        };
        return icons[tipo] || '📋';
    };

    const getLogisticaLabel = (tipo) => {
        const labels = {
            'retirada': 'Retirada',
            'entrega_gerador': 'Entrega',
            'terceirizada': 'Transportadora'
        };
        return labels[tipo] || tipo;
    };

    // Agrupar disponibilidades por dia
    const groupedByDay = disponibilidades.reduce((acc, slot) => {
        const dayKey = new Date(slot.dia).toISOString().split('T')[0];
        if (!acc[dayKey]) acc[dayKey] = [];
        acc[dayKey].push(slot);
        return acc;
    }, {});

    if (!isOpen) return null;

    return (
        <div className="fixed inset-0 bg-j-dim bg-opacity-50 flex items-center justify-center z-50 p-4">
            <div className="j-dialogo max-w-lg w-full max-h-[80vh] overflow-y-auto">
                <div className="p-6">
                    <div className="flex justify-between items-center mb-4">
                        <h3 className="text-xl font-bold text-j-fg ">Escolha a Data e Horário</h3>
                        <button onClick={onClose} aria-label="Fechar" className="j-circ"><JIcon nome="close" /></button>
                    </div>

                    <p className="text-sm text-j-fg2 mb-4">
                        Selecione um horário disponível. Os ícones indicam o tipo de entrega aceito em cada slot.
                    </p>

                    {error && (
                        <div className="bg-j-bad-bg text-j-bad p-3 rounded-xl mb-4 text-sm">{error}</div>
                    )}

                    {isLoading ? (
                        <div className="text-center py-8 text-j-fg2 ">Carregando horários...</div>
                    ) : disponibilidades.length === 0 ? (
                        <div className="text-center py-8 text-j-fg2 ">
                            <p>Nenhum horário disponível.</p>
                            <p className="text-sm mt-2">O vendedor ainda não cadastrou disponibilidades.</p>
                        </div>
                    ) : (
                        <div className="space-y-4">
                            {Object.entries(groupedByDay).map(([dayKey, slots]) => (
                                <div key={dayKey}>
                                    <h4 className="font-semibold text-j-fg mb-2 capitalize">
                                        {formatDate(dayKey)}
                                    </h4>
                                    <div className="space-y-2">
                                        {slots.map(slot => {
                                            const tiposLogistica = Array.isArray(slot.tiposLogistica)
                                                ? slot.tiposLogistica
                                                : JSON.parse(slot.tiposLogistica || '["retirada"]');
                                            const isSelected = selectedSlot?.id === slot.id;

                                            return (
                                                <button
                                                    key={slot.id}
                                                    onClick={() => setSelectedSlot(slot)}
                                                    className={`w-full p-3 border rounded-xl text-left transition-all ${
                                                        isSelected
                                                            ? 'border-j-tint bg-j-tint-bg ring-2 ring-j-tint-bg'
                                                            : 'border-j-sep hover:border-j-tint hover:bg-j-fill '
                                                    }`}
                                                >
                                                    <div className="flex justify-between items-center">
                                                        <span className="font-medium text-j-fg ">
                                                            {formatTime(slot.horaInicio)} - {formatTime(slot.horaFim)}
                                                        </span>
                                                        <div className="flex gap-1">
                                                            {tiposLogistica.map(tipo => (
                                                                <span
                                                                    key={tipo}
                                                                    className="inline-flex items-center px-2 py-1 rounded-full text-xs bg-j-fill "
                                                                    title={getLogisticaLabel(tipo)}
                                                                >
                                                                    {getLogisticaIcon(tipo)} {getLogisticaLabel(tipo)}
                                                                </span>
                                                            ))}
                                                        </div>
                                                    </div>
                                                </button>
                                            );
                                        })}
                                    </div>
                                </div>
                            ))}
                        </div>
                    )}

                    {selectedSlot && (
                        <div className="mt-6 pt-4 border-t">
                            <button
                                onClick={handleAgendar}
                                disabled={isSubmitting}
                                className="w-full py-3 bg-j-tint text-j-tint-ink font-semibold rounded-xl hover:opacity-90 disabled:opacity-40 transition-colors"
                            >
                                {isSubmitting ? 'Agendando...' : 'Confirmar Agendamento'}
                            </button>
                        </div>
                    )}
                </div>
            </div>
        </div>
    );
};
